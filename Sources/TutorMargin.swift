import SwiftUI

struct TutorMargin: View {
    let book: Notebook
    let wide: Bool
    var compact=false
    let open: (CourseHit) -> Void
    let search: () -> Void
    @State private var voice=TutorDictation()
    @Environment(\.scenePhase) private var scenePhase
    private var draft:String {get {book.chatDraft} nonmutating set {book.chatDraft=newValue}}
    private var draftBinding:Binding<String> {Binding(get:{book.chatDraft},set:{book.chatDraft=$0})}
    private func dictate(){
        if voice.phase != .idle {voice.stop();return}
        typing=false
        let prefix=draft,chat=book.currentChat.id,page=book.page.id
        voice.start { words in
            guard chat==book.currentChat.id,page==book.page.id else{return}
            draft=prefix+(prefix.isEmpty || prefix.last?.isWhitespace==true ? "":" ")+words
        }
    }
    @State private var attach = false
    @State private var showRules = false
    @FocusState private var typing: Bool
    @State private var showingPractice=false
    @State private var preview=false
    @State private var inspectContext=false
    @State private var handoff=false
    @State private var pickLesson=false
    @State private var pickSnapshot=false

    var body: some View {
        let discussion=book.discussion
        let anchor=book.scrollTarget
        let target=anchor.flatMap { id in discussion.firstIndex(where:{$0.id==id}) }
        let start=target.map{max(0,$0-3)} ?? max(0,discussion.count-12)
        let end=min(discussion.count,start+12)
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Menu {
                    if book.hasPageContent && book.useImage {Button("Preview page shared with tutor",systemImage:"doc.viewfinder"){inspectContext=true}}
                    if book.workbookProblem != nil {Button("Workbook guide",systemImage:"book.pages"){book.activeSheet = .volume}}
                    Section("Tutor") {
                        ForEach(TutorProvider.allCases) { provider in
                            Button{
                                if provider == .apple || book.choice(provider) != nil {book.setProvider(provider)}
                                else {book.requestedProvider=provider;book.activeSheet = .connection}
                            }label:{Label(provider.label,systemImage:book.provider==provider ? "checkmark":provider.symbol)}
                        }
                        Button("Tutor connection",systemImage:"desktopcomputer"){book.activeSheet = .connection}
                    }
                    Button("Select the whole page",systemImage:"viewfinder"){
                        book.selection=PageRenderer.full;book.tool = .pen;preview=true
                    }
                    Button("Use ChatGPT or Claude…",systemImage:"square.and.arrow.up"){handoff=true}
                    Button("Course sources",systemImage:"books.vertical",action:search)
                    if book.page.exercise && !book.page.messages.isEmpty {
                        Button(showingPractice ? "Show conversation":"Show practice hints"){showingPractice.toggle()}
                    }
                    Section {Text(LocalTutor.status)}
                }label:{
                    HStack(spacing:6){Image(systemName:"text.bubble").foregroundStyle(rust)
                        Text("Tutor").font(.system(size:21,weight:.medium,design:.serif))

                        Image(systemName:"chevron.down").font(.caption2)
                    }.frame(minHeight:42)
                }.accessibilityIdentifier("tutor-mode")
                Spacer()
                Button{book.activeSheet = .connection}label:{
                    Label(book.provider == .apple ? (LocalTutor.available ? "On device":"Sources"):book.provider.label,systemImage:book.provider.symbol)
                        .font(.caption.weight(.medium)).foregroundStyle(navy.opacity(0.74)).lineLimit(1).minimumScaleFactor(0.82)
                }.accessibilityIdentifier("engine-choice")
                Menu {
                    let text=draft
                    Button("Copy question + "+(book.selection == nil ? "page":"selection"),systemImage:"doc.on.doc"){book.copyQuestionSheet(text,universal:false)}
                    Button("Copy for Mac · Universal Clipboard",systemImage:"laptopcomputer"){book.copyQuestionSheet(text,universal:true)}
                    Button("Edit context or paste reply",systemImage:"square.and.pencil"){handoff=true}
                } label:{Image(systemName:"square.and.arrow.up").frame(width:32,height:42)}
                    .accessibilityLabel("Copy for another chat").accessibilityIdentifier("copy-for-chat")
                Button {book.activeSheet = .thread}label:{Image(systemName:"clock.arrow.circlepath").frame(width:32,height:42)}.accessibilityLabel("Conversations")
            }.padding(.horizontal,18).frame(height:wide ? 56:45)
            if book.provider != .apple {
                Button{book.activeSheet = .connection}label:{
                    HStack(spacing:7){
                        Image(systemName:book.projectChoice?.chat==nil ? "folder":"bubble.left")
                        Text(book.projectCaption ?? "Notebook only · Choose a project").lineLimit(1).truncationMode(.tail)
                        Spacer(minLength:3)
                        Text(book.macTutor.route).font(.caption2.weight(.medium)).foregroundStyle(book.macTutor.route=="Direct" ? Color.green:Color.secondary)
                            .accessibilityIdentifier("connection-route")
                        Image(systemName:"chevron.down")
                    }.font(.caption.weight(.medium)).foregroundStyle(rust).padding(.horizontal,16).frame(minHeight:32)
                }.accessibilityIdentifier("project-context")
            }
            HStack(spacing:8){
                Menu {
                    Button("New chat",systemImage:"square.and.pencil"){book.newChat()}
                    Divider()
                    ForEach(book.chatList.chats){chat in
                        Button {book.openChat(chat.id)}label:{Label(chat.title,systemImage:book.currentChat.id==chat.id ? "checkmark":"bubble.left")}
                    }
                }label:{Label(book.currentChat.title,systemImage:"bubble.left.and.text.bubble.right").lineLimit(1)}
                    .accessibilityIdentifier("choose-chat")
                Spacer(minLength:2)
                if book.provider != .apple {
                    Menu {
                        ForEach(TutorModels.choices(book.provider),id:\.id){choice in
                            Button {book.chooseModel(choice.id)}label:{Label(choice.name,systemImage:choice.id==book.tutorModel.id ? "checkmark":"cpu")}
                        }
                    }label:{HStack(spacing:3){Text(book.tutorModel.name);Image(systemName:"chevron.down")}}
                    .accessibilityIdentifier("choose-model")
                }
                Button {book.newChat()}label:{Image(systemName:"square.and.pencil").frame(width:34,height:36)}
                    .accessibilityLabel("New chat").accessibilityIdentifier("new-tutor-chat")
            }.font(.footnote.weight(.medium)).foregroundStyle(rust).padding(.horizontal,16).disabled(book.busy || voice.phase != .idle)
            if let pin=book.pinned, !book.page.isWorkbook {
                HStack(spacing:7){
                    Button {open(pin)}label:{Label(pin.title+" · "+pin.section,systemImage:"pin.fill").lineLimit(1)}
                    Spacer()
                    Button {book.pin(nil)}label:{Image(systemName:"xmark.circle.fill").frame(width:26,height:28)}.accessibilityLabel("Unpin")
                }.padding(.horizontal,12).font(.footnote.weight(.medium)).foregroundStyle(rust)
                    .background(ivory,in:Capsule()).padding(.horizontal,17).padding(.bottom,8)
            }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:16) {
                        if book.page.exercise && (book.page.messages.isEmpty || showingPractice) {
                            let layout: AnyLayout = wide || compact ? AnyLayout(VStackLayout(alignment:.leading,spacing:18)) : AnyLayout(HStackLayout(alignment:.top,spacing:22))
                            layout {
                                hint.id("hint")
                                references.frame(width:wide || compact ? nil:240)
                            }
                        } else if discussion.isEmpty {
                            if !book.page.isWorkbook && book.pinned == nil && book.page.prompt == nil {
                                TutorWelcome(book:book,wide:wide || compact,search:search,pickSnapshot:{pickSnapshot=true},pickLesson:{pickLesson=true})
                            }
                            if !book.page.isWorkbook && (book.pinned != nil || book.page.prompt != nil) {
                                Button("Give me a starting hint",systemImage:"lightbulb"){book.ask("How do I start this problem? Give one hint.",attach:false)}.font(.subheadline.weight(.semibold)).foregroundStyle(rust)
                            }
                            if !book.page.isWorkbook && (book.pinned != nil || book.page.prompt != nil) {Button("Browse course sources",systemImage:"books.vertical",action:search).foregroundStyle(rust)}
                        }
                        if start>0 {
                            Button("Show earlier messages"){
                                let previous=discussion[max(0,start-9)].id
                                book.scrollTarget=previous
                            }.font(.subheadline).foregroundStyle(rust)
                        }
                        ForEach(discussion[start..<end]) { row in turn(row).id(row.id) }
                        if end<discussion.count {
                            Button("Show newer messages"){
                                let next=discussion[end].id
                                book.scrollTarget=next
                            }.font(.subheadline).foregroundStyle(rust)
                        }
                        if book.busy {
                            VStack(alignment:.leading,spacing:10){
                                if let pending=book.pendingQuestion {bubble(pending)}
                                HStack{
                                    ProgressView()
                                    Text(book.provider == .apple ? "Reading your course" : "\(book.provider.label) · Mac")
                                    Text(book.pendingSince,style:.timer).monospacedDigit()
                                    Spacer()
                                    Button("Stop"){book.cancelReply()}
                                }.font(.subheadline)
                                if !book.streamingText.isEmpty {
                                    Text(verbatim:book.streamingText).font(.body).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                                        .accessibilityIdentifier("streaming-answer")
                                } else if book.provider != .apple {
                                    Text(book.macTutor.route=="Direct" ? "Local simulation" : "Using "+book.macTutor.route+"…")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }.id("progress")
                        }
                        Color.clear.frame(height:1).id("end")
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,19).padding(.bottom,8)
                }.scrollBounceBehavior(.basedOnSize)
                .onChange(of:showingPractice){_,show in if show {reader.scrollTo("hint",anchor:.top)}}
                .onChange(of:book.streamingText){_,value in if !value.isEmpty {reader.scrollTo("progress",anchor:.bottom)}}
                .onChange(of:book.busy){_,busy in if busy {book.scrollTarget=nil;reader.scrollTo("progress",anchor:.bottom)}}
                .task(id:anchor ?? discussion.last?.id) {
                    guard let id=anchor ?? discussion.last?.id else{return}
                    await Task.yield()
                    guard !Task.isCancelled else{return}
                    reader.scrollTo(id,anchor:.top)
                }
                if end<discussion.count {
                    Button("Back to latest",systemImage:"arrow.down"){
                        book.scrollTarget=nil
                    }.font(.footnote.weight(.medium)).foregroundStyle(rust).padding(.horizontal,18)
                        .frame(minHeight:32).accessibilityIdentifier("latest-turn")
                }
            }.id(book.page.id)
            if book.page.isWorkbook || book.provider != .apple || LocalTutor.available {
                HStack(spacing:12) {
                    if book.provider != .apple || LocalTutor.available {
                        Button("Write on page",systemImage:"pencil.line"){
                            let q=draft.trimmingCharacters(in:.whitespacesAndNewlines)
                            book.ask(q.isEmpty ? "Give me a short hint for the next step on this page." : q, attach:attach && book.useImage && book.selection != nil,writeOnPage:true)
                            if book.error==nil {draft=""}
                            typing=false
                        }.accessibilityIdentifier("write-hint")
                    }
                }.disabled(book.busy || book.locked).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(rust).padding(.horizontal,18).frame(minHeight:36)
            }
            if book.selection != nil || book.tool == .select {
                HStack {
                    if book.selection == nil { Text("Drag around your ink on the page.") }
                    else if book.useImage {
                        Button("Preview"){preview.toggle()}.accessibilityLabel("Preview selection")
                        Toggle("Include selection",isOn:$attach)
                    }
                    else { Button("Read selected text",systemImage:"text.viewfinder"){preview=true} }
                    Spacer()
                    Button {book.clearSelection()} label:{Image(systemName:"xmark.circle.fill").font(.title3)}.accessibilityLabel("Clear selection")
                }.font(.footnote).padding(.horizontal,21).padding(.top,6).foregroundStyle(rust)
            }
            else if book.hasPageContent {
                HStack(spacing:7){
                    if book.useImage {
                        Button {book.includePage.toggle()} label:{
                            Label(book.includePage ? "Page included":"Text only",systemImage:book.includePage ? "checkmark.circle.fill":"circle")
                        }.accessibilityIdentifier("page-context")
                        Spacer()
                        if book.includePage,book.provider != .apple,let previous=book.priorPage(for:draft) {
                            Button{book.preferPrevious.toggle()}label:{
                                Label("+ "+previous.shortPageName,systemImage:book.preferPrevious ? "checkmark.circle.fill":"circle")
                            }.accessibilityIdentifier("previous-context")
                        } else if book.includePage {Text("On send").foregroundStyle(.secondary)}
                    } else {
                        Button {book.activeSheet = .connection}label:{Label("Text only · Select simulation",systemImage:"desktopcomputer")}
                    }
                }.font(.caption.weight(.medium)).padding(.horizontal,21).padding(.top,5)
            }
            if let problem=voice.problem {Text(problem).font(.caption).foregroundStyle(rust).padding(.horizontal,18)}
            HStack(spacing:6) {
                TextField("Message the tutor",text:draftBinding,axis:.vertical).lineLimit(1...3).focused($typing).disabled(voice.phase != .idle).accessibilityIdentifier("question")
                Button(action:dictate){Image(systemName:voice.phase == .idle ? "mic":"stop.circle.fill").font(.title3).frame(width:36,height:40)}.accessibilityLabel(voice.phase == .idle ? "Dictate message":"Stop dictation").accessibilityIdentifier("dictate").disabled(book.busy || book.locked || voice.phase == .finishing)
                Button {
                    showingPractice=false;book.ask(draft,attach:attach && book.useImage && book.selection != nil)
                    if book.error==nil {draft=""};typing=false
                } label:{Image(systemName:"arrow.up.circle.fill").font(.system(size:32)).foregroundStyle(navy)}
                .disabled(book.busy || book.locked || voice.phase != .idle || draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).accessibilityLabel("Send message").accessibilityIdentifier("send")
            }.padding(.leading,16).padding(.trailing,9).padding(.vertical,9)
                .background(ivory,in:RoundedRectangle(cornerRadius:21)).overlay(RoundedRectangle(cornerRadius:21).stroke(navy.opacity(0.15)))
                .padding(.horizontal,18).padding(.top,9).padding(.bottom,wide ? 17:10)
        }.onAppear{attach=book.selection != nil && book.useImage}
        .onChange(of:book.page.id){_,_ in voice.cancel();showRules=false;attach=false;showingPractice=false}
        .onChange(of:book.currentChat.id){_,_ in voice.cancel();voice.problem=nil}
        .onChange(of:scenePhase){_,phase in if phase == .background {voice.cancel()}}
        .onDisappear{voice.cancel()}
        .onChange(of:book.selection){_,r in attach = r != nil && book.useImage}
        .onChange(of:book.provider){_,_ in attach=book.selection != nil && book.useImage}
        .harborPicker(isPresented:$pickLesson,allowedContentTypes:[.sidenoteLesson]){ result in
            switch result{case .success(let u):book.importLesson(u);case .failure(let e):book.error=e.localizedDescription}
        }
        .harborPicker(isPresented:$pickSnapshot,allowedContentTypes:[.sidenotePack]){result in
            switch result{case .success(let u):book.importFiles([u]);case .failure(let e):book.error=e.localizedDescription}
        }
        .sheet(isPresented:$inspectContext) {QuestionContext(book:book,question:draft)}
        .sheet(isPresented:$preview) {SelectionPreview(book:book,attach:$attach,draft:draftBinding)}
        .sheet(isPresented:$handoff) {TutorHandoff(book:book,draft:draftBinding)}
    }
    private func bubble(_ text:String)->some View {
        Text(verbatim:text).font(.body).fixedSize(horizontal:false,vertical:true)
            .padding(.horizontal,14).padding(.vertical,10).background(navy.opacity(0.075),in:RoundedRectangle(cornerRadius:16))
            .padding(.leading,22).frame(maxWidth:.infinity,alignment:.trailing)
    }
    func turn(_ row:WorkbookTurn)->some View {
        let item=row.exchange
        return VStack(alignment:.leading,spacing:9) {
            bubble(item.question)
            HStack(spacing:8) {
                Text(item.modelName ?? item.teachingMode ?? (item.engine=="status" ? "Sidenote" : "Tutor")).font(.subheadline.weight(.semibold))
                if book.page.isWorkbook {
                    Button(row.name){book.showTurn(row)}.font(.caption).foregroundStyle(rust).accessibilityIdentifier("turn."+row.name)
                }
                Spacer()
                if item.generated || item.verified==true || item.external != nil || item.engine=="prepared" {
                    if row.pageID==book.page.id && book.page.tutorNotes?.contains(where:{$0.exchange==item.id}) != true {
                        Button {book.putOnPage(item,manual:true)}label:{Image(systemName:"pencil.line").frame(width:33,height:32)}
                            .accessibilityLabel("Put on page").accessibilityIdentifier("put-on-page")
                    }
                }
                Button{book.toggleSaved(row)}label:{Image(systemName:item.marked==true ? "bookmark.fill":"bookmark").frame(width:32,height:32)}.accessibilityLabel("Save answer")
            }
            TutorAnswer(text:item.answer)
            if item.engine != "status" {
                DisclosureGroup("Details") {
                    VStack(alignment:.leading,spacing:8) {
                        Text(item.attribution).font(.caption.bold())
                        if let project=item.projectLabel {Text(project).font(.caption)}
                        if let data=item.original,let photo=UIImage(data:data) {
                            Button{book.showTurn(row);book.selection=item.region;book.tool = .pan;if item.region == nil {book.zoom=1}}label:{
                                Image(uiImage:photo).resizable().scaledToFit().frame(maxHeight:100).clipShape(RoundedRectangle(cornerRadius:7))
                            }.accessibilityLabel("Locate this step")
                        }
                        if !item.references.isEmpty {Text("Course material supplied for context").font(.caption).foregroundStyle(.secondary)}
                        ForEach(item.references.compactMap{book.index.hit($0)}) {hit in source(hit)}
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical,4)
    }
    var hint: some View {
        let hints = ["Mark dawn and noon.", "Compare the depth with 3 m.", "Check your launch time against the nearest reading."]
        return VStack(alignment:.leading,spacing:wide ? 15:9) {
            HStack(spacing:7) {
                RoundedRectangle(cornerRadius:2).fill(Color(red:0.97,green:0.81,blue:0.39)).frame(width:19,height:8).rotationEffect(.degrees(-5))
                Text("Practice hint \(book.page.hint+1) of 3").font(.subheadline.weight(.semibold)).foregroundStyle(rust)
            }
            Text(hints[book.page.hint]).font(.system(size:wide ? 22:19,design:.serif)).lineSpacing(4).fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("hint-text")
            HStack(spacing:12) {
                Button(book.page.hint == 2 ? "Start again" : book.page.hint == 1 ? "Show answer":"Another hint"){book.hint()}
                    .buttonStyle(.plain).padding(.horizontal,15).frame(height:38).background(navy,in:Capsule()).foregroundStyle(ivory).accessibilityIdentifier("next-hint")
                Button(showRules ? "Hide rules":"Compare rules"){ showRules.toggle() }.foregroundStyle(rust)
            }.font(.subheadline.weight(.semibold))
            if showRules { Text("Use the same units for the water depth and the draft.").lineSpacing(3) }
        }.padding(wide ? 19:15).frame(maxWidth:.infinity,alignment:.leading).background(ivory,in:RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).stroke(navy.opacity(0.08)))
    }
    var references: some View {
        VStack(alignment:.leading,spacing:5) {
            if book.needsCourseSetup {
                Button(action:search){
                    VStack(alignment:.leading,spacing:8) {
                        Label("Load Harbor",systemImage:"icloud.and.arrow.down").font(.headline).foregroundStyle(rust)
                        Text("Open the sample course or choose Pier readings.").font(.subheadline).lineSpacing(3).multilineTextAlignment(.leading)
                    }
                }
            } else {
            Text("From your course").font(.system(size:16,weight:.semibold)).padding(.bottom,4)
            if let hw = book.reference("Dock readings","Page 1") { source(hw) }
            Divider()
            if let lecture = book.reference("Pier log","Slide 4") { source(lecture) }
            }
        }.padding(.horizontal,3)
    }
    func source(_ hit: CourseHit) -> some View {
        Button {open(hit)} label:{
            HStack(spacing:10) {
                Image(systemName:hit.kind.lowercased().contains("lecture") ? "rectangle.on.rectangle":"doc.text").foregroundStyle(rust)
                VStack(alignment:.leading,spacing:3) {
                    Text(hit.title).lineLimit(2).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                    Text(hit.section).font(.footnote).foregroundStyle(navy.opacity(0.66))
                }
                Spacer()
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
            }.frame(minHeight:48).contentShape(Rectangle())
        }.accessibilityIdentifier("source."+hit.title)
    }
}


private struct TutorWelcome:View {
    let book:Notebook
    let wide:Bool
    let search:()->Void
    let pickSnapshot:()->Void
    let pickLesson:()->Void
    var body:some View {
        let layout:AnyLayout = wide ? AnyLayout(VStackLayout(alignment:.leading,spacing:18)):AnyLayout(HStackLayout(alignment:.top,spacing:28))
        layout {
            VStack(alignment:.leading,spacing:10){
                Text("What are you working on?").font(.system(size:25,design:.serif)).fixedSize(horizontal:false,vertical:true)
                Text("Use the preview to review text and image settings. All replies are local simulations.").lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                if !book.macTutor.usable {
                    Button("Connect Codex or Claude",systemImage:"desktopcomputer"){book.activeSheet = .connection}
                        .font(.subheadline.weight(.medium)).foregroundStyle(rust).accessibilityIdentifier("connect-tutor")
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
            VStack(alignment:.leading,spacing:13){
                if !book.needsCourseSetup {
                    Button(action:search) {
                        Label(book.sourceStatus,systemImage:"books.vertical")
                            .font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                    }.accessibilityIdentifier("library-status")
                    if let progress=book.folderProgress {
                        HStack{ProgressView().controlSize(.small);Text(progress).lineLimit(2)}
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if book.course.folder != nil {
                        Button("Refresh folder",systemImage:"arrow.clockwise"){book.rescanFolder()}
                            .font(.footnote).disabled(book.folderIsScanning || book.importing)
                    }
                } else {
                    FolderConnectionButton(book:book).font(.headline).foregroundStyle(rust)
                    Text("Use the bundled Pier readings for this exercise.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    if book.courseID=="Harbor" && !book.hasPack {
                        Button("Open Harbor.sidenotecourse",systemImage:"doc",action:pickSnapshot).font(.subheadline).accessibilityIdentifier("open-snapshot")
                    }
                    Button(book.index.sourceCount>0 ? "\(book.index.sourceCount) sources":"Add course files",systemImage:"books.vertical",action:search)
                }
                Divider()
                Button("Open a lesson",systemImage:"book.pages",action:pickLesson).accessibilityIdentifier("open-lesson")
                if book.courseID=="Harbor",let i=book.pages.firstIndex(where:{$0.exercise && $0.archived != true}) {
                    Button("Try the example",systemImage:"pencil.and.list.clipboard"){book.open(i)}.accessibilityIdentifier("try-example")
                }
            }.font(.subheadline.weight(.medium)).padding(17).frame(maxWidth:.infinity,alignment:.leading)
                .background(ivory,in:RoundedRectangle(cornerRadius:17))
        }
    }
}
