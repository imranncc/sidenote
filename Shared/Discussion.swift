import Foundation
struct WorkbookTurn:Identifiable {
    var pageID:UUID
    var name:String
    var exchange:Exchange
    var id:UUID {exchange.id}
}


extension WorkbookTurn {
    static func rows(_ pages:[NotePage],active:NotePage,chat:String?) -> [WorkbookTurn] {
        let group=pages.filter { candidate in
            candidate.archived != true && (active.isWorkbook ? candidate.workbookID == active.workbookID : candidate.id == active.id)
        }
        return group.flatMap { owner in
            owner.messages.filter{$0.chatID==chat}.map{WorkbookTurn(pageID:owner.id,name:owner.shortPageName,exchange:$0)}
        }.sorted{($0.exchange.created ?? .distantPast)<($1.exchange.created ?? .distantPast)}
    }
}
