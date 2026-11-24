import SwiftUI
import PDFKit

@main
struct TideApp: App {
    var body: some Scene { WindowGroup { Desk() } }
}

struct Desk: View {
    @State private var book: Book?
    @State private var pdf = Data()
    @State private var preview: UIImage?
    @State private var stroke: [CGPoint] = []
    @State private var message = ""
    @State private var question = "Which reading should I mark?"
    @State private var review: Preview?
    private let file = URL.documentsDirectory.appending(path: "shelf.json")

    var body: some View {
        VStack(spacing: 12) {
            if let active = book, let preview {
                HStack {
                    Text("TIDE WINDOWS").font(.headline)
                    Spacer()
                    Button("Page 1") { edit { try $0.open(1) } }
                    Button("Page 2") { edit { try $0.open(2) } }
                    Button("New scratch") { edit { $0.addScratch() } }
                    Menu("Scratch sheets") {
                        ForEach(0..<active.scratchCount, id: \.self) { index in
                            Button("Sheet \(index + 1)") { edit { try $0.revisit(index + 1) } }
                        }
                    }
                }
                Text(active.sheet).font(.caption.monospaced())
                GeometryReader { space in
                    let scale = min(space.size.width / 612, space.size.height / 792)
                    ZStack {
                        Image(uiImage: preview).resizable()
                        Path { path in
                            path.addLines(stroke.map { CGPoint(x: $0.x * scale, y: $0.y * scale) })
                        }.stroke(.black, lineWidth: 4 * scale)
                    }
                    .frame(width: 612 * scale, height: 792 * scale)
                    .background(.white).shadow(radius: 3)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { event in
                            stroke.append(CGPoint(x: event.location.x / scale, y: event.location.y / scale))
                        }.onEnded { _ in
                            let path = stroke
                            stroke = []
                            if path.count > 1 { edit { try $0.ink(path) } }
                        })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack {
                    TextField("Local question", text: $question).textFieldStyle(.roundedBorder)
                    Button("Preview") {
                        do { review = try Preview(question: question) }
                        catch { message = "Check the question length." }
                    }
                }
                if let review {
                    Text("Text only • \(review.question)")
                    Button("Show local exercise") {
                        do {
                            let current = try Preview(question: question)
                            message = try Route.local.reply(current, confirmed: review, paired: false)
                        } catch { message = "Preview the new question first." }
                        self.review = nil
                    }
                }
            }
            Text(message).accessibilityIdentifier("status")
        }.padding(24).onAppear(perform: restore)
    }

    func restore() {
        do {
            guard let url = Bundle.main.url(forResource: "tide", withExtension: "sidenote")
            else { throw CourseFailure("Missing lesson") }
            let data = try Data(contentsOf: url)
            let pack = try WorkbookBrief.decode(data)
            guard let bytes = pack.pdf else { throw CourseFailure("Missing paper") }
            pdf = bytes
            var active = try Book(bytes)
            if FileManager.default.fileExists(atPath: file.path) {
                active = try Shelf.recover(file).resume(active)
            }
            try active.attach(data, to: bytes)
            try show(active)
        } catch { message = "Could not read the lesson or saved shelf. Keep the original save." }
    }

    func show(_ active: Book) throws {
        guard let page = PDFDocument(data: try active.render(pdf))?.page(at: 0)
        else { throw CourseFailure("Cannot draw page") }
        let image = page.thumbnail(of: CGSize(width: 1224, height: 1584), for: .mediaBox)
        var shelf = FileManager.default.fileExists(atPath: file.path) ? try Shelf.recover(file) : Shelf()
        shelf.save(active)
        try shelf.checkpoint(file)
        preview = image
        book = active
        review = nil
        message = ""
    }

    func edit(_ change: (inout Book) throws -> Void) {
        guard var next = book else { return }
        do { try change(&next); try show(next) }
        catch { message = "Change unsaved. Keep strokes within the page and check storage." }
    }
}
