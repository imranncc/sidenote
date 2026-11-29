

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


do {
    var first=tabA, second=tabB, revision=tabC, archived=retired
    var turn=Exchange(question:"Read?",answer:"Here",references:[],generated:true,chatID:"one")
    first.messages=[turn]
    turn.id=UUID(); turn.created=nil
    second.messages=[turn]
    archived.workbookID="one"; archived.messages=[turn]; revision.messages=[turn]
    turn.id=UUID(); turn.chatID="two"; first.messages.append(turn)
    let rows=WorkbookTurn.rows([first,second,revision,archived],active:first,chat:"one")
    precondition(rows.map{$0.pageID} == [second.id,first.id])
    precondition(WorkbookTurn.rows([first,second],active:first,chat:nil).isEmpty)
}
print("PASS Order discussion by turn time within the selected chat")


do {
    var first=tabA, second=tabB, third=tabC, scratch=NotePage(title:"Notes")
    first.originalNumber=1; second.originalNumber=2; third.originalNumber=3
    scratch.workbookID="one"; scratch.workingFor=1
    func prior(_ prompt:String)->UUID? {
        WorkbookTurn.prior([first,second,third,scratch],active:scratch,previousSheet:third.id,question:prompt)?.id
    }
    precondition(prior("page 2") == second.id && prior("p. 3") == first.id)
    second.archived=true
    precondition(prior("page 2") == first.id)
    first.archived=true
    precondition(prior("return") == nil)
}
print("PASS Resolve a referenced page before falling back to recent work")
