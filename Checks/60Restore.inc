
let live = NotePage(title:"Live")
var retired = NotePage(title:"Retired")
retired.archived = true
let tabs = SheetTabs.restore([live.id, live.id, retired.id, UUID()], pages:[sheet, live, retired], active:sheet.id)
precondition(tabs == [live.id, sheet.id])
print("PASS Restore only live tabs and keep the active sheet visible")

var visible = sheet
visible.hideTutorNotes = false
let hiddenCopy = sheet.forExport(includeTutor:true)
let explicitCopy = visible.forExport(includeTutor:false)
precondition(hiddenCopy.tutorNotes == nil && explicitCopy.tutorNotes == nil)
precondition(explicitCopy.pictures == visible.pictures && visible.tutorNotes?.count == 1)
precondition(visible.forExport(includeTutor:true).tutorNotes == visible.tutorNotes)
print("PASS Keep hidden tutor text out of exported sheet records")
