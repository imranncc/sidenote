
let live = NotePage(title:"Live")
var retired = NotePage(title:"Retired")
retired.archived = true
let tabs = SheetTabs.restore([live.id, live.id, retired.id, UUID()], pages:[sheet, live, retired], active:sheet.id)
precondition(tabs == [live.id, sheet.id])
print("PASS Restore only live tabs and keep the active sheet visible")
