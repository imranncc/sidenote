import Foundation

enum DeskPolicy {
    static func home(_ arguments:[String],debug:Bool) -> Bool {
        !debug || !arguments.contains("-uitesting") || arguments.contains("-home")
    }
}

extension DeskPolicy {
    static func wide(_ size:CGSize) -> Bool { size.width >= 900 && size.width > size.height }
    static func rail(_ width:CGFloat,requested:CGFloat) -> CGFloat {
        max(285,min(width-345,requested))
    }
}
