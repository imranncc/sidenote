
let request = TutorQuery(provider:"codex", query:"Depth?", course:"Harbor")
let packet = try JSONEncoder().encode(request)
let requestBody = try JSONSerialization.jsonObject(with: packet) as! [String:Any]
precondition(requestBody["image"] == nil && requestBody["previousImage"] == nil && requestBody["chat"] == nil)
let queryCopy = try JSONDecoder().decode(TutorQuery.self, from: packet)
precondition(queryCopy.course == "Harbor" && queryCopy.query == "Depth?")
print("PASS Encode the original tutor request without account access")
