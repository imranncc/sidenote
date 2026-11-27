import SwiftUI
@MainActor @Observable final class TutorDictation {
    enum Phase {case idle,authorizing,recording,finishing}
    private(set) var phase:Phase = .idle
    var problem:String?
    func start(append: @escaping @MainActor (String)->Void) { problem = "Dictation is disabled in this exercise." }
    func stop() { phase = .idle }
    func cancel() { phase = .idle }
}
