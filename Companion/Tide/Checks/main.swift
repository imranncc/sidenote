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

var first = try Book(pdf)
var shelf = Shelf()
try first.open(2)
shelf.save(first)
let copy = try Book(pdf)
let revised = try Book(second)
let retry = try Book(pdf, attempt: "retry")
precondition(shelf.resume(copy).page == 2)
precondition(shelf.resume(revised).page == 1 && shelf.resume(retry).page == 1)
mustFail { try first.open(3) }
precondition(first.page == 2)
print("PASS Resume each printing at its own page")

try first.attach(guide, to: pdf)
mustFail { try first.attach(guide, to: second) }
precondition(first.page == 2 && first.lesson == side.brief)
print("PASS Attach a guide without resetting the open page")
