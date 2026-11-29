import Foundation
import PDFKit
import UniformTypeIdentifiers
import Vision
import CryptoKit

extension UTType {
    static let sidenotePack = UTType(exportedAs:"org.example.harborlab.course",conformingTo:.data)
}
struct ImportBatch: Sendable {
    var files:[CourseFile] = []
    var failures:[String] = []
    var core = false
    var staging:URL
}
extension CourseImport {
    private struct Pack:Decodable {
        struct Entry:Decodable {
            let key,title,kind:String
            let segments:[Passage]
            let original:Data?
        }
        let course:String
        let version:Int
        let entries:[Entry]
    }
    static let formats:[UTType] = [.pdf,.plainText,.utf8PlainText,.image,.sidenotePack,.sidenoteLesson] + ["md","vtt","srt"].compactMap { UTType(filenameExtension:$0) }
    private static func original(_ url:URL,into staging:URL) throws -> [CourseFile] {
        let allowed=url.startAccessingSecurityScopedResource()
        defer {if allowed {url.stopAccessingSecurityScopedResource()} }
        var coordinated:NSError?
        var read:Result<Data,Error>?
        NSFileCoordinator().coordinate(readingItemAt:url,options:.withoutChanges,error:&coordinated) { local in
            read=Result {
                let size=try local.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard size <= 125_000_000 else {throw CourseFailure("Split files larger than 125 MB before importing.")}
                return try Data(contentsOf:local)
            }
        }
        if let coordinated {throw coordinated}
        guard let read else {throw CourseFailure("Wait for the selected file to finish downloading.")}
        let data=try read.get()
        let hash=key(data)
        if url.pathExtension.lowercased()=="sidenotecourse" {
            let valid = ["sha256","legacy"].compactMap { ext -> String? in
                guard let u=Bundle.main.url(forResource:"Harbor",withExtension:ext,subdirectory:"Core") else{return nil}
                return try? String(contentsOf:u,encoding:.utf8)
            }
            guard valid.contains(hash) else {throw CourseFailure("This course package is incomplete or from another version. Import the original PDFs instead.")}
            let pack=try JSONDecoder().decode(Pack.self,from:data)
            guard pack.course=="Harbor", pack.version==1 else {throw CourseFailure("Unsupported course package.")}
            return try pack.entries.map { entry in
                let doc=CourseFile(key:entry.key,title:entry.title,kind:entry.kind,segments:entry.segments,hasPDF:entry.original != nil)
                try entry.original?.write(to:doc.pdf(in:staging),options:.atomic)
                return doc
            }
        }
        let title=url.deletingPathExtension().lastPathComponent.replacingOccurrences(of:"_",with:" ")
        var doc=CourseFile(key:hash,title:title,kind:"Reading",segments:[])
        for type in ["Lecture","Assignment","Solution","Tutorial","Exam","Lab","Syllabus","Transcript","Test"] where title.localizedCaseInsensitiveContains(type) {doc.kind = type;break}
        if url.pathExtension.lowercased()=="pdf" {
            guard let pdf=PDFDocument(data:data), !pdf.isLocked, pdf.pageCount>0 else {throw CourseFailure("The PDF is locked or unreadable.")}
            guard pdf.pageCount<=800 else {throw CourseFailure("Split PDFs longer than 800 pages first.")}
            for i in 0..<pdf.pageCount {
                try Task.checkCancellation()
                guard let page=pdf.page(at:i) else {continue}
                let text=autoreleasepool { () -> String in
                    var body=page.string?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
                    if body.count<20, let cg=page.thumbnail(of:CGSize(width:1400,height:1800),for:.cropBox).cgImage, let words=try? ocr(cg),words.count>body.count { body=words }
                    return body
                }
                doc.segments.append(Passage(number:i+1,location:"Page \(i+1)",body:String(text.prefix(32000))))
            }
            doc.hasPDF = true
            try data.write(to:doc.pdf(in:staging),options:.atomic)
        } else if let source=CGImageSourceCreateWithData(data as CFData,nil),
                  let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:2600,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) {
            let text=try ocr(cg)
            let bounds=CGRect(x:0,y:0,width:cg.width,height:cg.height)
            let pdf=UIGraphicsPDFRenderer(bounds:bounds).pdfData { context in
                context.beginPage()
                UIImage(cgImage:cg).draw(in:bounds)
            }
            try pdf.write(to:doc.pdf(in:staging),options:.atomic)
            doc.hasPDF=true
            doc.segments=[Passage(number:1,location:"Page 1",body:text)]
        } else {
            guard data.count<12_000_000, let decoded=String(data:data,encoding:.utf8),!decoded.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {throw CourseFailure("Choose a readable PDF, image or UTF-8 text file.")}
            var body=decoded[...]
            var i=0
            while !body.isEmpty {
                let chunk=body.prefix(1800)
                let end=chunk.count<1800 ? chunk.endIndex : (chunk.lastIndex(where:{$0.isWhitespace}).flatMap { chunk.distance(from:chunk.startIndex,to:$0)>1050 ? chunk.index(after:$0) : nil } ?? chunk.endIndex)
                i+=1
                doc.segments.append(Passage(location:"Part \(i)",body:String(body[..<end])))
                body.removeSubrange(..<end)
            }
        }
        guard !doc.segments.isEmpty else {throw CourseFailure("No pages could be read.")}
        return [doc]
    }
    static func read(_ urls:[URL],progress:@escaping @Sendable (String)->Void) throws -> ImportBatch {
        let stage=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:stage,withIntermediateDirectories:true)
        var batch=ImportBatch(staging:stage)
        for (i,url) in urls.enumerated() {
            progress("\(i+1) of \(urls.count) · \(url.lastPathComponent)")
            do {
                try Task.checkCancellation()
                batch.files += try original(url,into:stage)
                if url.pathExtension.lowercased()=="sidenotecourse" { batch.core=true }
            } catch { batch.failures.append("\(url.lastPathComponent) — \(error.localizedDescription)") }
        }
        return batch
    }
}

extension Notebook {
    var course:CourseRecord { courses.first(where:{$0.id==courseID}) ?? .core }
    var courseTitle:String {course.title}
    var directory:URL { root.appendingPathComponent(courseID,isDirectory:true) }
    var libraryURL:URL { directory.appendingPathComponent("files.json") }
    var hasPack:Bool {
        courseID=="Harbor" && files.contains { $0.title=="Dock readings" && $0.hasPDF==true && !$0.segments.isEmpty && FolderScanner.fingerprints[$0.key] != nil }
    }
    var hasCurrentPack:Bool {
        hasPack && files.contains { $0.title=="Dock readings" && $0.hasPDF==true && $0.linked==nil && FolderScanner.fingerprints[$0.key] != nil }
    }
    func saveCourses() {
        do { try JSONEncoder().encode(Registry(courses:courses,current:courseID)).write(to:root.appendingPathComponent("courses.json"),options:.atomic) }
        catch {self.error=error.localizedDescription}
    }
    func newCourse(_ name:String) {
        let title=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty else{return}
        let c=CourseRecord(title:title)
        courses.append(c)
        switchCourse(c.id)
    }
    func updateCourse(_ c:CourseRecord) {
        if let i=courses.firstIndex(where:{$0.id==c.id}) {
            var copy=c
            copy.folder=courses[i].folder
            courses[i]=copy;saveCourses()
        }
    }
    func switchCourse(_ id:String,refresh:Bool=true) {
        guard !importing, id != courseID, courses.contains(where:{$0.id==id}) else {return}
        endFolderScan();cancelReply();saveInk();saveBook();selection=nil;tool = .pen;sources=[]
        courseID=id;requestedProvider=nil;loadCourse();provider=macTutor.preferred(for:tutorScope,fallback:id);saveCourses();if refresh {refreshLinkedFolderIfNeeded()}
    }
    func reindex() {
        index=CourseIndex(files:files.filter{$0.removed != true},folder:directory,core:courseID=="Harbor",link:course.folder)
        cachedReferences.removeAll()
    }
    func commitFiles(_ updated:[CourseFile]) throws {
        try JSONEncoder().encode(updated).write(to:libraryURL,options:.atomic)
        files=updated
        reindex()
    }
    func hideFile(_ doc:CourseFile) {
        guard !importing,let i=files.firstIndex(where:{$0.id==doc.id}) else{return}
        var copy=files
        copy[i].removed = !(copy[i].removed ?? false)
        do {try commitFiles(copy)} catch {self.error=error.localizedDescription}
    }
    func importFiles(_ urls:[URL],asReadings:Bool=false) {
        guard urls.allSatisfy(permitsFixture) else {error="Use only the bundled Harbor exercise.";return}
        guard !urls.isEmpty else{return}
        if let envelope=urls.first(where:{$0.pathExtension.lowercased()=="sidenote"}) {
            let pdf=urls.first(where:{$0.pathExtension.lowercased()=="pdf"})
            guard urls.count==1 || (urls.count==2 && pdf != nil) else {error="Choose one workbook, with its matching PDF if needed.";return}
            importLesson(envelope,alongside:pdf);return
        }
        if !asReadings,urls.count==1,urls[0].pathExtension.lowercased()=="pdf" {
            openWorkbook(pdf:urls[0]);return
        }
        guard !importing else {error="Wait for the current import to finish or stop the folder scan, then open the file again.";return}
        if urls.contains(where:{$0.pathExtension.lowercased()=="sidenotecourse"}) {
            guard urls.count==1 else {error="Open the Harbor package on its own.";return}
            switchCourse("Harbor",refresh:false)
        }
        endFolderScan();task?.cancel();busy=false
        importing=true;importStatus="Preparing files…"
        Task {
            defer {importing=false}
            do {
                let progress:@Sendable (String)->Void = { label in Task { @MainActor in self.importStatus=label } }
                let batch=try await Task.detached(priority:.userInitiated){try CourseImport.read(urls,progress:progress)}.value
                defer {try? FileManager.default.removeItem(at:batch.staging)}
                let count=try mergeBatch(batch)
                if !batch.failures.isEmpty { error=batch.failures.joined(separator:"\n") }
                else { notice = count==0 ? "These sources are already in \(courseTitle)." : "Added \(count) \(count==1 ? "source":"sources") to \(courseTitle)." }
            } catch {self.error=error.localizedDescription}
        }
    }
    func annotateSource(_ hit:CourseHit) {
        guard let pdf=hit.pdf else {error="Download the PDF in Files before opening it.";return}
        activeSheet=nil
        openWorkbook(pdf:pdf,source:hit)
    }
    func mergeBatch(_ batch:ImportBatch)throws->Int {
        var updated=files
        var count=0
        for doc in batch.files {
            if let i=updated.firstIndex(where:{$0.key==doc.key}),updated[i].linked==nil,updated[i].removed != true,
               doc.hasPDF != true || FileManager.default.fileExists(atPath:doc.pdf(in:directory).path) {continue}
            if updated.contains(where:{$0.linked?.digest==doc.key}) {continue}
            if doc.hasPDF==true {
                let dest=doc.pdf(in:directory)
                if !FileManager.default.fileExists(atPath:dest.path) {
                    try FileManager.default.moveItem(at:doc.pdf(in:batch.staging),to:dest)
                }
            }
            updated.removeAll{$0.key==doc.key};updated.append(doc);count+=1
        }
        if count>0 {try commitFiles(updated)}
        return count
    }
}
