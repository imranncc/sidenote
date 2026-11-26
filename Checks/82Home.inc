
var pageObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(sheet)) as! [String:Any]
pageObject["messages"] = "unreadable payload"
let lightData = try JSONSerialization.data(withJSONObject:["pages":[pageObject],"active":0])
let light = try JSONDecoder().decode(HomeDirectory.self,from:lightData)
precondition(light.pages[0].visible && light.pages[0].paper.messages.isEmpty)
precondition(!HomePage(NotePage(title:"Practice",exercise:true)).visible)
precondition(!HomePage(NotePage(title:"Old",archived:true)).visible)
print("PASS Load the home directory without decoding conversations")

var recentSeen = Set<RecentKey>()
let recentPage = HomePage(sheet)
precondition(recentPage.keep(course:"harbor",seen:&recentSeen))
precondition(!recentPage.keep(course:"harbor",seen:&recentSeen))
precondition(recentPage.keep(course:"field",seen:&recentSeen))
let noteCard = HomePage(NotePage(title:"Notes"))
precondition(noteCard.keep(course:"harbor",seen:&recentSeen))
print("PASS Show one recent workbook per course on Home")

let unvisited = HomePage(NotePage(title:"Harbor chart",typed:"Channel depth"))
precondition(!unvisited.matches("",course:"Bay",active:false))
precondition(unvisited.matches("",course:"Bay",active:true))
precondition(unvisited.matches("depth",course:"Bay",active:false))
precondition(!HomePage(NotePage(title:"Harbor",archived:true)).matches("Harbor",course:"Bay",active:true))
print("PASS Keep unvisited notes searchable without inventing recency")
