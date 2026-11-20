
final class Notebook {
    struct Preferences { var tutorChats: [String:TutorChatList]? }
    var writing = Preferences()
    var provider = TutorProvider.codex
    var pages: [NotePage]
    var active = 0
    var busy = false
    var scrollTarget: UUID?
    var courseID = "Harbor"
    var page: NotePage { pages[active] }
    init(_ pages: [NotePage]) { self.pages = pages }
}
let desk = Notebook([sheet, NotePage(title:sheet.title, workbookID:other.hash)])
desk.newChat()
desk.chatDraft = "Tide?"
let chat = desk.currentChat
desk.active = 1
precondition(desk.chatDraft.isEmpty && desk.currentChat.id == "original")
desk.active = 0
desk.courseID = "Other"
precondition(desk.currentChat.id == "original")
desk.courseID = "Harbor"
precondition(desk.currentChat.id == chat.id && desk.chatDraft == "Tide?")
print("PASS Reopen workbook conversations with independent drafts")
