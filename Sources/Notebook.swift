import SwiftUI
import PencilKit
import PDFKit
import UniformTypeIdentifiers

extension UTType {
    static let sidenoteLesson = UTType(exportedAs: "org.example.harborlab.lesson", conformingTo: .json)
}

let navy = Color(red: 0.114, green: 0.165, blue: 0.267)
let rust = Color(red: 0.65, green: 0.268, blue: 0.166)
let cream = Color(red: 0.974, green: 0.959, blue: 0.919)
let ivory = Color(red: 1, green: 0.995, blue: 0.974)
let blueInk = Color(red: 0.19, green: 0.36, blue: 0.64)

enum Tool: String, CaseIterable {
    case pen = "Pen", marker = "Highlight", erase = "Eraser", lasso = "Lasso"
    case shape = "Shapes", textBox = "Text box", pan = "Scroll", select = "Select ink"

    var icon: String {
        switch self {
        case .pen: "pencil.tip"
        case .marker: "highlighter"
        case .erase: "eraser"
        case .lasso: "lasso"
        case .shape: "square.on.circle"
        case .textBox: "character.textbox"
        case .select: "viewfinder"
        case .pan: "hand.draw"
        }
    }
}
