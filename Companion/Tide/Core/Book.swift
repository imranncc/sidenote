import Foundation
import CryptoKit
import CoreGraphics

struct CourseFailure: Error {
    let reason: String
    init(_ reason: String) { self.reason = reason }
}

enum CourseImport {
    static func key(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

struct Book: Codable, Equatable {
    let digest: String
    let attempt: String
    let count: Int
    var page = 1
    private(set) var scratchCount = 0
    private(set) var lines: [String: [[CGPoint]]] = [:]
    private(set) var scratch = 0
    private(set) var lesson: WorkbookBrief?
    var key: String { digest + "/" + attempt }

    init(_ data: Data, attempt: String = "first") throws {
        guard !attempt.isEmpty, data.count <= WorkbookBrief.pdfLimit,
              let provider = CGDataProvider(data: data as CFData),
              let doc = CGPDFDocument(provider), !doc.isEncrypted,
              (1...800).contains(doc.numberOfPages) else { throw CourseFailure("Unreadable paper") }
        digest = CourseImport.key(data)
        count = doc.numberOfPages
        self.attempt = attempt
    }

    mutating func open(_ number: Int) throws {
        guard (1...count).contains(number) else { throw CourseFailure("Missing page") }
        page = number
        scratch = 0
    }
}

struct Shelf: Codable {
    var books: [String: Book] = [:]
    func resume(_ candidate: Book) -> Book { books[candidate.key] ?? candidate }
    mutating func save(_ book: Book) { books[book.key] = book }
}

extension Book {
    mutating func attach(_ data: Data, to pdf: Data) throws {
        let result = try WorkbookBrief.decode(data)
        try result.brief.validate(pdf: pdf)
        guard result.brief.pdfSHA256 == digest else { throw CourseFailure("Wrong book") }
        lesson = result.brief
    }
}

extension Book {
    var sheet: String { scratch == 0 ? "page-\(page)" : "scratch-\(scratch)" }
    mutating func addScratch() { scratchCount += 1; scratch = scratchCount }
}

extension Book {
    mutating func ink(_ points: [CGPoint]) throws {
        guard points.count >= 2, points.allSatisfy({ (0...612).contains($0.x) && (0...792).contains($0.y) })
        else { throw CourseFailure("Stroke outside paper") }
        lines[sheet, default: []].append(points)
    }
}

extension Book {
    mutating func revisit(_ number: Int) throws {
        guard (1...max(1, scratchCount)).contains(number), number <= scratchCount else {
            throw CourseFailure("Missing scratch sheet")
        }
        scratch = number
    }
}

extension Shelf {
    func store(_ file: URL) throws {
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }
    static func load(_ file: URL) throws -> Shelf {
        try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
    }
}

struct Save: Codable {
    let version: Int
    let shelf: Shelf
}

extension Shelf {
    static func recover(_ file: URL) throws -> Shelf {
        let bytes = try Data(contentsOf: file)
        let decoder = JSONDecoder()
        let header = try JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        let result: Shelf
        if header?["version"] != nil {
            let save = try decoder.decode(Save.self, from: bytes)
            guard save.version == 2 else { throw CourseFailure("Unsupported version") }
            result = save.shelf
        } else if header?["books"] != nil {
            result = try load(file)
        } else {
            let one = try decoder.decode(Book.self, from: bytes)
            result = Shelf(books: [one.key: one])
        }
        for (key, book) in result.books {
            guard key == book.key, (1...800).contains(book.count), book.page >= 1,
                  book.page <= book.count, book.scratch >= 0, book.scratch <= book.scratchCount,
                  book.lesson == nil || book.lesson?.pdfSHA256 == book.digest
            else { throw CourseFailure("Invalid shelf") }
        }
        return result
    }
    func checkpoint(_ file: URL) throws {
        try JSONEncoder().encode(Save(version: 2, shelf: self)).write(to: file, options: .atomic)
    }
}
