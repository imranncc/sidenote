import Foundation
import PDFKit

@MainActor final class FixtureNotebook {
    let directory:URL
    let courseID="Harbor"
    var courses:[CourseRecord]=[.core]
    var course:CourseRecord {courses[0]}
    var files:[CourseFile]=[]
    var importing=false,locked=false,notice:String?,error:String?
    var sources:[CourseHit]=[]
    var index=CourseIndex()
    init(_ directory:URL,_ link:FolderLink,files:[CourseFile])throws {
        self.directory=directory
        courses[0].folder=link
        try commitFiles(files)
    }
    func commitFiles(_ docs:[CourseFile]) throws {
        files=docs
        index=CourseIndex(files:docs,folder:directory,link:course.folder)
    }
    func saveCourses(){}
    func endFolderScan(){}
    var revoked=false
    func dropCourseTutorAccess(){revoked=true}
}

@main struct FolderHarness {
    @MainActor static func main() throws {
        let directory=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let redacted = CourseFile(key:"hidden",title:"Harbor",kind:"Lecture",segments:[Passage(number:1,location:"Slide 1",body:"Harbor")],hasPDF:true,removed:true)
        let hiddenIndex = CourseIndex(files:[redacted],folder:directory)
        let excluded = LibrarySearch.find("Harbor",catalog:[LibraryItem(redacted,core:false)],index:hiddenIndex)
        precondition(excluded.isEmpty)
        print("PASS Keep excluded readings out of direct title searches")
        let tidePages = [Passage(number:1,location:"Slide 1",body:"Dock"), Passage(number:2,location:"Slide 2",body:"Tidal rise")]
        let deckFile = CourseFile(key:"pier",title:"Harbor",kind:"Lecture",segments:tidePages,hasPDF:true)
        let duplicate = CourseFile(key:"log",title:"Harbor log",kind:"Lecture",segments:Array(tidePages.prefix(1)),hasPDF:true)
        let jumpIndex = CourseIndex(files:[deckFile, duplicate],folder:directory)
        let catalog = [duplicate,deckFile].map { LibraryItem($0,core:false) }
        let matches = LibrarySearch.find("Harbor slide 2", catalog:catalog,index:jumpIndex)
        precondition(matches.count == 1 && matches[0].target?.number == 2)
        precondition(LibrarySearch.find("Harbor page 99",catalog:catalog,index:jumpIndex).isEmpty)
        precondition(LibrarySearch.find("Harbor",catalog:catalog,index:jumpIndex).first?.item.id == "pier")
        print("PASS Open a requested slide instead of a document summary")
        let deckItem = LibraryItem(CourseFile(key:"slides",title:"Pier",kind:"Lecture",segments:[],hasPDF:true),core:false)
        let noteItem = LibraryItem(CourseFile(key:"news",title:"Pier",kind:"Announcement",segments:[]),core:false)
        let goneItem = LibraryItem(CourseFile(key:"gone",title:"Pier",kind:"Lecture",segments:[],hasPDF:true,removed:true),core:false)
        precondition(deckItem.matches(.lectures) && deckItem.matches(.pdf))
        precondition(noteItem.matches(.announcements) && !noteItem.matches(.pdf))
        precondition(goneItem.matches(.excluded) && !goneItem.matches(.pdf) && !goneItem.matches(.all))
        print("PASS Classify library originals and exclude removed documents")
        let temporary=directory.appendingPathComponent("fixture",isDirectory:true)
        let fm=FileManager.default
        let nest=temporary.appendingPathComponent("Unit 1",isDirectory:true)
        try fm.createDirectory(at:nest,withIntermediateDirectories:true)
        let edited=nest.appendingPathComponent("Orbital motion.md")
        try "Kepler places one focus at the primary.".write(to:edited,atomically:true,encoding:.utf8)
        try "Do not index this".write(to:nest.appendingPathComponent("passwords.txt"),atomically:true,encoding:.utf8)
        try "Hidden".write(to:nest.appendingPathComponent(".account.md"),atomically:true,encoding:.utf8)
        try fm.createSymbolicLink(at:nest.appendingPathComponent("Ignore-me.md"),withDestinationURL:edited)
        let cloud=nest.appendingPathComponent(".Pending.pdf.icloud")
        try Data().write(to:cloud)
        let single=FolderAccess(url:temporary)
        let singleLink=try single.renewed(nil)
        let resolved=try FolderAccess(singleLink)
        var legacy=try JSONSerialization.jsonObject(with:JSONEncoder().encode(singleLink)) as! [String:Any]
        for name in ["waiting","pathsByKey","paused","accessIssue","initialScan","packProblem","packageStamp","packageRevision"] {
            legacy.removeValue(forKey:name)
        }
        let upgraded=try JSONDecoder().decode(FolderLink.self,from:JSONSerialization.data(withJSONObject:legacy))
        precondition(upgraded.id==singleLink.id && upgraded.problemCount==0 && upgraded.issueSummary==nil)
        let pack=temporary.appendingPathComponent("Harbor.sidenotecourse")
        try Data("old".utf8).write(to:pack)
        let first=FolderScanner.packageState(at:pack,previous:upgraded,current:false,request:false)
        precondition(!FolderScanner.packRevision.isEmpty && first.read && first.stamp != nil)
        var checked=singleLink
        checked.seeded=true
        checked.packageStamp=first.stamp
        checked.packageRevision=FolderScanner.packRevision
        precondition(!FolderScanner.packageState(at:pack,previous:checked,current:false,request:false).read)
        checked.packageRevision="old"
        precondition(FolderScanner.packageState(at:pack,previous:checked,current:false,request:false).read)
        checked.packageRevision=FolderScanner.packRevision
        try Data("updated".utf8).write(to:pack)
        precondition(FolderScanner.packageState(at:pack,previous:checked,current:false,request:false).read)
        precondition(!FolderScanner.packageState(at:pack,previous:checked,current:true,request:false).read)
        print("Passed build 2 record migration, package revision and modified package checks. An unchanged or current package is skipped.")
        let sample=try FolderScanner.scan(resolved,link:singleLink,core:false,previous:[],directory:directory,progress:{_ in})
        precondition(sample.documents.count==1 && sample.readCount==1)
        precondition(sample.link.waiting==["Unit 1/Pending.pdf"] && sample.link.problemCount==1)
        let resumed=try FolderScanner.scan(resolved,link:sample.link,core:false,previous:[],directory:directory,progress:{_ in})
        precondition(resumed.resumed==1 && resumed.readCount==0 && resumed.documents.first?.key==sample.documents.first?.key)
        try fm.removeItem(at:cloud)
        print("Passed placeholder reporting and interrupted-scan recovery from SQLite with zero source rereads.")
        let stable=try FolderScanner.scan(resolved,link:singleLink,core:false,previous:sample.documents,directory:directory,progress:{_ in})
        precondition(stable.changed==0 && stable.documents.count==1 && stable.readCount==0 && stable.link.problemCount==0)
        try "Add a revision about Kepler's ellipse and periastron. A worked example.".write(to:edited,atomically:true,encoding:.utf8)
        let updated=try FolderScanner.scan(resolved,link:singleLink,core:false,previous:stable.documents,directory:directory,progress:{_ in})
        precondition(updated.documents.count==1 && updated.changed==1 && updated.readCount==1)
        precondition(updated.documents.first?.key==sample.documents.first?.key)
        let manual=CourseFile(key:"manual",title:"Manual",kind:"Reading",segments:[Passage(location:"Part 1",body:"User material.")])
        let nb=try FixtureNotebook(directory,singleLink,files:updated.documents+[manual])
        precondition(nb.index.search("exam").isEmpty && nb.index.search("example").count==1)
        print("Passed exact exam search. Worked examples stay out of exam-only matches.")
        let hits=nb.index.search("periastron")
        precondition(hits.count==1 && nb.index.hit(hits[0].id)?.fullText.contains("revision")==true)
        try fm.setAttributes([.modificationDate:Date(timeIntervalSinceNow:-60)],ofItemAtPath:edited.path)
        let retimed=try FolderScanner.scan(resolved,link:updated.link,core:false,previous:updated.documents,directory:directory,progress:{_ in})
        precondition(retimed.readCount==1 && retimed.resumed==1 && retimed.documents.first?.linked?.version==updated.documents.first?.linked?.version)
        try fm.removeItem(at:edited)
        let evicted=nest.appendingPathComponent(".Orbital motion.md.icloud")
        try Data().write(to:evicted)
        let waiting=try FolderScanner.scan(resolved,link:retimed.link,core:false,previous:retimed.documents,directory:directory,progress:{_ in})
        precondition(waiting.documents.count==1 && waiting.link.waiting==["Unit 1/Orbital motion.md"] && waiting.readCount==0)
        try fm.removeItem(at:evicted)
        try Data([0,1,2,3,5]).write(to:edited)
        let broken=try FolderScanner.scan(resolved,link:waiting.link,core:false,previous:waiting.documents,directory:directory,progress:{_ in})
        precondition(broken.documents.count==1 && broken.link.unavailable==1 && broken.link.issues.first?.contains("Orbital motion.md")==true)
        precondition(nb.index.search("periastron").first?.id==hits.first?.id)
        print("Passed timestamp-only changes, cloud eviction and corrupt-file reporting. Previously indexed text remains searchable.")
        try fm.removeItem(at:edited)
        let deleted=try FolderScanner.scan(resolved,link:singleLink,core:false,previous:updated.documents,directory:directory,progress:{_ in})
        precondition(deleted.documents.isEmpty)
        try "Keep the actual course file".write(to:edited,atomically:true,encoding:.utf8)
        nb.unlinkFolder()
        precondition(nb.revoked)
        precondition(nb.course.folder==nil && nb.files.count==1 && nb.files.first?.key=="manual")
        precondition(nb.index.search("periastron").isEmpty && fm.fileExists(atPath:edited.path))
        precondition(!fm.fileExists(atPath:singleLink.database(in:directory).path))
        print("Passed bookmark resolution, recursion, hidden files, credential names, symlinks, edits, unchanged scans, stable references, search and removal.")
        print("Passed disconnect. The live file and manual source remained while folder results and the course index database were cleared.")
    }
}
