import SwiftUI
import PencilKit
import PDFKit
import UniformTypeIdentifiers

struct SidenoteHome: View {
    let book: Notebook
    let openNotebook: () -> Void
    @State private var otherBooks: [String: HomeDirectory] = [:]
    @State private var query = ""
    @State private var creating = false
    @State private var pickingWorkbook = false
    @FocusState private var searching: Bool

    private struct Entry: Identifiable {
        let course: CourseRecord
        let page: HomePage
        var id: UUID { page.id }
    }

    private var courses: [CourseRecord] {
        [book.course] + book.courses.filter { !$0.hidden && $0.id != book.courseID }
    }

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func directory(_ course: CourseRecord) -> HomeDirectory? {
        if course.id == book.courseID {
            return HomeDirectory(pages: book.pages.map(HomePage.init), active: book.active)
        }
        return otherBooks[course.id]
    }

    private var matchingPages: [Entry] {
        var result: [Entry] = []
        for course in courses {
            guard let directory = directory(course) else { continue }
            for (index, page) in directory.pages.enumerated() where page.visible {
                guard page.matches(term,course:course.title,active:index == directory.active) else { continue }
                result.append(Entry(course: course, page: page))
            }
        }
        result.sort { ($0.page.openedAt ?? .distantPast) > ($1.page.openedAt ?? .distantPast) }
        var seen=Set<RecentKey>()
        return result.filter { $0.page.keep(course:$0.course.id,seen:&seen) }
    }

    var body: some View {
        GeometryReader { geometry in
            let narrow = geometry.size.width < 700
            let gutter: CGFloat = narrow ? 20 : min(68, geometry.size.width * 0.055)
            VStack(spacing: 0) {
                header(narrow)
                    .frame(maxWidth: 1140)
                    .padding(.horizontal, gutter)
                    .padding(.vertical, narrow ? 8 : 14)
                Divider()
                ScrollView {
                    shelf(width: min(1140, geometry.size.width - 2 * gutter), narrow: narrow)
                        .frame(maxWidth: 1140, alignment: .leading)
                        .padding(.horizontal, gutter)
                        .padding(.top, narrow ? 24 : 38)
                        .padding(.bottom, 64)
                        .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(navy)
        .background(cream.ignoresSafeArea())
        .buttonStyle(.plain)
        .task(id: courses.map(\.id)) {
            let ids = courses.dropFirst().map(\.id)
            let directories = await HomeDirectory.load(ids, in: book.root)
            if !Task.isCancelled { otherBooks = directories }
        }
        .harborPicker(isPresented:$pickingWorkbook, allowedContentTypes:[.pdf,.sidenoteLesson],allowsMultipleSelection:true){result in
            switch result {
            case .success(let urls):
                guard urls.count==1 || (urls.count==2 && Set(urls.map{$0.pathExtension.lowercased()})==Set(["pdf","sidenote"])) else {
                    book.error="Choose a workbook or a single PDF. You can also select a PDF together with its matching .sidenote guide.";return
                }
                if !urls.isEmpty {book.importFiles(urls)}
            case .failure(let e):book.error=e.localizedDescription
            }
        }
        .onChange(of: book.courses.count) { previous, current in
            if creating && current > previous {
                creating = false
                openNotebook()
            }
        }
    }

    private func header(_ narrow: Bool) -> some View {
        HStack(spacing: 16) {
            HStack(spacing: 0) {
                Text("Side").italic()
                Text("note").foregroundStyle(rust)
            }
            .font(.system(size: narrow ? 28 : 32, weight: .semibold, design: .serif))
            .tracking(-1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sidenote")
            if !narrow {
                Divider().frame(height: 22)
                Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button { book.activeSheet = .connection } label: {
                HStack(spacing: 8) {
                    Image(systemName: "bubble.left.and.text.bubble.right")
                    Text("Tutor").fontWeight(.medium)
                    if !narrow {
                        Text("·").foregroundStyle(.secondary)
                        Text(book.provider.label).foregroundStyle(navy.opacity(0.72))
                    }
                    Image(systemName: "slider.horizontal.3").font(.subheadline)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Tutor settings, \(book.provider.label)")
            .accessibilityIdentifier("home-tutor")
        }
    }

    @ViewBuilder private func shelf(width: CGFloat, narrow: Bool) -> some View {
        let notebooks = courses.filter { term.isEmpty || $0.title.localizedStandardContains(term) }
        let pages = matchingPages
        let paired = width >= 820 && notebooks.count > 1
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("Notebooks")
                    .font(.system(size: narrow ? 31 : 42, weight: .medium, design: .serif))
                    .tracking(-0.8).minimumScaleFactor(0.72).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("home-notebooks")
                Spacer(minLength: 0)
                if !narrow { searchField.frame(maxWidth: 290) }
                Button{pickingWorkbook=true}label:{
                    HStack(spacing:7) {
                        Image(systemName:"square.and.arrow.down")
                        if width>=755 {Text("Open workbook")}
                    }.font(.subheadline.weight(.semibold)).lineLimit(1).frame(height:46)
                        .padding(.horizontal,width>=755 ? 17:14).foregroundStyle(rust).background(rust.opacity(0.09),in:Capsule())
                }.disabled(book.importing || book.locked)
                    .accessibilityLabel("Open workbook in \(book.courseTitle)").accessibilityIdentifier("home-workbook")
                Button {
                    creating = true
                    book.activeSheet = .addCourse
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus").fontWeight(.semibold)
                        if width > 385 { Text("New notebook") }
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, width > 385 ? 19 : 14)
                    .frame(height: 46).foregroundStyle(ivory).background(navy, in: Capsule())
                }
                .disabled(book.importing)
                .accessibilityLabel("New notebook")
                .accessibilityIdentifier("home-create")
            }
            if narrow { searchField.padding(.top, 18) }
            if !notebooks.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 22), count: paired ? 2 : 1), spacing: 20) {
                    ForEach(notebooks) { course in
                        notebook(course, wide: !paired && width >= 705, compact: width < 405)
                    }
                }
                .padding(.top, narrow ? 16 : 24)
            }
            if !pages.isEmpty || term.isEmpty {
                HStack(spacing: 10) {
                    Text(!term.isEmpty ? "Pages" : pages.contains(where: { $0.page.openedAt != nil }) ? "Recently opened" : "Pages")
                        .font(.system(size: narrow ? 26 : 32, weight: .medium, design: .serif))
                        .tracking(-0.5).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if term.isEmpty {
                        Button {
                            book.addPage()
                            openNotebook()
                        } label: {
                            Label(courses.count == 1 || narrow ? "New page" : "New page in \(book.courseTitle)", systemImage: "square.and.pencil")
                                .font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(rust)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .frame(maxWidth: width * 0.5, alignment: .trailing)
                        .disabled(book.locked)
                        .accessibilityLabel("New page in \(book.courseTitle)")
                        .accessibilityIdentifier("home-new-page")
                    }
                }
                .padding(.top, narrow ? 26 : 38)
                .padding(.bottom, 16)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: narrow ? 142 : 188, maximum: 270), spacing: 22)], alignment: .leading, spacing: 24) {
                    ForEach(pages) { entry in
                        pageTile(entry)
                    }
                }
            } else if notebooks.isEmpty {
                ContentUnavailableView.search(text: term).frame(minHeight: 260)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find notebooks or pages", text: $query,
                      prompt: Text("Find notebooks or pages").foregroundStyle(navy.opacity(0.56)))
                .focused($searching).autocorrectionDisabled()
                .accessibilityIdentifier("home-search")
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = ""; searching = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 34, height: 44)
                }
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("home-clear")
            }
        }
        .font(.subheadline).padding(.leading, 16).padding(.trailing, 8)
        .frame(minHeight: 46).background(ivory, in: Capsule())
        .overlay(Capsule().stroke(navy.opacity(searching ? 0.4 : 0.12)))
    }

    private func notebook(_ course: CourseRecord, wide: Bool, compact: Bool) -> some View {
        let visible = directory(course)?.pages.filter(\.visible)
        let count = visible?.count
        let volumes = Set(visible?.compactMap(\.workbookID) ?? []).count
        let notes = visible?.filter { $0.workbookID == nil }.count ?? 0
        let summary = [volumes == 0 ? nil : volumes == 1 ? "1 workbook" : "\(volumes) workbooks",
                       notes == 0 ? nil : notes == 1 ? "1 note" : "\(notes) notes"].compactMap{$0}.joined(separator:" · ")
        let disabled = course.id != book.courseID && book.importing
        let colourIndex = book.courses.firstIndex(where: { $0.id == course.id }) ?? 0
        let inset: CGFloat = wide ? 30 : (compact ? 14 : 21)
        return HStack(spacing: inset) {
            Button { enter(course) } label: {
                HStack(spacing: inset) {
                    ClothCover(index: colourIndex)
                        .frame(width: wide ? 141 : compact ? 78 : 103, height: wide ? 180 : compact ? 108 : 139)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: wide ? 12 : 7) {
                        Text(course.title)
                            .font(.system(size: wide ? 36 : 26, weight: .medium, design: .serif))
                            .tracking(-0.5).lineLimit(2).minimumScaleFactor(0.74)
                        if count != nil {
                            Text(summary.isEmpty ? "No notes yet" : summary)
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let exam = course.exam, exam >= Calendar.current.startOfDay(for: .now) {
                            Label("Exam \(exam.formatted(date: .abbreviated, time: .omitted))", systemImage: "calendar")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if wide {
                            Label("Open notebook", systemImage: "arrow.right")
                                .labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold)).foregroundStyle(rust)
                                .padding(.top, 9)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Open \(course.title)")
            .accessibilityValue(count.map { $0 == 1 ? "1 page" : "\($0) pages" } ?? "")
            .accessibilityIdentifier("home-course." + course.title)
            if wide {
                Divider().frame(height: 140)
                VStack(spacing: 8) {
                    shortcut(course, review: false, wide: true)
                    Divider()
                    shortcut(course, review: true, wide: true)
                }
                .frame(width: 194)
            } else {
                Menu {
                    shortcut(course, review: false, wide: false)
                    shortcut(course, review: true, wide: false)
                    Button("Course settings", systemImage: "slider.horizontal.3") { enter(course, sheet: .course) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("\(course.title) actions")
                .accessibilityIdentifier("home-actions." + course.title)
            }
        }
        .padding(inset)
        .frame(maxWidth: .infinity)
        .background(ivory, in: RoundedRectangle(cornerRadius: 21))
        .overlay(RoundedRectangle(cornerRadius: 21).stroke(navy.opacity(0.09)))
        .shadow(color: navy.opacity(0.045), radius: 9, y: 4)
        .disabled(disabled)
        .contextMenu {
            Button("Course settings", systemImage: "slider.horizontal.3") { enter(course, sheet: .course) }
                .disabled(disabled)
        }
    }

    private func shortcut(_ course: CourseRecord, review: Bool, wide: Bool) -> some View {
        Button { enter(course, sheet: review ? .review : .sources) } label: {
            HStack(spacing: 12) {
                Image(systemName: review ? "rectangle.stack" : "books.vertical").frame(width: 25)
                    .foregroundStyle(rust)
                Text(review ? "Flashcards" : "Sources").font(.body.weight(.medium))
                if wide {
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .disabled(course.id != book.courseID && book.importing)
        .accessibilityIdentifier("home-" + (review ? "review." : "sources.") + course.title)
    }

    private func pageTile(_ entry: Entry) -> some View {
        Button { enter(entry.course, page: entry.page.id) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HomePagePreview(page: entry.page, course: entry.course.title, index: book.index,
                                directory: book.root.appendingPathComponent(entry.course.id))
                    .overlay(alignment: .topTrailing) {
                        if entry.page.starred == true {
                            Image(systemName: "bookmark.fill").foregroundStyle(rust).padding(.trailing, 14)
                        }
                    }
                    .padding(.bottom, 6)
                Text(term.isEmpty ? entry.page.workbookName ?? entry.page.title:entry.page.title).font(.body.weight(.semibold)).lineLimit(1)
                Text(entry.course.title+(term.isEmpty && entry.page.workbookID != nil ? "  ·  "+entry.page.paper.shortPageName:"")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(entry.page.title), \(entry.course.title)")
        .accessibilityIdentifier("home-page." + entry.course.title + "." + entry.page.title)
        .disabled(entry.course.id != book.courseID && book.importing)
    }

    private func enter(_ course: CourseRecord, page: UUID? = nil, sheet: DeskSheet? = nil) {
        if course.id != book.courseID { book.switchCourse(course.id) }
        guard course.id == book.courseID else { return }
        if let page, let index = book.pages.firstIndex(where: { $0.id == page && $0.archived != true }) {
            book.open(index)
        } else if book.page.exercise || book.page.archived == true {
            if let index = book.pages.firstIndex(where: { !$0.exercise && $0.archived != true }) { book.open(index) }
            else { book.addPage() }
        }
        openNotebook()
        if let sheet { book.activeSheet = sheet }
    }
}

/// A small hand-bound cover drawn at the card's native size. The registration
/// order keeps each notebook's colour stable when the most recent moves first.
private struct ClothCover: View {
    let index: Int
    private let inks = [navy, Color(red: 0.21, green: 0.37, blue: 0.32), rust,
                        Color(red: 0.27, green: 0.33, blue: 0.48), Color(red: 0.44, green: 0.27, blue: 0.32)]

    var body: some View {
        let ink = inks[index % inks.count]
        let cover = UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 4,
                                           bottomTrailingRadius: 11, topTrailingRadius: 11)
        ZStack {
            cover.fill(ink).offset(x: 2, y: 5)
            cover.fill(Color(red: 0.88, green: 0.84, blue: 0.75)).offset(x: 2, y: 3)
            cover.fill(LinearGradient(colors: [ink, ink.opacity(0.93), ink], startPoint: .topLeading, endPoint: .bottomTrailing))
            Canvas { context, size in
                let w = size.width, h = size.height
                for n in 0..<16 {
                    let t = CGFloat(n) / 15
                    var thread = Path()
                    thread.move(to: CGPoint(x: w * 0.08, y: h * (0.54 + 0.36 * t)))
                    thread.addCurve(to: CGPoint(x: w, y: h * (0.14 + 0.64 * t)),
                                    control1: CGPoint(x: w * 0.55, y: h * (0.42 + 0.92 * t)),
                                    control2: CGPoint(x: w * 0.66, y: h * (1.04 - 1.07 * t)))
                    context.stroke(thread, with: .color(ivory.opacity(0.62)), lineWidth: 0.66)
                }
                context.fill(Path(ellipseIn: CGRect(x: 0.27 * w, y: 0.22 * h, width: w * 0.15, height: w * 0.15)),
                             with: .color(Color(red: 0.92, green: 0.61, blue: 0.38)))
            }
            .clipShape(cover)
            HStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.28), .white.opacity(0.10), .clear, .black.opacity(0.27)],
                               startPoint: .leading, endPoint: .trailing).frame(width: 10)
                Color.white.opacity(0.20).frame(width: 1)
                Spacer()
            }.clipShape(cover)
        }
        .shadow(color: navy.opacity(0.19), radius: 5, x: 3, y: 5)
        .rotationEffect(.degrees(-4))
    }
}

/// Render an immutable workbook original and its own course's ink and overlays.
private struct HomePagePreview: View {
    let page: HomePage
    let course: String
    let index: CourseIndex
    let directory: URL
    @State private var ink: UIImage?
    @State private var original: UIImage?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        ivory.aspectRatio(1.36, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    ZStack(alignment: .topLeading) {
                        if let original {
                            Image(uiImage: original).resizable().scaledToFit().frame(width:760,height:1040)
                            PaperLayers(page:page.paper,index:index,previewDirectory:directory)
                            if let ink { Image(uiImage: ink).resizable().frame(width: 760, height: 560) }
                        } else if page.annotation == nil {
                            PaperBackground(page: page.paper, index: index, course: course)
                            if let ink { Image(uiImage: ink).resizable().frame(width: 760, height: 560) }
                        } else {
                            Image(systemName: "doc.richtext").font(.system(size: 128, weight: .light))
                                .foregroundStyle(rust).frame(width: 760, height: 560)
                        }
                    }
                    .frame(width: 760, height: 560, alignment: .topLeading)
                    .scaleEffect(geometry.size.width / 760, anchor: .topLeading)
                    .accessibilityHidden(true)
                }
            }
            .clipShape(shape)
            .overlay(shape.stroke(ivory, lineWidth: 5).padding(2.5))
            .overlay(shape.stroke(navy.opacity(0.14)))
            .shadow(color: navy.opacity(0.05), radius: 4, y: 3)
            .task(id: page.id) {
                if let hash=page.workbookID, hash.count==64, hash.allSatisfy(\.isHexDigit), let n=page.originalNumber, n>0 {
                    let url=directory.appendingPathComponent("Workbooks/"+hash+".pdf")
                    original = await Self.renderOriginal(url,n)
                }
                guard page.annotation == nil || original != nil else {return}
                let file = directory.appendingPathComponent(page.id.uuidString + ".drawing")
                ink = await Self.renderInk(file)
            }
    }

    private nonisolated static func renderOriginal(_ url:URL,_ n:Int) async ->UIImage? {
        guard !Task.isCancelled,let pdf=PDFDocument(url:url),n<=pdf.pageCount else{return nil}
        return pdf.page(at:n-1)?.thumbnail(of:CGSize(width:415,height:570),for:.cropBox)
    }
    private nonisolated static func renderInk(_ url: URL) async -> UIImage? {
        guard !Task.isCancelled, let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty else { return nil }
        return drawing.image(from: CGRect(x: 0, y: 0, width: 760, height: 560), scale: 0.75)
    }
}
