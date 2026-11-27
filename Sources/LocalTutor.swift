import UIKit

enum LocalTutor {
    static let available = true
    static let canReadInk = false
    static let status = "Offline exercise. No model or account."
    static func reply(question: String, context: String, ink: UIImage?) async throws -> String {
        try Task.checkCancellation()
        return "Local exercise: mark the two depths on your graph."
    }
}
