import SwiftUI
import PencilKit
/// Use PencilKit's native scroll view for both gestures and drawing. A second
/// scroll view around the canvas would compete for fingers and move ink twice.
struct PageViewport: UIViewControllerRepresentable {
    let book: Notebook
    let showTutor: () -> Void
    var turnPage: ((Int) -> Void)? = nil

    func makeUIViewController(context: Context) -> PageViewportController {
        PageViewportController(book: book, showTutor: showTutor)
    }
    func updateUIViewController(_ controller: PageViewportController, context: Context) {
        controller.showTutor = showTutor
        controller.turnPage = turnPage
        controller.refresh()
    }
    static func dismantleUIViewController(_ controller: PageViewportController, coordinator: ()) {
        controller.disconnect()
    }
}

@MainActor final class PageViewportController: UIViewController, PKCanvasViewDelegate, UIGestureRecognizerDelegate {
    private let book: Notebook
    var showTutor: () -> Void
    var turnPage: ((Int) -> Void)?
    var embeddedOnSheet = false
    private var canvas: PKCanvasView { book.canvas }
    private let sheet: UIHostingController<PaperBackground>
    private let textSheet = UIHostingController(rootView: PlacedTextLayer(items: []))
    private var shownBoxes: [PageText] = []
    private var textDrag: (original: PageText, resizing: Bool)?
    private var draftBox: PageText?
    private let textHandles = CAShapeLayer()
    private let textGrips = CAShapeLayer()
    private let figurePreview = CAShapeLayer()
    private var figurePoints: [CGPoint] = []
    private var previousTool: Tool?
    private lazy var pageSwipe = UIPanGestureRecognizer(target: self, action: #selector(swipePage(_:)))
    private var swipePageID: UUID?
    private var swipeStartY: CGFloat = 0
    private var enterAtBottom = false
    private var backgroundKey: BackgroundKey?
    private var displayedPage: UUID?
    private var appliedZoom: CGFloat = 1
    private var adjusting = false
    private var previousSelection: CGRect?
    private var lastRevealedNote: UUID?
    private var dragOrigin: CGPoint?
    private var dragStart: CGPoint?
    private var dragBox: CGRect?
    private let selectionBox = UIView()
    private let close = UIButton(type: .custom)
    private var pinchOrigin: (paper: CGPoint, scale: CGFloat)?
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(magnify(_:)))
    private lazy var drag = UIPanGestureRecognizer(target: self, action: #selector(selectArea(_:)))
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapPaper(_:)))

    // A draft, chat change or Pencil stroke shouldn't re-render the PDF.
    private struct BackgroundKey: Equatable {
        let id: UUID
        let index: ObjectIdentifier
        let exercise: Bool
        let text: [String?]
        let tutorNotes: [TutorMark]?
        let hideTutorNotes: Bool?
        let pictures: [PaperPicture]?
    }

    init(book: Notebook, showTutor: @escaping () -> Void) {
        self.book = book
        self.showTutor = showTutor
        var paper = book.page
        paper.textBoxes = nil
        sheet = UIHostingController(rootView: PaperBackground(page: paper, index: book.index, course: book.courseTitle))
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(navy).withAlphaComponent(0.075)
        view.accessibilityIdentifier = "writing-desk"
        view.clipsToBounds = true

        addChild(sheet)
        sheet.safeAreaRegions = []
        sheet.view.isUserInteractionEnabled = false
        sheet.view.backgroundColor = .clear
        sheet.view.bounds = PageRenderer.full
        sheet.view.layer.anchorPoint = .zero
        view.addSubview(sheet.view)
        sheet.didMove(toParent: self)

        // Keep movable text separate from the PDF. A drag redraws the text
        // overlay only. Exports use the same layer inside PaperBackground.
        addChild(textSheet)
        textSheet.safeAreaRegions = []
        textSheet.view.isUserInteractionEnabled = false
        textSheet.view.backgroundColor = .clear
        textSheet.view.bounds = PageRenderer.full
        textSheet.view.layer.anchorPoint = .zero
        view.addSubview(textSheet.view)
        textSheet.didMove(toParent: self)

        canvas.autoresizingMask = []
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.automaticallyAdjustsScrollIndicatorInsets = false
        canvas.isScrollEnabled = true
        canvas.panGestureRecognizer.isEnabled = !embeddedOnSheet
        canvas.isUserInteractionEnabled = true
        canvas.bounces = false
        canvas.bouncesZoom = false
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        view.addSubview(canvas)
        canvas.delegate = self
        for layer in [textHandles, textGrips, figurePreview] {
            layer.fillColor = nil
            layer.lineCap = .round
            layer.lineJoin = .round
            layer.actions = ["path": NSNull(), "hidden": NSNull(), "bounds": NSNull(), "position": NSNull()]
            view.layer.addSublayer(layer)
        }
        textHandles.lineDashPattern = [4, 4]
        textHandles.lineWidth = 1.4
        textHandles.strokeColor = UIColor(blueInk).cgColor
        textGrips.fillColor = UIColor(blueInk).cgColor
        textGrips.strokeColor = UIColor(ivory).cgColor
        textGrips.lineWidth = 2

        // The selection and its hit target stay in viewport points at every zoom.
        selectionBox.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.16)
        selectionBox.layer.borderColor = UIColor(rust).withAlphaComponent(0.85).cgColor
        selectionBox.layer.borderWidth = 1.5
        selectionBox.layer.cornerRadius = 7
        selectionBox.isUserInteractionEnabled = false
        selectionBox.isHidden = true
        view.addSubview(selectionBox)
        let config = UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
            .applying(UIImage.SymbolConfiguration(paletteColors: [UIColor(ivory), UIColor(navy)]))
        close.setImage(UIImage(systemName: "xmark.circle.fill", withConfiguration: config), for: .normal)
        close.bounds.size = CGSize(width: 44, height: 44)
        close.accessibilityIdentifier = "dismiss-selection"
        close.accessibilityLabel = "Dismiss selection on page"
        close.addTarget(self, action: #selector(clearSelection), for: .touchUpInside)
        close.isHidden = true
        view.addSubview(close)

        drag.maximumNumberOfTouches = 1
        drag.delegate = self
        tap.require(toFail: drag)
        pinch.delegate = self
        view.addGestureRecognizer(pinch)
        canvas.addGestureRecognizer(drag)
        canvas.addGestureRecognizer(tap)
        pageSwipe.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        pageSwipe.maximumNumberOfTouches = 1
        pageSwipe.cancelsTouchesInView = false
        pageSwipe.delaysTouchesBegan = false
        pageSwipe.delegate = self
        view.addGestureRecognizer(pageSwipe)
    }

    func disconnect() {
        turnPage = nil
        view.removeGestureRecognizer(pageSwipe)
        view.removeGestureRecognizer(pinch)
        if canvas.superview === view { canvas.panGestureRecognizer.isEnabled = true }
        canvas.removeGestureRecognizer(drag)
        canvas.removeGestureRecognizer(tap)
        if canvas.delegate === self { canvas.delegate = nil }
        if canvas.superview === view { canvas.removeFromSuperview() }
    }

    func refresh() {
        loadViewIfNeeded()
        let p = book.page
        let key = BackgroundKey(id: p.id, index: ObjectIdentifier(book.index), exercise: p.exercise,
                                text: [book.courseTitle, p.title, p.section, p.prompt, p.typed, p.ruling, p.annotation, p.workbookName, p.printedText],
                                tutorNotes: p.tutorNotes, hideTutorNotes: p.hideTutorNotes, pictures: p.pictures)
        if backgroundKey != key {
            var paper = p
            paper.textBoxes = nil
            sheet.rootView = PaperBackground(page: paper, index: book.index, course: book.courseTitle)
            backgroundKey = key
        }
        let selecting = book.tool == .select
        let shaping = book.tool == .shape && !book.locked
        let placingText = book.tool == .textBox && !book.locked
        if displayedPage != p.id || previousTool != book.tool {
            cancelEdit()
            previousTool = book.tool
        }
        book.applyInkTool()
        let canDraw = !book.locked && [.pen, .marker, .erase, .lasso].contains(book.tool)
        if canvas.isDrawingEnabled != canDraw { canvas.isDrawingEnabled = canDraw }
        // A finger moves the sheet in Pencil-only mode. With finger ink or a
        // rectangular selection active, two fingers can still pan and pinch.
        let pan = canvas.panGestureRecognizer
        let count = selecting || placingText || ((canDraw || shaping) && !book.pencilOnly) ? 2 : 1
        if pan.minimumNumberOfTouches != count { pan.minimumNumberOfTouches = count }
        let panTypes: [UITouch.TouchType] = book.tool == .pan ? [.direct, .indirect, .indirectPointer, .pencil] : [.direct, .indirect, .indirectPointer]
        let allowed = panTypes.map { NSNumber(value: $0.rawValue) }
        if pan.allowedTouchTypes != allowed { pan.allowedTouchTypes = allowed }
        let dragTypes: [UITouch.TouchType] = shaping && book.pencilOnly ? [.pencil] : [.pencil, .direct, .indirectPointer]
        let types = dragTypes.map { NSNumber(value: $0.rawValue) }
        if drag.allowedTouchTypes != types { drag.allowedTouchTypes = types }
        let dragEnabled = selecting || shaping || placingText
        if drag.isEnabled != dragEnabled { drag.isEnabled = dragEnabled }
        let tapEnabled = selecting || placingText
        if tap.isEnabled != tapEnabled { tap.isEnabled = tapEnabled }
        let swipeEnabled = turnPage != nil
        if pageSwipe.isEnabled != swipeEnabled { pageSwipe.isEnabled = swipeEnabled }
        if displayedPage != p.id || !embeddedOnSheet && abs(book.zoom - appliedZoom) > 0.00001 {
            view.setNeedsLayout()
        }
        // A saved tutor crop may be outside the current viewport.
        if book.tool == .pan, let region = book.selection, previousSelection != region,
           displayedPage == p.id, !view.bounds.contains(projection.displayRect(region)) {
            canvas.contentOffset = projection.offsetKeeping(CGPoint(x: region.midX, y: region.midY))
        }
        previousSelection = book.selection
        if let token=book.revealTutorNote,token != lastRevealedNote,displayedPage == p.id,
           let note=p.tutorNotes?.first(where:{$0.id==token}) {
            lastRevealedNote=token
            let rect=note.frame.insetBy(dx:-5,dy:-8)
            if !view.bounds.contains(projection.displayRect(rect)) {
                let offset=projection.offsetKeeping(CGPoint(x:rect.midX,y:rect.midY))
                canvas.setContentOffset(offset,animated:!UIAccessibility.isReduceMotionEnabled)
            }
        }
        if embeddedOnSheet {
            pinch.isEnabled=false
            canvas.panGestureRecognizer.isEnabled=false
        }
        updateLayers()
    }

    private var projection: PageProjection {
        PageProjection(page: PageRenderer.full.size, window: canvas.bounds.size,
                       scale: canvas.zoomScale, offset: canvas.contentOffset)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.width > 0, view.bounds.height > 0, !adjusting else { return }
        // On iPadOS 27 PencilKit can start a keyboard session for the
        // selection itself. Resizing the canvas during that transient safe-
        // area change would immediately discard the selected strokes.
        if #available(iOS 27.0, *), book.tool == .lasso, !canvas.selection.isEmpty,
           displayedPage == book.page.id, canvas.bounds.width == view.bounds.width,
           canvas.bounds.height > view.bounds.height, canvas.endEditing(true) {
            return
        }
        let changed = displayedPage != book.page.id
        let fitPage=min(1,max(0.25,view.bounds.height/view.bounds.width*760/1040))
        let requested:CGFloat = embeddedOnSheet ? 1 : book.fittingPage ? fitPage : min(5, max(0.25, book.zoom))
        guard changed || canvas.bounds.size != view.bounds.size || abs(requested - appliedZoom) > 0.00001 else { return }
        let focus = projection.center
        cancelEdit()
        adjusting = true
        defer { adjusting = false }
        if pinchOrigin != nil {
            pinchOrigin = nil
            canvas.panGestureRecognizer.isEnabled = true
        }
        canvas.stopScrollingAndZooming()
        canvas.frame = view.bounds
        if changed { canvas.contentSize = projection.scaledSize }
        displayedPage = book.page.id
        appliedZoom = requested
        if !embeddedOnSheet && book.fittingPage && abs(book.zoom-requested)>0.0001 {
            DispatchQueue.main.async { [weak self] in
                guard let self,self.book.fittingPage,abs(self.appliedZoom-requested)<0.0001 else{return}
                self.book.zoom=requested
            }
        }
        let fit = view.bounds.width / PageRenderer.full.width
        canvas.maximumZoomScale = max(canvas.minimumZoomScale, fit * 5)
        canvas.minimumZoomScale = fit * 0.25
        canvas.maximumZoomScale = fit * 5
        // Keep one recognizer in charge of the focal point. On some iPadOS
        // versions PKCanvasView clamps a native spread at its fit-width scale.
        canvas.pinchGestureRecognizer?.isEnabled = false
        canvas.setZoomScale(fit * requested, animated: false)
        let map = projection
        canvas.contentSize = map.scaledSize
        centerSmallPage()
        // Open each new page at the top. A resize or menu zoom instead preserves
        // the point the student was working on, within the paper's edges.
        canvas.contentOffset = changed ? map.offsetKeeping(CGPoint(x: PageRenderer.full.midX, y: enterAtBottom ? PageRenderer.full.maxY : 0))
                                       : map.offsetKeeping(focus)
        if changed {enterAtBottom=false}
        updateLayers()
    }

    private func centerSmallPage() {
        let map = projection
        let insets = UIEdgeInsets(top: map.insetY, left: map.insetX, bottom: map.insetY, right: map.insetX)
        if canvas.contentInset != insets { canvas.contentInset = insets }
    }

    private func updateLayers() {
        guard isViewLoaded, canvas.bounds.width > 0 else { return }
        let map = projection
        sheet.view.transform = CGAffineTransform(scaleX: map.scale, y: map.scale)
        sheet.view.layer.position = CGPoint(x: -map.offset.x, y: -map.offset.y)
        textSheet.view.transform = sheet.view.transform
        textSheet.view.layer.position = sheet.view.layer.position
        drawEdits(map)
        let percent = Int((map.scale * map.page.width / map.window.width * 100).rounded())
        canvas.accessibilityValue = "Zoom \(percent)%, center \(Int(map.center.x.rounded())), \(Int(map.center.y.rounded()))"
        if book.tool == .textBox {
            let items = book.page.textBoxes ?? []
            canvas.accessibilityValue = "Text boxes \(items.count)" + items.map {
                " at \(Int($0.origin.x)), \(Int($0.origin.y)), width \(Int($0.width))"
            }.joined(separator: " ·")
        } else if book.tool == .lasso {
            let bounds = canvas.drawing.bounds
            let origin = bounds.isNull ? CGPoint.zero : bounds.origin
            canvas.accessibilityValue = "Ink at \(Int(origin.x)), \(Int(origin.y))"
            if #available(iOS 27.0, *) { canvas.accessibilityValue? += ", \(canvas.selection.count) selected" }
        }
        view.accessibilityValue = canvas.accessibilityValue
        let region = dragBox ?? book.selection
        selectionBox.isHidden = region == nil
        close.isHidden = region == nil || dragStart != nil
        if let region {
            let frame = map.displayRect(region)
            selectionBox.frame = frame
            close.center = CGPoint(x: min(view.bounds.maxX - 23, max(23, frame.maxX)),
                                   y: min(view.bounds.maxY - 23, max(23, frame.minY)))
        }
    }

    // A second finger can turn a selection gesture into navigation. Never
    // commit a rectangle from the abandoned one-finger drag.
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        cancelEdit()
        updateLayers()
    }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        cancelEdit()
        updateLayers()
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if !adjusting { updateLayers() }
    }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !adjusting else { return }
        centerSmallPage()
        updateLayers()
    }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        guard !adjusting, canvas.bounds.width > 0 else { return }
        let map = projection
        if canvas.contentSize != map.scaledSize { canvas.contentSize = map.scaledSize }
        centerSmallPage()
        appliedZoom = min(5, max(0.25, map.scale * map.page.width / map.window.width))
        if abs(book.zoom - appliedZoom) > 0.00001 { book.zoom = appliedZoom }
        updateLayers()
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard canvasView === canvas, canvas.delegate === self, !book.locked else { return }
        book.strokeCount = canvasView.drawing.strokes.count
        book.handwritingRevision += 1
        book.saveInk()
        if book.tool == .lasso { updateLayers() }
    }

    func canvasViewSelectionDidChange(_ canvasView: PKCanvasView) {
        guard canvasView === canvas, book.tool == .lasso else { return }
        if #available(iOS 27.0, *), !canvas.selection.isEmpty { canvas.endEditing(true) }
        updateLayers()
        view.setNeedsLayout()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === drag, gestureRecognizer.numberOfTouches == 0 {
            // UIPan may report zero initial translation after the touch moved
            // past the recognition threshold. Keep the actual touchdown.
            dragOrigin = touch.location(in: view)
        }
        if gestureRecognizer === pageSwipe && gestureRecognizer.numberOfTouches > 0 { swipePageID = nil }
        return true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === pageSwipe { return allowsPageSwipe }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === pageSwipe || other === pageSwipe { return true }
        if gestureRecognizer === pinch { return other === canvas.panGestureRecognizer || other === drag }
        return gestureRecognizer === drag && (other === canvas.panGestureRecognizer || other === pinch)
    }

    /// Keep the original point on the paper under the moving midpoint of both
    /// touches. Apply the zoom to PencilKit so it redraws strokes at full detail.
    @objc private func magnify(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            let focus = gesture.location(in: view)
            if gesture.state == .began {
                cancelEdit()
                swipePageID = nil
                book.fittingPage=false
                canvas.stopScrollingAndZooming()
                canvas.panGestureRecognizer.isEnabled = false
                pinchOrigin = (projection.paperPoint(focus), canvas.zoomScale)
            }
            guard let start = pinchOrigin else { return }
            let scale = min(canvas.maximumZoomScale, max(canvas.minimumZoomScale, start.scale * gesture.scale))
            adjusting = true
            canvas.setZoomScale(scale, animated: false)
            let map = projection
            if canvas.contentSize != map.scaledSize { canvas.contentSize = map.scaledSize }
            centerSmallPage()
            canvas.contentOffset = map.offsetKeeping(start.paper, at: focus)
            adjusting = false
            updateLayers()
        case .ended, .cancelled, .failed:
            guard pinchOrigin != nil else { return }
            pinchOrigin = nil
            canvas.panGestureRecognizer.isEnabled = true
            let map = projection
            appliedZoom = min(5, max(0.25, map.scale * map.page.width / map.window.width))
            if abs(book.zoom - appliedZoom) > 0.00001 { book.zoom = appliedZoom }
            updateLayers()
        default: break
        }
    }

    @objc private func selectArea(_ gesture: UIPanGestureRecognizer) {
        guard pinchOrigin == nil else { cancelEdit(); return }
        let location = gesture.location(in: view)
        if gesture.state == .began {
            let translation = gesture.translation(in: view)
            let start = projection.paperPoint(dragOrigin ?? CGPoint(x: location.x - translation.x, y: location.y - translation.y))
            dragOrigin = nil
            dragStart = PageRenderer.full.contains(start) ? start : nil
            if book.tool == .textBox, let item = textBox(at: start) {
                let grip = CGPoint(x: item.frame.maxX, y: item.frame.maxY)
                textDrag = (item, hypot(start.x - grip.x, start.y - grip.y) * projection.scale < 25)
            }
        }
        if book.tool == .shape || book.tool == .textBox {
            editOnPaper(gesture, at: projection.paperPoint(location))
            return
        }
        guard book.tool == .select else { return }
        if let start = dragStart, gesture.state != .cancelled && gesture.state != .failed {
            let end = projection.paperPoint(location)
            let box = CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y)
                .standardized.intersection(PageRenderer.full)
            dragBox = box.isNull ? nil : box
        }
        switch gesture.state {
        case .ended:
            if let box = dragBox, box.width > 8, box.height > 8 {
                book.selection = box
                showTutor()
            }
            dragStart = nil; dragBox = nil
        case .failed, .cancelled:
            dragStart = nil; dragBox = nil
        default: break
        }
        updateLayers()
    }

    @objc private func clearSelection() {
        dragStart = nil; dragBox = nil
        book.clearSelection()
        updateLayers()
    }
}

private extension PageViewportController {
    var allowsPageSwipe: Bool {
        guard book.zoom <= 1.001, pinchOrigin == nil, !canvas.isRulerActive,
              ![.began, .changed].contains(canvas.drawingGestureRecognizer.state) else { return false }
        return book.tool == .pan || (book.pencilOnly && [.pen, .marker, .erase].contains(book.tool))
    }

    // A passive observer lets the native pan judge its own movement. This
    // recognizer never receives Pencil touches and never takes over a pinch.
    @objc func swipePage(_ gesture: UIPanGestureRecognizer) {
        let d = gesture.translation(in: view)
        switch gesture.state {
        case .began:
            // iPadOS starts a pan at zero translation. Determine direction
            // only after there is enough motion to distinguish it from jitter.
            swipeStartY = canvas.contentOffset.y
            swipePageID = allowsPageSwipe ? book.page.id : nil
        case .changed:
            if gesture.numberOfTouches != 1 || !allowsPageSwipe {
                swipePageID = nil
            }
        case .ended:
            defer { swipePageID = nil }
            guard allowsPageSwipe, swipePageID == book.page.id, !canvas.isZooming else{return}
            if abs(d.x)>max(55,view.bounds.width*0.11),abs(d.x)>abs(d.y)*2.2 {
                turnPage?(d.x < 0 ? 1 : -1)
            } else if abs(d.y)>abs(d.x)*1.7 {
                let edge = d.y < 0 ? canvas.contentSize.height - canvas.bounds.height + canvas.contentInset.bottom : -canvas.contentInset.top
                let travel = abs(edge-swipeStartY)
                guard abs(d.y)>travel+64 else{return}
                let delta = d.y < 0 ? 1 : -1
                guard book.workbookIndices.indices.contains(book.place+delta) else{return}
                enterAtBottom = delta < 0
                turnPage?(delta)
            }
        case .cancelled, .failed: swipePageID = nil
        default: break
        }
    }

    func cancelEdit() {
        dragStart = nil
        dragBox = nil
        draftBox = nil
        textDrag = nil
        figurePoints.removeAll(keepingCapacity: true)
    }

    func drawEdits(_ map: PageProjection) {
        var boxes = book.page.textBoxes ?? []
        if let draftBox, let i = boxes.firstIndex(where: { $0.id == draftBox.id }) { boxes[i] = draftBox }
        if shownBoxes != boxes {
            textSheet.rootView = PlacedTextLayer(items: boxes)
            shownBoxes = boxes
        }
        if book.tool == .textBox {
            let frames = UIBezierPath(), grips = UIBezierPath()
            for item in boxes {
                let r = map.displayRect(item.frame)
                frames.append(UIBezierPath(roundedRect: r.insetBy(dx: -4, dy: -4), cornerRadius: 5))
                grips.append(UIBezierPath(ovalIn: CGRect(x: r.maxX - 4, y: r.maxY - 4, width: 14, height: 14)))
            }
            textHandles.path = frames.cgPath
            textGrips.path = grips.cgPath
        } else {
            textHandles.path = nil
            textGrips.path = nil
        }
        guard !figurePoints.isEmpty else { figurePreview.path = nil; return }
        let path = UIBezierPath()
        for (index, point) in figurePoints.enumerated() {
            let pixel = map.displayRect(CGRect(origin: point, size: .zero)).origin
            if index == 0 { path.move(to: pixel) } else { path.addLine(to: pixel) }
        }
        figurePreview.strokeColor = UIColor(Color(ink: book.activeColor)).cgColor
        figurePreview.lineWidth = book.penWidth * map.scale
        figurePreview.path = path.cgPath
    }

    func textBox(at point: CGPoint) -> PageText? {
        let radius = 15 / projection.scale
        return book.page.textBoxes?.last { box in
            box.frame.insetBy(dx: -radius, dy: -radius).contains(point)
        }
    }

    @objc func tapPaper(_ gesture: UITapGestureRecognizer) {
        if book.tool == .select { clearSelection(); return }
        guard book.tool == .textBox, !book.locked, presentedViewController == nil else { return }
        let point = projection.paperPoint(gesture.location(in: view))
        guard PageRenderer.full.contains(point) else { return }
        let existing = textBox(at: point)
        let item = existing ?? PageText(text: "", origin: point, color: book.activeColor)
        let pageID = book.page.id
        let panel = PageTextEditor(item: item, editing: existing != nil) { [weak self] updated in
            guard let self, self.book.page.id == pageID, !self.book.locked else { return }
            var boxes = self.book.page.textBoxes ?? []
            if let existing {
                guard let index = boxes.firstIndex(where: { $0.id == existing.id }) else { return }
                if let updated { boxes[index] = updated } else { boxes.remove(at: index) }
            } else if let updated {
                boxes.append(updated)
            }
            self.book.replaceTextBoxes(boxes, action: updated == nil ? "Delete text" : "Edit text")
            self.updateLayers()
        }
        let host = UIHostingController(rootView: panel)
        host.preferredContentSize = CGSize(width: 505, height: 450)
        host.modalPresentationStyle = .formSheet
        host.overrideUserInterfaceStyle = .light
        present(host, animated: true)
    }

    func editOnPaper(_ gesture: UIPanGestureRecognizer, at location: CGPoint) {
        guard let start = dragStart, !book.locked, displayedPage == book.page.id,
              gesture.state != .cancelled, gesture.state != .failed else {
            cancelEdit()
            updateLayers()
            return
        }
        let paper = PageRenderer.full
        let end = CGPoint(x: max(0, min(paper.maxX, location.x)), y: max(0, min(paper.maxY, location.y)))
        let figure = book.writing.figure ?? .line
        if book.tool == .shape {
            figurePoints = figure.points(from: start, to: end, width: book.penWidth)
        } else if let drag = textDrag {
            var box = drag.original
            if drag.resizing { box.width = min(paper.maxX - box.origin.x, box.width + end.x - start.x) }
            else {
                box.origin.x += end.x - start.x
                box.origin.y += end.y - start.y
            }
            box = box.fitted(to: paper)
            if box.frame.height <= paper.height { draftBox = box }
        }
        if gesture.state == .ended {
            if book.tool == .shape, let stroke = figure.stroke(points: figurePoints, width: book.penWidth,
                                                                color: UIColor(Color(ink: book.activeColor))) {
                var drawing = canvas.drawing
                drawing.strokes.append(stroke)
                book.replaceInk(drawing, action: figure.rawValue)
            } else if let draftBox, let drag = textDrag, var boxes = book.page.textBoxes,
                      let index = boxes.firstIndex(where: { $0.id == draftBox.id }) {
                boxes[index] = draftBox
                book.replaceTextBoxes(boxes, action: drag.resizing ? "Resize text" : "Move text")
            }
            cancelEdit()
        }
        updateLayers()
    }
}
