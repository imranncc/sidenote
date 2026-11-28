import Foundation

struct NotebookArchive: Codable {
    var pages: [NotePage]
    var active: Int
    var layoutVersion: Int? = 2

    func validate() throws {
        guard [nil, 1, 2].contains(layoutVersion), pages.indices.contains(active), Set(pages.map(\.id)).count == pages.count else {
            throw CourseFailure("Check page identity and selection before saving.")
        }
    }

    static func read(_ url: URL) throws -> Self {
        let saved = try JSONDecoder().decode(Self.self, from: Data(contentsOf:url))
        try saved.validate()
        return saved
    }
}
