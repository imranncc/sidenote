import Foundation
import JavaScriptCore

struct CourseHit: Identifiable,Hashable,Sendable {
    let title,section,excerpt,kind,href,fullText:String
    var pdf:URL?
    var number:Int?
    var id:String {href+"|"+section}
    var document:String {String(href.split(separator:"#").first ?? "")}
}
@MainActor final class CourseIndex {
    private var lookup:JSValue?
    private var db:FolderDatabase?
    private var access:FolderAccess?
    private var linked:[String:CourseFile]=[:]
    private var lookupByKey:[String:CourseFile]=[:]
    private var directory:URL = .documentsDirectory
    private var linkedPassages=0
    private var results:[String:CourseHit]=[:]
    private(set) var documents:[CourseFile]=[]
    func pictureURL(_ id:UUID)->URL {directory.appendingPathComponent("Media/"+id.uuidString+".jpg")}
    var sourceCount:Int {documents.count}
    var passageCount:Int {results.count + linkedPassages}
    var ready:Bool {lookup != nil}
    init(files:[CourseFile]=[],folder:URL = .documentsDirectory,core:Bool=false,link:FolderLink?=nil) {
        documents=files
        directory=folder
        if let link {
            access=try? FolderAccess(link)
            db=try? FolderDatabase(link.database(in:folder),writing:false)
        }
        guard let js=JSContext(),let url=Bundle.main.url(forResource:"search",withExtension:"js",subdirectory:"Core"),let script=try? String(contentsOf:url,encoding:.utf8) else {return}
        var docs:[[Any]]=[]
        for doc in files {
            if let row=doc.linked {
                linked[row.version]=doc
                lookupByKey[doc.url]=doc
                linkedPassages+=row.pages
                continue
            }
            // Prefer the offline package. An indexed document whose copy is
            // missing can still open the original in the connected folder.
            var original: URL?
            if doc.hasPDF == true {
                let copy = doc.pdf(in: folder)
                if FileManager.default.fileExists(atPath: copy.path) { original = copy }
                else if let relative = link?.pathsByKey?[doc.key] { original = access?.item(relative) }
            }
            var sections:[[Any]]=[]
            for s in doc.segments {
                let location:Any = (s.number as Any?) ?? s.location
                sections.append([location,s.body])
                let href=doc.url+(s.number.map{"#page="+String($0)} ?? "")
                let section=s.number.map{(doc.kind=="Lecture" ? "Slide ":"Page ")+String($0)} ?? s.location
                let hit=CourseHit(title:doc.title,section:section,excerpt:String(s.body.prefix(285)),kind:doc.kind,href:href,fullText:s.body,pdf:original,number:s.number)
                results[hit.id]=hit
            }
            docs.append([doc.kind,doc.title,doc.url,sections])
        }
        // Data crosses the JS bridge as a value. Never evaluate text supplied by a course.
        js.evaluateScript("globalThis.window = globalThis")
        js.setObject(docs,forKeyedSubscript:"courseDocs" as NSString)
        js.setObject(core,forKeyedSubscript:"isHarbor" as NSString)
        js.evaluateScript(script)
        if js.exception==nil {lookup=js.objectForKeyedSubscript("courseSearch")}
    }
    private func makeHit(_ match:FolderDatabase.Match)->CourseHit? {
        guard let doc=linked[match.version],let row=doc.linked else{return nil}
        let part=match.part,href=doc.url+(part.number.map{"#page="+String($0)} ?? "")
        var pdf:URL?
        if doc.hasPDF==true {
            pdf=row.inPlace ? access?.item(row.path):doc.preview(in:directory)
        }
        return CourseHit(title:doc.title,section:part.location,excerpt:match.snippet,kind:doc.kind,
                         href:href,fullText:part.body,pdf:pdf,number:part.number)
    }
    func hit(_ id:String)->CourseHit? {
        if id.hasPrefix("workbook/") {
            let parts=id.split(separator:"/")
            guard parts.count==3,parts[1].count==64,parts[1].allSatisfy(\.isHexDigit),let n=Int(parts[2]), (1...800).contains(n) else{return nil}
            let url=directory.appendingPathComponent("Workbooks/"+parts[1]+".pdf")
            guard FileManager.default.fileExists(atPath:url.path) else{return nil}
            return CourseHit(title:"Workbook",section:"Page "+String(n),excerpt:"",kind:"Workbook",href:id,fullText:"",pdf:url,number:n)
        }
        if id.hasPrefix("marked/"),let uuid=UUID(uuidString:String(id.dropFirst("marked/".count))) {
            let file=directory.appendingPathComponent("Marked pages").appendingPathComponent(uuid.uuidString+".pdf")
            guard FileManager.default.fileExists(atPath:file.path) else{return nil}
            return CourseHit(title:"Annotated page",section:"Page 1",excerpt:"",kind:"Notebook",href:id,fullText:"",pdf:file,number:1)
        }
        if id.hasPrefix("../../"), let end=id.firstIndex(where:{$0=="#" || $0=="|"}) {
            let key=CourseImport.key(Data(id[..<end].utf8))
            return hit("source/"+key+id[end...])
        }
        if let hit=results[id] {return hit}
        guard let bar=id.firstIndex(of:"|"),let root=id[..<bar].split(separator:"#").first,
              let row=lookupByKey[String(root)]?.linked,
              let part=db?.parts(row.version,location:String(id[id.index(after:bar)...])).first,
              let hit=makeHit(part),hit.id==id else{return nil}
        return hit
    }
    func reference(_ title:String,_ section:String)->CourseHit? {
        if let hit=results.values.first(where:{$0.title==title && $0.section==section}) {return hit}
        guard let row=linked.values.first(where:{$0.title==title})?.linked,
              let part=db?.parts(row.version,location:section).first else{return nil}
        return makeHit(part)
    }
    /// A library selection opens the file at a real page. In particular, avoid
    /// materializing hundreds of full-text rows just to find page one of a PDF.
    func firstPassage(_ file: CourseFile) -> CourseHit? {
        if file.hasPDF == true {
            let first = file.segments.first?.number ?? 1
            if let page = page(first, in: file) { return page }
        }
        if let first = file.segments.first {
            return hit(file.url + "|" + first.location)
        }
        if file.linked != nil { return hit(file.url + "|Part 1") }
        return nil
    }

    func page(_ number: Int, in file: CourseFile) -> CourseHit? {
        guard number > 0, file.hasPDF == true else { return nil }
        let section = (file.kind == "Lecture" ? "Slide " : "Page ") + String(number)
        return hit(file.url + "#page=" + String(number) + "|" + section)
    }

    func passages(_ file:CourseFile)->[CourseHit] {
        if let row=file.linked {return db?.parts(row.version).compactMap(makeHit) ?? []}
        return file.segments.compactMap{ s in
            let section=s.number.map{(file.kind=="Lecture" ? "Slide ":"Page ")+String($0)} ?? s.location
            return hit(file.url + (s.number.map{"#page="+String($0)} ?? "")+"|"+section)
        }
    }
    /// An announcement and a PDF can have the same name. When the student
    /// actually names the handout, make its original a tappable reference.
    /// Compare whole words so "Assignment 1" never matches "Dock readings".
    func namedOriginals(_ question:String, matching hits:[CourseHit]) -> [CourseHit] {
        func words(_ value:String) -> [String] {
            value.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        let phrase = " " + words(String(question.prefix(1200))).joined(separator:" ") + " "
        var names = [(CourseFile,String)]()
        for file in documents where file.hasPDF == true {
            let parts = words(file.title)
            guard parts.count > 1 else {continue}
            let name = parts.joined(separator:" ")
            if phrase.contains(" "+name+" "){names.append((file,name))}
        }
        let requested = question.lowercased().firstMatch(of: #/\b(?:page|slide)\s*(\d{1,4})\b/#).flatMap {Int($0.1)}
        // A longer title, e.g. "Assignment 1 Solutions", is more specific.
        var used = [String](), originals = [CourseHit]()
        for (doc,name) in names.sorted(by:{$0.1.count > $1.1.count}) {
            guard !used.contains(where:{(" "+$0+" ").contains(" "+name+" ")}) else {continue}
            let direct = requested.flatMap {page($0,in:doc)}
            if let hit = direct ?? hits.first(where:{$0.document == doc.url}) ?? firstPassage(doc) {
                originals.append(hit)
                used.append(name)
            }
            if originals.count>=3 {break}
        }
        return originals
    }
    func search(_ query:String,topic:String="",limit:Int=6)->[CourseHit] {
        guard !query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,limit>0 else{return []}
        let raw=lookup?.call(withArguments:[query,limit,["topic":topic]])?.toArray() as? [[String:String]] ?? []
        var ranked:[CourseHit]=raw.compactMap{ m in
            guard let href=m["href"],let section=m["section"],let h=hit(href+"|"+section) else{return nil}
            return CourseHit(title:h.title,section:h.section,excerpt:m["excerpt"] ?? h.excerpt,kind:h.kind,href:h.href,fullText:h.fullText,pdf:h.pdf,number:h.number)
        }
        guard !linked.isEmpty,let db else{return ranked}
        // Keep the best match from the prepared course, then interleave the
        // live folder so a newly-added handout can be used on the next turn.
        var position=ranked.isEmpty ? 0:1
        var seen=[String:Int]()
        for result in db.search(query,limit:limit) {
            guard position<limit,let item=makeHit(result),seen[result.version,default:0]<3 else{continue}
            seen[result.version,default:0]+=1
            ranked.insert(item,at:min(position,ranked.count))
            position=min(ranked.count,position+2)
        }
        return Array(ranked.prefix(limit))
    }
}
