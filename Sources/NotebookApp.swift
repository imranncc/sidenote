import SwiftUI
import PencilKit
enum DeskSheet:Identifiable {
    case layers, volume, notebook, sources, review, page, course, edit, source(CourseHit), share(URL), addCourse, thread, ink, newText, connection
    var id:String {
        switch self {
        case .layers:"layers"
        case .volume:"volume"
        case .notebook:"books"
        case .sources:"sources"
        case .review:"review"
        case .page:"page"
        case .course:"course"
        case .edit:"edit"
        case .source(let hit):"source"+hit.id
        case .share(let url):url.path
        case .addCourse:"add"
        case .thread:"thread"
        case .ink:"ink"
        case .newText:"text"
        case .connection:"connection"
        }
    }
}
