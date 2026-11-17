
let card = ["id":"pier", "prompt":"What changed?", "answer":"The water level."]
var planData: [String: Any] = ["version":1, "id":"dock", "title":"Field log", "cards":[card]]
let cardData = try JSONSerialization.data(withJSONObject: planData)
let lesson = try StudyPlan.decode(cardData)
precondition(lesson.steps.count == 1 && !WorkbookBrief.isWorkbook(cardData))
planData["cards"] = [card, card]
rejects { _ = try StudyPlan.decode(JSONSerialization.data(withJSONObject: planData)) }
rejects { _ = try StudyPlan.decode(embedded) }
print("PASS Read version one study cards alongside workbook guides")
