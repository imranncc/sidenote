
let card = ["id":"pier", "prompt":"What changed?", "answer":"The water level."]
var planData: [String: Any] = ["version":1, "id":"dock", "title":"Field log", "cards":[card]]
let cardData = try JSONSerialization.data(withJSONObject: planData)
let lesson = try StudyPlan.decode(cardData)
precondition(lesson.steps.count == 1 && !WorkbookBrief.isWorkbook(cardData))
planData["cards"] = [card, card]
rejects { _ = try StudyPlan.decode(JSONSerialization.data(withJSONObject: planData)) }
rejects { _ = try StudyPlan.decode(embedded) }
print("PASS Read version one study cards alongside workbook guides")

var ledger = PlanLedger()
try ledger.install(lesson, in: root)
ledger.plans[0].position = lesson.steps[0].id
try ledger.save(root)
let resume = try PlanLedger.load(root)
precondition(resume.plans[0].position == lesson.steps[0].id)
let changedLesson = try StudyPlan.decode(Data(String(decoding: cardData, as: UTF8.self)
    .replacingOccurrences(of: "Field log", with: "New log").utf8))
rejects { try ledger.install(changedLesson, in: root) }
rejects { _ = try PlanLedger.location("../other", in: root) }
let unchanged = try PlanLedger.plan(lesson.id, in: root)
precondition(unchanged == lesson)
print("PASS Protect installed lesson progress when an identifier collides")

MainActor.assumeIsolated {
let reviews = ReviewStore()
reviews.load(root)
reviews.rate("pier", .easy)
let reopened = ReviewStore()
reopened.load(root)
precondition(reopened.progress["pier"]?.box == 2)
precondition(reopened.outcome("pier", .again).wait == 600)
precondition(reopened.outcome("pier", .hard).wait == 86400)
precondition(!reopened.isDue("pier", .now))
}
print("PASS Restore spaced review intervals from the course archive")
