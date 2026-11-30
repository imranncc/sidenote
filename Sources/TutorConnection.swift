import SwiftUI

struct MacConnectionView: View {
    let book: Notebook
    @Environment(\.dismiss) private var dismiss
    private func choose(_ chat: StudyChat?) {
        do {
            try book.macTutor.use(ProjectChoice(id:"harbor", name:"Harbor", chat:chat),
                                  provider:book.provider, course:book.tutorScope)
            dismiss()
        } catch { book.error = error.localizedDescription }
    }

    var body: some View {
        NavigationStack {
            Form {
                Text("All replies and project examples are simulated locally.")
                Button("Local exercise") {
                    book.setProvider(.apple)
                    dismiss()
                }
                ForEach([TutorProvider.codex, .claude]) { engine in
                    Button(engine.label) {
                        book.macTutor.enableSimulation()
                        book.setProvider(engine)
                        dismiss()
                    }
                }
                if book.provider != .apple && book.macTutor.usable {
                    Button("Use the Harbor project") { choose(nil) }
                    Button("Use the sample dock conversation") {
                        choose(StudyChat(id:"pier",title:"Dock exercise",at:0,shared:false))
                    }
                    Button("Use this notebook only") {
                        do { try book.macTutor.use(nil,provider:book.provider,course:book.tutorScope); dismiss() }
                        catch { book.error = error.localizedDescription }
                    }
                }
                Button("Disconnect simulation") {
                    book.cancelReply()
                    book.macTutor.disconnect()
                    book.provider = .apple
                    dismiss()
                }
            }.navigationTitle("Offline exercises")
        }
    }
}
