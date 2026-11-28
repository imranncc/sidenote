import Foundation

enum SheetTabs {
    static func restore(_ stored: [UUID], pages: [NotePage], active: UUID) -> [UUID] {
        let live = Set(pages.filter { $0.archived != true }.map(\.id))
        var seen = Set<UUID>()
        return (stored + [active]).filter { live.contains($0) && seen.insert($0).inserted }
    }
}

extension SheetTabs {
    static func move(_ ids:[UUID], pages:[NotePage], from old:UUID, to next:UUID) -> [UUID] {
        var result = restore(ids, pages:pages, active:next)
        guard !ids.contains(next), result.last == next,
              let key = pages.first(where:{$0.id == next})?.workbookID,
              pages.first(where:{$0.id == old})?.workbookID == key,
              let slot = result.firstIndex(of:old), old != next else { return result }
        result.removeLast()
        result[slot] = next
        return result
    }
}
