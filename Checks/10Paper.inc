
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

func prepare(_ url: URL?, _ data: Data?, course: String = "Harbor") throws -> WorkbookInput {
    try WorkbookInput.prepare(pdf: url, package: data, directory: root,
                              course: course, title: course, sourceTitle: nil)
}
let plain = try prepare(original, nil)
let paired = try prepare(nil, side)
precondition(plain.hash == paired.hash && paired.brief == guide.brief)
precondition(plain.count == 4 && plain.text.first?.contains("dawn") == true)
rejects { _ = try prepare(original, embedded) }
rejects { _ = try prepare(nil, embedded, course: "Other") }
print("PASS Open plain and guided papers through WorkbookInput")

let renamed = root.appendingPathComponent("new-name.pdf")
try pdf.write(to: renamed)
try Data("bad".utf8).write(to: plain.source)
rejects { _ = try prepare(nil, side) }
let fixed = try prepare(renamed, nil)
let repaired = try Data(contentsOf: fixed.source)
precondition(fixed.source == plain.source && repaired == pdf)
let changed = root.appendingPathComponent("second.pdf")
try (pdf + Data([10])).write(to: changed)
let other = try prepare(changed, nil)
precondition(other.hash != plain.hash && other.source != plain.source)
print("PASS Recover a corrupt cached PDF from the exact original")

var revision = try JSONSerialization.jsonObject(with: side) as! [String: Any]
revision["summary"] = "New dock observations"
let refreshed = try prepare(nil, JSONSerialization.data(withJSONObject: revision))
precondition(refreshed.brief?.summary == "New dock observations")
revision["id"] = "unrelated"
rejects { _ = try prepare(nil, JSONSerialization.data(withJSONObject: revision)) }
let stored = try Data(contentsOf: plain.source.deletingPathExtension().appendingPathExtension("json"))
let persisted = try JSONDecoder().decode(WorkbookBrief.self, from: stored)
precondition(persisted == refreshed.brief)
print("PASS Keep a revised guide attached to the same study plan")
