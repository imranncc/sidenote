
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
