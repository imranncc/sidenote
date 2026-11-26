
var pageObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(sheet)) as! [String:Any]
pageObject["messages"] = "unreadable payload"
let lightData = try JSONSerialization.data(withJSONObject:["pages":[pageObject],"active":0])
let light = try JSONDecoder().decode(HomeDirectory.self,from:lightData)
precondition(light.pages[0].visible && light.pages[0].paper.messages.isEmpty)
precondition(!HomePage(NotePage(title:"Practice",exercise:true)).visible)
precondition(!HomePage(NotePage(title:"Old",archived:true)).visible)
print("PASS Load the home directory without decoding conversations")
