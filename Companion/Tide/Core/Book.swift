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
