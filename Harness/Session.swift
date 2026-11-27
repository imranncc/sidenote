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
        tutor.enableSimulation()
        let probe = Probe()
        let reply = try await tutor.reply(provider:.codex,course:"Harbor",question:"When?",context:"Pier",
                                          image:nil,project:nil,model:"sample") { route,part in
            precondition(route == "Offline")
            probe.parts.append(part)
        }
        precondition(probe.parts.count == 1 && !probe.parts[0].isEmpty)
        precondition(reply.hasPrefix(probe.parts[0]) && reply != probe.parts[0])
        print("PASS Show a partial tutor response before final delivery")
        let interrupted = Task { @MainActor in
            try await tutor.reply(provider:.claude,course:"Harbor",question:"Depth?",context:"Pier",
                                  image:nil,project:nil,model:"demo") { _,_ in
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        do {
            _ = try await interrupted.value
            fatalError("canceled reply escaped")
        } catch is CancellationError {}
        print("PASS Stop a simulated answer after its first progress event")
        do {
            _ = try await tutor.reply(provider:.codex,course:"Harbor",question:"When?",context:"Dock",
                                      image:Data(count:3700000),project:nil,model:"demo")
            fatalError("oversized request")
        } catch let error as CourseFailure {
            precondition(error.errorDescription?.contains("smaller") == true)
        }
        print("PASS Refuse a page image that exceeds the encoded request limit")
    }
}
