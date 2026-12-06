# Native architecture

    SampleCatalog → Notebook → WorkbookInput → Workbooks/<digest>.pdf
                           ↘ NotePage → notebook.json + UUID.drawing
                            ↘ ContinuousWorkbook → PageViewport → PKCanvasView
                             ↘ PaperBackground + PaperLayers → PageRenderer
    FolderAccess → FolderScanner → FolderDatabase → CourseIndex → Library
    TutorChats → WorkbookTutor → ContextPolicy → TutorQuery → OfflineWire
                                ↘ ReplyGate → origin conversation or visible mark

Notebook owns the current course, canvas, ink revision, selection and pending request. A single live editor moves between preview sheets. SheetGrid maps points to paper in either scroll direction. File names for drawings follow the page UUID even when the printed page number changes. The native workbook ID follows PDF bytes. A working sheet records its parent problem separately.

The Mac harness compiles the app’s native records, decoder, import path, chat extension, grid, archive, review store and stream logic. It uses an explicit fixture notebook for chat and folder checks. The folder adapter substitutes AppKit image APIs for UIKit. The app still uses the native UIKit implementation. The simplified JavaScript search ranks exact tokens and never evaluates course text.

Tide runs in its own directory and process. Its attempt keys, mock inbox and vector cue are useful controls. Its renderer cannot establish fidelity for the native UIKit share sheet.
