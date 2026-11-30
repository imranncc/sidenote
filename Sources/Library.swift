import SwiftUI

struct Library: View {
    let book: Notebook
    @State private var query = ""
    @State private var filter = LibraryGroup.all
    @State private var selecting = false
    @State private var pasting = false
    @State private var folderDetails = false
    @State private var catalog: [LibraryItem] = []
    @State private var results: [LibraryMatch] = []
    @State private var searching = false
    @Environment(\.dismiss) private var dismiss

    private var phrase: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var filters: [LibraryGroup] {
        LibraryGroup.allCases.filter { choice in choice == .all || catalog.contains { $0.matches(choice) } }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                status
                if !book.importing && !book.folderIsScanning && (book.needsCourseSetup || folderDetails) {
                    FolderLibraryControls(book: book) { selecting = true }
                        .padding(.horizontal, 16).padding(.bottom, 10)
                }
                if filters.count > 1 { filterBar }
                Divider()
                listings
            }
            .background(cream).foregroundStyle(navy)
            .navigationTitle(book.courseTitle + " sources").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search titles, concepts or a page number")
            .task(id: ObjectIdentifier(book.index)) {
                catalog = book.files.map { LibraryItem($0, core: book.courseID == "Harbor") }.sorted {
                    let order = $0.title.localizedStandardCompare($1.title)
                    return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
                }
                if !filters.contains(filter) { filter = .all }
                search()
            }
            .task(id: phrase) {
                guard !phrase.isEmpty else { results = []; searching = false; return }
                searching = true
                try? await Task.sleep(for: .milliseconds(130))
                guard !Task.isCancelled else { return }
                search()
            }
            .toolbar { Button("Done") { dismiss() } }
        }
        .sheet(isPresented: $pasting) { TextSource(book: book) }
        .harborPicker(isPresented: $selecting, allowedContentTypes: CourseImport.formats, allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): dismiss(); book.importFiles(urls,asReadings:true)
            case .failure(let error): book.error = error.localizedDescription
            }
        }
    }

    private var status: some View {
        HStack(spacing: 10) {
            if book.importing || book.folderIsScanning {
                ProgressView().controlSize(.small)
                Text(book.folderProgress ?? book.importStatus).lineLimit(1).truncationMode(.middle)
                if book.folderIsScanning {
                    Button("Stop") { book.stopFolderRefresh() }.foregroundStyle(rust).accessibilityIdentifier("stop-folder-refresh")
                }
            } else {
                Text("\(book.index.sourceCount) \(book.index.sourceCount == 1 ? "document" : "documents")")
                    .monospacedDigit().lineLimit(1)
                if let folder = book.course.folder {
                    Text("·")
                    Button { folderDetails.toggle() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: folder.problemCount == 0 ? "folder" : "exclamationmark.triangle")
                            Text(folder.name).lineLimit(1).truncationMode(.middle)
                            Image(systemName: folderDetails ? "chevron.up" : "chevron.down").font(.caption)
                        }
                    }.accessibilityIdentifier("library-folder")
                }
            }
            Spacer(minLength: 4)
            if book.needsCourseSetup {
                Button("Paste text") { pasting = true }.foregroundStyle(rust).frame(minHeight: 44)
            }
            Menu {
                Button("Open sample material", systemImage: "tray.and.arrow.down") { selecting = true }
                if !book.needsCourseSetup {
                    Button("Paste text", systemImage: "doc.on.clipboard") { pasting = true }
                }
                if !book.folderIsScanning && (book.hasCourseSources || book.course.folder != nil) {
                    Button(book.course.folder == nil ? "Connect folder" : "Folder details", systemImage: "folder") {
                        folderDetails.toggle()
                    }
                }
            } label: {
                Label("Add sources", systemImage: "plus").foregroundStyle(rust).frame(minHeight: 44)
            }.accessibilityIdentifier("add-source").disabled(book.importing)
        }
        .font(.subheadline.weight(.medium)).foregroundStyle(navy.opacity(0.76))
        .padding(.horizontal, 20).frame(minHeight: 50)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters) { choice in
                    Button { filter = choice } label: {
                        Text(choice.rawValue).font(.subheadline.weight(.medium)).padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(filter == choice ? navy : ivory, in: Capsule())
                            .foregroundStyle(filter == choice ? ivory : navy)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == choice ? .isSelected : [])
                    .accessibilityIdentifier("library-filter." + choice.rawValue)
                }
            }.padding(.horizontal, 18).padding(.bottom, 12)
        }
    }

    private var listings: some View {
        let items = catalog.filter { $0.matches(filter) }
        let grouped = Dictionary(grouping: items, by: \.group)
        let found = results.filter { $0.item.matches(filter) }
        return List {
            if !phrase.isEmpty {
                ForEach(found) { result in row(result.item, target: result.target) }
            } else if filter == .all {
                ForEach(LibraryGroup.allCases) { category in
                    if let docs = grouped[category], !docs.isEmpty {
                        Section {
                            ForEach(docs) { doc in row(doc) }
                        } header: {
                            HStack {
                                Text(category.rawValue).font(.system(.title3, design: .serif).weight(.medium))
                                Spacer()
                                Text(String(docs.count)).font(.subheadline.monospacedDigit())
                            }.foregroundStyle(navy).textCase(nil)
                        }
                    }
                }
            } else {
                ForEach(items) { doc in row(doc) }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .id(filter).scrollDismissesKeyboard(.immediately)
        .overlay {
            if searching && !phrase.isEmpty { ProgressView() }
            else if !phrase.isEmpty && found.isEmpty { ContentUnavailableView.search(text: phrase) }
            else if items.isEmpty && !book.importing && !book.files.isEmpty {
                ContentUnavailableView("No documents here", systemImage: "books.vertical")
            }
        }
    }

    @ViewBuilder private func row(_ item: LibraryItem, target: CourseHit? = nil) -> some View {
        if item.file.removed == true {
            HStack {
                Text(item.title)
                Spacer()
                Button("Restore") { book.hideFile(item.file); filter = .all }
            }
        } else {
            NavigationLink {
                if let hit = target ?? book.index.firstPassage(item.file) {
                    Reading(book: book, hit: hit, fromLibrary: true, documentTitle: item.title)
                } else {
                    ContentUnavailableView("Source unavailable", systemImage: "doc.badge.ellipsis",
                        description: Text("Refresh the linked folder or import the original document again."))
                }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: item.isPDF ? "doc.richtext" : "doc.plaintext")
                        .font(.title3).foregroundStyle(item.isPDF ? rust : navy.opacity(0.62)).frame(width: 25)
                        .accessibilityHidden(true)
                    Text(item.title).font(.system(size: 18, weight: .medium, design: .serif))
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if let target {
                        Text(target.section).font(.subheadline.weight(.medium)).foregroundStyle(rust)
                    } else if item.isPDF {
                        Text("PDF").font(.caption2.weight(.semibold)).foregroundStyle(navy.opacity(0.57))
                    }
                }.frame(minHeight: 42).contentShape(Rectangle())
            }
            .accessibilityIdentifier("document." + item.title)
            .swipeActions { Button("Exclude") { book.hideFile(item.file) }.tint(rust) }
            .listRowBackground(ivory)
        }
    }

    private func search() {
        searching = false
        guard !phrase.isEmpty else { results = []; return }
        results = LibrarySearch.find(phrase,catalog:catalog,index:book.index)
    }
}

struct TextSource:View {
    let book:Notebook
    @State private var title=""
    @State private var content=""
    @Environment(\.dismiss) var dismiss
    var body:some View {
        NavigationStack {
            Form {
                Section("Source title"){TextField("e.g. Tutorial notes",text:$title).accessibilityIdentifier("text-title")}
                Section("Course material"){TextEditor(text:$content).frame(minHeight:265).accessibilityIdentifier("text-body")}
            }.navigationTitle("Add text").navigationBarTitleDisplayMode(.inline).scrollContentBackground(.hidden).background(cream)
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){
                        Button("Add"){
                            let key=CourseImport.key(Data(content.utf8))
                            var rest=book.files.filter{$0.id != key}
                            var parts:[Passage]=[]
                            var left=content[...]
                            while !left.isEmpty {
                                let part=left.prefix(1700)
                                parts.append(Passage(location:"Part \(parts.count+1)",body:String(part)))
                                left=left.dropFirst(part.count)
                            }
                            rest.append(CourseFile(key:key,title:title,kind:"Note",segments:parts))
                            do{try book.commitFiles(rest);book.notice="Added \(title)";dismiss()}catch{book.error=error.localizedDescription}
                        }.disabled(content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || title.isEmpty || book.importing).accessibilityIdentifier("commit-text")
                    }
                }
        }
    }
}

struct Reading: View {
    let book: Notebook
    let hit: CourseHit
    var fromLibrary = false
    var documentTitle: String? = nil
    @State private var number: Int?
    @State private var textOnly = false
    @State private var textParts: [CourseHit] = []
    @State private var textPosition: String?
    private enum OriginalStatus { case opening, ready, unavailable }
    @State private var originalStatus = OriginalStatus.opening
    @State private var attempt = 0
    private var hasOriginal: Bool { hit.pdf != nil || document?.hasPDF == true }
    private var document: CourseFile? { book.files.first { $0.url == hit.document } }
    private var current: CourseHit {
        if let number, let doc = document, let page = book.index.page(number, in: doc) { return page }
        if let textPosition, let visible = textParts.first(where: { $0.id == textPosition }) { return visible }
        return hit
    }
    private var title: String { documentTitle ?? hit.title }

    var body: some View {
        VStack(spacing: 0) {
            if !fromLibrary {
                HStack {
                    Text(title).font(.system(size: 21, weight: .medium, design: .serif)).lineLimit(2)
                    Spacer()
                    position
                }.padding(17)
            }
            if hasOriginal && !textOnly {
                original
            } else if hasOriginal {
                ScrollView {
                    Text(current.fullText.isEmpty ? "No readable text was found on this page. Open the PDF to read the original." : current.fullText)
                        .font(.system(size: 20, design: .serif)).lineSpacing(7)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(22)
                }
            } else {
                continuousText
            }
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) {
                    if fromLibrary { position; Spacer(minLength: 6) }
                    controls
                }
                VStack(spacing: 12) {
                    if fromLibrary { position }
                    controls
                }
            }.padding(14)
        }
        .background(ivory).foregroundStyle(navy)
        .task(id: attempt) { await openOriginal() }
        .navigationTitle(fromLibrary ? title : "Course source").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if fromLibrary { Button("Done") { book.activeSheet = nil } }
        }
    }

    @ViewBuilder private var original: some View {
        if let pdf = hit.pdf, originalStatus == .ready {
            OriginalPage(url: pdf, number: current.number ?? 1, visible: $number)
                .accessibilityIdentifier("source-original-pdf")
        } else if originalStatus == .opening {
            ProgressView("Opening PDF…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label("PDF unavailable", systemImage: "doc.badge.ellipsis")
            } description: {
                Text("Download the original in Files or reconnect the course folder. You can still read the saved text.")
            } actions: {
                Button("Try again") { attempt += 1 }
            }
        }
    }

    // A linked file can be evicted after indexing. Ask for this one document
    // only when opened, and let the reader switch to saved text immediately.
    private func openOriginal() async {
        guard hasOriginal else { return }
        guard let url = hit.pdf else { originalStatus = .unavailable; return }
        originalStatus = .opening
        for check in 0...24 {
            if Task.isCancelled { return }
            let local = await Task.detached(priority: .userInitiated) { FolderScanner.isLocal(url) }.value
            if local { originalStatus = .ready; return }
            if check == 0 {
                let requested = await Task.detached(priority: .userInitiated) { FolderScanner.requestDownload(url) }.value
                if !requested { break }
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        if !Task.isCancelled { originalStatus = .unavailable }
    }

    private var position: some View {
        Text(current.section).font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(rust)
            .accessibilityIdentifier("source-position")
    }

    private var continuousText: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(textParts) { part in
                    VStack(alignment: .leading, spacing: 5) {
                        if part.kind == "Transcript" && !part.section.hasPrefix("Part ") {
                            Text(part.section).font(.caption.monospacedDigit()).foregroundStyle(rust)
                        }
                        Text(part.fullText).font(.system(size: 20, design: .serif)).lineSpacing(7)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }.id(part.id)
                }
            }.scrollTargetLayout().padding(24)
        }.scrollPosition(id: $textPosition, anchor: .top)
        .task(id: hit.id) {
            let parts = document.map { book.index.passages($0) } ?? []
            textParts = parts.isEmpty ? [hit] : parts
            textPosition = hit.id
        }
    }

    @ViewBuilder private var controls: some View {
        if hasOriginal {
            Button(textOnly ? "View PDF" : "Read text") { textOnly.toggle() }.font(.subheadline.weight(.medium))
        }
        Button("Pin to page", systemImage: "pin") {
            book.pin(current); book.activeSheet = nil
        }.buttonStyle(.bordered).accessibilityIdentifier("pin")
        if hasOriginal {
            Button("Write on PDF", systemImage: "pencil.tip") { book.annotateSource(current) }
                .disabled(originalStatus != .ready)
                .buttonStyle(.borderedProminent).tint(navy).foregroundStyle(ivory).accessibilityIdentifier("annotate")
        } else {
            Button("Start a page", systemImage: "square.and.pencil") {
                book.newPractice(title: current.title, prompt: String(current.fullText.prefix(420)), reference: current.id)
            }.buttonStyle(.borderedProminent).tint(navy).foregroundStyle(ivory)
        }
    }
}

struct ThreadHistory:View {
    let book:Notebook
    @State private var query=""
    @State private var results=[WorkbookTurn]()
    @State private var searching=true
    @State private var limit=40
    @Environment(\.dismiss) var dismiss
    var body:some View {
        NavigationStack {
            VStack(spacing:0){
                HStack {
                    Image(systemName:"magnifyingglass")
                    TextField("Search questions and answers",text:$query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("history-search")
                    if !query.isEmpty {Button("Clear",systemImage:"xmark.circle.fill"){query=""}.labelStyle(.iconOnly)}
                }.padding(12).background(navy.opacity(0.06),in:RoundedRectangle(cornerRadius:14)).padding(.horizontal,16)
                List {
                    ForEach(results.prefix(limit)){row in
                        let item=row.exchange
                        Button {
                            book.showTurn(row);dismiss()
                        }label:{
                            VStack(alignment:.leading,spacing:6){
                                HStack {
                                    Text(row.name).lineLimit(1)
                                    if item.marked==true {Label("Saved",systemImage:"bookmark.fill")}
                                }.font(.caption.weight(.medium)).foregroundStyle(rust)
                                Text(verbatim:item.question).font(.headline).lineLimit(2)
                                Text(verbatim:String(item.answer.prefix(260))).font(.body).lineLimit(3)
                            }.multilineTextAlignment(.leading)
                        }.accessibilityIdentifier("history-turn")
                    }
                    if results.count>limit {Button("Show more"){limit+=40}}
                }.overlay {
                    if searching {ProgressView()}
                    else if results.isEmpty {ContentUnavailableView(query.isEmpty ? "No conversations yet":"No matching messages",systemImage:"text.bubble")}
                }
            }.navigationTitle("Conversations").navigationBarTitleDisplayMode(.inline).toolbar{Button("Done"){dismiss()}}
        }.task(id:query) {
            searching=true
            let term=query.trimmingCharacters(in:.whitespacesAndNewlines)
            if !term.isEmpty {try? await Task.sleep(for:.milliseconds(180))}
            guard !Task.isCancelled else{return}
            let pages=book.pages
            let rows=await Task.detached(priority:.userInitiated) {
                var found=[WorkbookTurn]()
                for p in pages where p.archived != true {
                    let name=p.workbookName.map{$0+" · "+p.shortPageName} ?? p.title
                    for m in p.messages where term.isEmpty || m.question.localizedCaseInsensitiveContains(term) || m.answer.localizedCaseInsensitiveContains(term) {
                        found.append(WorkbookTurn(pageID:p.id,name:name,exchange:m))
                    }
                }
                return found.sorted{($0.exchange.created ?? .distantPast)>($1.exchange.created ?? .distantPast)}
            }.value
            guard !Task.isCancelled else{return}
            results=rows;limit=40;searching=false
        }
    }
}
