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
