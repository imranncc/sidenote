import Foundation
enum TutorProvider:String, CaseIterable, Codable, Identifiable {
    case apple, codex, claude
    var id:String {rawValue}
    var label:String { switch self {case .apple:"Local exercise";case .codex:"Codex stub";case .claude:"Claude stub"} }
    var symbol:String {self == .apple ? "ipad":"desktopcomputer"}
}
