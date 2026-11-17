import Foundation
// A portable plan contains only prose, exercises and references into the open
// course. User progress and notebook page identifiers never enter the file.
struct StudyPlan: Codable, Equatable, Sendable {
    struct Reference: Codable, Hashable, Sendable {
        let title: String
        let section: String
    }
    struct Exercise: Codable, Equatable, Sendable {
        let id: String
        let topic: String?
        let prompt: String
        let hint: String?
        let answer: String
        let references: [Reference]?
    }
    struct Lesson: Codable, Equatable, Sendable {
        let id: String
        let title: String
        let body: String
        let references: [Reference]?
        let exercises: [Exercise]
    }
    let version: Int
    let id: String
    let title: String
    let course: String?
    let lessons: [Lesson]?
    let cards: [Exercise]?

    struct Step: Identifiable {
        let id: String
        let lesson: Lesson?
        let exercise: Exercise
        var topic: String { exercise.topic ?? lesson?.title ?? "Quick checks" }
        var references: [Reference] {
            var seen = Set<Reference>()
            return ((exercise.references ?? []) + (lesson?.references ?? [])).filter { seen.insert($0).inserted }
        }
    }
    var steps: [Step] {
        var result: [Step] = []
        for lesson in lessons ?? [] {
            for exercise in lesson.exercises {
                result.append(Step(id: "plan/\(id)/lesson/\(lesson.id)/\(exercise.id)", lesson: lesson, exercise: exercise))
            }
        }
        for card in cards ?? [] {
            result.append(Step(id: "plan/\(id)/card/\(card.id)", lesson: nil, exercise: card))
        }
        return result
    }

    static let limit = 2_000_000
    static func validID(_ value: String) -> Bool {
        (1...64).contains(value.utf8.count) &&
        value.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 }
    }
    static func decode(_ data: Data) throws -> StudyPlan {
        guard data.count <= limit else { throw CourseFailure("A study plan can contain up to 2 MB of text.") }
        let plan: StudyPlan
        do { plan = try JSONDecoder().decode(Self.self, from: data) }
        catch {
            throw CourseFailure("Check the .sidenote JSON file. Each exercise needs an id, a prompt and a worked answer.")
        }
        guard plan.version == 1 else { throw CourseFailure("This version of Sidenote reads version 1 study plans.") }
        func checkID(_ id: String) throws {
            guard validID(id) else { throw CourseFailure("Use 1–64 lowercase letters, digits, underscores or hyphens in each id.") }
        }
        func text(_ value: String, _ label: String, _ limit: Int) throws {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, value.count <= limit else {
                throw CourseFailure("\(label) must contain 1–\(limit) characters.")
            }
        }
        func sources(_ refs: [Reference]?) throws {
            guard let refs else { return }
            guard refs.count <= 8 else { throw CourseFailure("Use at most eight sources for each lesson or question.") }
            for ref in refs {
                try text(ref.title, "A document title", 240)
                try text(ref.section, "A source location", 140)
            }
        }
        func check(_ questions: [Exercise]) throws {
            var ids = Set<String>()
            for q in questions {
                try checkID(q.id)
                guard ids.insert(q.id).inserted else { throw CourseFailure("Two questions in the same section share the id “\(q.id)”.") }
                try text(q.prompt, "A question", 900)
                try text(q.answer, "A worked answer", 12_000)
                if let topic = q.topic { try text(topic, "A topic", 100) }
                if let hint = q.hint { try text(hint, "A hint", 1_600) }
                try sources(q.references)
            }
        }
        try checkID(plan.id)
        try text(plan.title, "The plan title", 120)
        if let course = plan.course { try text(course, "The course name", 160) }
        let lessons = plan.lessons ?? [], cards = plan.cards ?? []
        let count = lessons.reduce(cards.count) { $0 + $1.exercises.count }
        guard lessons.count <= 100, (1...500).contains(count) else {
            throw CourseFailure("Use up to 100 lessons and 1–500 questions in a plan.")
        }
        var ids = Set<String>()
        for lesson in lessons {
            try checkID(lesson.id)
            guard ids.insert(lesson.id).inserted else { throw CourseFailure("Two lessons share the id “\(lesson.id)”.") }
            guard !lesson.exercises.isEmpty else { throw CourseFailure("Each lesson needs at least one exercise.") }
            try text(lesson.title, "A lesson title", 100)
            try text(lesson.body, "A lesson", 24_000)
            try sources(lesson.references)
            try check(lesson.exercises)
        }
        try check(cards)
        return plan
    }

    static func read(_ url: URL) throws -> StudyPlan {
        var problem: NSError?
        var result: Result<StudyPlan, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { file in
            result = Result {
                let handle = try FileHandle(forReadingFrom: file)
                defer { try? handle.close() }
                return try decode(handle.read(upToCount: limit + 1) ?? Data())
            }
        }
        if let problem { throw problem }
        guard let result else { throw CourseFailure("Wait for the plan to finish downloading and try again.") }
        return try result.get()
    }
}
