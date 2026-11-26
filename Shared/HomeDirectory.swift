import Foundation
/// Home only needs a page directory. Inactive notebooks can contain long tutor
/// transcripts and image attachments, so skip those fields and their source indexes.
struct HomePage: Identifiable, Decodable, Sendable {
    let id: UUID
    let title: String
    let section: String?
    let openedAt: Date?
    let starred: Bool?
    let archived: Bool?
    let exercise: Bool
    let annotation: String?
    let ruling: String?
    let typed: String?
    let prompt: String?
    let workbookID: String?
    let workbookName: String?
    let originalNumber: Int?
    let printedText: String?
    let textBoxes: [PageText]?
    let pictures: [PaperPicture]?
    let tutorNotes: [TutorMark]?
    let hideTutorNotes: Bool?

    var visible: Bool { archived != true && !exercise }

    var paper: NotePage {
        NotePage(id: id, title: title, ruling: ruling, prompt: prompt.map { String($0.prefix(1800)) },
                 typed: typed.map { String($0.prefix(1800)) }, section: section, workbookID:workbookID,
                 workbookName:workbookName, originalNumber:originalNumber, printedText:printedText,
                 textBoxes:textBoxes, tutorNotes:tutorNotes, hideTutorNotes:hideTutorNotes, pictures:pictures)
    }

    init(_ page: NotePage) {
        id = page.id
        title = page.title
        section = page.section
        openedAt = page.openedAt
        starred = page.starred
        archived = page.archived
        exercise = page.exercise
        annotation = page.annotation
        ruling = page.ruling
        typed = page.typed
        prompt = page.prompt
        workbookID=page.workbookID
        workbookName=page.workbookName
        originalNumber=page.originalNumber
        printedText=page.printedText
        textBoxes=page.textBoxes
        pictures=page.pictures
        tutorNotes=page.tutorNotes
        hideTutorNotes=page.hideTutorNotes
    }
}

struct HomeDirectory: Decodable, Sendable {
    let pages: [HomePage]
    let active: Int

    static func load(_ ids: [String], in root: URL) async -> [String: HomeDirectory] {
        var result: [String: HomeDirectory] = [:]
        for id in ids {
            guard !Task.isCancelled else { return [:] }
            let file = root.appendingPathComponent(id).appendingPathComponent("notebook.json")
            if let data = try? Data(contentsOf: file, options: .mappedIfSafe),
               let directory = try? JSONDecoder().decode(Self.self, from: data) {
                result[id] = directory
            }
        }
        return result
    }
}


extension NotePage {
    var isWorkbook:Bool {workbookID != nil}
    var shortPageName:String {
        if let sheet=originalNumber {return "Page \(sheet)"}
        return title
    }
    var textForSearch:String {
        [title,section,typed,prompt,workbookName,printedText,textBoxes?.map(\.text).joined(separator:" "),
         tutorNotes?.map(\.text).joined(separator:" ")].compactMap{$0}.joined(separator:"\n")
    }
}

struct RecentKey: Hashable {
    let course: String
    let workbook: String
}

extension HomePage {
    func keep(course:String, seen:inout Set<RecentKey>) -> Bool {
        guard let workbookID else { return true }
        return seen.insert(RecentKey(course:course,workbook:workbookID)).inserted
    }
}

extension HomePage {
    func matches(_ term:String, course:String, active:Bool) -> Bool {
        guard visible else { return false }
        if term.isEmpty { return openedAt != nil || active }
        return [course,paper.textForSearch].contains { $0.localizedStandardContains(term) }
    }
}
