import SwiftUI
import PencilKit

struct WorkbookBar:View {
    let book:Notebook
    var body:some View {
        let total=book.workbookIndices.count
        HStack(spacing:9) {
            Button {book.turn(-1)}label:{Image(systemName:"chevron.left").frame(width:40,height:41)}
                .disabled(book.place==0).accessibilityLabel("Previous page").accessibilityIdentifier("workbook-previous")
            Button {book.activeSheet = .volume}label:{
                HStack(spacing:9) {
                    Image(systemName:"rectangle.grid.2x2")
                    Text("\(book.place+1) / \(total)").fontWeight(.semibold).monospacedDigit()
                }.padding(.horizontal,10).frame(height:32).background(navy.opacity(0.055),in:Capsule())
            }.accessibilityIdentifier("workbook-page").accessibilityValue("\(book.place+1) of \(total)")
            Button {book.turn(1)}label:{Image(systemName:"chevron.right").frame(width:40,height:41)}
                .disabled(book.place+1>=total).accessibilityLabel("Next page").accessibilityIdentifier("workbook-next")
            Menu {
                Picker("Page layout",selection:Binding(get:{book.writing.readingLayout ?? .vertical},set:{book.writing.readingLayout=$0})){
                    ForEach(WorkbookLayout.allCases,id:\.self){mode in Label(mode.title,systemImage:mode.icon).tag(mode)}
                }
            } label:{
                Label("Layout",systemImage:(book.writing.readingLayout ?? .vertical).icon).font(.subheadline.weight(.medium)).frame(minHeight:40)
            }.accessibilityLabel("Page layout").accessibilityValue((book.writing.readingLayout ?? .vertical).title).accessibilityIdentifier("scroll-workbook")
            Spacer(minLength:0)
            if let source=book.pinned,source.kind != "Workbook" {
                Button {book.activeSheet = .source(source)}label:{Image(systemName:"doc.text").frame(width:33,height:40)}
                    .accessibilityLabel("Open pinned source")
                Button {book.pin(nil)}label:{Image(systemName:"pin.slash").frame(width:33,height:40)}
                    .accessibilityLabel("Unpin").foregroundStyle(rust)
            }
            if book.page.tutorNotes != nil || book.page.pictures != nil {
                Button {book.activeSheet = .layers}label:{Image(systemName:"square.3.layers.3d").frame(width:40,height:40)}
                    .foregroundStyle(rust).accessibilityLabel("Edit layers").accessibilityIdentifier("workbook-layers")
            }
            Button {
                book.pages[book.active].starred = !(book.page.starred ?? false);book.saveBook()
            }label:{Image(systemName:book.page.starred==true ? "bookmark.fill":"bookmark").frame(width:34,height:40)}
                .foregroundStyle(book.page.starred==true ? rust:navy)
                .accessibilityLabel(book.page.starred==true ? "Remove bookmark":"Bookmark page").accessibilityIdentifier("workbook-star")
            Button {book.insertWorkingPage()}label:{Image(systemName:"doc.badge.plus").frame(width:35,height:40)}
                .accessibilityLabel("Insert working page").accessibilityIdentifier("workbook-insert")
        }.font(.subheadline).padding(.horizontal,10).frame(height:42).foregroundStyle(navy).background(ivory)
        .overlay(alignment:.bottom){Divider()}
    }
}

struct VolumeBrowser:View {
    let book:Notebook
    @Environment(\.dismiss) private var dismiss
    @State private var filter=0
    @State private var query=""
    @State private var showBrief=false
    @State private var handwriting=InkLookup()
    private var pages:[NotePage] {
        book.pages.filter { p in
            guard p.workbookID==book.page.workbookID else {return false}
            if filter==2 && p.archived != true {return false}
            if filter != 2 && p.archived==true {return false}
            if filter==1 && p.starred != true {return false}
            return query.isEmpty || handwriting.match(query,on:p.id) != .none || p.textForSearch.localizedStandardContains(query) || p.messages.contains{$0.question.localizedStandardContains(query) || $0.answer.localizedStandardContains(query)}
        }
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18){
                    if let b=book.brief {
                        DisclosureGroup(isExpanded:$showBrief){
                            VStack(alignment:.leading,spacing:10) {
                                Text(b.summary)
                                Text(b.scope)
                                Text(b.notation)
                                if let c=b.chatReference {Text("Author’s chat · "+c).foregroundStyle(.secondary)}
                                Text("The author’s guide is saved with this workbook. You can choose the sample project and its fictional chat in Tutor connection.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }.font(.subheadline).padding(.top,12)
                        }label:{Label("From your course project",systemImage:"books.vertical").fontWeight(.medium)}
                            .padding(15).background(ivory,in:RoundedRectangle(cornerRadius:13))
                    }
                    InkLookupControls(book:book,lookup:handwriting)
                    Picker("Filter",selection:$filter){
                        Text("Pages").tag(0);Text("Bookmarks").tag(1);Text("Archived").tag(2)
                    }.pickerStyle(.segmented)
                    if pages.isEmpty {ContentUnavailableView("No matching pages",systemImage:"doc.text.magnifyingglass")}
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:143,maximum:210),spacing:23)],alignment:.leading,spacing:24) {
                        ForEach(pages){page in
                            if let i=book.pages.firstIndex(where:{$0.id==page.id}) {
                                VStack(alignment:.leading,spacing:6){
                                    Button {
                                        if page.archived==true {book.setArchived(i)}
                                        book.open(i);dismiss()
                                    }label:{
                                        PageThumb(book:book,page:page)
                                            .overlay(RoundedRectangle(cornerRadius:6).stroke(page.id==book.page.id ? rust : navy.opacity(0.15),lineWidth:page.id==book.page.id ? 2:1))
                                            .overlay(alignment:.topTrailing){if page.starred==true {Image(systemName:"bookmark.fill").foregroundStyle(rust).padding(.trailing,10)}}
                                    }.accessibilityLabel(page.shortPageName).accessibilityIdentifier("sheet."+page.shortPageName)
                                    if handwriting.match(query,on:page.id) == .possible && !page.textForSearch.localizedStandardContains(query) {
                                        Label("Possible ink match",systemImage:"pencil").font(.caption).foregroundStyle(rust)
                                    }
                                    HStack{
                                        Text(page.firstAttempt==nil ? page.shortPageName : page.shortPageName+" copy").font(.subheadline.weight(.medium)).lineLimit(1)
                                        Spacer()
                                        Menu {
                                            if page.archived != true {
                                                Button(page.starred==true ? "Remove bookmark":"Bookmark"){book.pages[i].starred = !(page.starred ?? false);book.saveBook()}
                                                Button("Duplicate"){book.open(i);book.duplicate();dismiss()}
                                                Button("Move earlier"){book.moveInWorkbook(i,-1)}.disabled(i==book.workbookIndices.first)
                                                Button("Move later"){book.moveInWorkbook(i,1)}.disabled(i==book.workbookIndices.last)
                                            }
                                            Button(page.archived==true ? "Restore":"Archive"){book.setArchived(i)}
                                                .disabled(page.archived != true && book.workbookIndices.count==1)
                                        }label:{Image(systemName:"ellipsis").frame(width:34,height:36)}
                                    }
                                }
                            }
                        }
                    }
                }.padding(24)
            }.background(cream).foregroundStyle(navy).navigationTitle(book.page.workbookName ?? "Workbook")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text:$query,prompt:"Find text, notes or questions")
            .toolbar {Button("Done"){dismiss()}}
        }
    }
}
extension Notebook {
    func moveInWorkbook(_ i:Int,_ by:Int) {
        let group=workbookIndices
        guard let pos=group.firstIndex(of:i),group.indices.contains(pos+by) else{return}
        let current=page.id
        pages.swapAt(i,group[pos+by]);active=pages.firstIndex{$0.id==current} ?? active;saveBook()
    }
}
