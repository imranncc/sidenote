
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

let local = try Route.local.reply(prompt, confirmed: prompt, paired: false)
precondition(local.hasPrefix("Local"))
mustFail { _ = try Route.macStub.reply(prompt, confirmed: prompt, paired: false) }
mustFail { _ = try Route.macStub.reply(clipped, confirmed: prompt, paired: true) }
let remote = try Route.macStub.reply(clipped, confirmed: clipped, paired: true)
precondition(remote.hasPrefix("Mac simulation"))
print("PASS Require explicit confirmation before a mock Mac request")

var inbox = Inbox()
let pending = Ticket("harbor", first)
precondition(!inbox.finish(pending, local, course: "harbor", current: notes))
var edited = first
try edited.ink(stroke)
precondition(!inbox.finish(Ticket("harbor", first), local, course: "harbor", current: edited))
precondition(!inbox.finish(Ticket("harbor", first), remote, course: "other", current: first))
precondition(!inbox.finish(Ticket("harbor", first), local, course: "harbor", current: revised))
precondition(inbox.conversations[dock]?.count == 3 && inbox.conversations[ThreadKey("harbor", revised)] == nil)
print("PASS Keep delayed hints off the newly selected sheet")

let stopped = Ticket("harbor", first)
inbox.cancel(stopped)
precondition(!inbox.finish(stopped, local, course: "harbor", current: first))
let accepted = Ticket("harbor", first)
precondition(inbox.finish(accepted, local, course: "harbor", current: first))
precondition(!inbox.finish(accepted, local, course: "harbor", current: first))
precondition(inbox.conversations[dock]?.count == 4)
print("PASS callback lifetime")
