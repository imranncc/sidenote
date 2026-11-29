
let bookFile = root.appendingPathComponent("notebook.json")
let savedBook = NotebookArchive(pages: [sheet], active: 0)
try JSONEncoder().encode(savedBook).write(to: bookFile, options: .atomic)
let openedBook = try NotebookArchive.read(bookFile)
precondition(openedBook.pages == [sheet])
rejects { try NotebookArchive(pages:[sheet,sheet],active:0).validate() }
rejects { try NotebookArchive(pages:[sheet],active:2).validate() }
print("PASS Validate notebook identity before restoring page state")

var futureBook = savedBook
futureBook.layoutVersion = 99
let futureBytes = try JSONEncoder().encode(futureBook)
try futureBytes.write(to: bookFile)
rejects { _ = try NotebookArchive.read(bookFile) }
let afterFailure = try Data(contentsOf:bookFile)
precondition(afterFailure == futureBytes)
print("PASS Leave unsupported notebook versions untouched")

var oldPractice = NotePage(title:"Practice",exercise:true)
let practiceID = oldPractice.id
var old = NotebookArchive(pages:[oldPractice,sheet],active:0,layoutVersion:nil)
let legacy = try JSONEncoder().encode(old)
old = try JSONDecoder().decode(NotebookArchive.self,from:legacy)
old.upgrade(core:true)
precondition(old.active == 1 && old.pages.first?.id == practiceID)
var single = NotebookArchive(pages:[oldPractice],active:0,layoutVersion:nil)
single.upgrade(core:true)
single.upgrade(core:true)
precondition(single.pages.count == 2 && single.pages.last?.id == practiceID && !single.pages[0].exercise)
print("PASS Move legacy practice pages behind the learner’s notes")

var printed = sheet
printed.openedAt = Date(timeIntervalSince1970:1)
let scratch = NotePage(title:"Working", openedAt:Date(timeIntervalSince1970:2), workbookID:plain.hash, workingFor:2)
let closed = NotePage(title:"Closed", archived:true, openedAt:.now, workbookID:plain.hash, originalNumber:1)
let choices = [printed,scratch,closed,NotePage(title:"Other",openedAt:.now,workbookID:other.hash)]
precondition(Resume.index(choices, plain.hash, nil) == 1)
precondition(Resume.index(choices, plain.hash, 2) == 0)
precondition(Resume.index(choices, plain.hash, 1) == 1)
precondition(Resume.index([closed], plain.hash, nil) == nil)
print("PASS Prefer an explicit page over the last open workbook sheet")

try JSONEncoder().encode(savedBook).write(to:bookFile)
let finalOpen = try NotebookArchive.read(bookFile)
precondition(Resume.index(finalOpen.pages, plain.hash, nil) == finalOpen.active)
print("PASS Use validated archives and resume rules in the iPad app")
