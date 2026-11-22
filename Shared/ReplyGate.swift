import Foundation

enum ReplyGate {
    static func canDraw<Revision: Equatable>(_ origin: UUID, _ active: UUID,
                                              _ before: Revision, _ now: Revision) -> Bool {
        origin == active && before == now
    }
}
