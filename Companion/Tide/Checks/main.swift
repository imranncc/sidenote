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

var notes = first
notes.addScratch()
precondition(notes.sheet != first.sheet && notes.page == first.page)
notes.addScratch()
precondition(notes.sheet == "scratch-2")
print("PASS Keep scratch sheets separate from printed page numbers")

let stroke = [CGPoint(x: 50, y: 310), CGPoint(x: 170, y: 380)]
try notes.ink(stroke)
mustFail { try notes.ink([.zero, CGPoint(x: -1, y: 90)]) }
precondition(notes.lines[first.sheet] == nil && notes.lines[notes.sheet] == [stroke])
print("PASS Save pen strokes separately for each sheet")

try notes.revisit(1)
precondition(notes.lines[notes.sheet] == nil)
try notes.open(1)
precondition(notes.sheet == "page-1")
try notes.revisit(2)
precondition(notes.lines[notes.sheet] == [stroke])
mustFail { try notes.revisit(3) }
print("PASS scratch navigation")

let file = root.appendingPathComponent("shelf.json")
shelf.save(notes)
shelf.save(retry)
try shelf.store(file)
let restored = try Shelf.load(file)
precondition(restored.resume(copy) == notes && restored.resume(retry).lines.isEmpty)
print("PASS Restore a saved shelf after a cold start")

try JSONEncoder().encode(notes).write(to: file)
let upgraded = try Shelf.recover(file)
try upgraded.checkpoint(file)
let again = try Shelf.recover(file)
precondition(again.resume(copy) == notes)
let future = try JSONEncoder().encode(Save(version: 9, shelf: shelf))
try future.write(to: file)
mustFail { _ = try Shelf.recover(file) }
let protected = try Data(contentsOf: file)
precondition(protected == future)
try Shelf(books: ["wrong": notes]).store(file)
mustFail { _ = try Shelf.recover(file) }
print("PASS Upgrade a single workbook and protect newer saves")
