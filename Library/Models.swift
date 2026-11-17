import Foundation
import PDFKit
import UniformTypeIdentifiers
import Vision
import CryptoKit

struct CourseRecord: Codable, Identifiable, Equatable, Sendable {
    var id = UUID().uuidString
    var title:String
    var guide = ""
    var exam:Date?
    var hidden = false
    var folder:FolderLink?
    static let core = CourseRecord(id:"Harbor",title:"Harbor",guide:"Real-time systems. Use the instructor’s notation. Explain one step at a time and distinguish assignment rules from lecture examples.")
}
struct Passage: Codable, Sendable, Hashable {
    var number:Int?
    var location:String
    var body:String
}
struct CourseFile: Codable, Identifiable, Sendable {
    var key:String
    var title:String
    var kind:String
    var segments:[Passage]
    var hasPDF:Bool?
    var removed:Bool?
    var linked:LinkedFile?
    var passageCount:Int {linked?.pages ?? segments.count}
    func preview(in folder:URL) -> URL {
        folder.appendingPathComponent("Folder previews").appendingPathComponent((linked?.version ?? key)+".pdf")
    }
    var id:String { key }
    var url:String { "source/" + key }
    func pdf(in folder:URL) -> URL { folder.appendingPathComponent(key+".pdf") }
}
struct CourseFailure: LocalizedError {
    let errorDescription:String?
    init(_ text:String) { errorDescription=text }
}
enum CourseImport {
    static func key(_ data:Data) -> String {
        SHA256.hash(data:data).map {String(format:"%02x",$0)}.joined()
    }
    static func ocr(_ image:CGImage,fast:Bool=false) throws -> String {
        let r=VNRecognizeTextRequest()
        r.recognitionLevel = fast ? .fast : .accurate
        r.usesLanguageCorrection = true
        r.automaticallyDetectsLanguage = !fast
        try VNImageRequestHandler(cgImage:image).perform([r])
        return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
    }
}
