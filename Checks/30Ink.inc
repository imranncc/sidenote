
var sheet = NotePage(title: "Pier", workbookID: plain.hash, originalNumber: 2)
sheet.chatDrafts = ["first":"Depth?", "second":"Current?"]
sheet.tutorNotes = [TutorMark(text: "Compare", origin: .zero, exchange: UUID())]
sheet.hideTutorNotes = true
sheet.pictures = [PaperPicture(asset: UUID(), frame: CGRect(x: 12, y: 24, width: 50, height: 40))]
let restored = try JSONDecoder().decode(NotePage.self, from: JSONEncoder().encode(sheet))
precondition(restored == sheet && restored.typed == nil && restored.hideTutorNotes == true)
precondition(restored.chatDrafts?["second"] == "Current?")
print("PASS Restore the original sheet, tutor mark and picture records")

final class NavigationFixture {
    var pages: [NotePage]
    var active = 0
    var locked = false
    var brief: WorkbookBrief? = guide.brief
    var page: NotePage { pages[active] }
    init(_ input: [NotePage]) { pages = input }
    func open(_ index: Int) { active = index }
    var workbookIndices:[Int] {
        guard let key=page.workbookID else{return []}
        return pages.indices.filter {pages[$0].workbookID==key && pages[$0].archived != true}
    }
    var place:Int { workbookIndices.firstIndex(of:active) ?? 0 }
    var problemNumber:Int? {page.originalNumber ?? page.workingFor}
    var workbookProblem:WorkbookBrief.Page? {problemNumber.flatMap{brief?.page($0)}}
    var activeWorkbookPages:[NotePage] {workbookIndices.map{pages[$0]}}
    func turn(_ delta:Int){
        let group=workbookIndices,next=place+delta
        guard group.indices.contains(next) else{return}
        open(group[next])
    }
    func insertWorkingPage(){
        guard let id=page.workbookID,!locked else{return}
        let ordinal=workbookIndices.filter{pages[$0].originalNumber==nil}.count+1
        let next=NotePage(title:"Working \(ordinal)",ruling:"Dots",pin:page.pin,section:page.workbookName,workbookID:id,workbookName:page.workbookName,workingFor:problemNumber)
        pages.insert(next,at:active+1)
        open(active+1)
    }
}
var archived = sheet
archived.archived = true
let nav = NavigationFixture([sheet, archived, NotePage(title:"Other", workbookID:other.hash)])
nav.insertWorkingPage()
precondition(nav.problemNumber == 2 && nav.activeWorkbookPages.count == 2)
nav.turn(1)
precondition(nav.place == 1 && nav.workbookProblem?.number == 2)
nav.turn(-1)
precondition(nav.page.id == sheet.id)
print("PASS Keep working pages bound to their printed problem")

for axis in [WorkbookLayout.vertical, .horizontal] {
    let grid = SheetGrid(axis: axis, paper: CGSize(width: 760, height: 1040), gap: 20, count: 3)
    let point = axis == .vertical ? CGPoint(x: 3, y: 1080) : CGPoint(x: 790, y: 5)
    precondition(grid.position(point) == 1 && grid.rect(1).contains(point))
    precondition(grid.position(CGPoint(x: -99, y: -10)) == 0)
    precondition(grid.position(CGPoint(x: 10000, y: 10000)) == 2)
    precondition(!grid.rect(0).contains(CGPoint(x: 765, y: 1045)))
}
print("PASS Resolve continuous scroll positions along either axis")
