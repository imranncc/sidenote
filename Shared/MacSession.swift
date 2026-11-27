import SwiftUI
private struct Pairing {
    var provider:TutorProvider
    var viaCourse:Bool?
    var contexts:[String:ProjectChoice]?
    var preferences:[String:TutorProvider]?
    var explicitChoices:[String:Bool]?
}
typealias StreamUpdate = @MainActor @Sendable (String,String) -> Void

private enum TutorWire {
    static func transact(_ pair:Pairing,_ input:TutorQuery,timeout:Int=210,progress:StreamUpdate?=nil) async throws -> String {
        try Task.checkCancellation()
        let packet = try JSONEncoder().encode(input)
        guard packet.count < 4_800_000 else { throw CourseFailure("Choose a smaller selection") }
        let decoded = try JSONDecoder().decode(TutorQuery.self,from:packet)
        let text = try OfflineWire.answer(decoded,connected:true)
        if input.action != nil { return text }
        var stream = TutorStream()
        if let part = try stream.accept(Frame(delta:String(text.prefix(16)))) {
            await progress?("Offline",part)
        }
        try await Task.sleep(for:.milliseconds(250))
        _ = try stream.accept(Frame(text:text))
        return try stream.finish()
    }
}
@MainActor @Observable final class MacTutor {
    var route = "Offline"
    var probing = false
    func checkDirect() async { route = "Offline" }
    private var pair: Pairing?
    func restore(in root: URL) { pair = nil }
    func enableSimulation() { pair = Pairing(provider:.apple) }
    private func save(_ p:Pairing) throws { pair = p }
    func disconnect() { pair = nil }
    var usable: Bool { pair != nil }
    func preferred(for course:String,fallback:String?=nil)->TutorProvider {
        guard let pair,usable else{return .apple}
        return pair.preferences?[course] ?? fallback.flatMap{pair.preferences?[$0]} ?? (pair.preferences==nil && course=="Harbor" ? pair.provider:.apple)
    }
    var checking=false
    var problem:String?
    func select(_ provider:TutorProvider,course:String){
        guard var p=pair else{return}
        var settings=p.preferences ?? ["Harbor":p.provider]
        settings[course]=provider;p.preferences=settings
        p.provider=provider;do{try save(p)}catch{problem=error.localizedDescription}
    }
    func hasPreference(for scope:String,provider:TutorProvider)->Bool {
        let key=scope+"."+provider.rawValue
        return pair?.explicitChoices?[key]==true || pair?.contexts?[key] != nil
    }
    var usesCourseBookmark:Bool {usable && pair?.viaCourse == true}
    func selection(_ provider:TutorProvider,_ course:String)->ProjectChoice? {
        guard usable,provider != .apple else{return nil}
        return pair?.contexts?[course+"."+provider.rawValue]
    }
    func use(_ context:ProjectChoice?,provider:TutorProvider,course:String)throws {
        guard var pair,usable else{throw CourseFailure("Connect to the offline simulator first.")}
        var all=pair.contexts ?? [:]
        all[course+"."+provider.rawValue]=context
        pair.contexts=all
        var explicit=pair.explicitChoices ?? [:]
        explicit[course+"."+provider.rawValue]=true
        pair.explicitChoices=explicit
        try save(pair)
    }
    func projects(_ provider:TutorProvider,course:String)async throws->CourseProject {
        guard let pair,usable else{throw CourseFailure("Connect to the offline simulator first.")}
        let q=TutorQuery(provider:provider.rawValue,action:"catalog",course:course)
        let data=try await TutorWire.transact(pair,q,timeout:90)
        return try JSONDecoder().decode(CourseProject.self,from:Data(data.utf8))
    }
    func recent(_ provider:TutorProvider,course:String,project:String,chat:String)async throws->[PastMessage] {
        guard let pair,usable else{throw CourseFailure("Connect to the offline simulator first.")}
        let q=TutorQuery(provider:provider.rawValue,action:"messages",course:course,project:project,chat:chat)
        let data=try await TutorWire.transact(pair,q,timeout:90)
        return try JSONDecoder().decode([PastMessage].self,from:Data(data.utf8))
    }
    func reply(provider:TutorProvider,course:String,question:String,context:String,image:Data?,previousImage:Data?=nil,project selected:ProjectChoice?,model:String,progress:StreamUpdate?=nil)async throws->String{
        guard let pair,usable else{throw CourseFailure("Connect the offline simulator first.")}
        let query="Course material and page context\n"+String(context.prefix(26000))+"\n\nQuestion from the student\n"+String(question.prefix(4000))
        let prior=ContextPolicy.prior(image,previousImage)
        return try await TutorWire.transact(pair,TutorQuery(provider:provider.rawValue,model:model,query:query,image:image,previousImage:prior,course:course,project:selected?.id,chat:selected?.chat?.id),progress:progress)
    }
}
