import Foundation
struct ProjectChoice: Codable, Equatable, Sendable {
    let id:String
    let name:String
    var chat:StudyChat?
}
struct StudyChat:Identifiable,Codable,Equatable,Sendable {
    let id:String
    let title:String
    let at:Double
    var shared:Bool?
}
struct CourseProject:Codable,Sendable {
    let id:String
    let name:String
    let chats:[StudyChat]
    let count:Int
}
struct PastMessage:Codable,Sendable {
    let role:String
    let text:String
}
struct TutorQuery:Codable,Sendable {
    var provider:String
    var model:String?
    var at=Int64(Date.now.timeIntervalSince1970*1000)
    var query:String?
    var image:Data?
    var previousImage:Data?
    var action:String?
    var course:String?
    var project:String?
    var chat:String?
}
