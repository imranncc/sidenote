import Foundation
struct NotePage: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var exercise = false
    var messages: [Exchange] = []
    var hint = 0
    var ruling:String?
    var prompt:String?
    var pin:String?
    var annotation:String?
    var typed:String?
    var starred:Bool?
    var archived:Bool?
    var chatDrafts:[String:String]?
    var draft:String?
    var section:String?
    var openedAt:Date?
    var workbookID:String?
    var workbookName:String?
    var originalNumber:Int?
    var workingFor:Int?
    var printedText:String?
    var textBoxes:[PageText]?
    var tutorNotes:[TutorMark]?
    var hideTutorNotes:Bool?
    var writtenHints:Int?
    var pictures:[PaperPicture]?
    var firstAttempt:UUID?
}
struct Exchange: Codable, Hashable, Identifiable {
    var id = UUID()
    var question: String
    var answer: String
    var references: [String]
    var generated: Bool
    var verified: Bool? = nil
    var region:CGRect?
    var marked:Bool?
    var original:Data?
    var external:String?
    var engine:String?
    var sawPage: Bool?
    var projectLabel:String?
    var chatID:String?
    var modelName:String?
    var teachingMode:String?
    var created:Date? = Date()
}
struct PaperPicture:Codable,Identifiable,Hashable,Sendable {
    var id=UUID()
    var asset:UUID
    var frame:CGRect
}

struct TutorMark:Codable,Identifiable,Hashable,Sendable {
    var id=UUID()
    var text:String
    var origin:CGPoint
    var exchange:UUID
    var width:CGFloat=402
    var frame:CGRect {CGRect(origin:origin,size:CGSize(width:width,height:128))}
}
struct PageText: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var origin: CGPoint
    var width: CGFloat = 260
    var size: CGFloat = 22
    var color: Int = 0x1D2A44
    var bold = false

}
