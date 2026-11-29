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

extension WorkbookTurn {
    static func prior(_ pages:[NotePage],active page:NotePage,previousSheet:UUID?,question:String)->NotePage? {
        let activeWorkbookPages=pages.filter { $0.archived != true && $0.workbookID == page.workbookID }
        guard page.isWorkbook else{return nil}
        let candidates=activeWorkbookPages.filter{$0.id != page.id}
        if let match=question.lowercased().firstMatch(of:#/\b(?:page|p\.?)\s*(\d{1,3})\b/#),let n=Int(match.1),
           let explicit=candidates.first(where:{$0.originalNumber==n}) {return explicit}
        if let parent=page.workingFor,let original=candidates.first(where:{$0.originalNumber==parent}) {return original}
        if let p=previousSheet,let recent=candidates.first(where:{$0.id==p}) {return recent}
        if let recent=candidates.filter({$0.openedAt != nil}).max(by:{($0.openedAt ?? .distantPast)<($1.openedAt ?? .distantPast)}) {return recent}
        return nil
    }
}
