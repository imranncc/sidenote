import Foundation
import CryptoKit
struct CourseFailure: LocalizedError {
    let errorDescription:String?
    init(_ text:String) { errorDescription=text }
}
enum CourseImport {
    static func key(_ data:Data) -> String {
        SHA256.hash(data:data).map {String(format:"%02x",$0)}.joined()
    }
}
