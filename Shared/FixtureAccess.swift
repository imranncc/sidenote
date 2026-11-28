import Foundation

enum FixtureAccess {
    static func allows(_ url:URL, roots:[URL]) -> Bool {
        guard url.isFileURL, (url.host ?? "").isEmpty else { return false }
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        return roots.contains { base in
            path.hasPrefix(base.resolvingSymlinksInPath().standardizedFileURL.path + "/")
        }
    }
}
