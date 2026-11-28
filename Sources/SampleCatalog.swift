import SwiftUI
import UniformTypeIdentifiers

/// Keep the existing importer callbacks while replacing Files with a closed sample catalog.
private struct SampleCatalog: View {
    let types: [UTType]
    let select: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Harbor field school") {
                    if types.contains(.folder) {
                        sample("Pier readings", "Readings")
                    }
                    if types.contains(.sidenoteLesson) {
                        sample("Guided tide workbook", "Workbook.sidenote")
                    }
                    if types.contains(.pdf) {
                        sample("Original paper", "Workbook.pdf")
                        sample("Revised printing", "Revision.pdf")
                    }
                    if types.contains(.sidenotePack) {
                        sample("Course library", "Harbor.sidenotecourse")
                    }
                    if types == [.image] {
                        Text("Pictures from outside this exercise are disabled.")
                    }
                }
            }
            .navigationTitle("Sample material")
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }

    @ViewBuilder private func sample(_ label: String, _ name: String) -> some View {
        if let item = Bundle.main.resourceURL?.appendingPathComponent("Core/" + name),
           FileManager.default.fileExists(atPath: item.path) {
            Button(label) { dismiss(); select(item) }
        }
    }
}

extension View {
    func harborPicker(isPresented: Binding<Bool>, allowedContentTypes: [UTType],
                      onCompletion: @escaping (Result<URL, Error>) -> Void) -> some View {
        sheet(isPresented:isPresented) {
            SampleCatalog(types:allowedContentTypes) { onCompletion(.success($0)) }
        }
    }
    func harborPicker(isPresented: Binding<Bool>, allowedContentTypes: [UTType],
                      allowsMultipleSelection: Bool,
                      onCompletion: @escaping (Result<[URL], Error>) -> Void) -> some View {
        sheet(isPresented:isPresented) {
            SampleCatalog(types:allowedContentTypes) { onCompletion(.success([$0])) }
        }
    }
}

