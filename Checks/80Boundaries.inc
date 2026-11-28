

var tabA = NotePage(title:"First"), tabB = NotePage(title:"Second"), tabC = NotePage(title:"Revision")
tabA.workbookID="one"; tabB.workbookID="one"; tabC.workbookID="two"
let tabSet=[tabA,tabB,tabC,retired]
func moveTab(_ ids:[UUID], _ target:UUID)->[UUID] {
    SheetTabs.move(ids, pages:tabSet, from:tabA.id, to:target)
}
precondition(moveTab([tabA.id], tabB.id) == [tabB.id])
precondition(moveTab([tabA.id,tabB.id], tabB.id) == [tabA.id,tabB.id])
precondition(moveTab([tabA.id], tabC.id) == [tabA.id,tabC.id])
precondition(moveTab([tabA.id], retired.id) == [tabA.id])
print("PASS Keep explicitly opened workbook tabs during navigation")


do {
    let fm=FileManager.default, temp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? fm.removeItem(at:temp)}
    let base=temp.appendingPathComponent("Book"), other=temp.appendingPathComponent("Book2")
    for dir in [base,other] {try fm.createDirectory(at:dir,withIntermediateDirectories:true)}
    let link=base.appendingPathComponent("Escape")
    try fm.createSymbolicLink(at:link,withDestinationURL:other)
    precondition(FixtureAccess.allows(base.appendingPathComponent("Page"),roots:[other,base]))
    for url in [other,base,link,URL(string:"https://example.invalid/")!] {
        precondition(!FixtureAccess.allows(url,roots:[base]))
    }
}
print("PASS Reject sample links that escape their allowed directory")
