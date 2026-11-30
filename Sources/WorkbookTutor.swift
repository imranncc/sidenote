import SwiftUI
import PencilKit

extension Notebook {
    func showTurn(_ row:WorkbookTurn) {
        if let i=pages.firstIndex(where:{$0.id==row.pageID && $0.archived != true}) {open(i);openChat(row.exchange.chatID ?? TutorChat.original.id);scrollTarget=row.id}
    }
}
