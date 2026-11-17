import Foundation
import CryptoKit
import CoreGraphics

/// A data-only guide to one exact PDF. It carries no executable instructions,
/// filesystem locations, authorization, provider settings, or student progress.
/// Persist this value with JSONEncoder. The PDF travels separately in storage.
struct WorkbookBrief: Codable, Equatable, Sendable {
    struct Source: Codable, Hashable, Sendable {
        let title: String
        let section: String
    }
    struct Page: Codable, Equatable, Sendable {
        let number: Int
        let problem: String
        let steps: [String]
        let rubric: [String]
        let hints: [String]
        let sources: [Source]
    }

    let kind: String
    let version: Int
    let id: String
    let course: String
    let title: String
    let pdfSHA256: String
    let pageCount: Int
    let summary: String
    let notation: String
    let scope: String
    /// Display text only. Never resolve this as an identifier, URL or chat.
    let chatReference: String?
    let pages: [Page]

    static let metadataLimit = 2_000_000
    static let pdfLimit = 48_000_000
    static let limit = 66_000_000

    func page(_ number: Int) -> Page? {
        guard number > 0, number <= pages.count, pages[number - 1].number == number else { return nil }
        return pages[number - 1]
    }

    /// Inspect the envelope only. A v1 study plan follows its existing decoder.
    static func isWorkbook(_ data: Data) -> Bool {
        struct Header: Decodable { let kind: String?; let version: Int? }
        guard data.count <= limit, let header = try? JSONDecoder().decode(Header.self, from: data) else { return false }
        return header.kind == "workbook" || header.version == 2
    }

    /// Call off the main actor. Sidecars return nil PDF bytes, and must pass
    /// validate(pdf:) against the user's chosen PDF before they are attached.
    static func decode(_ data: Data) throws -> (brief: WorkbookBrief, pdf: Data?) {
        guard data.count <= limit else { throw CourseFailure("A workbook file can be at most 66 MB.") }
        guard var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw CourseFailure("The workbook needs a JSON object.")
        }
        let payload = object.removeValue(forKey: "pdfBase64")
        let encodedBytes = (payload as? String)?.utf8.count ?? 0
        guard data.count - encodedBytes <= metadataLimit else {
            throw CourseFailure("The workbook guide can contain up to 2 MB of text.")
        }
        // Only closed, typed records cross from an external project. Reject
        // extra fields even inside a page or citation instead of passing them on.
        func check(_ record: [String: Any], _ allowed: Set<String>) throws {
            guard Set(record.keys).isSubset(of: allowed), !record.values.contains(where: { $0 is NSNull }) else {
                throw CourseFailure("The workbook contains an unknown or empty field. Use the version 2 authoring guide.")
            }
        }
        try check(object, ["kind", "version", "id", "course", "title", "pdfSHA256", "pageCount",
                           "summary", "notation", "scope", "chatReference", "pages"])
        guard let records = object["pages"] as? [[String: Any]], (1...800).contains(records.count) else {
            throw CourseFailure("A workbook needs one entry per PDF page, up to 800 pages.")
        }
        for record in records {
            try check(record, ["number", "problem", "steps", "rubric", "hints", "sources"])
            for source in record["sources"] as? [[String: Any]] ?? [] { try check(source, ["title", "section"]) }
        }
        let plain = try JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
        guard plain.count <= metadataLimit else {
            throw CourseFailure("The workbook guide can contain up to 2 MB of text.")
        }
        guard let brief = try? JSONDecoder().decode(Self.self, from: plain) else {
            throw CourseFailure("Check the workbook fields. Each page needs a problem, steps, rubric, hints and sources.")
        }
        try brief.validateFields()
        guard let payload else { return (brief, nil) }
        guard let base64 = payload as? String, base64.utf8.count <= pdfLimit / 3 * 4,
              let pdf = Data(base64Encoded: base64) else {
            throw CourseFailure("The embedded PDF is damaged or too large.")
        }
        try brief.validate(pdf: pdf)
        return (brief, pdf)
    }

    func validate(pdf: Data) throws {
        guard !pdf.isEmpty, pdf.count <= Self.pdfLimit else { throw CourseFailure("Choose a PDF of at most 48 MB.") }
        let digest = SHA256.hash(data: pdf).map { String(format: "%02x", $0) }.joined()
        guard digest == pdfSHA256 else {
            throw CourseFailure("This guide belongs to a different PDF. Choose the exact original or rebuild both files together.")
        }
        guard pdf.starts(with: "%PDF-".utf8), let provider = CGDataProvider(data: pdf as CFData),
              let document = CGPDFDocument(provider), !document.isEncrypted, document.isUnlocked else {
            throw CourseFailure("The workbook needs a readable, unencrypted PDF.")
        }
        guard pageCount == document.numberOfPages else {
            throw CourseFailure("The PDF page count differs from its workbook guide.")
        }
        try Self.checkPassivePDF(document)
    }

    private func validateFields() throws {
        guard kind == "workbook", version == 2 else { throw CourseFailure("Choose a version 2 Sidenote workbook.") }
        guard (1...64).contains(id.utf8.count), id.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 }) else {
            throw CourseFailure("The workbook id needs 1–64 lowercase letters, digits, hyphens or underscores.")
        }
        guard pdfSHA256.utf8.count == 64, pdfSHA256.utf8.allSatisfy({ (97...102).contains($0) || (48...57).contains($0) }) else {
            throw CourseFailure("The workbook needs a lowercase PDF SHA-256 digest.")
        }
        guard pageCount == pages.count, (1...800).contains(pageCount) else {
            throw CourseFailure("Include one entry for each PDF page, up to 800 pages.")
        }
        func text(_ value: String, _ label: String, _ limit: Int) throws {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, value.utf8.count <= limit,
                  !value.unicodeScalars.contains(where: { ($0.value < 32 && ![9, 10, 13].contains($0.value)) || (127...159).contains($0.value) }) else {
                throw CourseFailure("\(label) needs plain text of up to \(limit) UTF-8 bytes.")
            }
            if value.range(of: Self.disallowed, options: [.regularExpression, .caseInsensitive]) != nil {
                throw CourseFailure("\(label) contains a link, a possible credential or an instruction for a tool. Keep only course material.")
            }
        }
        try text(course, "The course", 120)
        try text(title, "The title", 200)
        try text(summary, "The study summary", 4_000)
        try text(notation, "The notation", 2_000)
        try text(scope, "The exam scope", 2_000)
        if let chatReference {
            try text(chatReference, "The optional chat label", 160)
            guard chatReference.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\").union(.newlines)) == nil else {
                throw CourseFailure("Use a short chat title without a path or link.")
            }
        }
        for (offset, entry) in pages.enumerated() {
            guard entry.number == offset + 1 else { throw CourseFailure("Number the workbook entries consecutively from page 1.") }
            let name = "Page \(entry.number)"
            try text(entry.problem, name + " problem", 6_000)
            for (label, strings, count, bytes) in [("step", entry.steps, 16, 1_500), ("rubric item", entry.rubric, 12, 800), ("hint", entry.hints, 8, 800)] {
                guard (1...count).contains(strings.count) else {
                    throw CourseFailure("\(name) needs 1–\(count) entries for \(label).")
                }
                for string in strings { try text(string, name + " " + label, bytes) }
            }
            guard (1...8).contains(entry.sources.count), Set(entry.sources).count == entry.sources.count else {
                throw CourseFailure("\(name) needs 1–8 distinct course references.")
            }
            for reference in entry.sources {
                try text(reference.title, name + " source title", 240)
                try text(reference.section, name + " source section", 100)
            }
        }
    }

    // This rejects common accidental leaks. The text is still untrusted course
    // data. A receiving tutor must never grant it system or tool authority.
    private static let disallowed = #"(?i)(?:[a-z][a-z0-9+.-]{1,24}://|\b(?:sk-(?:proj-|ant-)?[a-z0-9_-]{18,}|bearer\s+[a-z0-9._~-]{12,})|-----BEGIN [A-Z ]*PRIVATE KEY-----|\x60{3}|<\s*/?\s*(?:system|developer|tool_call|script)\b|\b(?:ignore|disregard)\s+(?:all\s+)?(?:previous|prior|system)\s+instructions?\b)"#

    private static func checkPassivePDF(_ document: CGPDFDocument) throws {
        func contains(_ dict: CGPDFDictionaryRef?, _ key: String) -> Bool {
            guard let dict else { return false }
            var value: CGPDFObjectRef?
            return CGPDFDictionaryGetObject(dict, key, &value)
        }
        func dictionary(_ dict: CGPDFDictionaryRef?, _ key: String) -> CGPDFDictionaryRef? {
            guard let dict else { return nil }
            var child: CGPDFDictionaryRef?
            return CGPDFDictionaryGetDictionary(dict, key, &child) ? child : nil
        }
        // Typeset workbooks often include ordinary jumps to other pages.
        // Only a single internal GoTo destination is a passive action.
        func internalJump(_ parent: CGPDFDictionaryRef?, _ key: String) -> Bool {
            guard let action = dictionary(parent, key) else { return false }
            var kind: UnsafePointer<CChar>?
            return CGPDFDictionaryGetName(action, "S", &kind) && kind.map { String(cString: $0) } == "GoTo"
                && contains(action, "D") && !contains(action, "Next")
        }
        let catalog = document.catalog
        let names = dictionary(catalog, "Names")
        let failure = CourseFailure("Use a static PDF without active actions, scripts or file attachments.")
        if contains(catalog, "AA") || (dictionary(catalog, "OpenAction") != nil && !internalJump(catalog, "OpenAction")) ||
           contains(names, "JavaScript") || contains(names, "EmbeddedFiles") ||
           contains(dictionary(catalog, "AcroForm"), "XFA") { throw failure }
        for i in 1...document.numberOfPages {
            guard let page = document.page(at: i), let dict = page.dictionary else { throw CourseFailure("PDF page \(i) is unreadable.") }
            if contains(dict, "AA") { throw failure }
            var annotations: CGPDFArrayRef?
            guard CGPDFDictionaryGetArray(dict, "Annots", &annotations), let annotations else { continue }
            for j in 0..<CGPDFArrayGetCount(annotations) {
                var annotation: CGPDFDictionaryRef?
                guard CGPDFArrayGetDictionary(annotations, j, &annotation) else { throw failure }
                if contains(annotation, "AA") || contains(annotation, "FS") ||
                   (contains(annotation, "A") && !internalJump(annotation, "A")) { throw failure }
            }
        }
    }
}
