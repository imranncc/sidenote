import SwiftUI
import PencilKit

@main struct SidenoteApp: App {
    var body: some Scene { WindowGroup { Desk().preferredColorScheme(.light) } }
}
enum DeskSheet:Identifiable {
    case layers, volume, notebook, sources, review, page, course, edit, source(CourseHit), share(URL), addCourse, thread, ink, newText, connection
    var id:String {
        switch self {
        case .layers:"layers"
        case .volume:"volume"
        case .notebook:"books"
        case .sources:"sources"
        case .review:"review"
        case .page:"page"
        case .course:"course"
        case .edit:"edit"
        case .source(let hit):"source"+hit.id
        case .share(let url):url.path
        case .addCourse:"add"
        case .thread:"thread"
        case .ink:"ink"
        case .newText:"text"
        case .connection:"connection"
        }
    }
}
struct Desk: View {
    private static var debugMode:Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
    @State private var book=Notebook()
    @State private var showHome = DeskPolicy.home(ProcessInfo.processInfo.arguments,debug:Desk.debugMode)
    func goHome() {
        book.pages[book.active].openedAt=Date()
        book.saveBook();book.saveInk()
        book.clearSelection()
        showHome=true
    }
    func enterNotebook() {
        book.pages[book.active].openedAt=Date()
        book.saveBook()
        if book.page.isWorkbook {tutorOpen=book.workbookTutorOpen}
        showHome=false
    }
    @State private var tutorOpen=true
    @State private var pickingPicture=false
    @State private var picker=false
    @State private var pickFolder=false
    @State private var pickLesson=false
    @State private var startSplit:CGFloat?
    @State private var liveSplit:CGFloat?
    @State private var exportBusy=false
    @State private var portraitHeight:CGFloat?
    @State private var startHeight:CGFloat?
    @Environment(\.scenePhase) var scenePhase
    @ViewBuilder private var transferStatus: some View {
        if book.importing || exportBusy {
            HStack { ProgressView();Text(exportBusy ? "Preparing PDF…":book.importStatus).lineLimit(1);if book.folderTask != nil {Button("Stop"){book.stopFolderRefresh()}} }
                .padding(16).background(.regularMaterial,in:Capsule()).padding(.bottom,8).accessibilityIdentifier("transfer-progress")
        } else if let notice=book.notice {
            Text(notice).font(.subheadline.weight(.medium)).foregroundStyle(ivory).padding(14)
                .background(navy,in:Capsule()).padding(.bottom,10).accessibilityIdentifier("notebook-notice").onTapGesture {book.notice=nil}
                .task(id:notice){try? await Task.sleep(for:.seconds(3));if !Task.isCancelled {book.notice=nil}}
        }
    }
    var paperDesk:some View {
        GeometryReader { size in
            let wide=DeskPolicy.wide(size.size)
            let compact=size.size.width<745
            let railWidth=DeskPolicy.rail(size.size.width,requested:size.size.width*(liveSplit ?? book.writing.split ?? 0.32))
            let layout:AnyLayout=wide ? AnyLayout(HStackLayout(spacing:0)) : AnyLayout(VStackLayout(spacing:0))
            VStack(spacing:0) {
                topBar(compact)
                Divider()
                tools(compact)
                Divider()
                layout {
                    VStack(spacing:0) {
                        WorkbookTabs(book:book) { picker=true }.id(book.courseID)
                        if book.page.isWorkbook {WorkbookBar(book:book)}
                        Group {
                            if book.page.isWorkbook && book.writing.readingLayout != .single {
                                ContinuousWorkbook(book:book,showTutor:{tutorOpen=true})
                            } else {
                                PageViewport(book:book, showTutor:{tutorOpen=true},turnPage:book.page.isWorkbook ? {book.turn($0)}:nil)
                            }
                        }
                            .frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
                            .accessibilityIdentifier("writing-desk")
                            .overlay(alignment:.bottom) { transferStatus }
                    }
                        .frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
                    if tutorOpen {
                        if wide {
                            ZStack {
                                Rectangle().fill(cream)
                                Rectangle().fill(navy.opacity(0.14)).frame(width:1)
                                Capsule().fill(navy.opacity(0.36)).frame(width:4,height:48)
                            }.frame(width:17).contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance:2,coordinateSpace:.global).onChanged{v in
                                    if startSplit==nil {startSplit=railWidth}
                                    let next=DeskPolicy.rail(size.size.width,requested:(startSplit ?? railWidth)-v.translation.width)
                                    liveSplit=next/size.size.width
                                }.onEnded{_ in book.writing.split=liveSplit;liveSplit=nil;startSplit=nil})
                                .onTapGesture(count:2){book.writing.split=nil;liveSplit=nil;startSplit=nil}
                                .accessibilityElement().accessibilityLabel("Resize tutor").accessibilityIdentifier("split-handle")
                                .accessibilityValue("\(Int(railWidth)) points")
                                .accessibilityAdjustableAction {direction in
                                    book.writing.split=DeskPolicy.rail(size.size.width,requested:railWidth+(direction == .increment ? 45 : -45))/size.size.width
                                }
                        } else {
                            Capsule().fill(navy.opacity(0.29)).frame(width:40,height:4).padding(.vertical,5)
                                .frame(maxWidth:.infinity).background(cream).contentShape(Rectangle())
                                .gesture(DragGesture(coordinateSpace:.global).onChanged{ value in
                                    if startHeight==nil {startHeight=portraitHeight ?? min(425,size.size.height*0.38)}
                                    portraitHeight=max(160,min(size.size.height*0.62,(startHeight ?? 280)-value.translation.height))
                                }.onEnded{_ in startHeight=nil})
                                .onTapGesture(count:2){portraitHeight=nil}
                                .accessibilityLabel("Resize tutor")
                        }
                        TutorMargin(book:book,wide:wide,compact:size.size.width<690,open:{book.activeSheet = .source($0)},search:{book.activeSheet = .sources})
                            .frame(width:wide ? railWidth : nil,
                                   height:wide ? nil : min(max(140,size.size.height-218),portraitHeight ?? min(425,max(290,size.size.height*0.38))))
                            .background(Color(red:0.95,green:0.933,blue:0.892))
                    }
                }
            }
        }
    }
    var body:some View {
        Group {
            if showHome { SidenoteHome(book:book,openNotebook:enterNotebook).overlay(alignment:.bottom) { transferStatus } }
            else { paperDesk }
        }
        .background(cream.ignoresSafeArea()).tint(navy).foregroundStyle(navy)
        .sheet(item:$book.activeSheet) { item in
            sheet(item).tint(navy).preferredColorScheme(.light)
                .alert("Sidenote",isPresented:errorAlert){Button("OK"){book.error=nil}}message:{Text(book.error ?? "")}
        }
        .task(id:book.courseID){
            await book.openIncomingWorkbook()
            guard !Task.isCancelled else{return}
            book.refreshLinkedFolderIfNeeded()
            await book.finishHomeSetup()
            await book.macTutor.checkDirect()
        }
        .harborPicker(isPresented:$pickingPicture,allowedContentTypes:[.image]){result in
            if case .success(let url)=result {book.insertPicture(url)}
        }
        .harborPicker(isPresented:$pickFolder,allowedContentTypes:[.folder]) { result in
            switch result {case .success(let url):book.connectFolder(url);case .failure(let e):book.error=e.localizedDescription}
        }
        .harborPicker(isPresented:$pickLesson,allowedContentTypes:[.sidenoteLesson]) { result in
            switch result {case .success(let url):book.importLesson(url);case .failure(let e):book.error=e.localizedDescription}
        }
        .harborPicker(isPresented:$picker,allowedContentTypes:CourseImport.formats,allowsMultipleSelection:true){result in
            switch result {
            case .success(let files):book.importFiles(files)
            case .failure(let e):book.error=e.localizedDescription
            }
        }
        .alert("Sidenote",isPresented:Binding(get:{book.activeSheet==nil && book.error != nil},set:{if !$0{book.error=nil}})){
            Button("OK"){book.error=nil}
        }message:{Text(book.error ?? "")}
        .onChange(of:scenePhase){_,phase in if phase != .active {book.saveBook();book.saveInk()} else {book.refreshLinkedFolderIfNeeded();Task{await book.finishHomeSetup();if !book.busy {await book.macTutor.checkDirect()}}} }
        .onChange(of:book.page.pin){_,v in if v != nil && !book.page.isWorkbook {tutorOpen=true}}
        .onChange(of:book.page.workbookID){ old,new in
            if new != nil {tutorOpen=book.workbookTutorOpen}
            else if old != nil {tutorOpen=true}
        }
        .onChange(of:tutorOpen){_,value in if book.page.isWorkbook {book.workbookTutorOpen=value}}
        .onChange(of:book.workbookOpened){_,value in
            guard value != nil else{return}
            showHome=false;tutorOpen=book.workbookTutorOpen
        }
        .onAppear {if book.page.isWorkbook {tutorOpen=book.workbookTutorOpen}}
    }
    var errorAlert:Binding<Bool> { Binding(get:{book.error != nil},set:{if !$0{book.error=nil}}) }
    @ViewBuilder func sheet(_ item:DeskSheet)->some View {
        switch item {
        case .layers:LayerEditor(book:book).presentationSizing(.page)
        case .volume:VolumeBrowser(book:book).presentationSizing(.page)
        case .share(let url):ShareDocument(url:url)
        case .review: NavigationStack { ReviewStudio(book:book) }.presentationSizing(.page)
        case .notebook: NotebookShelf(book:book).presentationSizing(.page)
        case .sources: Library(book:book).presentationSizing(.page)
        case .source(let hit):
            NavigationStack {Reading(book:book,hit:hit).toolbar{ Button("Done"){book.activeSheet=nil} }}.presentationSizing(.page)
        case .edit, .page: PageEditor(book:book)
        case .course:CourseEditor(book:book,creating:false)
        case .addCourse:CourseEditor(book:book,creating:true)
        case .thread:ThreadHistory(book:book)
        case .ink:InkSettings(book:book).presentationDetents([.large])
        case .connection:MacConnectionView(book:book)
        case .newText:TextSource(book:book)
        }
    }
    func topBar(_ narrow:Bool)->some View {
        HStack(spacing:narrow ? 3:11) {
            Button(action:goHome) {
                HStack(spacing:8) {
                    Image(systemName:"house").font(.body)
                    if !narrow {
                        HStack(spacing:0){Text("Side").italic();Text("note").foregroundStyle(rust)}
                            .font(.system(size:26,weight:.semibold,design:.serif)).tracking(-0.8)
                    }
                }.frame(minWidth:34,minHeight:44)
            }.accessibilityLabel("Home").accessibilityIdentifier("home-button")
            if !narrow { Divider().frame(height:22) }
            Button {book.activeSheet = .notebook} label:{
                HStack(spacing:7) {
                    Image(systemName:"sidebar.left").font(.body)
                    Text(book.courseTitle.count>15 ? String(book.courseTitle.prefix(14))+"…":book.courseTitle).fontWeight(.semibold).lineLimit(1).layoutPriority(1)
                    if !narrow && !book.page.isWorkbook {Text("/").foregroundStyle(.secondary);Text(book.page.title).lineLimit(1)}
                    Image(systemName:"chevron.down").font(.caption.bold())
                }.frame(minHeight:44)
            }.accessibilityIdentifier("pages")
            Spacer(minLength:1)
            Button {book.activeSheet = .sources} label:{Image(systemName:"magnifyingglass").frame(width:35,height:44)}.accessibilityLabel("Search course").accessibilityIdentifier("search")
            Button {book.activeSheet = .review} label:{
                HStack(spacing:6) { Image(systemName:"rectangle.stack")
                    if !narrow {Text("Flashcards").font(.subheadline.weight(.medium))}
                }.frame(minWidth:35,minHeight:44)
            }.accessibilityLabel("Flashcards").accessibilityIdentifier("review")
            Button {if book.page.isWorkbook {book.insertWorkingPage()} else {book.addPage()}} label:{Image(systemName:"square.and.pencil").frame(width:35,height:44)}.accessibilityLabel("New page").accessibilityIdentifier("newpage")
            Menu {
                Button("Picture import disabled",systemImage:"photo"){pickingPicture=true}.disabled(true)
                Button("Pictures and tutor writing",systemImage:"square.3.layers.3d"){book.activeSheet = .layers}
                    .disabled(book.page.pictures==nil && book.page.tutorNotes==nil)
                Button("Page details & typing",systemImage:"textformat"){book.activeSheet = .page}
                Button("Duplicate page",systemImage:"plus.square.on.square"){book.duplicate()}
                Button(book.page.starred==true ? "Unstar page":"Star page",systemImage:"star"){
                    book.pages[book.active].starred = !(book.page.starred ?? false);book.saveBook()
                }
                Divider()
                Button(book.course.folder == nil ? "Connect course folder" : "Change course folder",systemImage:"folder.badge.plus"){pickFolder=true}.disabled(book.importing)
                Button("Open a lesson",systemImage:"book.pages"){pickLesson=true}.disabled(book.importing)
                Button("Tutor connection",systemImage:"desktopcomputer"){book.activeSheet = .connection}
                Button("Open sample material",systemImage:"square.and.arrow.down"){picker=true}.disabled(book.importing)
                Button("Paste course material",systemImage:"doc.on.clipboard"){book.activeSheet = .newText}
                Button("Tutor conversations",systemImage:"bubble.left.and.bubble.right"){tutorOpen=true;book.activeSheet = .thread}
                Button("Course settings",systemImage:"slider.horizontal.3"){book.activeSheet = .course}
                Divider()
                Button("Share page as PDF",systemImage:"square.and.arrow.up"){export(false)}
                Button(book.page.isWorkbook ? "Share workbook as PDF":"Share notebook as PDF",systemImage:"doc.on.doc"){export(true)}
                if book.page.isWorkbook && book.activeWorkbookPages.contains(where:{$0.tutorNotes != nil}) {
                    Button("Share without tutor notes",systemImage:"pencil.slash"){export(true,includeTutor:false)}
                }
            } label:{ Image(systemName:"ellipsis.circle").frame(width:35,height:44) }.accessibilityIdentifier("more")
            Button {if tutorOpen && (book.selection != nil || book.tool == .select) {book.clearSelection()};tutorOpen.toggle()} label:{
                HStack(spacing:7){Image(systemName:"text.bubble");if !narrow {Text("Tutor").font(.subheadline.weight(.semibold))}}
                    .padding(.horizontal,narrow ? 11:15).frame(height:37)
                    .foregroundStyle(tutorOpen ? ivory:navy).background(tutorOpen ? navy:navy.opacity(0.08),in:Capsule())
            }.accessibilityLabel("Toggle tutor").accessibilityIdentifier("toggle")
        }.padding(.horizontal,narrow ? 9:20).frame(height:60)
    }
    func export(_ all:Bool,includeTutor:Bool=true) {
        exportBusy=true
        Task {
            await Task.yield()
            defer {exportBusy=false}
            do {book.activeSheet = .share(try PageRenderer.export(book:book,all:all,includeTutor:includeTutor))}
            catch {book.error=error.localizedDescription}
        }
    }
    func tools(_ narrow:Bool)->some View {
        WritingToolbar(book: book, narrow: narrow, showTutor: { tutorOpen = true })
    }
}
