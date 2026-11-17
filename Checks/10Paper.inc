
import Foundation
import PDFKit
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let resources = root.appendingPathComponent("Core")
let original = resources.appendingPathComponent("Workbook.pdf")
let pdf = try Data(contentsOf: original)
let embedded = try Data(contentsOf: resources.appendingPathComponent("Workbook.sidenote"))
let side = try Data(contentsOf: resources.appendingPathComponent("guide.json"))
func rejects(_ operation: () throws -> Void) {
    do { try operation() } catch { return }
    fatalError("invalid input accepted")
}
let decoded = try WorkbookBrief.decode(embedded)
let guide = try WorkbookBrief.decode(side)
precondition(decoded.pdf == pdf && guide.pdf == nil && guide.brief == decoded.brief)
try guide.brief.validate(pdf: pdf)
rejects { try guide.brief.validate(pdf: pdf + Data([10])) }
print("PASS Decode the handout with the production Swift guide reader")
