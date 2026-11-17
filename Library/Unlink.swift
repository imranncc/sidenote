import Foundation
extension Notebook {
    private func independentSources()->[CourseFile] {
        files.compactMap { item in
            guard item.linked != nil else{return item}
            guard !item.segments.isEmpty else{return nil}
            var restored=item;restored.linked=nil
            return restored
        }
    }
    private func clearFolderDatabase(_ link:FolderLink) {
        let url=link.database(in:directory)
        for suffix in ["","-wal","-shm"] {try? FileManager.default.removeItem(atPath:url.path+suffix)}
    }
    private func saveLink(_ link:FolderLink?,documents:[CourseFile]?)throws {
        guard let i=courses.firstIndex(where:{$0.id==courseID}) else{throw CourseFailure("Select a course first.")}
        let original=courses[i].folder
        courses[i].folder=link
        do {
            if let documents {try commitFiles(documents)}
            saveCourses()
        } catch {courses[i].folder=original;throw error}
    }
    func unlinkFolder() {
        guard let link=course.folder,!importing,!locked else{return}
        endFolderScan()
        do {
            try saveLink(nil,documents:independentSources())
            dropCourseTutorAccess()
            clearFolderDatabase(link)
            try? FileManager.default.removeItem(at:directory.appendingPathComponent("Folder previews"))
            sources=[]
            notice="Folder disconnected. The original files are untouched."
        } catch { self.error=error.localizedDescription }
    }
}
