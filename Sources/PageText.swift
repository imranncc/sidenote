import SwiftUI

extension PageText {
    var frame: CGRect {
        let font = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
        return CGRect(origin: origin, size: CGSize(width: width, height: ceil(max(font.lineHeight, measured.height)) + 4))
    }

    func fitted(to paper: CGRect) -> PageText {
        var item = self
        item.width = min(paper.width, max(75, width))
        let bounds = item.frame
        item.origin = CGPoint(x: max(paper.minX, min(paper.maxX - bounds.width, origin.x)),
                              y: max(paper.minY, min(paper.maxY - bounds.height, origin.y)))
        return item
    }
}

/// Shared by the editable viewport and PaperBackground's export/tutor render.
struct PlacedTextLayer: View {
    let items: [PageText]
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(items) { item in
                let bounds = item.frame
                Text(item.text)
                    .font(.system(size: item.size, weight: item.bold ? .bold : .regular))
                    .foregroundStyle(Color(ink: item.color))
                    .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
                    .position(x: bounds.midX, y: bounds.midY)
            }
        }
        .frame(width: 760, height: 1040, alignment: .topLeading)
        .clipped()
    }
}

extension Notebook {
    func replaceTextBoxes(_ boxes: [PageText], action: String) {
        let before = page.textBoxes ?? []
        guard !locked, boxes != before else { return }
        let pageID = page.id
        canvas.undoManager?.registerUndo(withTarget: self) { book in
            guard book.page.id == pageID else { return }
            book.replaceTextBoxes(before, action: action)
        }
        canvas.undoManager?.setActionName(action)
        pages[active].textBoxes = boxes.isEmpty ? nil : boxes
        handwritingRevision += 1
        saveBook()
    }
}

struct PageTextEditor: View {
    @State var item: PageText
    let editing: Bool
    let commit: (PageText?) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Bool
    @State private var confirming = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                HStack(spacing: 14) {
                    Button { item.bold.toggle() } label: {
                        Image(systemName: "bold").frame(width: 42, height: 42)
                            .foregroundStyle(item.bold ? ivory : navy)
                            .background(item.bold ? navy : navy.opacity(0.06), in: Circle())
                    }.accessibilityLabel("Bold").accessibilityIdentifier("box-bold")
                        .accessibilityAddTraits(item.bold ? .isSelected : [])
                    ColorPicker("Text color", selection: Binding(get: { Color(ink: item.color) },
                                                                 set: { item.color = $0.inkCode }),
                                supportsOpacity: false).labelsHidden()
                    Spacer()
                    Text("\(Int(item.size)) pt").monospacedDigit()
                    Stepper("Type size", value: $item.size, in: 12...54, step: 2)
                        .labelsHidden().accessibilityIdentifier("box-size")
                }
                TextEditor(text: $item.text)
                    .font(.system(size: item.size, weight: item.bold ? .bold : .regular))
                    .foregroundStyle(Color(ink: item.color)).focused($focus)
                    .scrollContentBackground(.hidden).padding(10)
                    .background(ivory, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(navy.opacity(0.12)))
                    .accessibilityIdentifier("box-text")
                HStack {
                    Text("Width").font(.subheadline)
                    Slider(value: $item.width, in: 75...760).accessibilityLabel("Text box width")
                    Text("\(Int(item.width))").monospacedDigit().frame(minWidth: 36)
                }
                if item.frame.height > PageRenderer.full.height {
                    Text("Widen the box or reduce the type size to fit this page.").foregroundStyle(rust)
                }
                if editing {
                    Button("Delete text box", systemImage: "trash", role: .destructive) { confirming = true }
                        .accessibilityIdentifier("box-delete")
                        .confirmationDialog("Delete this text box?", isPresented: $confirming) {
                            Button("Delete", role: .destructive) { commit(nil); dismiss() }
                        }
                }
            }
            .padding(22).background(cream)
            .navigationTitle(editing ? "Edit text box" : "New text box")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { commit(item.fitted(to: PageRenderer.full)); dismiss() }
                        .disabled(item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                  item.frame.height > PageRenderer.full.height)
                        .accessibilityIdentifier("box-save")
                }
            }
        }
        .tint(navy).foregroundStyle(navy)
        .onAppear { focus = true }
    }
}
