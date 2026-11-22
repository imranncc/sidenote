import Foundation

struct Frame: Codable {
    var text: String?
    var delta: String?
    var error: String?
    var stage: String?
}

struct TutorStream {
    private var partial = ""
    private var final: String?
    private var sequence = 0

    mutating func accept(_ frame: Frame) throws -> String? {
        guard final == nil, sequence < 12008 else { throw CourseFailure("Unexpected frame") }
        sequence += 1
        if let code = frame.error { throw Self.failure(code) }
        if let text = frame.text, !text.isEmpty {
            guard text.utf8.count <= 100000 else { throw CourseFailure("Reply too long") }
            final = text
            return nil
        }
        if let delta = frame.delta {
            guard partial.utf8.count + delta.utf8.count <= 100000 else { throw CourseFailure("Reply too long") }
            partial += delta
            if "FIND_COURSE ".hasPrefix(partial) || partial.hasPrefix("FIND_COURSE ") { return nil }
            return partial
        }
        return nil
    }
    func finish() throws -> String {
        guard let final else { throw CourseFailure("Incomplete reply. Keep the draft.") }
        return final
    }
    static func failure(_ code:String?)->CourseFailure {
                let reason:String
                switch code {
                case "busy":reason="Another tutor request is active. Try again shortly."
                case "codex-limit","claude-limit":reason="The subscription has reached its usage limit. Try later or switch tutors."
                case "codex-login","codex-unavailable":reason="Codex needs a ChatGPT sign-in on the offline simulator."
                case "claude-login","claude-unavailable":reason="Claude Code needs a subscription sign-in on the offline simulator. Your notebook is still available."
                case "codex-incompatible":reason="The home server’s Codex installation needs an update."
                case "project-empty":reason="This course needs an index on the home server. Your workbook is still available."
                case "project-missing":reason="This course has no matching project on the home server. Reopen Tutor connection or use just your notebook."
                case "chat-missing":reason="That chat is unavailable in this project. Choose a different chat or use the project by itself."
                case "other-device":reason="The home server is paired with another installation. Reset pairing on the Mac before reconnecting."
                case "pair":reason="Reconnect the offline simulator before asking."
                case "slow-down":reason="Too many questions at once. Try again in a minute."
                case "timeout","interrupted":reason="The home server stopped before the reply was ready. Please try again."
                default:reason="The selected tutor couldn’t answer. Check its subscription and connection on the home server."
                }
                return CourseFailure(reason)
    }
}
