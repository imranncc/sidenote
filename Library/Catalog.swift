import Foundation
// Group whole documents for browsing. Passage ranking still drives the tutor
// and supplies the best opening position for a search inside a document.
enum LibraryGroup: String, CaseIterable, Identifiable {
    case all = "All", assignments = "Assignments", exams = "Exams & tests"
    case lectures = "Lectures", pdf = "PDFs", solutions = "Solutions", labs = "Labs"
    case examples = "Examples", outline = "Course information", announcements = "Announcements"
    case transcripts = "Transcripts", readings = "Readings & notes", project = "Project files"
    case excluded = "Excluded"
    var id: String { rawValue }
}

struct LibraryItem: Identifiable {
    let file: CourseFile
    let group: LibraryGroup
    let title: String
    let isPDF: Bool
    let isSolution: Bool
    var id: String { file.id }

    init(_ file: CourseFile, core: Bool) {
        self.file = file
        let path = file.linked?.path.lowercased() ?? ""
        let stem = file.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = stem.lowercased()
        isPDF = file.hasPDF == true && (path.isEmpty || path.hasSuffix(".pdf"))
        isSolution = file.kind != "Announcement" && (file.kind == "Solution" || lower.hasSuffix(" solns") || lower.hasSuffix(" solutions"))
        let components = path.split(separator: "/")
        let loose = file.linked != nil && file.segments.isEmpty
        // A small number of technical filenames appear when the course folder
        // is linked without the prepared package. Leave other titles intact.
        let knownTitle: String?
        if let match = lower.wholeMatch(of: #/assignment[ _-]?([0-9]+)(?:[ _-](solns|solutions))?/#) {
            knownTitle = "Assignment \(match.1)" + (match.2 == nil ? "" : " Solutions")
        } else if let match = lower.wholeMatch(of: #/test[ _-]?([0-9]+)([ _-]sample[ _-](?:qs|questions))?([ _-](?:solns|solutions))?/#) {
            knownTitle = "Test \(match.1)" + (match.2 == nil ? "" : " Sample Questions") + (match.3 == nil ? "" : " Solutions")
        } else if lower == "exam sample qs" { knownTitle = "Exam Sample Questions" }
        else { knownTitle = nil }
        title = core && file.kind != "Announcement" ? knownTitle ?? stem : stem
        if core && loose && (
            (components.first == "test-exam-materials" && (components.count > 2 || !isPDF)) ||
            ["prediction-audit", "final-forecast", "prep-history", "reference-images", "scripts", "verification", "generated"].contains(where: components.contains) ||
            path.hasSuffix(".tex") || path.hasSuffix(".csv") ||
            ((components.first == "assignments" || components.first == "labs") && !isPDF)
        ) { group = .project; return }
        if file.kind == "Announcement" { group = .announcements; return }
        if ["Exam","Test","Midterm"].contains(file.kind)
            || lower.contains(#/\b(?:final exam|midterm|sample exam|exam sample|test\s*[0-9]+)/#)
            || (components.first == "test-exam-materials" && components.count == 2 && isPDF) {
            group = .exams; return
        }
        if isSolution { group = .solutions; return }
        switch file.kind {
        case "Assignment": group = .assignments
        case "Lecture": group = .lectures
        case "Lab": group = .labs
        case "Example", "Tutorial": group = .examples
        case "Outline", "Syllabus": group = .outline
        case "Transcript": group = .transcripts
        default: group = .readings
        }
    }

    func matches(_ filter: LibraryGroup) -> Bool {
        if filter == .excluded { return file.removed == true }
        guard file.removed != true else { return false }
        switch filter {
        case .all: return true
        case .pdf: return isPDF
        case .solutions: return isSolution
        default: return group == filter
        }
    }
}

struct LibraryMatch: Identifiable {
    let item: LibraryItem
    let target: CourseHit?
    var id: String { item.id }
}


@MainActor enum LibrarySearch {
    static func find(_ phrase:String, catalog:[LibraryItem], index:CourseIndex) -> [LibraryMatch] {
        guard !phrase.isEmpty else { return [] }
        let needle = phrase.lowercased()
        // “Scheduling Algorithms slide 32” jumps straight to that source page.
        let marker = needle.firstMatch(of: #/\b(?:page|slide|p\.?)\s*(\d{1,5})\s*$/#)
        let requestedPage = marker.flatMap { Int($0.1) }
        let words = marker.map { String(needle[..<$0.range.lowerBound]).trimmingCharacters(in: .whitespaces) } ?? needle
        let indexed = index.search(words, limit: 120)
        var seen = Set<String>()
        var titles = [LibraryMatch](), exact = [LibraryMatch](), body = [LibraryMatch]()
        var files: [String: LibraryItem] = [:]
        for item in catalog where item.file.removed != true {
            files[item.file.url] = item
            let title = item.title.lowercased()
            let isTitleMatch = !words.isEmpty && (title.contains(words) || item.file.title.localizedCaseInsensitiveContains(words))
            guard isTitleMatch || (words.isEmpty && requestedPage != nil) else { continue }
            let page = requestedPage.flatMap { index.page($0, in: item.file) }
            if requestedPage != nil && page == nil { continue }
            let match = LibraryMatch(item: item, target: page)
            if title == words { exact.append(match) } else { titles.append(match) }
            seen.insert(item.id)
        }
        for hit in indexed {
            guard let item = files[hit.document], seen.insert(item.id).inserted else { continue }
            let target = requestedPage.flatMap { index.page($0, in: item.file) }
            if requestedPage != nil && target == nil { continue }
            body.append(LibraryMatch(item: item, target: target ?? hit))
        }
        return exact + titles + body
    }
}
