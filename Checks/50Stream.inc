
let request = TutorQuery(provider:"codex", query:"Depth?", course:"Harbor")
let packet = try JSONEncoder().encode(request)
let requestBody = try JSONSerialization.jsonObject(with: packet) as! [String:Any]
precondition(requestBody["image"] == nil && requestBody["previousImage"] == nil && requestBody["chat"] == nil)
let queryCopy = try JSONDecoder().decode(TutorQuery.self, from: packet)
precondition(queryCopy.course == "Harbor" && queryCopy.query == "Depth?")
print("PASS Encode the original tutor request without account access")

var stream = TutorStream()
let hidden = try stream.accept(Frame(delta:"FIND_"))
let hiddenAgain = try stream.accept(Frame(delta:"COURSE tide"))
precondition(hidden == nil && hiddenAgain == nil)
rejects { _ = try stream.finish() }
var direct = TutorStream()
let shown = try direct.accept(Frame(delta:"Mark the pier"))
precondition(shown == "Mark the pier")
rejects { _ = try direct.accept(Frame(delta:String(repeating:"x", count:100001))) }
_ = try direct.accept(Frame(text:"Use both readings"))
let finalText = try direct.finish()
precondition(finalText == "Use both readings")
print("PASS Handle partial tutor frames without exposing lookup commands")

rejects { _ = try direct.accept(Frame(text:"Another")) }
var failed = TutorStream()
rejects { _ = try failed.accept(Frame(error:"busy")) }
precondition(TutorStream.failure("busy").errorDescription != TutorStream.failure("timeout").errorDescription)
print("PASS Reject duplicate completions and surface provider errors")

rejects { _ = try OfflineWire.answer(request, connected:false) }
rejects { _ = try OfflineWire.answer(TutorQuery(provider:"codex",action:"messages",project:"other",chat:"pier"),connected:true) }
let catalog = try OfflineWire.answer(TutorQuery(provider:"codex",action:"catalog"),connected:true)
let sample = try JSONDecoder().decode(CourseProject.self, from: Data(catalog.utf8))
precondition(sample.chats.count == 1 && sample.id == "harbor")
let answer = try OfflineWire.answer(request, connected:true)
precondition(answer.contains("dock"))
print("PASS Limit the offline transport to the selected synthetic project")

let selected = TutorQuery(provider:"claude",action:"messages",course:"Harbor",project:"harbor",chat:"pier")
let text = try OfflineWire.answer(selected,connected:true)
let sampleHistory = try JSONDecoder().decode([PastMessage].self,from:Data(text.utf8))
precondition(sampleHistory.count == 1 && sampleHistory[0].text.contains("dock"))
rejects { _ = try OfflineWire.answer(TutorQuery(provider:"claude",action:"messages",project:"harbor",chat:"other"),connected:true) }
print("PASS synthetic project conversation")
