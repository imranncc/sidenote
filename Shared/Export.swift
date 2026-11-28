import Foundation

extension NotePage {
    func forExport(includeTutor: Bool) -> NotePage {
        var copy = self
        if !includeTutor || hideTutorNotes == true {
            copy.tutorNotes = nil
            copy.hideTutorNotes = true
        }
        return copy
    }
}
