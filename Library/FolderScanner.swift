import Foundation
import PDFKit
import UniformTypeIdentifiers
import CryptoKit
import Vision
import Darwin

struct FolderLink: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var bookmark: Data
    var lastChecked:Date?
    var count=0
    var skipped=0
    var unavailable=0
    var issues=[String]()
    var seeded=false
    // Keep new state optional for the course records saved by build 2.
    var waiting:[String]?
    var pathsByKey:[String:String]?
    var paused:Bool?
    var accessIssue:String?
    var initialScan:Bool?
    var packProblem:String?
    var packageStamp:Stamp?
    var packageRevision:String?
    var problemCount:Int {unavailable + (waiting?.count ?? 0) + (packProblem==nil ? 0:1) + (accessIssue==nil ? 0:1)}
    var issueSummary:String? {
        if let accessIssue {return accessIssue}
        var items=[String]()
        if let n=waiting?.count,n>0 {items.append(n==1 ? "1 file waiting for download":"\(n) files waiting for download")}
        if unavailable>0 {items.append(unavailable==1 ? "1 unreadable file":"\(unavailable) unreadable files")}
        if packProblem != nil {items.append("Course package unavailable")}
        return items.isEmpty ? nil:items.joined(separator:" · ")
    }
    struct Stamp:Codable,Equatable,Sendable {
        let bytes:Int
        let modified:Date
    }
    // Avoid asking iCloud to hydrate prepared originals every time the app
    // returns to the foreground. Metadata is sufficient for unchanged files.
    var verified:[String:Stamp]?
    func database(in course:URL)->URL {
        course.appendingPathComponent("folder-"+id.uuidString+".sqlite")
    }
}

/// iOS grants scoped access to the document picker's directory. Keep access
/// balanced and retain just one scope for every PDF in the open course.
final class FolderAccess: @unchecked Sendable {
    let url: URL
    private let scoped: Bool
    private var stale = false
    init(url:URL) {
        self.url=url
        scoped=url.startAccessingSecurityScopedResource()
    }
    convenience init(_ link:FolderLink)throws {
        var stale=false
        let url=try URL(resolvingBookmarkData:link.bookmark,options:[.withoutUI],relativeTo:nil,bookmarkDataIsStale:&stale)
        self.init(url:url)
        self.stale=stale
    }
    deinit {if scoped {url.stopAccessingSecurityScopedResource()}}
    func renewed(_ previous:FolderLink?,force:Bool=false) throws ->FolderLink {
        guard url.isFileURL,try url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true else {
            throw CourseFailure("Choose a course folder in Files.")
        }
        if var previous,!force,!stale {
            previous.name=url.lastPathComponent
            return previous
        }
        let data=try url.bookmarkData(options:.minimalBookmark,includingResourceValuesForKeys:nil,relativeTo:nil)
        var link=previous ?? FolderLink(name:url.lastPathComponent,bookmark:data)
        link.name=url.lastPathComponent
        link.bookmark=data
        return link
    }
    func item(_ path:String)->URL? {
        let components=path.split(separator:"/",omittingEmptySubsequences:false)
        guard !components.contains(where:{$0.isEmpty || $0==".." || $0=="."}) else{return nil}
        return url.appendingPathComponent(path)
    }
}

enum FolderScanner {
    struct Candidate {
        let url:URL, path:String, bytes:Int, modified:Date?, priority:Int
        var placeholder=false
        var ext:String {url.pathExtension.lowercased()}
        var keyName:String {url.deletingPathExtension().lastPathComponent.lowercased()}
        var examMaterial: Bool { keyName == "dock-review" }
        var displayTitle: String { url.deletingPathExtension().lastPathComponent }
        var seedKey:String {
            let safe=CharacterSet.alphanumerics.union(CharacterSet(charactersIn:"/-._~"))
            let href="../../"+(path.addingPercentEncoding(withAllowedCharacters:safe) ?? path)
            return CourseImport.key(Data(href.utf8))
        }
    }
    struct Report:Sendable {
        var link:FolderLink
        var documents=[CourseFile]()
        var changed=0
        var incomplete=false
        var readCount=0
        var resumed=0
        var downloadsRequested=0
        mutating func warning(_ name:String,_ reason:String) {
            link.unavailable+=1
            link.issues.append("\(name) — \(reason)")
        }
    }
    static let supported:Set<String>=["pdf","md","mdx","markdown","txt","text","vtt","srt","csv","tex","png","jpg","jpeg","heic","tif","tiff","webp"]
    static let images:Set<String>=["png","jpg","jpeg","heic","tif","tiff","webp"]
    static let ignored:Set<String>=[".git","node_modules","__pycache__","deriveddata","packages","build","dist","vendor","venv","target","cache","caches","tmp","temp","private_keys","credentials","secrets","xcuserdata","tutor studio","backups"]
    static let coreGenerated:Set<String>=["archive","backups"]
    static let fingerprints:[String:String] = {
        guard let bundleURL=Bundle.main.url(forResource:"Harbor",withExtension:"fingerprints",subdirectory:"Core"),
              let bytes=try? Data(contentsOf:bundleURL) else{return [:]}
        return (try? JSONDecoder().decode([String:String].self,from:bytes)) ?? [:]
    }()
    static func safeName(_ name:String)->Bool {
        let stem=(name as NSString).deletingPathExtension.lowercased()
        if stem.hasSuffix("-stderr") || stem.hasSuffix("-stdout") || stem.hasSuffix("-prompt") || stem.hasPrefix("prompt-") {return false}
        if ["agents","claude","gemini","license","changelog","readme.xcode","auth","env","tokens"].contains(stem){return false}
        let words=stem.split(whereSeparator:{!$0.isLetter && !$0.isNumber})
        let privateWords:Set<String>=["password","passwords","passphrase","secrets","secret","credentials","credential","apikey","apikeys","privatekey","accesskey","keychain","id_rsa","authorization"]
        return !words.contains{privateWords.contains(String($0))} && !stem.contains("api_key") && !stem.contains("api-key") && !stem.contains("private key")
    }
    static func enumerate(root:URL,core:Bool,report:inout Report)throws->[Candidate] {
        let keys:[URLResourceKey]=[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.isHiddenKey,.isPackageKey,.isAliasFileKey,.fileSizeKey,.contentModificationDateKey]
        var issues=[(String,String)]()
        guard let iterator=FileManager.default.enumerator(at:root,includingPropertiesForKeys:keys,options:[.skipsPackageDescendants],errorHandler:{url,error in
            issues.append((url.lastPathComponent,error.localizedDescription));return true
        }) else {throw CourseFailure("Files could not open this folder. Reconnect it to keep your existing notes and index.")}
        var files=[Candidate]()
        for case let url as URL in iterator {
            try Task.checkCancellation()
            let name=url.lastPathComponent.lowercased()
            do {
                let meta=try url.resourceValues(forKeys:Set(keys))
                // Older iCloud providers represent a cloud-only file named
                // Guide.pdf by a hidden placeholder named .Guide.pdf.icloud.
                let placeholder=name.hasPrefix(".") && name.hasSuffix(".icloud") && name.count>8 && meta.isRegularFile==true
                if meta.isSymbolicLink==true || meta.isAliasFile==true || meta.isPackage==true || ((name.hasPrefix(".") || meta.isHidden==true) && !placeholder) {
                    if meta.isDirectory==true {iterator.skipDescendants()}
                    report.link.skipped+=1
                    continue
                }
                if meta.isDirectory==true {
                    if ignored.contains(name) || (core && coreGenerated.contains(name)) || ["app","xcodeproj","xcworkspace","xcarchive","xcresult","bundle","framework","playground"].contains(url.pathExtension.lowercased()) {
                        iterator.skipDescendants();report.link.skipped+=1
                    }
                    continue
                }
                let source=placeholder ? url.deletingLastPathComponent().appendingPathComponent(String(url.lastPathComponent.dropFirst().dropLast(7))):url
                let ext=source.pathExtension.lowercased()
                guard meta.isRegularFile==true, (placeholder || meta.fileSize != 0 || isDataless(source)), supported.contains(ext), safeName(source.lastPathComponent) else{report.link.skipped+=1;continue}
                // The provider can return /private/var/... for a bookmark
                // granted as /var/... . Use the iterator's relative depth so
                // alias prefixes never become part of the saved source path.
                let path=source.pathComponents.suffix(iterator.level).joined(separator:"/")
                guard !path.isEmpty else {continue}
                let priority=(images.contains(ext) ? 4:ext=="pdf" ? 2:1)+(path.split(separator:"/").count>3 ? 1:0)
                files.append(Candidate(url:source,path:path,bytes:placeholder ? 0:meta.fileSize ?? 0,modified:meta.contentModificationDate,priority:priority,placeholder:placeholder))
            } catch {issues.append((url.lastPathComponent,error.localizedDescription))}
        }
        if !issues.isEmpty {
            if files.isEmpty {throw CourseFailure("Files could not read this folder. Your previous index is safe. Reconnect it from the course library.")}
            report.incomplete=true
            for (name,error) in issues {report.warning(name,error)}
        }
        let localPaths=Set(files.filter{!$0.placeholder}.map(\.path))
        let stems=Set(files.filter{["vtt","pdf","srt"].contains($0.ext)}.map{($0.path as NSString).deletingPathExtension.lowercased()})
        return files.filter { file in
            if file.placeholder,localPaths.contains(file.path) {return false}
            if file.ext=="txt", stems.contains((file.path as NSString).deletingPathExtension.lowercased()) {report.link.skipped+=1;return false}
            return true
        }.sorted {
            if $0.examMaterial != $1.examMaterial {return $0.examMaterial}
            if $0.examMaterial,$0.ext != $1.ext {return $0.ext=="pdf"}
            return $0.priority==$1.priority ? $0.path<$1.path : $0.priority<$1.priority
        }
    }

    /// A File Provider dataless entry must not be opened by the scanner.
    /// Even a metadata-only query to a legacy iCloud provider can return a
    /// positive logical file size before its bytes are available locally.
    static func isDataless(_ url:URL)->Bool {
        var info=stat()
        let result=url.withUnsafeFileSystemRepresentation { name in
            guard let name else{return Int32(-1)}
            return lstat(name,&info)
        }
        return result==0 && (info.st_flags & UInt32(SF_DATALESS)) != 0
    }
    static func isLocal(_ url:URL)->Bool {
        if isDataless(url) {return false}
        var url=url
        url.removeCachedResourceValue(forKey:.ubiquitousItemDownloadingStatusKey)
        if let metadata=try? url.resourceValues(forKeys:[.ubiquitousItemDownloadingStatusKey]),
           metadata.ubiquitousItemDownloadingStatus == .notDownloaded {return false}
        return FileManager.default.fileExists(atPath:url.path)
    }
    @discardableResult static func requestDownload(_ url:URL)->Bool {
        return false
    }
    static func coordinated<T>(_ file:URL,_ read:(URL)throws->T) throws ->T {
        var issue:NSError?
        var value:Result<T,Error>?
        let coordinator=NSFileCoordinator()
        // An unresponsive provider cannot hold up every other document.
        // Cancelling a pending claim has no effect once access is granted.
        let timeout=DispatchWorkItem {coordinator.cancel()}
        DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+8,execute:timeout)
        defer {timeout.cancel()}
        coordinator.coordinate(readingItemAt:file,options:.withoutChanges,error:&issue) { local in
            timeout.cancel()
            value=Result{try Task.checkCancellation();return try read(local)}
        }
        if let issue {throw issue}
        guard let value else {throw CourseFailure("The file is still downloading.")}
        return try value.get()
    }
    static func digest(_ url:URL)throws->String {
        let handle=try FileHandle(forReadingFrom:url)
        defer {try? handle.close()}
        var hash=SHA256()
        while let piece=try handle.read(upToCount:256*1024),!piece.isEmpty {
            try Task.checkCancellation()
            hash.update(data:piece)
        }
        return hash.finalize().map{String(format:"%02x",$0)}.joined()
    }
    static func classify(_ file:Candidate)->String {
        if ["vtt","srt"].contains(file.ext) {return "Transcript"}
        if file.path.lowercased().contains("announcements-and-posts/"){return "Announcement"}
        if file.keyName.hasSuffix("_solns"){return "Solution"}
        if file.examMaterial {
            if file.keyName.contains("solns"){return "Solution"}
            return file.keyName.hasPrefix("test") ? "Test":"Exam"
        }
        let name=file.path.lowercased()
        for kind in ["Solution","Assignment","Tutorial","Exam","Lab","Syllabus","Transcript","Test","Lecture"] {
            if name.contains(kind.lowercased()){return kind}
        }
        return "Reading"
    }
    static func emit(_ file:Candidate,local:URL,kind:String,imageURL:URL,insert:(Passage)throws->Void)throws {
        if file.ext=="pdf" {
            guard let pdf=PDFDocument(url:local),!pdf.isLocked,pdf.pageCount>0 else{throw CourseFailure("Locked or unreadable PDF")}
            for i in 0..<pdf.pageCount {
                try Task.checkCancellation()
                try autoreleasepool {
                    guard let page=pdf.page(at:i) else{return}
                    var body=page.string?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
                    if body.count<20,let cg=page.thumbnail(of:CGSize(width:1100,height:1450),for:.cropBox).cgImage,
                       let ocr=try? CourseImport.ocr(cg,fast:true),ocr.count>body.count {body=ocr}
                    let location=(kind=="Lecture" ? "Slide ":"Page ")+String(i+1)
                    try insert(Passage(number:i+1,location:location,body:String(body.prefix(64_000))))
                }
            }
        } else if images.contains(file.ext) {
            guard let src=CGImageSourceCreateWithURL(local as CFURL,nil),
                  let cg=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1800,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) else {throw CourseFailure("Unreadable image")}
            let body=try CourseImport.ocr(cg,fast:true)
            let box=CGRect(x:0,y:0,width:cg.width,height:cg.height)
            let pdf=UIGraphicsPDFRenderer(bounds:box).pdfData { ctx in ctx.beginPage();UIImage(cgImage:cg).draw(in:box) }
            try pdf.write(to:imageURL,options:.atomic)
            try insert(Passage(number:1,location:kind=="Lecture" ? "Slide 1":"Page 1",body:body))
        } else {
            // Bounded chunks, including very large plain text files. Preserve
            // complete UTF-8 characters across reads.
            let source=try FileHandle(forReadingFrom:local)
            defer {try? source.close()}
            var carry=Data(),part=0,tail=""
            while true {
                try Task.checkCancellation()
                let piece=try source.read(upToCount:64*1024) ?? Data()
                var data=carry;data.append(piece);carry.removeAll(keepingCapacity:true)
                var decoded=String(data:data,encoding:.utf8)
                if decoded==nil && !piece.isEmpty {
                    for delta in 1...min(3,data.count) {
                        if let valid=String(data:data.dropLast(delta),encoding:.utf8) {decoded=valid;carry=Data(data.suffix(delta));break}
                    }
                }
                guard let decoded,!decoded.contains("\0") else{throw CourseFailure("Use UTF-8 text.")}
                var text=(tail+decoded)[...]
                while text.count>=1800 || (piece.isEmpty && !text.isEmpty) {
                    let chunk=text.prefix(1800)
                    var end=chunk.endIndex
                    if chunk.count==1800,let last=chunk.lastIndex(where:{$0.isWhitespace}),chunk.distance(from:chunk.startIndex,to:last)>1000 {end=chunk.index(after:last)}
                    let body=String(text[..<end]).trimmingCharacters(in:.whitespacesAndNewlines)
                    if !body.isEmpty {part+=1;try insert(Passage(location:"Part \(part)",body:body))}
                    text=text[end...]
                }
                tail=String(text)
                if piece.isEmpty {break}
            }
        }
    }
}

extension FolderScanner {
    private struct Work {
        let file:Candidate
        let digest:String?
    }
    static func scan(_ access:FolderAccess,link:FolderLink,core:Bool,previous:[CourseFile],directory:URL,
                     fetch:Int=0, checkpoint:(@Sendable (Report)->Void)?=nil,
                     progress:@escaping @Sendable (String)->Void)throws->Report {
        let db=try FolderDatabase(link.database(in:directory),writing:true)
        var report=Report(link:link)
        report.link.skipped=0;report.link.unavailable=0;report.link.issues=[];report.link.verified=[:]
        report.link.waiting=[];report.link.pathsByKey=[:]
        report.link.accessIssue=nil;report.link.paused=false
        let candidates=try enumerate(root:access.url,core:core,report:&report)
        let originals=previous.filter{$0.linked==nil || !$0.segments.isEmpty}
        let base=Dictionary(originals.map{($0.key,$0)},uniquingKeysWith:{a,_ in a})
        let prior=Dictionary(previous.compactMap{ d in d.linked.map{($0.path,d)} },uniquingKeysWith:{a,_ in a})
        let prepared=core ? fingerprints.filter{base[$0.key] != nil}:[:]
        var seen=Set(prepared.values).union(originals.map(\.key))
        var covered=0,matched=Set<String>()
        let manager=FileManager.default
        let imageDirectory=directory.appendingPathComponent("Folder previews",isDirectory:true)
        try manager.createDirectory(at:imageDirectory,withIntermediateDirectories:true)
        var pending=[Work]()
        var attempted=0
        func retain(_ file:Candidate) {
            if let old=prior[file.path],let row=old.linked,seen.insert(row.digest).inserted {
                report.documents.append(old);matched.insert(file.path)
            }
        }
        func useCached(_ old:CourseFile,_ file:Candidate) throws {
            guard let row=old.linked,seen.insert(row.digest).inserted else{report.link.skipped+=1;return}
            var source=old
            // Build 2 used raw file stems for previously unseen exam files.
            // Rename the row in place without changing any saved citation IDs.
            if file.examMaterial && (old.title != file.displayTitle || old.kind != classify(file)) {
                source.title=file.displayTitle
                source.kind=classify(file)
                try db.setTitle(source.title,version:row.version)
                report.changed+=1
            }
            report.documents.append(source);matched.insert(file.path)
        }
        func makeDocument(_ file:Candidate,digest:String,pages:Int)->CourseFile {
            let seed=file.seedKey,known=core && fingerprints[seed] != nil
            let old=prior[file.path]
            let key=known ? seed:(old?.key ?? CourseImport.key(Data((link.id.uuidString+"/"+file.path).utf8)))
            let kind=known ? (base[key]?.kind ?? classify(file)):classify(file)
            var doc=base[key] ?? CourseFile(key:key,title:file.displayTitle,kind:kind,segments:[],hasPDF:images.contains(file.ext) || file.ext=="pdf")
            doc.removed=old?.removed ?? doc.removed
            doc.linked=LinkedFile(path:file.path,bytes:file.bytes,modified:file.modified,digest:digest,pages:pages)
            return doc
        }
        // First compare metadata. Only local files that really need work are
        // eligible for the progress count. A cloud placeholder never opens a
        // blocking coordinated read, and a previous index stays searchable.
        for file in candidates {
            try Task.checkCancellation()
            let seed=file.seedKey
            if core && fingerprints[seed] != nil {report.link.pathsByKey?[seed]=file.path}
            let stamp=file.modified.map{FolderLink.Stamp(bytes:file.bytes,modified:$0)}
            if let stamp,prepared[seed] != nil,link.verified?[seed]==stamp {
                report.link.verified?[seed]=stamp;covered+=1;continue
            }
            if let old=prior[file.path],let row=old.linked,row.bytes==file.bytes,row.modified==file.modified,row.modified != nil,
               db.contains(row.version),old.hasPDF != true || row.inPlace || manager.fileExists(atPath:old.preview(in:directory).path) {
                try useCached(old,file);continue
            }
            let cached=db.cached(path:file.path,bytes:file.bytes,modified:file.modified)
            if let cached {
                if prepared[seed]==cached.digest {covered+=1;report.link.verified?[seed]=stamp;continue}
                if seen.contains(cached.digest) {report.link.skipped+=1;continue}
                let doc=makeDocument(file,digest:cached.digest,pages:cached.pages)
                if let row=doc.linked,cached.pages>0,db.contains(row.version),
                   doc.hasPDF != true || row.inPlace || manager.fileExists(atPath:doc.preview(in:directory).path) {
                    try useCached(doc,file)
                    report.resumed+=1
                    continue
                }
            }
            guard !file.placeholder,isLocal(file.url) else {
                if prepared[seed] != nil {covered+=1;continue}
                retain(file)
                report.link.waiting?.append(file.path)
                if attempted<fetch || (fetch<0 && file.examMaterial && attempted<6) {
                    attempted+=1
                    if requestDownload(file.url) {report.downloadsRequested+=1}
                }
                continue
            }
            pending.append(Work(file:file,digest:cached?.digest))
        }
        var lastUpdate=Date.distantPast
        for (i,work) in pending.enumerated() {
            if Task.isCancelled {report.incomplete=true;break}
            let file=work.file
            if Date().timeIntervalSince(lastUpdate)>0.35 {
                progress("Checking changes · \(file.url.lastPathComponent)")
                lastUpdate=Date()
            }
            let seed=file.seedKey
            let stamp=file.modified.map{FolderLink.Stamp(bytes:file.bytes,modified:$0)}
            do {
                try autoreleasepool {
                    try coordinated(file.url) { local in
                        let digest=try work.digest ?? digest(local)
                        report.readCount+=1
                        if prepared[seed]==digest || seen.contains(digest) {
                            if prepared[seed]==digest {covered+=1;report.link.verified?[seed]=stamp}
                            else {report.link.skipped+=1}
                            if work.digest==nil {try db.remember(path:file.path,bytes:file.bytes,modified:file.modified,digest:digest,pages:0)}
                            return
                        }
                        var doc=makeDocument(file,digest:digest,pages:0)
                        guard let version=doc.linked?.version else{return}
                        let image=doc.preview(in:directory)
                        // Some providers update file dates during a download.
                        // A matching digest means the extracted pages are
                        // still valid, even if the metadata changed.
                        if let old=prior[file.path],let row=old.linked,row.version==version,db.contains(version),
                           old.hasPDF != true || row.inPlace || manager.fileExists(atPath:image.path) {
                            var current=old
                            current.linked=LinkedFile(path:file.path,bytes:file.bytes,modified:file.modified,digest:digest,pages:row.pages)
                            try db.remember(path:file.path,bytes:file.bytes,modified:file.modified,digest:digest,pages:row.pages)
                            try useCached(current,file)
                            report.resumed+=1
                            report.changed+=1
                            return
                        }
                        let count=try db.add(version,title:doc.title) { insert in
                            try emit(file,local:local,kind:doc.kind,imageURL:image,insert:insert)
                        }
                        try db.remember(path:file.path,bytes:file.bytes,modified:file.modified,digest:digest,pages:count)
                        doc.linked=LinkedFile(path:file.path,bytes:file.bytes,modified:file.modified,digest:digest,pages:count)
                        seen.insert(digest)
                        report.documents.append(doc);matched.insert(file.path)
                        report.changed+=1
                    }
                }
            } catch is CancellationError {report.incomplete=true;break}
            catch {
                if !isLocal(file.url) {report.link.waiting?.append(file.path)}
                else {report.warning(file.path,error.localizedDescription)}
                retain(file)
            }
            if file.examMaterial, i+1<pending.count,!pending[i+1].file.examMaterial,report.changed>0 {
                checkpoint?(report)
            }
        }
        if report.incomplete {
            for (path,old) in prior where !matched.contains(path) {
                if let row=old.linked,seen.insert(row.digest).inserted {report.documents.append(old)}
            }
        }
        report.link.count=report.documents.count+covered
        report.link.lastChecked=Date()
        report.link.initialScan=false
        return report
    }
}

extension FolderScanner {
    static let packRevision:String = {
        guard let url=Bundle.main.url(forResource:"Harbor",withExtension:"sha256",subdirectory:"Core") else{return ""}
        return (try? String(contentsOf:url,encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)) ?? ""
    }()
    struct PackageState:Sendable {
        var stamp:FolderLink.Stamp?
        var read=false
        var requested=false
        var issue:String?
    }
    static func packageState(at url:URL,previous:FolderLink,current:Bool,request:Bool)->PackageState {
        guard !current else{return PackageState()}
        var url=url
        url.removeAllCachedResourceValues()
        let legacy=url.deletingLastPathComponent().appendingPathComponent("."+url.lastPathComponent+".icloud")
        let fm=FileManager.default
        guard fm.fileExists(atPath:url.path) || fm.fileExists(atPath:legacy.path) else{return PackageState()}
        guard isLocal(url) else {
            return PackageState(requested:request && requestDownload(url),issue:"Download Harbor.sidenotecourse in Files to use the prepared library.")
        }
        guard let values=try? url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey,.isSymbolicLinkKey,.isRegularFileKey]),values.isRegularFile==true,values.isSymbolicLink != true else {
            return PackageState(issue:"The prepared library is unavailable. Sidenote can still read the original course folder.")
        }
        let stamp=FolderLink.Stamp(bytes:values.fileSize ?? -1,modified:values.contentModificationDate ?? .distantPast)
        if previous.packageRevision==packRevision && previous.packageStamp==stamp {return PackageState(stamp:stamp,issue:previous.packProblem)}
        return PackageState(stamp:stamp,read:true)
    }
}
