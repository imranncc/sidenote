import SwiftUI
extension Notebook {
    var sharesTutorBookmark:Bool {courseID=="Harbor" && macTutor.usesCourseBookmark}
    func dropCourseTutorAccess(){
        guard sharesTutorBookmark else{return}
        cancelReply()
        macTutor.disconnect()
        provider = .apple
    }
    func setProvider(_ new:TutorProvider){
        guard !busy else{return}
        if new != .apple && !macTutor.usable {activeSheet = .connection;return}
        provider=new;macTutor.select(new,course:tutorScope)
    }
}
