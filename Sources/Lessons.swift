import SwiftUI
import UniformTypeIdentifiers


extension Notification.Name {
    static let studyPlanInstalled = Notification.Name("Sidenote.studyPlanInstalled")
}

extension Notebook {
    func installLegacyLesson(_ url: URL) {
        guard !locked else {
            error = "The course is locked. Reopen it before importing a study plan."
            return
        }
        // An automatic folder refresh may already own the progress indicator
        // when Files launches the app. Its index and this ledger are independent.
        let courseAtStart = courseID
        let scope = url.startAccessingSecurityScopedResource()
        let showingProgress = !importing
        if showingProgress {
            importing = true
            importStatus = "Opening study plan…"
        }
        Task {
            defer {
                if scope { url.stopAccessingSecurityScopedResource() }
                if showingProgress { importing = false }
            }
            do {
                let plan = try await Task.detached(priority: .userInitiated) { try StudyPlan.read(url) }.value
                guard courseAtStart == courseID, !locked else { throw CourseFailure("Reopen the plan in its course.") }
                if let name = plan.course, ![courseID, courseTitle].contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
                    throw CourseFailure("This plan belongs to \(name). Open that notebook before importing it.")
                }
                var ledger = try PlanLedger.load(directory)
                try ledger.install(plan, in: directory)
                activeSheet = .review
                NotificationCenter.default.post(name: .studyPlanInstalled, object: directory)
            } catch { self.error = error.localizedDescription }
        }
    }

    /// Never send the answer key or other plans as part of the student's question.
    func lessonContext() -> String {
        guard let ledger = try? PlanLedger.load(directory) else { return "" }
        let uid = page.id.uuidString
        guard let record = ledger.plans.first(where: { $0.pages[uid] != nil }),
              let plan = try? PlanLedger.plan(record.id, in: directory),
              let step = plan.steps.first(where: { $0.id == record.pages[uid] }) else { return "" }
        let body = step.lesson.map { String($0.body.prefix(2_400)) } ?? ""
        return "Study plan — \(plan.title)\n\(step.topic)\n\(body)\nExercise — \(step.exercise.prompt)"
    }
}

