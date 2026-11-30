import SwiftUI
// MARK: - Review studio

struct ReviewStudio: View {
    let book: Notebook
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var store = ReviewStore()
    @State private var shelf = StudyShelf()
    @State private var queue: [String] = []
    @State private var revealed = false
    @State private var topic: String?
    @State private var draft: ReviewCard?
    @State private var doomed: ReviewCard?
    @State private var cited: [CourseHit] = []
    @State private var examPost: CourseHit?

    private var deck: [ReviewCard] { shelf.plan != nil ? shelf.cards : (book.courseID == "Harbor" ? ReviewCard.courseHarbor : []) + store.custom }
    private var scoped: [ReviewCard] { topic == nil ? deck : deck.filter { $0.topic == topic } }
    private var current: ReviewCard? { queue.first.flatMap { id in deck.first { $0.id == id } } }
    private var topics: [String] {
        var seen = Set<String>()
        return deck.map(\.topic).filter { seen.insert($0).inserted }
    }
    private var lastExchange: Exchange? { book.page.messages.last }

    var body: some View {
        VStack(spacing: 0) {
            PlanHeader(shelf: shelf)
            if shelf.plan == nil {
                Text("Practice one question at a time. Rate your recall to schedule the next review. Your workbook stays open behind this deck.")
                    .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,24).padding(.vertical,8)
            }
            if let warning = shelf.problem { Text(warning).font(.footnote).foregroundStyle(rust).padding(10) }
            if shelf.learning { LessonReader(book: book, shelf: shelf, store: store) }
            else { cardsView }
        }
        .background(cream.ignoresSafeArea())
        .foregroundStyle(navy).tint(rust)
        .navigationTitle(shelf.plan == nil ? "Course flashcards" : "Study plan").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { PlanChooser(book: book, shelf: shelf) }
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        .task(id: book.courseID) {
            store.load(book.directory)
            shelf.load(book)
            reloadDeck()
        }
        .onReceive(NotificationCenter.default.publisher(for: .studyPlanInstalled)) { note in
            guard let folder = note.object as? URL, folder == book.directory else { return }
            shelf.load(book)
            reloadDeck()
        }
        .onChange(of: ObjectIdentifier(book.index)) { _, _ in
            shelf.resolve(book)
            cited = current.map { sources(for: $0) } ?? []
        }
        .onChange(of: shelf.key) { _, _ in reloadDeck() }
        .task(id: current?.id) { cited = current.map { sources(for: $0) } ?? [] }
        .onChange(of: topic) { _, _ in rebuild() }
    }

    private func reloadDeck() {
        topic = nil
        examPost = nil
        rebuild()
        cited = current.map { sources(for: $0) } ?? []
    }

    private var cardsView: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 760 && !typeSize.isAccessibilitySize
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 30))
                              : AnyLayout(VStackLayout(alignment: .leading, spacing: 28))
            ScrollViewReader { reader in
            ScrollView {
                layout {
                    main.frame(maxWidth: .infinity, alignment: .topLeading)
                    margin.frame(width: wide ? 300 : nil, alignment: .topLeading)
                }
                .padding(.horizontal, wide ? 32 : 20).padding(.vertical, 22)
                .frame(maxWidth: 1080).frame(maxWidth: .infinity)
                .id("review-top")
            }
            .onChange(of:current?.id) {_,_ in reader.scrollTo("review-top",anchor:.top)}
            .onChange(of:revealed){_,show in if show {withAnimation { reader.scrollTo("solution",anchor:.top) }}}
            }
        }
        .sheet(item: $draft) { card in
            let isNew = !store.custom.contains { $0.id == card.id }
            ReviewCardEditor(book: book, card: card, isNew: isNew, caution: isNew && !card.answer.isEmpty, save: keep)
        }
        .confirmationDialog("Delete this card?", isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }),
                            titleVisibility: .visible, presenting: doomed) { card in
            Button("Delete card and its progress", role: .destructive) { remove(card) }
        }
    }

    // MARK: Writing column

    @ViewBuilder private var main: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                eyebrow("\(book.courseTitle)   /   Review")
                Text(topic ?? "Today’s cards").font(.system(.largeTitle, design: .serif).weight(.medium))
                if current != nil {
                    Text(queue.count == 1 ? "One card in this sitting" : "\(queue.count) cards in this sitting")
                        .font(.subheadline).foregroundStyle(navy.opacity(0.66))
                }
            }
            if let problem = store.problem { Text(problem).font(.footnote).foregroundStyle(rust) }
            if !store.loaded { ProgressView() }
            else if deck.isEmpty { empty }
            else if let card = current { quiz(card) }
            else { caughtUp }
        }
    }

    private func quiz(_ card: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                eyebrow(card.custom ? "\(card.topic)   ·   Your card" : card.topic)
                Spacer(minLength: 8)
                Text(stage(card.id)).font(.caption.weight(.medium)).foregroundStyle(navy.opacity(0.66))
            }
            Text(card.prompt).font(.system(.title2, design: .serif)).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                .accessibilityIdentifier("review-prompt")
            if revealed {
                Divider()
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.97, green: 0.81, blue: 0.39))
                        .frame(width: 19, height: 8).rotationEffect(.degrees(-5))
                    Text("Worked answer").font(.subheadline.weight(.semibold)).id("solution").foregroundStyle(rust)
                }
                Text(card.answer).font(.system(.title3, design: .serif)).lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .accessibilityIdentifier("review-answer")
                evidence(card)
                Divider()
                Text("How did it go? This is your own call.").font(.subheadline.weight(.semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 10)], spacing: 10) {
                    ForEach(ReviewGrade.allCases, id: \.self) { grade in gradeButton(card, grade) }
                }
                Button("Try it again on paper", systemImage: "pencil.tip") { write(card) }
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 40)
            } else {
                Text("Work it out first, in your head or on paper.").font(.subheadline).foregroundStyle(navy.opacity(0.66))
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { revealButton; writeButton(card) }
                    VStack(alignment: .leading, spacing: 6) { revealButton; writeButton(card) }
                }
            }
        }
        .reviewPaper()
    }

    private var revealButton: some View {
        Button("Show worked answer") { withAnimation(.easeOut(duration: 0.2)) { revealed = true } }
            .buttonStyle(.plain).font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16).frame(minHeight: 40)
            .background(navy, in: Capsule()).foregroundStyle(ivory)
            .accessibilityIdentifier("review-reveal")
    }
    private func writeButton(_ card: ReviewCard) -> some View {
        Button("Write on paper", systemImage: "pencil.tip") { write(card) }
            .font(.subheadline.weight(.semibold)).frame(minHeight: 40)
            .accessibilityIdentifier("review-write")
    }
    private func gradeButton(_ card: ReviewCard, _ grade: ReviewGrade) -> some View {
        let wait = ReviewStore.phrase(store.outcome(card.id, grade).wait)
        return Button { rate(card, grade) } label: {
            VStack(spacing: 2) {
                Text(grade.label).font(.subheadline.weight(.semibold))
                Text(wait).font(.caption).opacity(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 48).padding(.vertical, 4)
            .background(grade == .good ? navy : ivory, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(navy.opacity(0.18)))
            .foregroundStyle(grade == .good ? ivory : navy)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(grade.label). Comes back in \(wait).")
        .accessibilityIdentifier("review-grade-\(grade.rawValue)")
    }

    private func evidence(_ card: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("From your course").font(.subheadline.weight(.semibold)).padding(.bottom, 2)
            if cited.isEmpty {
                Text(card.custom ? "No source linked. Edit the card to attach one."
                                 : "No matching passage was found in this course index.")
                    .font(.footnote).foregroundStyle(navy.opacity(0.66))
            }
            ForEach(cited) { hit in
                sourceRow(hit)
                if hit.id != cited.last?.id { Divider() }
            }
            if !card.custom {
                Text(shelf.plan == nil ? "Check this practice answer against the original course material." : "This answer comes from your imported study plan. Check it against the course material.")
                    .font(.footnote).foregroundStyle(navy.opacity(0.66)).padding(.top, 4)
            }
        }
    }

    private var caughtUp: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nothing is due.").font(.system(.title2, design: .serif))
            if let next = scoped.compactMap({ store.progress[$0.id]?.due }).filter({ $0 > .now }).min() {
                Text("The next card comes back \(Text(next, format: .relative(presentation: .named))).")
                    .font(.system(.body, design: .serif))
            }
            Button("Review ahead anyway") { rebuild(ahead: true) }
                .font(.subheadline.weight(.semibold)).frame(minHeight: 40)
                .accessibilityIdentifier("review-ahead")
        }
        .reviewPaper()
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "rectangle.on.rectangle.angled").font(.largeTitle).foregroundStyle(rust.opacity(0.8))
            Text("No review cards yet.").font(.system(.title2, design: .serif))
            Text("Write a question you want to answer cold, and the working you would want to see beside it. Link the page it came from so you can check yourself.")
                .font(.system(.body, design: .serif)).lineSpacing(4)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { newCardPill; tutorCardButton }
                VStack(alignment: .leading, spacing: 6) { newCardPill; tutorCardButton }
            }
        }
        .reviewPaper()
    }
    private var newCardPill: some View {
        Button("Write a card") { newCard() }
            .buttonStyle(.plain).font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16).frame(minHeight: 40)
            .background(navy, in: Capsule()).foregroundStyle(ivory)
            .accessibilityIdentifier("review-new-card")
    }
    @ViewBuilder private var tutorCardButton: some View {
        if let last = lastExchange {
            Button("Start from the last tutor answer") { cardFrom(last) }
                .font(.subheadline.weight(.semibold)).frame(minHeight: 40)
        }
    }

    // MARK: Margin

    private var margin: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !deck.isEmpty {
                progressNote
                VStack(alignment: .leading, spacing: 0) {
                    Text("Topics").font(.headline).padding(.bottom, 4)
                    topicRow(nil)
                    ForEach(topics, id: \.self) { name in Divider(); topicRow(name) }
                }
            }
            if shelf.plan == nil {
                personalCards
            } else {
                Button("Return to course cards", systemImage: "rectangle.stack") { shelf.select(nil, book: book) }
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    .accessibilityIdentifier("lesson-back")
            }
            if let examPost {
                VStack(alignment: .leading, spacing: 4) {
                    Text("From your course").font(.headline)
                    sourceRow(examPost)
                }
            }
            Text("Ratings are self-assessed and stay on this device. Nothing here predicts what an exam will ask.")
                .font(.footnote).foregroundStyle(navy.opacity(0.66))
        }
    }

    private var personalCards: some View {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your cards").font(.headline)
                ForEach(store.custom) { card in
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.prompt).font(.subheadline).lineLimit(2)
                            Text("\(card.topic) · \(stage(card.id))").font(.footnote).foregroundStyle(navy.opacity(0.66))
                        }
                        Spacer(minLength: 8)
                        Menu {
                            Button("Edit", systemImage: "pencil") { draft = card }
                            Button("Delete", systemImage: "trash", role: .destructive) { doomed = card }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Card options")
                    }
                    Divider()
                }
                if !deck.isEmpty {
                    Button("New card", systemImage: "plus") { newCard() }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 40)
                    tutorCardButton
                }
            }
    }

    private var progressNote: some View {
        let now = Date.now
        let seen = deck.compactMap { store.progress[$0.id] }
        let settled = seen.filter { $0.box >= 3 }.count, learning = seen.count - settled
        let due = deck.filter { store.isDue($0.id, now) }.count
        let total = CGFloat(max(deck.count, 1))
        return VStack(alignment: .leading, spacing: 8) {
            Text("Progress").font(.headline)
            GeometryReader { g in
                HStack(spacing: 0) {
                    navy.frame(width: g.size.width * CGFloat(settled) / total)
                    blueInk.opacity(0.55).frame(width: g.size.width * CGFloat(learning) / total)
                    navy.opacity(0.12)
                }
            }
            .frame(height: 6).clipShape(Capsule()).accessibilityHidden(true)
            Text("\(due) due now").font(.system(.title3, design: .serif))
            Text("\(settled) settled · \(learning) learning · \(deck.count - seen.count) new")
                .font(.subheadline).foregroundStyle(navy.opacity(0.75))
            Text("\(seen.reduce(0) { $0 + $1.reviews }) self-ratings recorded")
                .font(.footnote).foregroundStyle(navy.opacity(0.66))
        }
        .accessibilityElement(children: .combine)
    }

    private func topicRow(_ name: String?) -> some View {
        let now = Date.now, chosen = topic == name
        let due = deck.filter { (name == nil || $0.topic == name) && store.isDue($0.id, now) }.count
        return Button { topic = name } label: {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5).fill(chosen ? rust : .clear).frame(width: 3, height: 18)
                Text(name ?? "All topics").font(.subheadline.weight(chosen ? .semibold : .regular)).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(due == 0 ? "–" : "\(due) due").font(.footnote).foregroundStyle(due == 0 ? navy.opacity(0.45) : rust)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: Pieces

    private func eyebrow(_ words: String) -> some View {
        Text(words.uppercased()).font(.caption.weight(.bold)).tracking(1.6).foregroundStyle(rust)
    }
    private func sourceRow(_ hit: CourseHit) -> some View {
        NavigationLink { SourceDetail(hit: hit) } label: {
            HStack(spacing: 10) {
                Image(systemName: hit.kind.lowercased().contains("lecture") ? "rectangle.on.rectangle" : "doc.text").foregroundStyle(rust)
                VStack(alignment: .leading, spacing: 3) {
                    Text(hit.title).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                    Text("\(hit.kind) · \(hit.section)").font(.footnote).foregroundStyle(navy.opacity(0.66))
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(navy.opacity(0.4))
            }
            .frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("review-source." + hit.title)
    }
    private func stage(_ id: String) -> String {
        guard let p = store.progress[id] else { return "New" }
        return p.box == 0 ? "Relearning" : p.box < 3 ? "Learning" : "Settled"
    }

    // MARK: Actions

    private func sources(for card: ReviewCard) -> [CourseHit] {
        let pinned = card.cites.compactMap { book.index.hit($0) }
        if !pinned.isEmpty || card.query.isEmpty { return pinned }
        return book.index.search(card.query, topic: "", limit: 2)
    }
    private func rebuild(ahead: Bool = false) {
        if let chosen = topic, !topics.contains(chosen) { topic = nil }
        let now = Date.now
        let pool = scoped.filter { ahead || store.isDue($0.id, now) }
        // Cards seen before come first, most overdue first; new cards follow in deck order.
        queue = pool.enumerated().sorted { a, b in
            let da = store.progress[a.element.id]?.due ?? .distantFuture
            let db = store.progress[b.element.id]?.due ?? .distantFuture
            return da == db ? a.offset < b.offset : da < db
        }.map(\.element.id)
        revealed = false
    }
    private func rate(_ card: ReviewCard, _ grade: ReviewGrade) {
        store.rate(card.id, grade)
        if !queue.isEmpty { queue.removeFirst() }
        if grade == .again { queue.append(card.id) }
        revealed = false
    }
    private func write(_ card: ReviewCard) {
        if shelf.plan != nil { shelf.write(card, book: book); return }
        book.newPractice(title: card.topic, prompt: card.prompt, reference: cited.first?.id ?? card.cites.first)
        dismiss()
    }
    private func newCard() {
        draft = ReviewCard(id: UUID().uuidString, topic: topic ?? "", prompt: "", answer: "", custom: true)
    }
    private func cardFrom(_ exchange: Exchange) {
        draft = ReviewCard(id: UUID().uuidString, topic: book.page.title, prompt: exchange.question,
                           answer: exchange.answer, cites: exchange.references, custom: true)
    }
    private func keep(_ edited: ReviewCard) {
        var card = edited
        card.topic = card.topic.trimmingCharacters(in: .whitespacesAndNewlines)
        if card.topic.isEmpty { card.topic = "General" }
        if let i = store.custom.firstIndex(where: { $0.id == card.id }) { store.custom[i] = card }
        else { store.custom.append(card) }
        store.save()
        rebuild()
    }
    private func remove(_ card: ReviewCard) {
        store.custom.removeAll { $0.id == card.id }
        store.progress[card.id] = nil
        store.save()
        doomed = nil
        rebuild()
    }
}

extension View {
    func reviewPaper() -> some View {
        padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .background(ivory, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(navy.opacity(0.1)))
            .shadow(color: navy.opacity(0.05), radius: 2, y: 2)
    }
}

// MARK: - Card editor

fileprivate struct ReviewCardEditor: View {
    let book: Notebook
    @State var card: ReviewCard
    let isNew: Bool
    let caution: Bool
    let save: (ReviewCard) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var find = ""

    private var matches: [CourseHit] {
        let words = find.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.count < 3 ? [] : book.index.search(words, topic: "", limit: 4).filter { !card.cites.contains($0.id) }
    }
    private var ready: Bool {
        !card.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !card.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Topic") {
                    TextField("For example, Scheduling", text: $card.topic)
                }
                Section("Question") {
                    TextField("What should you be able to answer?", text: $card.prompt, axis: .vertical)
                        .lineLimit(2...6).font(.system(.body, design: .serif))
                }
                Section {
                    TextField("The working you would want to see", text: $card.answer, axis: .vertical)
                        .lineLimit(3...12).font(.system(.body, design: .serif))
                } header: { Text("Worked answer") } footer: {
                    if caution { Text("This came from a tutor reply. Check it against the source before you rely on it.") }
                }
                Section {
                    ForEach(card.cites, id: \.self) { id in
                        HStack {
                            if let hit = book.index.hit(id) { label(hit) } else { Text("Source no longer in this index").font(.subheadline) }
                            Spacer(minLength: 8)
                            Button { card.cites.removeAll { $0 == id } } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("Unlink source")
                        }
                    }
                    TextField("Search your course to link a passage", text: $find)
                        .autocorrectionDisabled()
                    ForEach(matches) { hit in
                        Button { card.cites.append(hit.id) } label: {
                            HStack { label(hit); Spacer(minLength: 8); Image(systemName: "plus.circle").foregroundStyle(rust) }
                        }
                        .buttonStyle(.plain)
                    }
                } header: { Text("Course sources") } footer: {
                    Text("Linked passages open the original page when you reveal the answer.")
                }
            }
            .scrollContentBackground(.hidden).background(cream)
            .foregroundStyle(navy)
            .navigationTitle(isNew ? "New card" : "Edit card").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(card); dismiss() }.disabled(!ready)
                }
            }
        }
        .tint(navy)
    }
    private func label(_ hit: CourseHit) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(hit.title).font(.subheadline.weight(.medium))
            Text("\(hit.kind) · \(hit.section)").font(.footnote).foregroundStyle(navy.opacity(0.66))
        }
    }
}


extension ReviewCard {
    static let courseHarbor = [ReviewCard(id:"dock", topic:"Tides",
        prompt:"Which measurement was taken earlier?", answer:"The dawn reading.", query:"dawn")]
}
