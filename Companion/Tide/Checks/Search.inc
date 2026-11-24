let index = try FolderDatabase(root.appendingPathComponent("dock.sqlite"), writing: true)
let empty = try FolderDatabase(root.appendingPathComponent("other.sqlite"), writing: true)
let tide = Passage(number: 1, location: "pier", body: "Tidal exam")
let example = Passage(number: 2, location: "bay", body: "Tidal example")
_ = try index.add("dock", title: "Pier") { try $0(tide); try $0(example) }
precondition(index.search("exam", limit: 5).count == 1)
precondition(empty.search("tidal", limit: 5).isEmpty)
print("PASS isolated FTS")
var reading = Reading(database: index, authorized: true)
precondition(reading.find("tidal", limit: 1).count == 1)
reading.authorized = false
precondition(reading.find("tidal", limit: 1).isEmpty)
print("PASS reading access")

mustFail { try reading.replace("dock", with: [tide]) }
reading.authorized = true
mustFail { try reading.replace("dock", with: [tide, tide]) }
precondition(index.parts("dock").count == 2)
try reading.unlink()
precondition(index.parts("dock").isEmpty && !reading.authorized)
print("PASS Keep the last readable index after a failed rescan")
