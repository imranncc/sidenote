import Foundation

enum Resume {
    static func index(_ pages: [NotePage], _ key: String, _ request: Int?) -> Int? {
        let live = pages.indices.filter { pages[$0].workbookID == key && pages[$0].archived != true }
        if let request, let index = live.first(where: { pages[$0].originalNumber == request }) {
            return index
        }
        return live.max { (pages[$0].openedAt ?? .distantPast) < (pages[$1].openedAt ?? .distantPast) }
    }
}
