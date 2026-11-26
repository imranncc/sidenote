import SwiftUI

struct TutorChat: Codable, Identifiable {
    let id: String
    var title: String
    var models: [String:String] = [:]
    static let original = TutorChat(id:"original", title:"Original chat")
}
struct TutorChatList: Codable {
    var chats = [TutorChat.original]
    var selected = TutorChat.original.id
}
enum TutorModels {
    static func choices(_ provider:TutorProvider)->[(id:String,name:String)] {
        switch provider {
        case .codex: [("gpt-6-luna","GPT-6 Luna"),("gpt-6.2-sol","GPT-6.2 Sol"),("gpt-6.2-astra","GPT-6.2 Astra")]
        case .claude: [("haiku","Claude Haiku"),("sonnet","Claude Sonnet"),("claude-fable-5-2","Claude Fable 5.2")]
        case .apple: [("apple","On device")]
        }
    }
}
