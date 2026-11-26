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

