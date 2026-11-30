import SwiftUI

/// This is an optional, local preview. Opening it never calls a model,
/// looks up a chat, or writes to the companion mailbox.
struct QuestionContext:View {
    let book:Notebook
    let question:String
    @State private var current:UIImage?
    @State private var prior:UIImage?
    @State private var reading=true
    @Environment(\.dismiss) private var dismiss
    private var earlier:NotePage? {book.priorPage(for:question)}
    private var wantsPrior:Bool {book.provider != .apple && book.preferPrevious && book.includePage && earlier != nil}
    private var destination:String {
        if book.provider == .apple {return LocalTutor.available ? "On this iPad":"On-device search"}
        return book.provider.label+" · offline simulator"
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:17) {
                    VStack(alignment:.leading,spacing:9){
                        Label(destination,systemImage:book.provider.symbol).font(.headline)
                            .accessibilityIdentifier("preview-provider")
                        if book.provider != .apple {
                            Text(book.projectCaption ?? "Notebook only").font(.subheadline.weight(.medium)).foregroundStyle(rust)
                            Text("This simulation stays inside the app. It uses fictional project data.").font(.subheadline)
                        }
                        if let title=book.page.workbookName{
                            Text(title+" · "+book.page.shortPageName).font(.system(size:23,design:.serif))
                        }else{Text(book.page.title).font(.system(size:23,design:.serif))}
                        if let p=book.workbookProblem{
                            Text(p.problem).font(.body).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                        }
                    }.padding(17).frame(maxWidth:.infinity,alignment:.leading).background(ivory,in:RoundedRectangle(cornerRadius:14))
                    Toggle("Include the current page image",isOn:Binding(get:{book.includePage},set:{book.includePage=$0}))
                        .accessibilityIdentifier("preview-current")
                    if book.provider != .apple,let earlier,book.includePage {
                        Toggle("Also include "+earlier.shortPageName,isOn:Binding(get:{book.preferPrevious},set:{book.preferPrevious=$0}))
                            .accessibilityIdentifier("preview-previous")
                    }
                    if book.includePage {
                        if reading {ProgressView("Preparing a local preview…")}
                        else if let current {
                            HStack(alignment:.top,spacing:14) {
                                paper(current,"Current page")
                                if wantsPrior,let prior,let earlier {paper(prior,earlier.shortPageName)}
                            }
                            if wantsPrior && prior==nil {
                                Text("Only the current image fits in this request.").font(.footnote).foregroundStyle(rust)
                            }
                        }else{Text("Unable to preview this page. Try a smaller selection.").foregroundStyle(rust)}
                    }
                    VStack(alignment:.leading,spacing:9){
                        Text("Other context").font(.headline)
                        Text("The tutor can use your question, printed problem, typed notes, course instructions, matching source passages and recent discussion. Turning off images keeps this text available.").lineSpacing(3)
                        if book.workbookProblem != nil {
                            Label("Author’s guide with course notation, hints and checks",systemImage:"book.pages")
                        }
                        if let chat=book.projectChoice?.chat {
                            Label(chat.shared==true ? "Selected chat · Read-only excerpt":"Selected home server chat",systemImage:"text.bubble")
                        }
                        Text("This preview stays on the iPad. Sidenote refreshes the page when you ask. It does not use the handwriting search index for tutoring.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }.font(.subheadline).padding(.bottom,20)
                }.padding(24)
            }.background(cream).foregroundStyle(navy)
             .navigationTitle("What the tutor sees").navigationBarTitleDisplayMode(.inline)
             .toolbar{Button("Done"){dismiss()}}
        }.presentationSizing(.page)
        .task(id:wantsPrior) {
            reading=true
            defer{reading=false}
            guard book.includePage else{current=nil;prior=nil;return}
            current=book.pageSnapshot()
            if wantsPrior,let image=current,let jpeg=book.previousImage(earlier),
               let photo=image.jpegData(compressionQuality:0.82),jpeg.count+photo.count<=3_200_000 {
                prior=UIImage(data:jpeg)
            }else{prior=nil}
        }.onChange(of:book.includePage){_,enabled in
            if !enabled {current=nil;prior=nil}
            else if current==nil {current=book.pageSnapshot()}
        }
    }
    private func paper(_ image:UIImage,_ text:String)->some View {
        VStack(alignment:.leading,spacing:5){
            Text(text).font(.caption.weight(.semibold)).foregroundStyle(rust)
            Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:390)
                .clipShape(RoundedRectangle(cornerRadius:6))
                .overlay(RoundedRectangle(cornerRadius:6).stroke(navy.opacity(0.15)))
                .accessibilityLabel(text+" preview").accessibilityIdentifier("preview-paper")
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
