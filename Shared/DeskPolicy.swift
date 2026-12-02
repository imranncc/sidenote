import Foundation

enum DeskPolicy {
    static func home(_ arguments:[String],debug:Bool) -> Bool {
        !debug || !arguments.contains("-uitesting") || arguments.contains("-home")
    }
}
