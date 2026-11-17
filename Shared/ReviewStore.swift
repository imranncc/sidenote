import Foundation
import Observation
struct ReviewCard: Identifiable, Codable, Hashable {
    var id: String
    var topic: String
    var prompt: String
    var answer: String
    var cites: [String] = []   // CourseHit ids
    var query = ""             // fallback search when no id resolves
    var custom = false
}

struct ReviewProgress: Codable, Hashable {
    var box = 0
    var due = Date.distantPast
    var reviews = 0
}

enum ReviewGrade: String, CaseIterable {
    case again, hard, good, easy
    var label: String {
        switch self {
        case .again: "Missed it"
        case .hard: "Shaky"
        case .good: "Got it"
        case .easy: "Easy"
        }
    }
}

@MainActor @Observable final class ReviewStore {
    var custom: [ReviewCard] = []
    var progress: [String: ReviewProgress] = [:]
    var problem: String?
    var loaded = false
    @ObservationIgnored private var file: URL?
    private struct Archive: Codable { var custom: [ReviewCard]; var progress: [String: ReviewProgress] }
    static let days = [1, 3, 7, 14, 30, 60]

    func load(_ directory: URL) {
        let url = directory.appendingPathComponent("review.json")
        file = url; custom = []; progress = [:]; problem = nil
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                let saved = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: url))
                custom = saved.custom; progress = saved.progress
            } catch {
                let aside = directory.appendingPathComponent("review-unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: url, to: aside)
                problem = "Earlier review progress couldn’t be read. It was set aside and a fresh record started."
            }
        }
        loaded = true
    }
    func save() {
        guard let file else { return }
        do { try JSONEncoder().encode(Archive(custom: custom, progress: progress)).write(to: file, options: .atomic) }
        catch { problem = "Review progress could not be saved. \(error.localizedDescription)" }
    }
    func isDue(_ id: String, _ now: Date) -> Bool { (progress[id]?.due ?? .distantPast) <= now }

    /// Leitner-style boxes. A miss returns in ten minutes; each success widens the gap.
    func outcome(_ id: String, _ grade: ReviewGrade) -> (box: Int, wait: TimeInterval) {
        let box = progress[id]?.box ?? 0, day = 86_400.0, top = Self.days.count
        switch grade {
        case .again: return (0, 600)
        case .hard:
            let b = max(1, box)
            return (b, b == 1 ? day / 2 : Double(Self.days[b - 2]) * day)
        case .good:
            let b = min(box + 1, top)
            return (b, Double(Self.days[b - 1]) * day)
        case .easy:
            let b = min(box + 2, top)
            return (b, Double(Self.days[b - 1]) * day)
        }
    }
    func rate(_ id: String, _ grade: ReviewGrade) {
        let next = outcome(id, grade)
        var p = progress[id] ?? ReviewProgress()
        p.box = next.box; p.due = Date.now.addingTimeInterval(next.wait); p.reviews += 1
        progress[id] = p
        save()
    }
    static func phrase(_ seconds: TimeInterval) -> String {
        if seconds < 3600 { return "\(Int(seconds / 60)) min" }
        if seconds < 86_400 { return "\(Int(seconds / 3600)) hours" }
        let d = Int((seconds / 86_400).rounded())
        return d == 1 ? "1 day" : "\(d) days"
    }
}
