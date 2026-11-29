import SwiftUI
import PencilKit


struct ContinuousWorkbook:UIViewControllerRepresentable {
    let book:Notebook
    let showTutor:()->Void
    func makeUIViewController(context:Context)->WorkbookScrollController { WorkbookScrollController(book,showTutor) }
    func updateUIViewController(_ vc:WorkbookScrollController,context:Context) {vc.editor.showTutor=showTutor;vc.refresh()}
    static func dismantleUIViewController(_ vc:WorkbookScrollController,coordinator:()){vc.disconnect()}
}

// Promote a visible sheet before UIKit chooses its touch target. A Pencil
// touchdown on the adjacent page can begin a stroke immediately.
private final class WorkbookSurface:UIView {
    var focus:((CGPoint)->Void)?
    override func hitTest(_ point:CGPoint,with event:UIEvent?)->UIView? {
        if event?.type == .touches,pointInside(point) {focus?(point)}
        return super.hitTest(point,with:event)
    }
    private func pointInside(_ p:CGPoint)->Bool {bounds.contains(p)}
}

@MainActor final class WorkbookScrollController:UIViewController,UIScrollViewDelegate {
    let book:Notebook
    let editor:PageViewportController
    private let scroll=UIScrollView(), surface=WorkbookSurface()
    private var indices:[Int]=[],ids:[UUID]=[]
    private var axis:WorkbookLayout = .vertical
    private var mounted:UUID?, oldWindow:CGSize = .zero
    private var applied:CGFloat = -1
    private var updating=false
    private var previews:[UUID:UIHostingController<PageThumb>]=[:]
    private let paper=PageRenderer.full.size
    private let gap:CGFloat=16
    init(_ book:Notebook,_ show:@escaping ()->Void){
        self.book=book;editor=PageViewportController(book:book,showTutor:show)
        editor.embeddedOnSheet=true
        super.init(nibName:nil,bundle:nil)
    }
    @available(*,unavailable) required init?(coder:NSCoder){fatalError()}
    override func viewDidLoad(){
        super.viewDidLoad()
        view.addSubview(scroll);scroll.frame=view.bounds;scroll.autoresizingMask=[.flexibleWidth,.flexibleHeight]
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.delegate=self;scroll.delaysContentTouches=false;scroll.canCancelContentTouches=true
        scroll.panGestureRecognizer.allowedTouchTypes=[UITouch.TouchType.direct, .indirect, .indirectPointer].map{NSNumber(value:$0.rawValue)}
        scroll.backgroundColor=UIColor(navy).withAlphaComponent(0.085)
        scroll.accessibilityIdentifier="workbook-scroll-surface"
        surface.autoresizesSubviews=false
        scroll.addSubview(surface)
        addChild(editor);editor.view.autoresizingMask=[];surface.addSubview(editor.view);editor.didMove(toParent:self)
        surface.focus={ [weak self] p in self?.focusAt(p) }
    }
    func disconnect(){
        scroll.delegate=nil;surface.focus=nil;editor.disconnect()
        for id in Array(previews.keys){removePreview(id)}
    }
    private var grid: SheetGrid { SheetGrid(axis: axis, paper: paper, gap: gap, count: indices.count) }
    private var vertical: Bool { axis == .vertical }
    private var stride: CGFloat { (vertical ? paper.height : paper.width) + gap }
    private func rect(_ pos: Int) -> CGRect { grid.rect(pos) }
    private func position(_ point: CGPoint) -> Int { grid.position(point) }
    private func focusAt(_ p:CGPoint){
        guard !updating,!scroll.isZooming, !indices.isEmpty else{return}
        let pos=position(p)
        if rect(pos).contains(p){activate(pos)}
    }
    private func activate(_ pos:Int){
        guard indices.indices.contains(pos),book.pages.indices.contains(indices[pos]),book.pages[indices[pos]].id==ids[pos],book.active != indices[pos],!book.locked else{return}
        let tool=book.tool
        book.open(indices[pos]);book.tool=tool
        mount(pos);tile()
    }
    private func mount(_ pos:Int){
        mounted=ids[pos];removePreview(ids[pos])
        editor.view.frame=rect(pos);editor.refresh();editor.view.setNeedsLayout();editor.view.layoutIfNeeded()
        surface.bringSubviewToFront(editor.view)
    }
    private func removePreview(_ id:UUID){
        guard let c=previews.removeValue(forKey:id) else{return}
        c.willMove(toParent:nil);c.view.removeFromSuperview();c.removeFromParent()
    }
    private func tile(){
        guard !updating,!indices.isEmpty,scroll.bounds.width>0 else{return}
        let visible=surface.convert(scroll.bounds,from:scroll)
        let a=position(visible.origin),b=position(CGPoint(x:visible.maxX,y:visible.maxY))
        let range=grid.previews(from:a,to:b)
        let keep=Set(range.map{ids[$0]})
        for id in Array(previews.keys) where !keep.contains(id)||id==mounted {removePreview(id)}
        for pos in range where ids[pos] != mounted {
            let id=ids[pos]
            if previews[id]==nil {
                let c=UIHostingController(rootView:PageThumb(book:book,page:book.pages[indices[pos]],reading:true))
                c.safeAreaRegions=[];c.view.autoresizingMask=[];c.view.isUserInteractionEnabled=false
                addChild(c);surface.insertSubview(c.view,belowSubview:editor.view);c.didMove(toParent:self)
                previews[id]=c
            }
            previews[id]?.view.frame=rect(pos)
        }
    }
    func refresh(){
        loadViewIfNeeded()
        let group=book.workbookIndices
        let nextIDs=group.map{book.pages[$0].id}
        let nextAxis=book.writing.readingLayout ?? .vertical
        let changed=nextIDs != ids || nextAxis != axis
        indices=group;ids=nextIDs;axis=nextAxis
        if changed {for id in Array(previews.keys){removePreview(id)}}
        guard let pos=ids.firstIndex(of:book.page.id) else{return}
        let destination=mounted != book.page.id || changed
        if destination {mount(pos)} else {editor.refresh()}
        let editing=[Tool.select,.textBox].contains(book.tool) || (!book.pencilOnly && book.tool != .pan)
        scroll.panGestureRecognizer.minimumNumberOfTouches=editing ? 2:1
        arrange(jump:destination || oldWindow == .zero)
    }
    override func viewDidLayoutSubviews(){super.viewDidLayoutSubviews();arrange(jump:oldWindow == .zero)}
    private func arrange(jump:Bool){
        let win=scroll.bounds.size
        guard !updating,win.width>0,win.height>0,!indices.isEmpty,!scroll.isZooming else{return}
        let fit=win.width/paper.width
        let requested=book.fittingPage ? min(1,win.height/(paper.height*fit)):book.zoom
        let scale=max(0.25,min(5,requested))*fit
        let total=CGFloat(indices.count)*stride-gap
        let size=CGSize(width:vertical ? paper.width:total,height:vertical ? total:paper.height)
        let resizing=oldWindow != win || surface.bounds.size != size
        guard jump || resizing || abs(scale-applied)>0.0001 else{tile();return}
        let focus=surface.convert(CGPoint(x:scroll.bounds.midX,y:scroll.bounds.midY),from:scroll)
        updating=true
        if resizing {
            scroll.minimumZoomScale=min(scroll.minimumZoomScale,1);scroll.maximumZoomScale=max(scroll.maximumZoomScale,1)
            scroll.setZoomScale(1,animated:false)
            surface.frame=CGRect(origin:.zero,size:size);scroll.contentSize=size
        }
        scroll.maximumZoomScale=max(scroll.minimumZoomScale,fit*5)
        scroll.minimumZoomScale=fit*0.25;scroll.maximumZoomScale=fit*5
        scroll.setZoomScale(scale,animated:false);applied=scale;oldWindow=win
        // The initial document can grow from zero to tens of thousands of
        // points. Keep the editable controller exactly one sheet tall.
        let start=rect(book.place)
        editor.view.frame=start
        editor.view.setNeedsLayout();editor.view.layoutIfNeeded()
        insets()
        var target=CGPoint(x:focus.x*scale-win.width/2,y:focus.y*scale-win.height/2)
        if jump {target=CGPoint(x:start.minX*scale-scroll.contentInset.left,y:start.minY*scale-scroll.contentInset.top)}
        let inset=scroll.contentInset
        target.x=max(-inset.left,min(target.x,scroll.contentSize.width-win.width+inset.right))
        target.y=max(-inset.top,min(target.y,scroll.contentSize.height-win.height+inset.bottom))
        scroll.setContentOffset(target,animated:false)
        updating=false;tile()
        if book.fittingPage && abs(book.zoom-requested)>0.0001 {
            DispatchQueue.main.async { [weak self] in if let self,self.book.fittingPage {self.book.zoom=requested} }
        }
    }
    private func insets(){
        let x=max(0,(scroll.bounds.width-scroll.contentSize.width)/2),y=max(0,(scroll.bounds.height-scroll.contentSize.height)/2)
        scroll.contentInset=UIEdgeInsets(top:y,left:x,bottom:y,right:x)
    }
    func viewForZooming(in scrollView:UIScrollView)->UIView?{surface}
    func scrollViewDidZoom(_ scrollView:UIScrollView){if !updating{insets();tile()}}
    func scrollViewDidEndZooming(_ scrollView:UIScrollView,with view:UIView?,atScale scale:CGFloat){
        guard !updating,scroll.bounds.width>0 else{return}
        applied=scale;book.fittingPage=false;book.zoom=scale*paper.width/scroll.bounds.width;settle()
    }
    func scrollViewDidScroll(_ scrollView:UIScrollView){tile()}
    func scrollViewDidEndDragging(_ scrollView:UIScrollView,willDecelerate decelerate:Bool){if !decelerate{settle()}}
    func scrollViewDidEndDecelerating(_ scrollView:UIScrollView){settle()}
    private func settle(){guard !indices.isEmpty else{return};let p=surface.convert(CGPoint(x:scroll.bounds.midX,y:scroll.bounds.midY),from:scroll);activate(position(p))}
}
