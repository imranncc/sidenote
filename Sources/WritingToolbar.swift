import SwiftUI
import PencilKit

enum PenStyle: String, CaseIterable, Codable {
    case pen = "Pen", monoline = "Monoline", fountain = "Fountain pen"
    case pencil = "Pencil", crayon = "Crayon", watercolor = "Watercolor"

    var ink: PKInk.InkType {
        switch self {
        case .pen: .pen
        case .monoline: .monoline
        case .fountain: .fountainPen
        case .pencil: .pencil
        case .crayon: .crayon
        case .watercolor: .watercolor
        }
    }
}

enum EraserMode: String, CaseIterable, Codable {
    case stroke = "Whole stroke", partial = "Partial"
    static var widths: ClosedRange<CGFloat> { PKEraserTool.EraserType.fixedWidthBitmap.validWidthRange }

    func tool(width: CGFloat?) -> PKEraserTool {
        if self == .stroke { return PKEraserTool(.vector) }
        let w = width ?? PKEraserTool.EraserType.fixedWidthBitmap.defaultWidth
        return PKEraserTool(.fixedWidthBitmap, width: max(Self.widths.lowerBound, min(w, Self.widths.upperBound)))
    }
}

struct EraserOptions: View {
    let book: Notebook
    var body: some View {
        Picker("Erase", selection: Binding(get: { book.writing.eraserMode ?? .stroke },
                                          set: { book.writing.eraserMode = $0 })) {
            ForEach(EraserMode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
        }.pickerStyle(.segmented).accessibilityIdentifier("eraser-mode")
        if book.writing.eraserMode == .partial {
            let width = Binding<CGFloat>(
                get: { EraserMode.partial.tool(width: book.writing.eraserWidth).width },
                set: { book.writing.eraserWidth = $0 })
            HStack(spacing: 12) {
                Image(systemName: "circle").font(.caption)
                Slider(value: width, in: EraserMode.widths)
                    .accessibilityLabel("Eraser width").accessibilityIdentifier("eraser-width")
                Image(systemName: "circle").font(.title)
            }
        }
    }
}

struct WritingToolbar: View {
    let book: Notebook
    let narrow: Bool
    let showTutor: () -> Void
    @State private var ruler = false
    @State private var eraserOptions = false
    @State private var introduced: Set<Tool> = []

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: narrow ? 0 : 2) {
                ForEach(Tool.allCases, id: \.self) { tool in
                    switch tool {
                    case .shape: shapes
                    case .lasso:
                        control(tool)
                        if #available(iOS 27.0, *), book.tool == .lasso {
                            Button {
                                book.canvas.selection = Set(book.canvas.drawing.strokes.map(\.id))
                            } label: {
                                Label("All", systemImage: "selection.pin.in.out")
                                    .font(.subheadline.weight(.medium)).frame(minWidth: 60, minHeight: 40)
                            }
                            .accessibilityLabel("Select all ink").accessibilityIdentifier("select-all-ink")
                            .disabled(book.strokeCount == 0 || book.locked)
                        }
                    case .erase:
                        control(tool)
                            .popover(isPresented: $eraserOptions) {
                                VStack(alignment: .leading, spacing: 16) {
                                    Text("Eraser").font(.system(.title2, design: .serif))
                                    EraserOptions(book: book)
                                }
                                .padding(20).frame(width: 306).background(cream)
                                .presentationCompactAdaptation(.popover)
                            }
                    default: control(tool)
                    }
                }
                Button {
                    if book.tool != .pen && book.tool != .marker { choose(.pen) }
                    ruler.toggle()
                    book.canvas.isRulerActive = ruler
                } label: {
                    Image(systemName: "ruler").frame(width: 40, height: 40)
                        .background(ruler ? navy.opacity(0.1) : .clear, in: Capsule())
                }
                .accessibilityLabel("Ruler").accessibilityIdentifier("ruler")
                .accessibilityValue(ruler ? "On" : "Off")
                Button { book.activeSheet = .edit } label: {
                    Image(systemName: "textformat").frame(width: 38, height: 44)
                }.accessibilityLabel("Page details and typing").accessibilityIdentifier("type")
                rule
                QuickPalette(book: book)
                Button { book.activeSheet = .ink } label: {
                    Image(systemName: "slider.horizontal.3").frame(width: 38, height: 42)
                }.accessibilityLabel("Pen settings")
                rule
                Button { book.canvas.undoManager?.undo() } label: {
                    Image(systemName: "arrow.uturn.backward").frame(width: 38, height: 42)
                }.accessibilityLabel("Undo").accessibilityIdentifier("undo")
                    .accessibilityValue("\(book.strokeCount) strokes")
                Button { book.canvas.undoManager?.redo() } label: {
                    Image(systemName: "arrow.uturn.forward").frame(width: 38, height: 42)
                }.accessibilityLabel("Redo").accessibilityIdentifier("redo")
                rule
                Menu {
                    Button("Fit page",systemImage:"arrow.down.right.and.arrow.up.left"){
                        let view=book.canvas.bounds.size
                        guard view.width>0,view.height>0 else{return}
                        book.fittingPage=true
                        book.zoom=max(0.25,min(1,view.height/view.width*760/1040))
                    }.accessibilityIdentifier("fit-page")
                    Button("Fit width",systemImage:"arrow.left.and.right"){book.fittingPage=false;book.zoom=1}
                    ForEach([25,50,75,100,125,150,200,250,300,400,500], id: \.self) { level in
                        Button("\(level)%") { book.fittingPage=false;book.zoom = CGFloat(level) / 100 }
                    }
                } label: {
                    Text("\(Int((book.zoom * 100).rounded()))%")
                        .font(.subheadline.monospacedDigit()).frame(minWidth: 50, minHeight: 42)
                }.accessibilityLabel("Zoom")
            }.padding(.horizontal, narrow ? 7 : 13).frame(height: 52)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(ivory.opacity(0.6))
        .onChange(of: book.tool) { _, tool in
            if tool != .pen && tool != .marker { hideRuler() }
        }
        .onDisappear { hideRuler() }
    }

    private var rule: some View { Divider().frame(height: 23).padding(.horizontal, 4) }

    private func hideRuler() {
        if ruler || book.canvas.isRulerActive {
            book.canvas.isRulerActive = false
            ruler = false
        }
    }

    private func choose(_ tool: Tool) {
        if tool == .select {
            if book.tool == .select || book.selection != nil { book.clearSelection() }
            else { book.tool = .select; showTutor() }
            return
        }
        if tool == book.tool {
            if tool == .pen || tool == .marker { book.activeSheet = .ink }
            if tool == .erase { eraserOptions = true }
        }
        book.selection = nil
        book.tool = tool
        if introduced.insert(tool).inserted, book.notice == nil {
            switch tool {
            case .textBox: book.notice = "Tap to add or edit text. Drag to move, or pull the blue handle to resize."
            case .lasso: book.notice = "Circle handwriting, then drag the selected ink to move it."
            case .shape: book.notice = book.pencilOnly ? "Drag with Apple Pencil to draw a shape." : "Drag across the page to draw a shape."
            default: break
            }
        }
    }

    @ViewBuilder private func control(_ tool: Tool) -> some View {
        let label = tool == .select ? "Ask here" : tool.rawValue
        Button { choose(tool) } label: {
            HStack(spacing: 5) {
                Image(systemName: tool.icon).font(.system(size: 18))
                if tool == .select && !narrow { Text("Ask here").font(.subheadline.weight(.medium)) }
                if tool == .erase && tool == book.tool {
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
            }
            .padding(.horizontal, 8).frame(minWidth: 40, minHeight: 40)
            .background(book.tool == tool ? navy.opacity(0.1) : .clear, in: Capsule())
        }
        .accessibilityLabel(label).accessibilityIdentifier("tool." + tool.rawValue)
        .accessibilityAddTraits(book.tool == tool ? .isSelected : [])
        .accessibilityValue(tool == .erase ? (book.writing.eraserMode ?? .stroke).rawValue :
                            tool == .pen ? (book.writing.penStyle ?? .pen).rawValue : "")
        .help(tool == .erase ? "Eraser · Tap again for options" : label)
        .contextMenu {
            if tool == .erase {
                ForEach(EraserMode.allCases, id: \.self) { mode in
                    Button(mode.rawValue) {
                        book.writing.eraserMode = mode
                        book.selection = nil
                        book.tool = .erase
                    }
                }
            }
            if tool == .pen {
                ForEach(PenStyle.allCases, id: \.self) { style in
                    Button(style.rawValue) {
                        book.writing.penStyle = style
                        book.selection = nil
                        book.tool = .pen
                    }
                }
            }

        }
    }

    private var shapes: some View {
        Menu {
            ForEach(InkFigure.allCases, id: \.self) { kind in
                Button(kind.rawValue, systemImage: kind.icon) {
                    book.writing.figure = kind
                    choose(.shape)
                }.accessibilityIdentifier("shape." + kind.rawValue)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: book.tool == .shape ? (book.writing.figure ?? .line).icon : Tool.shape.icon)
                    .font(.system(size: 17))
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
            .frame(width: 46, height: 40)
            .background(book.tool == .shape ? navy.opacity(0.1) : .clear, in: Capsule())
        }
        .accessibilityLabel("Shapes").accessibilityIdentifier("tool.Shapes")
        .accessibilityValue(book.tool == .shape ? (book.writing.figure ?? .line).rawValue : "")
    }
}
