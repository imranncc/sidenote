import SwiftUI
import UniformTypeIdentifiers


extension Notification.Name {
    static let studyPlanInstalled = Notification.Name("Sidenote.studyPlanInstalled")
}

extension Notebook {
    func installLegacyLesson(_ url: URL) {
        guard !locked else {
            error = "The course is locked. Reopen it before importing a study plan."
            return
        }
        // An automatic folder refresh may already own the progress indicator
        // when Files launches the app. Its index and this ledger are independent.
        let courseAtStart = courseID
        let scope = url.startAccessingSecurityScopedResource()
        let showingProgress = !importing
        if showingProgress {
            importing = true
            importStatus = "Opening study plan…"
        }
        Task {
            defer {
                if scope { url.stopAccessingSecurityScopedResource() }
                if showingProgress { importing = false }
            }
            do {
                let plan = try await Task.detached(priority: .userInitiated) { try StudyPlan.read(url) }.value
                guard courseAtStart == courseID, !locked else { throw CourseFailure("Reopen the plan in its course.") }
                if let name = plan.course, ![courseID, courseTitle].contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
                    throw CourseFailure("This plan belongs to \(name). Open that notebook before importing it.")
                }
                var ledger = try PlanLedger.load(directory)
                try ledger.install(plan, in: directory)
                activeSheet = .review
                NotificationCenter.default.post(name: .studyPlanInstalled, object: directory)
            } catch { self.error = error.localizedDescription }
        }
    }

    /// Never send the answer key or other plans as part of the student's question.
    func lessonContext() -> String {
        guard let ledger = try? PlanLedger.load(directory) else { return "" }
        let uid = page.id.uuidString
        guard let record = ledger.plans.first(where: { $0.pages[uid] != nil }),
              let plan = try? PlanLedger.plan(record.id, in: directory),
              let step = plan.steps.first(where: { $0.id == record.pages[uid] }) else { return "" }
        let body = step.lesson.map { String($0.body.prefix(2_400)) } ?? ""
        return "Study plan — \(plan.title)\n\(step.topic)\n\(body)\nExercise — \(step.exercise.prompt)"
    }
}

@MainActor @Observable final class StudyShelf {
    private var ledger = PlanLedger()
    private var directory: URL?
    private(set) var plan: StudyPlan?
    private(set) var steps: [StudyPlan.Step] = []
    private(set) var cards: [ReviewCard] = []
    private(set) var offset = 0
    var problem: String?
    var choices: [(id: String, title: String)] { ledger.plans.map { ($0.id, $0.title) } }
    var learning: Bool { plan != nil && !ledger.reviewing }
    var key: String { (plan?.id ?? "") + (learning ? "/learn" : "/review") }
    var current: StudyPlan.Step? { steps.indices.contains(offset) ? steps[offset] : nil }

    func load(_ book: Notebook) {
        ledger = PlanLedger()
        directory = book.directory
        plan = nil; steps = []; cards = []; offset = 0; problem = nil
        do {
            ledger = try PlanLedger.load(book.directory)
            if let id = ledger.selected { try open(id, book: book) }
        } catch { problem = "The last plan could not be opened. \(error.localizedDescription)" }
    }
    private func open(_ id: String, book: Notebook) throws {
        let value = try PlanLedger.plan(id, in: book.directory)
        let items = value.steps
        let cursor = ledger.plans.first(where: { $0.id == id })?.position
        plan = value
        steps = items
        offset = items.firstIndex(where: { $0.id == cursor }) ?? 0
        resolve(book)
    }
    func resolve(_ book: Notebook) {
        // Resolve exact title + location pairs against this course. An ambiguous
        // name never silently links to an unrelated document.
        guard !steps.isEmpty else { cards = []; return }
        var counts = [String: Int]()
        for doc in book.index.documents { counts[doc.title, default: 0] += 1 }
        var resolved = [StudyPlan.Reference: String]()
        for item in Set(steps.flatMap(\.references)) where counts[item.title] == 1 {
            resolved[item] = book.reference(item.title, item.section)?.id
        }
        cards = steps.map { step in
            ReviewCard(id: step.id, topic: step.topic, prompt: step.exercise.prompt, answer: step.exercise.answer,
                       cites: step.references.compactMap { resolved[$0] })
        }
    }
    func select(_ id: String?, book: Notebook) {
        guard directory == book.directory else { return }
        do {
            if let id { try open(id, book: book) }
            else { plan = nil; steps = []; cards = []; offset = 0 }
            ledger.selected = id
            ledger.reviewing = (plan?.lessons ?? []).isEmpty
            persist()
        } catch { problem = error.localizedDescription }
    }
    func changeMode(learn: Bool) {
        ledger.reviewing = !learn
        persist()
    }
    func move(to index: Int) {
        guard steps.indices.contains(index), let row = ledger.plans.firstIndex(where: { $0.id == plan?.id }) else { return }
        offset = index
        ledger.plans[row].position = steps[index].id
        persist()
    }
    func pageIndex(_ stepID: String, book: Notebook) -> Int? {
        guard directory == book.directory, let record = ledger.plans.first(where: { $0.id == plan?.id }) else { return nil }
        return book.pages.firstIndex { $0.archived != true && record.pages[$0.id.uuidString] == stepID }
    }
    func write(_ card: ReviewCard, book: Notebook) {
        guard !book.locked, directory == book.directory, let plan,
              let cursor = steps.firstIndex(where: { $0.id == card.id }),
              let row = ledger.plans.firstIndex(where: { $0.id == plan.id }) else { return }
        if let i = pageIndex(card.id, book: book) {
            book.open(i)
        } else {
            let page = NotePage(title: card.topic, ruling: "Dots", prompt: card.prompt, pin: card.cites.first, section: plan.title)
            book.newPage(page)
            guard book.page.id == page.id else { return }
            ledger.plans[row].pages[page.id.uuidString] = card.id
        }
        ledger.reviewing = (plan.lessons ?? []).isEmpty
        move(to: cursor)
        if problem == nil { book.activeSheet = nil }
    }
    private func persist() {
        guard let directory else { return }
        do { try ledger.save(directory); problem = nil }
        catch { problem = "Your place in the plan could not be saved. \(error.localizedDescription)" }
    }
}

struct PlanChooser: View {
    let book: Notebook
    let shelf: StudyShelf
    @State private var importing = false
    var body: some View {
        Menu {
            Button("Course cards", systemImage: shelf.plan == nil ? "checkmark" : "rectangle.stack") {
                shelf.select(nil, book: book)
            }.accessibilityIdentifier("lesson-course-cards")
            if !shelf.choices.isEmpty {
                Section("Study plans") {
                    ForEach(shelf.choices, id: \.id) { item in
                        Button(item.title, systemImage: item.id == shelf.plan?.id ? "checkmark" : "book") {
                            shelf.select(item.id, book: book)
                        }.accessibilityIdentifier("lesson-select." + item.id)
                    }
                }
            }
            Divider()
            Button("Import a study plan…", systemImage: "square.and.arrow.down") { importing = true }
                .disabled(book.locked).accessibilityIdentifier("lesson-import")
        } label: {
            Label("Study plans", systemImage: "books.vertical").labelStyle(.titleAndIcon)
        }
        .accessibilityIdentifier("lesson-plans")
        .harborPicker(isPresented: $importing, allowedContentTypes: [.sidenoteLesson]) { result in
            switch result {
            case .success(let url): book.importLesson(url)
            case .failure(let error): book.error = error.localizedDescription
            }
        }
    }
}

struct PlanHeader: View {
    let shelf: StudyShelf
    var body: some View {
        if let plan = shelf.plan {
            VStack(alignment: .leading, spacing: 11) {
                Text(plan.title).font(.system(.title2, design: .serif).weight(.medium))
                    .accessibilityIdentifier("lesson-title")
                if !(plan.lessons ?? []).isEmpty {
                    HStack(spacing: 8) {
                        mode("Learn", learning: true)
                        mode("Review cards", learning: false)
                    }
                }
            }
            .frame(maxWidth: 1016, alignment: .leading)
            .padding(.horizontal, 22).padding(.vertical, 12)
            Divider()
        }
    }
    private func mode(_ title: String, learning: Bool) -> some View {
        Button(title) { shelf.changeMode(learn: learning) }
            .font(.subheadline.weight(.medium)).buttonStyle(.plain)
            .padding(.horizontal, 14).frame(minHeight: 36)
            .background(learning == shelf.learning ? navy : ivory, in: Capsule())
            .foregroundStyle(learning == shelf.learning ? ivory : navy)
            .accessibilityAddTraits(learning == shelf.learning ? .isSelected : [])
            .accessibilityIdentifier(learning ? "lesson-learn" : "lesson-review")
    }
}

// This reader shares its rating store and card identifiers with spaced review.
// Returning from paper resumes the same exercise without duplicating a page.
struct LessonReader: View {
    let book: Notebook
    let shelf: StudyShelf
    let store: ReviewStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var hinted = false
    @State private var revealed = false
    @State private var grade: ReviewGrade?
    private var answered: Int { shelf.steps.filter { store.progress[$0.id] != nil }.count }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 760 && !typeSize.isAccessibilitySize
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                              : AnyLayout(VStackLayout(alignment: .leading, spacing: 26))
            ScrollViewReader { reader in
                ScrollView {
                    if let step = shelf.current, shelf.cards.indices.contains(shelf.offset) {
                        layout {
                            activity(step, card: shelf.cards[shelf.offset])
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            outline.frame(width: wide ? 240 : nil, alignment: .topLeading)
                        }
                        .padding(.horizontal, wide ? 32 : 20).padding(.vertical, 22)
                        .frame(maxWidth: 1080).frame(maxWidth: .infinity)
                        .id("lesson-top")
                    }
                }
                .onChange(of: shelf.current?.id) { _, _ in
                    hinted = false; revealed = false; grade = nil
                    reader.scrollTo("lesson-top", anchor: .top)
                }
                .onChange(of: revealed) { _, value in
                    if value { withAnimation { reader.scrollTo("worked", anchor: .top) } }
                }
            }
        }
    }

    private func activity(_ step: StudyPlan.Step, card: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("EXERCISE  \(shelf.offset + 1)  /  \(shelf.steps.count)")
                .font(.caption.weight(.bold)).tracking(1.6).foregroundStyle(rust)
            Text(step.lesson?.title ?? step.topic).font(.system(.largeTitle, design: .serif))
            if let body = step.lesson?.body {
                Text(body).font(.system(.title3, design: .serif)).lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .accessibilityIdentifier("lesson-body")
            }
            references(step, card)
            VStack(alignment: .leading, spacing: 14) {
                Text(step.exercise.prompt).font(.system(.title3, design: .serif).weight(.medium))
                    .lineSpacing(4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).accessibilityIdentifier("lesson-prompt")
                let resume = shelf.pageIndex(step.id, book: book) != nil
                Button(resume ? "Continue on paper" : "Write on paper", systemImage: "pencil.tip") {
                    shelf.write(card, book: book)
                }.font(.subheadline.bold()).frame(minHeight: 38).accessibilityIdentifier("lesson-write")
                if let hint = step.exercise.hint, !revealed {
                    Button(hinted ? "Hide hint" : "Give me a hint") { hinted.toggle() }
                        .accessibilityIdentifier("lesson-hint")
                    if hinted { Text(hint).lineSpacing(3).fixedSize(horizontal: false, vertical: true).foregroundStyle(navy.opacity(0.8)) }
                }
                if revealed { solution(card) }
                else {
                    Button("Show worked answer") { revealed = true }
                        .buttonStyle(.plain).font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(navy, in: Capsule()).foregroundStyle(ivory)
                        .accessibilityIdentifier("lesson-reveal")
                }
            }.reviewPaper()
            HStack {
                Button("Previous", systemImage: "chevron.left") { shelf.move(to: shelf.offset - 1) }
                    .disabled(shelf.offset == 0)
                Spacer()
                if shelf.offset + 1 < shelf.steps.count {
                    Button("Next exercise", systemImage: "chevron.right") { shelf.move(to: shelf.offset + 1) }
                        .accessibilityIdentifier("lesson-next")
                } else if let first = shelf.steps.firstIndex(where: { store.progress[$0.id] == nil }) {
                    if first != shelf.offset {
                        Button("First unrated exercise") { shelf.move(to: first) }
                    }
                } else {
                    Button("Review this plan") { shelf.changeMode(learn: false) }
                        .accessibilityIdentifier("lesson-finish")
                }
            }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
        }
    }

    @ViewBuilder private func references(_ step: StudyPlan.Step, _ card: ReviewCard) -> some View {
        if !step.references.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(card.cites, id: \.self) { id in
                    if let hit = book.index.hit(id) {
                        NavigationLink {
                            SourceDetail(hit: hit)
                        } label: {
                            Label("\(hit.title) · \(hit.section)", systemImage: "doc.text")
                                .multilineTextAlignment(.leading).frame(minHeight: 32)
                        }.accessibilityIdentifier("lesson-source." + hit.section)
                    }
                }
                if card.cites.count < step.references.count {
                    Text("Some references need a matching source in this course. Check the document titles and locations.")
                        .foregroundStyle(navy.opacity(0.68))
                    ForEach(step.references, id: \.self) { item in
                        if !card.cites.contains(where: { book.index.hit($0)?.title == item.title && book.index.hit($0)?.section == item.section }) {
                            Text("\(item.title) · \(item.section)").foregroundStyle(navy.opacity(0.8))
                        }
                    }
                }
            }.font(.subheadline)
        }
    }

    private func solution(_ card: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Divider()
            Text("Worked answer").font(.subheadline.bold()).foregroundStyle(rust).id("worked")
            Text(card.answer).font(.system(.body, design: .serif)).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                .accessibilityIdentifier("lesson-answer")
            if let grade {
                Text("\(grade.label) · Saved to your review schedule").font(.subheadline.weight(.medium))
                    .foregroundStyle(rust).accessibilityIdentifier("lesson-rated")
            } else {
                Text("How did it go?").font(.subheadline.bold())
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 10)]) {
                    ForEach(ReviewGrade.allCases, id: \.self) { choice in
                        Button {
                            store.rate(card.id, choice)
                            if store.problem == nil { grade = choice }
                        } label: {
                            VStack(spacing: 3) {
                                Text(choice.label).font(.subheadline.weight(.semibold))
                                Text(ReviewStore.phrase(store.outcome(card.id, choice).wait)).font(.caption)
                            }.frame(maxWidth: .infinity, minHeight: 54)
                                .background(choice == .good ? navy : cream, in: RoundedRectangle(cornerRadius: 10))
                                .foregroundStyle(choice == .good ? ivory : navy)
                        }.buttonStyle(.plain).accessibilityIdentifier("lesson-grade-" + choice.rawValue)
                    }
                }
            }
            if let problem = store.problem { Text(problem).font(.footnote).foregroundStyle(rust) }
        }
    }

    private var outline: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("In this plan").font(.headline)
            ProgressView(value: Double(answered), total: Double(max(1, shelf.steps.count))).tint(rust)
            Text(answered == shelf.steps.count ? "Plan complete" : "\(answered) of \(shelf.steps.count) rated")
                .font(.system(.title3, design: .serif)).accessibilityIdentifier("lesson-progress")
            ForEach(Array(shelf.steps.enumerated()), id: \.element.id) { n, step in
                if n == 0 || shelf.steps[n - 1].lesson?.id != step.lesson?.id {
                    Text(step.lesson?.title ?? "Quick checks").font(.subheadline.bold()).padding(.top, 6)
                }
                Button {
                    shelf.move(to: n)
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: store.progress[step.id] == nil ? "circle" : "checkmark.circle.fill")
                        Text(step.exercise.prompt).font(.subheadline).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 2)
                    }.frame(minHeight: 40).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(n == shelf.offset ? rust : navy)
                    .accessibilityIdentifier("lesson-step." + String(n + 1))
                Divider()
            }
            Text("Your notes and ratings stay in this course.").font(.footnote).foregroundStyle(navy.opacity(0.7))
        }
    }
}
