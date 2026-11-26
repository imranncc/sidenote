import SwiftUI
extension Notebook {
    var chatKey: String { courseID + "/" + (page.workbookID ?? page.id.uuidString) }
    var chatList: TutorChatList { writing.tutorChats?[chatKey] ?? TutorChatList() }
    var currentChat:TutorChat {chatList.chats.first{$0.id == chatList.selected} ?? .original}
    var chatTag:String? { currentChat.id == TutorChat.original.id ? nil : currentChat.id }
    var chatDraft:String {
        get { if let chatTag {return page.chatDrafts?[chatTag] ?? ""};return page.draft ?? "" }
        set {if let chatTag {var drafts=page.chatDrafts ?? [:];drafts[chatTag]=newValue.isEmpty ? nil:newValue;pages[active].chatDrafts=drafts}
            else {pages[active].draft=newValue}}
    }
    var tutorModel:(id:String,name:String) {
        let models=TutorModels.choices(provider)
        return models.first{$0.id==currentChat.models[provider.rawValue]} ?? models[0]
    }
    private func storeChats(_ list:TutorChatList){
        var library=writing.tutorChats ?? [:];library[chatKey]=list;writing.tutorChats=library
    }
    func chooseModel(_ id:String){
        guard !busy, TutorModels.choices(provider).contains(where:{$0.id==id}) else{return}
        var list=chatList
        guard let i=list.chats.firstIndex(where:{$0.id==list.selected}) else{return}
        list.chats[i].models[provider.rawValue]=id;storeChats(list)
    }
    func openChat(_ id:String){
        var list=chatList
        guard !busy,list.chats.contains(where:{$0.id==id}),list.selected != id else{return}
        list.selected=id;scrollTarget=nil;storeChats(list)
    }
    func newChat(){
        guard !busy else{return}
        let chat=TutorChat(id:UUID().uuidString,title:"New chat")
        var list=chatList;list.chats.insert(chat,at:0);list.selected=chat.id
        scrollTarget=nil;storeChats(list)
    }
    func titleChat(_ question:String){
        guard chatTag != nil else{return}
        var list=chatList
        guard let i=list.chats.firstIndex(where:{$0.id==list.selected}),list.chats[i].title=="New chat" else{return}
        list.chats[i].title=String(question.split(whereSeparator:\.isWhitespace).joined(separator:" ").prefix(48))
        storeChats(list)
    }
}
