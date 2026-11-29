import SwiftUI
import PencilKit
import PDFKit
import UniformTypeIdentifiers

extension UTType {
    static let sidenoteLesson = UTType(exportedAs: "org.example.harborlab.lesson", conformingTo: .json)
}

let navy = Color(red: 0.114, green: 0.165, blue: 0.267)
let rust = Color(red: 0.65, green: 0.268, blue: 0.166)
let cream = Color(red: 0.974, green: 0.959, blue: 0.919)
let ivory = Color(red: 1, green: 0.995, blue: 0.974)
let blueInk = Color(red: 0.19, green: 0.36, blue: 0.64)

enum Tool: String, CaseIterable {
    case pen = "Pen", marker = "Highlight", erase = "Eraser", lasso = "Lasso"
    case shape = "Shapes", textBox = "Text box", pan = "Scroll", select = "Select ink"

    var icon: String {
        switch self {
        case .pen: "pencil.tip"
        case .marker: "highlighter"
        case .erase: "eraser"
        case .lasso: "lasso"
        case .shape: "square.on.circle"
        case .textBox: "character.textbox"
        case .select: "viewfinder"
        case .pan: "hand.draw"
        }
    }
}
@MainActor @Observable final class Notebook {
    var index = CourseIndex()
    var brief:WorkbookBrief?
    var workbookOpened:UUID?
    var streamingText=""
    var pendingSince = Date()
    var pendingQuestion:String?
    var pendingRegion:CGRect?
    var pendingSheet:UUID?
    var writeBack=false
    var proposedMark:TutorMark?
    var revealTutorNote:UUID?
    var previousSheet:UUID?
    var preferPrevious:Bool {get {writing.sharePreviousPage ?? false} set {writing.sharePreviousPage=newValue}}
    var workbookTutorOpen:Bool {
        get {UserDefaults.standard.bool(forKey:testing ? "debug.workbookTutor" : "workbookTutor")}
        set {UserDefaults.standard.set(newValue,forKey:testing ? "debug.workbookTutor" : "workbookTutor")}
    }
    var courses:[CourseRecord]=[.core]
    var courseID="Harbor"
    var files:[CourseFile]=[]
    let root:URL
    var importing=false
    var importStatus=""
    var notice:String?
    var folderTask:Task<Void,Never>?
    @ObservationIgnored var folderRun=UUID()
    var scanningFolderStatus=""
    var writing=WritingPreferences() { didSet { persistPreferences() } }
    @ObservationIgnored private var loadingPreferences=true
    var penWidth: CGFloat { get { writing.penWidth } set { writing.penWidth=newValue } }
    var pencilOnly: Bool { get { writing.pencilOnly } set { writing.pencilOnly=newValue } }
    var macTutor = MacTutor()
    var provider:TutorProvider = .apple
    var requestedProvider:TutorProvider?
    var includePage:Bool { get {writing.shareCurrentPage ?? false} set {writing.shareCurrentPage=newValue} }
    var tutorScope:String {page.workbookID.map{courseID+"."+$0} ?? courseID}
    func choice(_ engine:TutorProvider)->ProjectChoice? {
        if page.workbookID != nil && !macTutor.hasPreference(for:tutorScope,provider:engine) {
            guard var project=macTutor.selection(engine,courseID) else{return nil}
            project.chat=nil
            return project
        }
        return macTutor.selection(engine,tutorScope)
    }
    var projectChoice:ProjectChoice? {choice(provider)}
    var projectCaption:String? {
        guard let choice=projectChoice else{return nil}
        return choice.name+(choice.chat.map{" · "+$0.title} ?? "")
    }
    var useImage:Bool { provider != .apple || LocalTutor.canReadInk }
    var hasPageContent:Bool { strokeCount>0 || page.textBoxes?.isEmpty==false || page.pictures?.isEmpty==false || page.tutorNotes?.isEmpty==false || page.exercise || page.annotation != nil || page.prompt != nil || page.typed?.isEmpty == false }
    var preferencesURL:URL {root.appendingPathComponent("writing.json")}
    private func persistPreferences(){
        guard !loadingPreferences else{return}
        do { try JSONEncoder().encode(writing).write(to:preferencesURL,options:.atomic) }
        catch { self.error="Writing preferences couldn’t be saved." }
    }
    var pendingChatID:String?
    var activeSheet:DeskSheet?
    var fittingPage=false
    var zoom:CGFloat=1
    var scrollTarget:UUID?
    var locked=false
    struct Registry:Codable {let courses:[CourseRecord];let current:String}
    var pages: [NotePage] = []
    var active = 0
    var tool: Tool = .pen

    var selection: CGRect?
    var sources: [CourseHit] = []
    @ObservationIgnored var cachedReferences: [String:CourseHit] = [:]
    let canvas = PKCanvasView()
    var busy = false
    var error: String?
    var task: Task<Void, Never>?
    var handwritingRevision = 0
    var strokeCount = 0
    var page: NotePage { pages[active] }
    var topic: String { page.exercise ? "tide" : "" }
    private let testing: Bool
    private var inkFile: URL { directory.appendingPathComponent(page.id.uuidString + ".drawing") }
    private var catalog: URL { directory.appendingPathComponent("notebook.json") }
    typealias Archive = NotebookArchive

    init() {
        #if DEBUG
        testing=ProcessInfo.processInfo.arguments.contains("-uitesting")
        #else
        testing=false
        #endif
        root=URL.applicationSupportDirectory.appendingPathComponent(testing ? (ProcessInfo.processInfo.arguments.contains("-scrollQA") ? "Sidenote-Scroll12-Tests":"Sidenote-UI-tests"):"Sidenote",isDirectory:true)
        if testing && ProcessInfo.processInfo.arguments.contains("-fresh") {try? FileManager.default.removeItem(at:root);UserDefaults.standard.removeObject(forKey:"debug.workbookTutor")}
        do {
            let url=root.appendingPathComponent("courses.json")
            if FileManager.default.fileExists(atPath:url.path) {
                let saved=try JSONDecoder().decode(Registry.self,from:Data(contentsOf:url))
                guard saved.courses.contains(where:{$0.id==saved.current}) else {throw CourseFailure("Course registry is invalid.")}
                courses=saved.courses;courseID=saved.current
            }
        } catch {self.error="Unable to open the course list. \(error.localizedDescription)"}
        if let data=try? Data(contentsOf:preferencesURL),let old=try? JSONDecoder().decode(WritingPreferences.self,from:data) {writing=old}
        loadingPreferences=false
        loadCourse()
        macTutor.restore(in:root)
        provider=macTutor.preferred(for:tutorScope,fallback:courseID)

        if !testing && !locked && courseID == "Harbor" && !pages.contains(where: { $0.workbookID != nil }),
           let bundled = Bundle.main.url(forResource:"Workbook",withExtension:"sidenote",subdirectory:"Core") {
            let incoming = directory.appendingPathComponent("Incoming.sidenote")
            if !FileManager.default.fileExists(atPath:incoming.path) {
                do { try FileManager.default.copyItem(at:bundled,to:incoming) }
                catch { self.error = "Could not stage the Harbor exercise." }
            }
        }
        #if DEBUG
        if testing && ProcessInfo.processInfo.arguments.contains("-finger") {pencilOnly=false}
        if testing && ProcessInfo.processInfo.arguments.contains("-example"),let i=pages.firstIndex(where:{$0.exercise}) {open(i)}

        if testing && ProcessInfo.processInfo.arguments.contains("-pdfFixture"),
           let file = Bundle.main.url(forResource:"Workbook",withExtension:"pdf",subdirectory:"Core") {
            openWorkbook(pdf:file)
        }
        if testing && ProcessInfo.processInfo.arguments.contains("-workbookFixture"),
           let file = Bundle.main.url(forResource:"Workbook",withExtension:"sidenote",subdirectory:"Core") {
            importLesson(file)
        }
        #endif
    }
    func loadCourse() {
        scrollTarget=nil;locked=false;zoom=1;fittingPage=false;active=0;files=[];brief=nil;previousSheet=nil;workbookOpened=nil
        pages=[NotePage(title:"Notes 1")]
        if courseID=="Harbor" {pages.append(NotePage(title:"Tide notes",exercise:true,section:"Examples"))}
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            if FileManager.default.fileExists(atPath:catalog.path) {
                var saved = try Archive.read(catalog)
                saved.upgrade(core:courseID=="Harbor")
                pages=saved.pages
                active=saved.active
            }
            if FileManager.default.fileExists(atPath:libraryURL.path){
                files=try JSONDecoder().decode([CourseFile].self,from:Data(contentsOf:libraryURL))
            }
        } catch { locked=true;self.error="Course could not be opened safely. \(error.localizedDescription)" }
        loadInk();reindex();reloadWorkbook()
        if !locked {saveBook()}
    }
    func saveBook() {
        guard !locked else {return}
        do { try JSONEncoder().encode(Archive(pages:pages, active:active)).write(to: catalog, options:.atomic) }
        catch { self.error = "Page changes could not be saved. \(error.localizedDescription)" }
    }
    func saveInk() {
        guard !locked else {return}
        do { try canvas.drawing.dataRepresentation().write(to: inkFile, options:.atomic) }
        catch { self.error = "Ink could not be saved. \(error.localizedDescription)" }
    }
    private func loadInk() {
        let next = canvas
        let delegate = next.delegate
        next.delegate = nil
        next.drawing = PKDrawing()
        next.isOpaque = false
        next.backgroundColor = .clear
        next.isScrollEnabled = true
        next.bounces = false
        next.drawingPolicy = pencilOnly ? .pencilOnly:.anyInput
        next.overrideUserInterfaceStyle = .light
        next.accessibilityIdentifier = "paper-ink"
        if FileManager.default.fileExists(atPath: inkFile.path) {
            do { next.drawing = try PKDrawing(data: Data(contentsOf: inkFile)) }
            catch { locked=true;self.error = "Could not load this page’s ink. Saving is paused to protect the original." }
        }
        strokeCount = next.drawing.strokes.count
        next.undoManager?.removeAllActions()
        next.delegate = delegate
    }
    func open(_ i: Int) {
        guard pages.indices.contains(i), i != active else { return }
        scrollTarget=nil
        let prior=page
        let sameVolume=prior.workbookID != nil && prior.workbookID==pages[i].workbookID
        if !sameVolume {cancelReply()}
        saveInk()
        revealTutorNote=nil;proposedMark=nil
        previousSheet=sameVolume ? prior.id:nil
        active = i; pages[active].openedAt=Date()
        reloadWorkbook()
        if prior.workbookID != page.workbookID {
            provider=macTutor.preferred(for:tutorScope,fallback:courseID)
        }
        selection = nil; sources = []; tool = .pen
        loadInk(); saveBook()
    }
    func addPage() {newPage(NotePage(title:"Notes \(pages.filter{!$0.exercise}.count + 1)",ruling:page.ruling,section:page.section))}
    func newPage(_ note:NotePage) {
        guard !locked else{return}
        pages.append(note);open(pages.count-1)
    }
    func newPractice(title:String,prompt:String,reference:String?){
        newPage(NotePage(title:title,ruling:"Dots",prompt:prompt,pin:reference,section:"Practice"))
        activeSheet=nil
    }
    func annotate(_ hit:CourseHit) {
        newPage(NotePage(title:"\(hit.title) · \(hit.section)",ruling:"Plain",pin:hit.id,annotation:hit.id,section:"Annotated"))
        activeSheet=nil
    }
    func duplicate() {
        var copy=page
        copy.firstAttempt=page.firstAttempt ?? page.id
        copy.id=UUID();copy.title += " copy";copy.messages=[];copy.draft=nil;copy.chatDrafts=nil
        copy.tutorNotes=nil;copy.writtenHints=nil
        do {try canvas.drawing.dataRepresentation().write(to:directory.appendingPathComponent(copy.id.uuidString+".drawing"),options:.atomic);newPage(copy)}
        catch {self.error=error.localizedDescription}
    }
    func setArchived(_ i:Int) {
        guard pages.indices.contains(i) else{return}
        pages[i].archived = !(pages[i].archived ?? false)
        if i==active && page.archived==true {
            if let next=workbookIndices.min(by:{abs($0-i)<abs($1-i)}) ?? pages.firstIndex(where:{$0.archived != true && !$0.exercise}) {open(next)} else {addPage()}
        }
        saveBook()
    }
    func move(_ id:UUID,by delta:Int) {
        let current=page.id
        guard let i=pages.firstIndex(where:{$0.id==id}),pages.indices.contains(i+delta) else{return}
        pages.swapAt(i,i+delta); active=pages.firstIndex(where:{$0.id==current}) ?? active;saveBook()
    }
    func hint() {pages[active].hint=(page.hint+1)%3;saveBook()}
    func reference(_ title:String,_ section:String)->CourseHit? {index.reference(title,section)}
    func pin(_ hit:CourseHit?) {pages[active].pin=hit?.id;saveBook()}
    func cancelReply(){
        streamingText=""
        task?.cancel();busy=false
        if let id=pendingSheet,let i=pages.firstIndex(where:{$0.id==id}),let q=pendingQuestion {
            if let tag=pendingChatID {
                var drafts=pages[i].chatDrafts ?? [:]
                if (drafts[tag] ?? "").isEmpty {drafts[tag]=q;pages[i].chatDrafts=drafts}
            } else if (pages[i].draft ?? "").isEmpty {pages[i].draft=q}
            if page.id==id, let rect=pendingRegion {selection=rect;tool = .pan}
            saveBook()
        }
        pendingQuestion=nil;pendingSheet=nil;pendingRegion=nil;writeBack=false
    }
    var pinned:CourseHit? {page.pin.flatMap{index.hit($0)}}
    func captureSelection() -> UIImage? {
        guard let r=selection,!r.isEmpty else{return nil}
        let hasInk=canvas.drawing.strokes.contains(where:{$0.renderBounds.intersects(r)})
        guard hasInk || hasPageContent else{return nil}
        return PageRenderer.fragment(page:page,index:index,drawing:canvas.drawing,region:r,course:courseTitle)
    }
    func matchingNotes(_ question:String)->String {
        let words=Set(question.lowercased().split{!$0.isLetter && !$0.isNumber}.map(String.init).filter{$0.count>3 && !["what","your","this","step","that","have","notes","more","with","help","from","should","explain","which"].contains($0)})
        guard !words.isEmpty else {return ""}
        let matches=pages.compactMap { p -> (Int,String)? in
            guard p.id != page.id,p.archived != true,p.workbookID==nil || p.workbookID==page.workbookID else{return nil}
            let text=[p.typed,p.textBoxes?.map(\.text).joined(separator:" ")].compactMap{$0}.joined(separator:" ")
            guard !text.isEmpty else{return nil}
            let combined=(p.title+" "+text).lowercased()
            let count=words.filter{combined.contains($0)}.count
            return count>0 ? (count,p.title+" — "+String(text.prefix(280))) : nil
        }
        return matches.sorted{$0.0>$1.0}.prefix(2).map{$0.1}.joined(separator:"\n")
    }
    func evidence(_ question:String,attach:Bool=false)->([CourseHit],Bool) {
        var hits = index.search(question, topic:topic, limit:4)
        let originals = index.namedOriginals(question,matching:hits)
        if !originals.isEmpty {
            let ids = Set(originals.map(\.id))
            hits = originals + hits.filter { !ids.contains($0.id) }
        }

        let focused = page.exercise && (attach || question.lowercased().contains("dock"))
        if focused, let hw = reference("Dock readings","Page 1") {
            hits.removeAll { $0.id == hw.id }; hits.insert(hw,at:0)
            if let lecture = reference("Pier log","Slide 4") {
                hits.removeAll { $0.id == lecture.id }; hits.insert(lecture,at:1)
            }
        }
        if hits.isEmpty, let clue=page.prompt ?? page.typed {
            hits=index.search(String(clue.prefix(220)),topic:topic,limit:3)
        }
        if let pin=pinned {
            hits.removeAll{$0.id==pin.id}; hits.insert(pin,at:0)
        }
        if hits.isEmpty, let last=page.messages.last,question.lowercased().contains(#/\b(here|that|this|it|why|explain|next|step|continue)\b/#) {
            hits=last.references.compactMap{index.hit($0)}
        }
        return (Array(hits.prefix(3)),focused)
    }
    // Render from the actual paper, source and PencilKit drawing at Send time.
    // No screen recording or transcription is involved in this path.
    func pageSnapshot(_ region:CGRect?=nil)->UIImage? {
        guard hasPageContent else{return nil}
        return PageRenderer.fragment(page:page,index:index,drawing:canvas.drawing,region:region ?? PageRenderer.full,course:courseTitle)
    }
    func tutorExcerpts(_ hits:[CourseHit],length:Int)->String {
        hits.map{ hit in
            let text=hit.fullText.count>length && hit.excerpt.count>100 ? hit.excerpt:hit.fullText
            return "\(hit.kind) · \(hit.title) · \(hit.section)\n"+String(text.prefix(length))
        }.joined(separator:"\n\n")
    }
}
/// Resolve the initial slide after PDFKit knows the actual sheet size. A
/// zero-sized PDFView can announce page one while opening a search result.
private final class PositionedPDFView:PDFView {
    var firstPage:Int?
    private var positioning=false
    override func layoutSubviews(){
        super.layoutSubviews()
        guard bounds.width>0,bounds.height>0,window != nil,let target=firstPage,!positioning else{return}
        positioning=true
        DispatchQueue.main.async { [weak self] in
            guard let self else{return}
            defer {self.positioning=false}
            guard self.window != nil,let doc=self.document,target>0,target<=doc.pageCount,let page=doc.page(at:target-1) else{return}
            self.layoutDocumentView()
            self.go(to:page)
            self.firstPage=nil
        }
    }
    override func didMoveToWindow() {super.didMoveToWindow();if window != nil {setNeedsLayout()}}
}
struct OriginalPage: UIViewRepresentable {
    let url: URL
    let number: Int
    var visible:Binding<Int?> = .constant(nil)
    @MainActor class Coordinator:NSObject {
        var visible:Binding<Int?>
        init(_ visible:Binding<Int?>) {self.visible=visible}
        @objc func changed(_ note:Notification) {
            guard let view=note.object as? PositionedPDFView,view.firstPage==nil,
                  let document=view.document,let page=view.currentPage else{return}
            let index=document.index(for:page)
            if index != NSNotFound,visible.wrappedValue != index+1 {visible.wrappedValue=index+1}
        }
    }
    func makeCoordinator()->Coordinator {Coordinator(visible)}
    func makeUIView(context: Context) -> PDFView {
        let v = PositionedPDFView()
        v.firstPage=number
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.document = PDFDocument(url:url)
        v.autoScales = true
        NotificationCenter.default.addObserver(context.coordinator,selector:#selector(Coordinator.changed(_:)),name:.PDFViewPageChanged,object:v)
        return v
    }
    func updateUIView(_ v:PDFView,context:Context) {context.coordinator.visible=visible}
    static func dismantleUIView(_ view:PDFView,coordinator:Coordinator){
        NotificationCenter.default.removeObserver(coordinator)
    }
}
struct SourceDetail: View {
    let hit: CourseHit
    var body: some View {
        let number = Int(hit.href.components(separatedBy:"#page=").last ?? "") ?? 1
        VStack(alignment:.leading,spacing:8){
            Text(hit.title).font(.title2.bold()).padding(.horizontal)
            Text("\(hit.kind)  ·  \(hit.section)").foregroundStyle(rust).padding(.horizontal)
            if let url = hit.pdf {
                OriginalPage(url:url,number:number).id(hit.id)
            } else {
                ScrollView { Text(hit.fullText).font(.system(.title3,design:.serif)).lineSpacing(7).frame(maxWidth:.infinity,alignment:.leading).padding().textSelection(.enabled) }
            }
        }.foregroundStyle(navy).navigationTitle("Course source").navigationBarTitleDisplayMode(.inline)
    }
}
