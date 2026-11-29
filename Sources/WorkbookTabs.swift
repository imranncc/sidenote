import SwiftUI

/// Each tab points at an existing sheet. Navigation replaces the active
/// workbook tab, while an explicit new tab keeps the current page in place.
struct WorkbookTabs: View {
    let book: Notebook
    let importWorkbook: () -> Void
    @State private var ids: [UUID] = []
    @State private var choosing = false
    private var saved: URL { book.directory.appendingPathComponent("OpenTabs.json") }
    private var sheets: [NotePage] { ids.compactMap { id in book.pages.first { $0.id == id && $0.archived != true } } }
    private func save() {
        if !book.locked { try? JSONEncoder().encode(ids).write(to: saved, options: .atomic) }
    }
    private func select(_ id: UUID) {
        guard let i = book.pages.firstIndex(where: { $0.id == id && $0.archived != true }) else { return }
        if !ids.contains(id) { ids.append(id); save() }
        book.open(i)
    }
    private func title(_ p: NotePage) -> String {
        guard let name = p.workbookName else { return p.title }
        return name
    }
    private func tabTitle(_ p:NotePage) -> String {
        guard let key=p.workbookID else{return p.title}
        let others=sheets.filter{$0.workbookID==key}
        guard others.count>1 else{return title(p)}
        if let n=p.originalNumber,book.brief?.pdfSHA256==key,let text=book.brief?.page(n)?.problem,!text.isEmpty {
            return String(text.prefix(52))
        }
        return title(p)+" · "+String(UnicodeScalar(65+min(25,others.firstIndex(where:{$0.id==p.id}) ?? 0))!)
    }
    private func load() {
        let stored = (try? Data(contentsOf: saved)).flatMap { try? JSONDecoder().decode([UUID].self, from: $0) } ?? []
        ids = SheetTabs.restore(stored, pages:book.pages, active:book.page.id)
        save()
    }
    private func close(_ id: UUID) {
        let visible = sheets
        guard visible.count > 1, let index = visible.firstIndex(where: { $0.id == id }) else { return }
        if book.page.id == id { select(visible[index == 0 ? 1 : index - 1].id) }
        ids.removeAll { $0 == id }
        save()
    }
    var body: some View {
        let visible = sheets
        HStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(visible) { page in
                            let active = page.id == book.page.id
                            HStack(spacing: 0) {
                                Button { select(page.id) } label: {
                                    Label(tabTitle(page), systemImage: page.isWorkbook ? "book.closed" : "doc")
                                        .lineLimit(1).truncationMode(.middle).frame(maxWidth: 235, alignment: .leading)
                                        .padding(.horizontal, 12).frame(minHeight: 38).contentShape(Rectangle())
                                }.accessibilityIdentifier("tab." + page.id.uuidString)
                                if visible.count > 1 {
                                    Button { close(page.id) } label: {
                                        Image(systemName: "xmark").font(.caption).frame(width: 38, height: 38).contentShape(Rectangle())
                                    }.accessibilityLabel("Close " + tabTitle(page))
                                }
                            }.font(.subheadline.weight(active ? .semibold : .regular))
                                .foregroundStyle(active ? rust : navy.opacity(0.8))
                                .background(active ? ivory : navy.opacity(0.045), in: UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9))
                                .id(page.id)
                        }
                    }.padding(.horizontal, 8)
                }
                .onAppear { load() }
                .onChange(of: book.page.id) { old, current in
                    ids = SheetTabs.move(ids,pages:book.pages,from:old,to:current)
                    save()
                    reader.scrollTo(current, anchor: .center)
                }
                .onChange(of: ids) { _, _ in reader.scrollTo(book.page.id, anchor: .center) }
            }
            Menu {
                Button("Blank page", systemImage: "doc.badge.plus") { book.addPage() }
                Button("Open page in new tab", systemImage: "rectangle.on.rectangle") { choosing = true }
                Button("Open workbook", systemImage: "book") { importWorkbook() }.disabled(book.importing)
            } label: { Image(systemName: "plus").frame(width: 48, height: 38) }
                .accessibilityLabel("New tab").accessibilityIdentifier("new-tab")
        }.frame(height: 38).background(cream)
        .sheet(isPresented: $choosing) {
            NavigationStack {
                List(book.pages.filter { $0.archived != true && !$0.exercise }) { page in
                    Button(title(page)+" · "+page.shortPageName) { choosing = false; select(page.id) }
                }.navigationTitle("Open page in new tab").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Cancel") { choosing = false } }
            }
        }
    }
}
