import Foundation

enum ContextPolicy {
    static func capture(allowed: Bool, supported: Bool, selected: Bool, full: Bool) -> Bool {
        allowed && supported && (selected || full)
    }
    static func prior(_ image: Data?, _ previous: Data?) -> Data? {
        guard let image, image.count + (previous?.count ?? 0) <= 3_200_000 else { return nil }
        return previous
    }
}
