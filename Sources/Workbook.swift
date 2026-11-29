import Foundation
import PDFKit
import PencilKit
import SwiftUI
extension Notebook {
    var workbookIndices:[Int] {
        guard let key=page.workbookID else{return []}
        return pages.indices.filter {pages[$0].workbookID==key && pages[$0].archived != true}
    }
    var place:Int { workbookIndices.firstIndex(of:active) ?? 0 }
    var problemNumber:Int? {page.originalNumber ?? page.workingFor}
    var workbookProblem:WorkbookBrief.Page? {problemNumber.flatMap{brief?.page($0)}}
    var activeWorkbookPages:[NotePage] {workbookIndices.map{pages[$0]}}
    func turn(_ delta:Int){
        let group=workbookIndices,next=place+delta
        guard group.indices.contains(next) else{return}
        open(group[next])
    }
    func insertWorkingPage(){
        guard let id=page.workbookID,!locked else{return}
        let ordinal=workbookIndices.filter{pages[$0].originalNumber==nil}.count+1
        let next=NotePage(title:"Working \(ordinal)",ruling:"Dots",pin:page.pin,section:page.workbookName,workbookID:id,workbookName:page.workbookName,workingFor:problemNumber)
        pages.insert(next,at:active+1)
        open(active+1)
    }
    func reloadWorkbook() {
        guard let hash=page.workbookID else{brief=nil;return}
        if brief?.pdfSHA256==hash {return}
        guard hash.count==64,hash.allSatisfy(\.isHexDigit),
              let data=try? Data(contentsOf:directory.appendingPathComponent("Workbooks/"+hash+".json")),
              let b=try? JSONDecoder().decode(WorkbookBrief.self,from:data), b.pdfSHA256==hash else {brief=nil;return}
        brief=b
    }
    /// Trusted device transfer into the course's private Application Support folder.
    /// Use the regular validator and PDF identity so retrying cannot duplicate pages.
    func openIncomingWorkbook() async {
        let dir=directory, course=courseID, name=courseTitle
        let file=dir.appendingPathComponent("Incoming.sidenote")
        guard !locked,!importing,FileManager.default.fileExists(atPath:file.path) else{return}
        importing=true;importStatus="Opening workbook…"
        defer {importing=false}
        do {
            let ready=try await Task.detached(priority:.userInitiated) {
                let package=try WorkbookInput.read(file,limit:WorkbookBrief.limit)
                return try WorkbookInput.prepare(pdf:nil,package:package,directory:dir,course:course,title:name,sourceTitle:nil)
            }.value
            guard !Task.isCancelled,courseID==course,!locked else{return}
            try installWorkbook(ready,source:nil)
            let saved=try JSONDecoder().decode(Archive.self,from:Data(contentsOf:dir.appendingPathComponent("notebook.json")))
            guard saved.pages.filter({$0.workbookID==ready.hash && $0.originalNumber != nil}).count==ready.count else {
                throw CourseFailure("The full revision could not be verified. The earlier workbook was kept.")
            }
            // A replacement request can only be staged in app-private storage.
            // A workbook from Files never chooses which existing notes to archive.
            let manifest=dir.appendingPathComponent("ReplaceWorkbook.json")
            if let raw=try? Data(contentsOf:manifest),
               let request=try? JSONDecoder().decode([String:String].self,from:raw),
               request["new"]==ready.hash,let old=request["old"],old != ready.hash,
               old.count==64,old.allSatisfy(\.isHexDigit),pages.contains(where:{$0.workbookID==old}) {
                var copy=pages
                for i in copy.indices where copy[i].workbookID==old {copy[i].archived=true}
                try JSONEncoder().encode(Archive(pages:copy,active:active)).write(to:dir.appendingPathComponent("notebook.json"),options:.atomic)
                pages=copy
                var updated=files
                for i in updated.indices where updated[i].key==old && updated[i].kind=="Workbook" {updated[i].removed=true}
                try commitFiles(updated)
                try FileManager.default.removeItem(at:manifest)
                notice="Updated workbook · Your earlier pages are in Archived"
            }
            try FileManager.default.removeItem(at:file)
        } catch {self.error=error.localizedDescription}
    }

    func openWorkbook(pdf:URL?,package:Data?=nil,source:CourseHit?=nil) {
        guard pdf.map(permitsFixture) ?? true else {error="Use only the bundled Harbor exercise.";return}
        guard !locked,!importing else {error="Finish the current import before opening another workbook.";return}
        endFolderScan()
        let current=courseID,dir=directory,name=courseTitle
        let access=pdf?.startAccessingSecurityScopedResource() == true
        let retainedIndex=index
        importing=true;importStatus="Opening workbook…"
        Task {
            defer {if access {pdf?.stopAccessingSecurityScopedResource()};withExtendedLifetime(retainedIndex){};importing=false}
            do {
                let ready=try await Task.detached(priority:.userInitiated) {
                    try WorkbookInput.prepare(pdf:pdf,package:package,directory:dir,course:current,title:name,sourceTitle:source?.title)
                }.value
                guard !locked,courseID==current else{throw CourseFailure("Return to \(name) to open that workbook.")}
                try installWorkbook(ready,source:source)
            } catch {self.error=error.localizedDescription}
        }
    }
    private func installWorkbook(_ info:WorkbookInput,source:CourseHit?)throws {
        let key=info.hash
        let matching=pages.indices.filter{pages[$0].workbookID==key}
        let title=info.brief?.title ?? matching.first.flatMap{pages[$0].workbookName} ?? info.title
        let doc=source.flatMap{hit in files.first{$0.url==hit.document}}
        // Workbooks have an independent, immutable original. Excluding a reading
        // or disconnecting its source folder cannot erase the student's paper.
        if source==nil && !files.contains(where:{$0.key==key || $0.linked?.digest==key}){
            let segments=info.text.enumerated().map{Passage(number:$0.offset+1,location:"Page \($0.offset+1)",body:$0.element)}
            let file=CourseFile(key:key,title:title,kind:"Workbook",segments:segments,hasPDF:true)
            let target=file.pdf(in:directory)
            if !FileManager.default.fileExists(atPath:target.path){
                do {try FileManager.default.linkItem(at:info.source,to:target)}
                catch {try FileManager.default.copyItem(at:info.source,to:target)}
            }
            try commitFiles(files+[file])
        }
        let underlying=doc ?? files.first{$0.key==key || $0.linked?.digest==key}
        if matching.isEmpty {
            for n in 1...info.count {
                let hit=underlying.flatMap{index.page(n,in:$0)}
                let annotation="workbook/"+key+"/"+String(n)
                let name=title+" · Page "+String(n)
                // Adopt a matching earlier annotation without rewriting that page's ink.
                // Never replace a frozen linked-file sheet whose original may have changed.
                if let hit, let j=pages.firstIndex(where:{$0.annotation==hit.id && $0.workbookID==nil && $0.archived != true}){
                    pages[j].workbookID=key;pages[j].workbookName=title;pages[j].originalNumber=n
                    pages[j].annotation=annotation;pages[j].printedText=info.text[n-1]
                }else{
                    pages.append(NotePage(title:name,ruling:"Plain",pin:hit?.id,annotation:annotation,section:"Workbook",workbookID:key,workbookName:title,originalNumber:n,printedText:info.text[n-1]))
                }
            }
        }else if info.brief != nil {
            for j in matching {
                if let old=pages[j].workbookName,let number=pages[j].originalNumber,
                   pages[j].title==old+" · Page \(number)" {pages[j].title=title+" · Page \(number)"}
                pages[j].workbookName=title
            }
        }
        if let b=info.brief {brief=b}
        guard let j=Resume.index(pages,key,source?.number) else {
            throw CourseFailure("This workbook is archived. Restore a page from Archived.")
        }
        activeSheet=nil
        if active != j {open(j)} else {reloadWorkbook()}
        pages[active].openedAt=Date();saveBook()
        workbookOpened=UUID()
        if !matching.isEmpty {notice=info.brief==nil ? "Resumed your workbook" : "Course notes linked · Your work is preserved"}
    }

    func importLesson(_ url:URL,alongside pdf:URL?=nil) {
        guard permitsFixture(url) && (pdf.map(permitsFixture) ?? true) else {error="Use only the bundled Harbor exercise.";return}
        guard !locked, !importing else {error="Wait for the current import to finish.";return}
        let course=courseID
        let scoped=url.startAccessingSecurityScopedResource(),other=pdf?.startAccessingSecurityScopedResource()==true
        importing=true;importStatus="Reading study material…"
        Task {
            defer {if scoped{url.stopAccessingSecurityScopedResource()};if other{pdf?.stopAccessingSecurityScopedResource()}}
            do {
                let data=try await Task.detached(priority:.userInitiated) {try WorkbookInput.read(url,limit:WorkbookBrief.limit)}.value
                importing=false
                guard course==courseID else {throw CourseFailure("Open this file in the course you selected.")}
                if WorkbookBrief.isWorkbook(data) {openWorkbook(pdf:pdf,package:data)}
                else if pdf != nil {throw CourseFailure("Choose a PDF and its matching workbook notes. Open legacy study plans separately.")}
                else {installLegacyLesson(url)}
            }catch {importing=false;self.error=error.localizedDescription}
        }
    }
}

