
import Foundation

struct ThreadKey: Hashable, Codable {
    let course: String
    let book: String

    init(_ course: String, _ book: Book) {
        self.course = course
        self.book = book.key
    }
}

struct Preview: Codable, Equatable {
    let question: String
    let passage: String?
    let image: Data?

    init(question: String, passage: String? = nil, images: Bool = false,
         full: Data? = nil, crop: Data? = nil) throws {
        guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              question.utf8.count <= 512, (passage?.utf8.count ?? 0) <= 1200
        else { throw CourseFailure("Choose a shorter prompt") }
        self.question = question
        self.passage = passage
        image = images ? (crop ?? full) : nil
        guard (image?.count ?? 0) <= 256000 else { throw CourseFailure("Reduce image") }
    }
}

enum Route {
    case local
    case macStub

    func reply(_ preview: Preview, confirmed: Preview?, paired: Bool) throws -> String {
        guard confirmed == preview else { throw CourseFailure("Review the exact selection") }
        switch self {
        case .local: return "Local exercise: mark both depths."
        case .macStub:
            guard paired else { throw CourseFailure("Pairing required") }
            return "Mac simulation: compare depth with clearance."
        }
    }
}

struct Ticket {
    let thread: ThreadKey
    let sheet: String
    let lines: [[CGPoint]]
    let id = UUID()

    init(_ course: String, _ book: Book) {
        thread = ThreadKey(course, book)
        sheet = book.sheet
        lines = book.lines[sheet] ?? []
    }
}

struct Inbox {
    private var closed: Set<UUID> = []
    mutating func cancel(_ ticket: Ticket) { closed.insert(ticket.id) }

    private(set) var conversations: [ThreadKey: [String]] = [:]

    mutating func finish(_ ticket: Ticket, _ text: String, course: String, current: Book) -> Bool {
        guard closed.insert(ticket.id).inserted, course == ticket.thread.course else { return false }
        conversations[ticket.thread, default: []].append(text)
        return ticket.thread == ThreadKey(course, current) && ticket.sheet == current.sheet
            && ticket.lines == (current.lines[current.sheet] ?? [])
    }
}
