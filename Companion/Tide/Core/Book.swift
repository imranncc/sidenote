import Foundation
import CryptoKit
import CoreGraphics

struct CourseFailure: Error {
    let reason: String
    init(_ reason: String) { self.reason = reason }
}

enum CourseImport {
    static func key(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
