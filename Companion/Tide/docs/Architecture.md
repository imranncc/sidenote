# From paper to share

```mermaid
flowchart LR
  Guide[Author JSON] --> Paper[Python renderer]
  Paper --> Package[PDF and guide]
  Package --> Gate[Swift decoder]
  Gate --> Book[Attempt and sheet]
  Book --> Shelf[Atomic shelf]
  Book --> Print[One page PDF]
  Book --> Ticket[Pending question]
  Ticket --> Inbox[Origin conversation]
  Index[SQLite reading] --> Choice[Selected passage]
  Choice --> Preview[Context preview]
  Preview --> Stub[Local or mock Mac]
  Stub --> Inbox
```

The arrows describe responsibility. The harness drives index and provider boundaries independently. The iPad view uses the bundled guide, a local reply and the same Book renderer. It regenerates a thumbnail after a successful save. This synchronous approach limits the demo to small exercises. A production canvas needs input latency and memory measurements.

WorkbookBrief and FolderDatabase are shared implementation files from Sidenote. Book, Reading, Preview, Inbox and the Tide app form a smaller offline implementation. A page is addressed inside an attempt. The index is disposable and cannot own the workbook. Removing the index cannot remove pen data. The generated PDF draws selected content into a fresh context with a fixed letter-sized field. A red vector cue stands in for a tutor annotation.
