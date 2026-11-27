import Foundation

@MainActor final class Probe {
    var parts: [String] = []
}
@main struct SessionChecks {
    @MainActor static func main() async throws {
        let tutor = MacTutor()
        do {
            _ = try await tutor.projects(.codex,course:"Harbor")
            fatalError("disconnected catalog")
        } catch is CourseFailure {}
        tutor.enableSimulation()
        let project = try await tutor.projects(.codex,course:"Harbor")
        let choice = ProjectChoice(id:project.id,name:project.name,chat:project.chats[0])
        try tutor.use(choice,provider:.codex,course:"Harbor.edition")
        precondition(tutor.selection(.codex,"Harbor.edition") == choice)
        precondition(tutor.selection(.claude,"Harbor.edition") == nil)
        precondition(tutor.selection(.codex,"Harbor.other") == nil)
        tutor.disconnect()
        precondition(!tutor.usable && tutor.selection(.codex,"Harbor.edition") == nil)
        print("PASS connection lifetime and per-provider choice")
    }
}
