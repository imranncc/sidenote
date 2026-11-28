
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
