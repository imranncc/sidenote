import Foundation

enum SheetTabs {
    static func restore(_ stored: [UUID], pages: [NotePage], active: UUID) -> [UUID] {
        let live = Set(pages.filter { $0.archived != true }.map(\.id))
        var seen = Set<UUID>()
        return (stored + [active]).filter { live.contains($0) && seen.insert($0).inserted }
    }
}
