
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

let model = TutorModels.choices(.codex).last!.id
desk.chooseModel(model)
desk.chooseModel("absent")
desk.titleChat("  Dock   reading ")
desk.titleChat("Overwrite")
desk.busy = true
desk.newChat()
desk.openChat("original")
precondition(desk.currentChat.id == chat.id && desk.currentChat.title == "Dock reading")
precondition(desk.tutorModel.id == model)
desk.busy = false
desk.openChat("original")
precondition(desk.chatDraft.isEmpty)
desk.openChat(chat.id)
precondition(desk.chatDraft == "Tide?")
print("PASS Prevent a busy chat from changing model or conversation")

precondition(!ContextPolicy.capture(allowed: false, supported: true, selected: true, full: true))
precondition(ContextPolicy.capture(allowed: true, supported: true, selected: true, full: false))
precondition(ContextPolicy.prior(nil, Data([1])) == nil)
precondition(ContextPolicy.prior(Data(count: 3200000), Data([1])) == nil)
precondition(ContextPolicy.prior(Data([1]), Data([2])) == Data([2]))
print("PASS Suppress both current and previous images on opt-out")

precondition(ReplyGate.canDraw(sheet.id, sheet.id, 7, 7))
precondition(!ReplyGate.canDraw(sheet.id, UUID(), 7, 7))
precondition(!ReplyGate.canDraw(sheet.id, sheet.id, 7, 8))
print("PASS Gate late write-back by both sheet and pen revision")

for enabled in [true, false] {
    for supported in [true, false] {
        for crop in [true, false] {
            for full in [true, false] {
                let actual = ContextPolicy.capture(allowed:enabled,supported:supported,selected:crop,full:full)
                precondition(actual == (enabled && supported && (crop || full)))
            }
        }
    }
}
print("PASS sixteen image permission combinations")
