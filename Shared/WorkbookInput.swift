import Foundation
import PDFKit
/// The original PDF, question context and drawings have distinct lifetimes.
/// Paper identity follows its bytes, never the name supplied by Files.
struct WorkbookInput: Sendable {
    let hash: String
    let title: String
    let count: Int
    let text: [String]
    let source: URL
    let brief: WorkbookBrief?

    static func read(_ url: URL, limit: Int) throws -> Data {
        let scoped=url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var problem:NSError?
        var result:Result<Data,Error>?
        NSFileCoordinator().coordinate(readingItemAt:url,options:.withoutChanges,error:&problem) { file in
            result=Result {
                guard let bytes=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize, bytes>0, bytes<=limit
                else { throw CourseFailure("This file is empty or too large. Split it into smaller workbooks.") }
                let data=try Data(contentsOf:file,options:.mappedIfSafe)
                guard data.count<=limit else {throw CourseFailure("This file is too large.")}
                return data
            }
        }
        if let problem {throw problem}
        guard let result else {throw CourseFailure("Wait for this document to download in Files.")}
        return try result.get()
    }
    static func prepare(pdf:URL?, package:Data?, directory:URL, course:String, title:String, sourceTitle:String?) throws -> Self {
        var brief:WorkbookBrief?, raw:Data?
        if let package {
            let payload=try WorkbookBrief.decode(package)
            let b=payload.brief
            guard [course,title].contains(where:{$0.localizedCaseInsensitiveCompare(b.course) == .orderedSame}) else {
                throw CourseFailure("This workbook belongs to \(b.course). Open that course before importing it.")
            }
            brief=b
            raw=payload.pdf
            if raw != nil && pdf != nil {throw CourseFailure("This workbook includes its PDF. Open the .sidenote file on its own.")}
        }
        if let pdf {raw=try read(pdf,limit:125_000_000)}
        if raw == nil,let b=brief {
            let existing=directory.appendingPathComponent("Workbooks/"+b.pdfSHA256+".pdf")
            guard b.pdfSHA256.count==64,b.pdfSHA256.allSatisfy(\.isHexDigit),FileManager.default.fileExists(atPath:existing.path) else {
                throw CourseFailure("Select this .sidenote file and its matching PDF together, or open the PDF first.")
            }
            raw=try read(existing,limit:WorkbookBrief.pdfLimit)
        }
        guard let raw,let doc=PDFDocument(data:raw), !doc.isLocked, (1...800).contains(doc.pageCount) else {
            throw CourseFailure("Choose an unlocked PDF containing 1 to 800 pages.")
        }
        if let brief {try brief.validate(pdf:raw)}
        let dir=directory.appendingPathComponent("Workbooks",isDirectory:true)
        let key=CourseImport.key(raw)
        let dest=dir.appendingPathComponent(key+".pdf")
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        if !FileManager.default.fileExists(atPath:dest.path) || (try? Data(contentsOf:dest,options:.mappedIfSafe)).map(CourseImport.key) != key {
            try raw.write(to:dest,options:.atomic)
        }
        let label=pdf?.deletingPathExtension().lastPathComponent.replacingOccurrences(of:"_",with:" ")
        let name=brief?.title ?? sourceTitle ?? label ?? "Workbook"
        var text:[String]=[]
        for i in 0..<doc.pageCount {
            try Task.checkCancellation()
            let body:String=try autoreleasepool {
                guard let sheet=doc.page(at:i) else {throw CourseFailure("Page \(i+1) could not be read.")}
                // A scanned sheet is still fully writable and is sent as an image.
                return String((sheet.string ?? "").prefix(12000))
            }
            text.append(body)
        }
        if let brief {
            let stored=dir.appendingPathComponent(key+".json")
            let bytes=try JSONEncoder().encode(brief)
            if let old=try? Data(contentsOf:stored),let saved=try? JSONDecoder().decode(WorkbookBrief.self,from:old),saved.id != brief.id {
                throw CourseFailure("This PDF already has a different study plan. Keep the original workbook ID when revising it.")
            }
            try bytes.write(to:stored,options:.atomic)
        }
        return WorkbookInput(hash:key,title:String(name.prefix(154)),count:doc.pageCount,text:text,source:dest,brief:brief)
    }
}
