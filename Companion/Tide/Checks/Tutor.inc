
let dock = ThreadKey("harbor", first)
precondition(dock == ThreadKey("harbor", notes))
precondition(dock != ThreadKey("harbor", retry))
precondition(dock != ThreadKey("harbor", revised))
precondition(dock != ThreadKey("other", first))
print("PASS Bind tutor threads to a course and workbook attempt")

let prompt = try Preview(question: "When?", full: pdf, crop: second)
let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(prompt)) as! [String: Any]
precondition(body.count == 1 && body["image"] == nil && body["passage"] == nil)
let clipped = try Preview(question: "When?", images: true, full: Data([1]), crop: Data([2]))
precondition(clipped.image == Data([2]))
mustFail { _ = try Preview(question: " ", passage: "dock") }
mustFail { _ = try Preview(question: "When?", images: true, full: Data(count: 256001)) }
print("PASS Preview only the selected passage and permitted image")
