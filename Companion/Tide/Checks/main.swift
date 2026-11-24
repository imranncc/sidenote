import Foundation
import PDFKit

func mustFail(_ operation: () throws -> Void) {
    do { try operation() } catch { return }
    fatalError("unexpected success")
}
let root = URL(fileURLWithPath: CommandLine.arguments[1])
func read(_ name: String) throws -> Data {
    try Data(contentsOf: root.appendingPathComponent(name))
}
let pdf = try read("tide.pdf")
let second = try read("second.pdf")
let guide = try read("guide.json")
let lesson = try WorkbookBrief.decode(read("tide.sidenote"))
precondition(lesson.pdf == pdf && lesson.brief.pages.count == 2)
let side = try WorkbookBrief.decode(guide)
try side.brief.validate(pdf: pdf)
precondition(side.pdf == nil && side.brief == lesson.brief)
mustFail { try side.brief.validate(pdf: second) }
print("PASS cross-language binding")
