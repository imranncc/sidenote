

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
