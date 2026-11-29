import SwiftUI
import PencilKit

struct WritingPreferences:Codable {
    var tutorChats:[String:TutorChatList]?
    var readingLayout: WorkbookLayout?
    var pencilOnly=true
    var penWidth:CGFloat=3.2
    var markerWidth:CGFloat=22
    var pen=0x1D2A44
    var marker=0xFFD747
    var pens=[0x1D2A44,0x305CA4,0xA64325,0x1E7356,0x7043A6]
    var markers=[0xFFD747,0xFF9965,0xF69ABB,0x70DABB,0x8CCBFF]
    var split:CGFloat?
    var shareCurrentPage:Bool?
    var sharePreviousPage:Bool?
    var custom:[Int]=[]
    // Optional additions keep every existing writing.json readable.
    var penStyle: PenStyle?
    var eraserMode: EraserMode?
    var eraserWidth: CGFloat?
    var figure: InkFigure?
    var markerOpacity: Double?
    static let inks=[0x171717,0x4E5360,0x8292A1,0x754532,0xA64325,0xE25D2E,0xF29A35,0xFFD747,
                     0x1D2A44,0x305CA4,0x327DDE,0x26A8BF,0x086760,0x1E7356,0x64A13B,0xBBC044,
                     0x492B77,0x7043A6,0x9972D8,0xBD53A8,0xB22554,0xDE3F49,0xE47886,0xFFFFFF,
                     0xA0B7DA,0x8CCBFF,0x70DABB,0xABE695,0xFFCC7C,0xFF9965,0xF69ABB,0xC7B2FB]
}
extension Color {
    init(ink value:Int){self.init(red:Double((value>>16)&255)/255,green:Double((value>>8)&255)/255,blue:Double(value&255)/255)}
    var inkCode:Int {
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        UIColor(self).getRed(&r,green:&g,blue:&b,alpha:&a)
        let channel:(CGFloat)->Int = {max(0,min(255,Int(($0*255).rounded())))}
        return channel(r)*65536 + channel(g)*256 + channel(b)
    }
}
extension Notebook {
    func clearSelection() {selection=nil;if tool == .select {tool = .pen}}
    var activeColor:Int {tool == .marker ? writing.marker : writing.pen}
    var favorites:[Int] {tool == .marker ? writing.markers : writing.pens}
    func pickInk(_ value:Int, pin:Bool=false){
        clearSelection()
        var next=writing
        if tool == .marker {next.marker=value}
        else {if tool != .shape && tool != .textBox { tool = .pen };next.pen=value}
        if pin && !favorites.contains(value) {
            var items=favorites;items.insert(value,at:0)
            if tool == .marker {next.markers=Array(items.prefix(5))}
            else {next.pens=Array(items.prefix(5))}
        }
        writing=next
    }
    func applyInkTool(){
        let ink=UIColor(Color(ink:activeColor))
        let policy:PKCanvasViewDrawingPolicy=pencilOnly ? .pencilOnly:.anyInput
        if canvas.drawingPolicy != policy {canvas.drawingPolicy=policy}
        switch tool {
        case .lasso:
            if !(canvas.tool is PKLassoTool) { canvas.tool = PKLassoTool() }
        case .erase:
            let eraser = (writing.eraserMode ?? .stroke).tool(width: writing.eraserWidth)
            if canvas.tool as? PKEraserTool != eraser { canvas.tool = eraser }
        case .marker, .pen:
            let kind: PKInk.InkType = tool == .marker ? .marker : (writing.penStyle ?? .pen).ink
            let width = tool == .marker ? writing.markerWidth : writing.penWidth
            let color = tool == .marker ? ink.withAlphaComponent(writing.markerOpacity ?? 0.48) : ink
            let pen = PKInkingTool(kind, color: color, width: min(kind.validWidthRange.upperBound, max(kind.validWidthRange.lowerBound, width)))
            if canvas.tool as? PKInkingTool != pen { canvas.tool = pen }
        case .select, .pan, .shape, .textBox: break
        }
    }
}
struct InkDot:View {
    let value:Int
    let selected:Bool
    var diameter:CGFloat=21
    var body:some View {
        Circle().fill(Color(ink:value)).overlay(Circle().stroke(navy.opacity(0.16)))
            .frame(width:diameter,height:diameter).padding(3.5)
            .overlay(Circle().stroke(navy,lineWidth:selected ? 1.6:0))
    }
}
struct QuickPalette:View {
    let book:Notebook
    @State private var opened=false
    var body:some View {
        HStack(spacing:0){
            ForEach(book.favorites,id:\.self){tone in
                Button{book.pickInk(tone)}label:{
                    InkDot(value:tone,selected:book.activeColor==tone,diameter:19).frame(width:33,height:42)
                }.accessibilityLabel("Ink "+String(format:"#%06X",tone))
            }
            Button{opened=true}label:{Image(systemName:"paintpalette").font(.system(size:19)).foregroundStyle(Color(ink:book.activeColor)).frame(width:39,height:42)}
                .accessibilityLabel("More colors").accessibilityIdentifier("palette")
                .popover(isPresented:$opened){Palette(book:book,close:{opened=false}).presentationCompactAdaptation(.popover)}
        }
    }
}
struct Palette:View {
    let book:Notebook
    let close:()->Void
    @State private var custom=navy
    private let columns=Array(repeating:GridItem(.flexible(),spacing:5),count:8)
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{
                Text(book.tool == .marker ? "Highlighter colors":"Pen colors").font(.system(.title2,design:.serif))
                Spacer()
                Button("Done",action:close)
            }
            LazyVGrid(columns:columns,spacing:8) {
                ForEach(WritingPreferences.inks+book.writing.custom,id:\.self) { code in
                    Button{book.pickInk(code,pin:true);close()}label:{
                        InkDot(value:code,selected:book.activeColor==code,diameter:29).frame(minHeight:39)
                    }.accessibilityIdentifier("swatch."+String(format:"%06X",code))
                    .accessibilityLabel("Ink "+String(format:"#%06X",code))
                }
            }
            Divider()
            HStack{
                ColorPicker("Custom color",selection:$custom,supportsOpacity:false)
                Button("Add") {
                    let code=custom.inkCode
                    if !WritingPreferences.inks.contains(code) {
                        var saved=book.writing.custom.filter{$0 != code};saved.insert(code,at:0)
                        book.writing.custom=Array(saved.prefix(16))
                    }
                    book.pickInk(code,pin:true);close()
                }.buttonStyle(.borderedProminent).foregroundStyle(ivory)
            }
            Text("Your five quick colors are saved separately for the pen and highlighter.").font(.footnote).foregroundStyle(.secondary)
        }.padding(20).frame(width:396).tint(navy).foregroundStyle(navy).background(cream).onAppear{custom=Color(ink:book.activeColor)}
    }
}
struct InkSettings:View {
    @Bindable var book:Notebook
    @Environment(\.dismiss) var dismiss
    @State private var showPalette=false
    var body:some View {
        NavigationStack{
            Form {
                Section("Pen") {
                    Picker("Ink", selection: Binding(get: { book.writing.penStyle ?? .pen },
                                                      set: { book.writing.penStyle = $0 })) {
                        ForEach(PenStyle.allCases, id: \.self) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }.accessibilityIdentifier("pen-style")

                    Capsule().fill(Color(ink:book.writing.pen)).frame(height:book.penWidth).frame(height:24)
                    Slider(value:$book.penWidth,in:1...12,step:0.5).accessibilityLabel("Pen width")
                }
                Section("Highlighter width"){
                    Capsule().fill(Color(ink:book.writing.marker).opacity(book.writing.markerOpacity ?? 0.48)).frame(height:book.writing.markerWidth).frame(height:45)
                    Slider(value:$book.writing.markerWidth,in:8...44,step:2).accessibilityLabel("Highlighter width")
                    HStack {
                        Text("Opacity")
                        Slider(value: Binding(get: {book.writing.markerOpacity ?? 0.48},
                                              set: {book.writing.markerOpacity = $0}), in: 0.15...0.85, step: 0.05)
                            .accessibilityLabel("Highlighter opacity")
                    }
                }
                Section{
                    Toggle("Only draw with Apple Pencil",isOn:$book.pencilOnly).accessibilityIdentifier("pencil-only")
                }footer:{
                    Text(book.pencilOnly ? "Drag with one finger to move. Pinch around any part of the page to zoom.":"You can write with your finger. Use two fingers or the hand tool to move.")
                }
                Section{
                    EraserOptions(book: book)
                } header: {
                    Text("Eraser")
                }
                Section {
                    Button("Choose a color",systemImage:"paintpalette"){showPalette=true}
                        .popover(isPresented:$showPalette){Palette(book:book,close:{showPalette=false})}
                }
            }.scrollContentBackground(.hidden).background(cream).navigationTitle("Writing tools").navigationBarTitleDisplayMode(.inline)
                .toolbar{Button("Done"){dismiss()}}
        }
    }
}
