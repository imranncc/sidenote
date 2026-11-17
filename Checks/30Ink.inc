
var sheet = NotePage(title: "Pier", workbookID: plain.hash, originalNumber: 2)
sheet.chatDrafts = ["first":"Depth?", "second":"Current?"]
sheet.tutorNotes = [TutorMark(text: "Compare", origin: .zero, exchange: UUID())]
sheet.hideTutorNotes = true
sheet.pictures = [PaperPicture(asset: UUID(), frame: CGRect(x: 12, y: 24, width: 50, height: 40))]
let restored = try JSONDecoder().decode(NotePage.self, from: JSONEncoder().encode(sheet))
precondition(restored == sheet && restored.typed == nil && restored.hideTutorNotes == true)
precondition(restored.chatDrafts?["second"] == "Current?")
print("PASS Restore the original sheet, tutor mark and picture records")
