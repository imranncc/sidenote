import Foundation

enum OfflineWire {
    static func answer(_ input: TutorQuery, connected: Bool) throws -> String {
        guard connected, ["codex","claude"].contains(input.provider) else { throw CourseFailure("Select a simulation") }
        guard input.project == nil || input.project == "harbor",
              input.chat == nil || (input.project == "harbor" && input.chat == "pier")
        else { throw TutorStream.failure("chat-missing") }
        let encoder = JSONEncoder()
        switch input.action {
        case "catalog":
            let chat = StudyChat(id:"pier",title:"Dock exercise",at:0,shared:false)
            let project = CourseProject(id:"harbor",name:"Harbor",chats:[chat],count:1)
            return String(decoding:try encoder.encode(project),as:UTF8.self)
        case "messages":
            guard input.chat == "pier" else { throw TutorStream.failure("chat-missing") }
            let sample = PastMessage(role:"user",text:"Which dock reading is lower?")
            return String(decoding:try encoder.encode([sample]),as:UTF8.self)
        case nil:
            guard let query = input.query, !query.isEmpty else { throw CourseFailure("Enter a question") }
            return "Offline exercise: mark the dock depth at both times."
        default: throw CourseFailure("Unsupported simulation")
        }
    }
}
