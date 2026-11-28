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

extension NotebookArchive {
    mutating func upgrade(core: Bool) {
        guard layoutVersion == nil, core, pages.indices.contains(active), pages[active].exercise else { return }
        if let index = pages.firstIndex(where: { !$0.exercise && $0.archived != true }) {
            active = index
        } else {
            pages.insert(NotePage(title:"Notes 1"), at:0)
            active = 0
        }
        layoutVersion = 2
    }
}
