import Foundation
// Each course owns its own catalog and copies of imported plans. Preserve both
// the prior file and all learner state on a conflicting package or read error.
struct PlanLedger: Codable {
    struct Record: Identifiable, Codable {
        let id: String
        let title: String
        var position: String?
        var pages: [String: String] = [:] // page UUID -> stable step identifier
    }
    var plans: [Record] = []
    var selected: String?
    var reviewing = false

    static func load(_ directory: URL) throws -> Self {
        let url = directory.appendingPathComponent("study-plans.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return Self() }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
    func save(_ directory: URL) throws {
        try JSONEncoder().encode(self).write(to: directory.appendingPathComponent("study-plans.json"), options: .atomic)
    }
    static func location(_ id: String, in directory: URL) throws -> URL {
        guard StudyPlan.validID(id) else { throw CourseFailure("The saved plan has an invalid id.") }
        return directory.appendingPathComponent("Plans", isDirectory: true).appendingPathComponent(id + ".sidenote")
    }
    static func plan(_ id: String, in directory: URL) throws -> StudyPlan {
        let loaded = try StudyPlan.decode(Data(contentsOf: location(id, in: directory)))
        guard loaded.id == id else { throw CourseFailure("Check that the original plan file is still available.") }
        return loaded
    }
    mutating func install(_ plan: StudyPlan, in directory: URL) throws {
        let path = try Self.location(plan.id, in: directory)
        if FileManager.default.fileExists(atPath: path.path) {
            guard try Self.plan(plan.id, in: directory) == plan else {
                throw CourseFailure("A different plan already uses “\(plan.id)”. Give this revision a new id to keep your earlier work.")
            }
        } else {
            try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(plan)
            guard data.count <= StudyPlan.limit else { throw CourseFailure("Split this plan into smaller files.") }
            try data.write(to: path, options: .atomic)
        }
        if !plans.contains(where: { $0.id == plan.id }) {
            plans.append(Record(id: plan.id, title: plan.title))
        }
        selected = plan.id
        reviewing = (plan.lessons ?? []).isEmpty
        try save(directory)
    }
}
