import SwiftUI
import PencilKit

struct NotebookShelf: View {
    let book:Notebook
    @State private var query=""
    @State private var filter="All pages"
    @State private var adding=false
    @State private var settings=false
    @State private var choosing=false
    @State private var editing=false
    @State private var openCourses=false
    var body: some View {
        NavigationStack {
            GeometryReader { g in
                HStack(spacing:0) {
                    if g.size.width>=720 { courseList.frame(width:226); Divider() }
                    VStack(alignment:.leading,spacing:16) {
                        HStack {
                            VStack(alignment:.leading,spacing:5) {
                                Text("NOTEBOOK").tracking(2).font(.caption.bold()).foregroundStyle(rust)
                                Text(book.courseTitle).font(.system(size:32,weight:.medium,design:.serif)).lineLimit(1)
                            }
                            Spacer()
                            Button{settings=true} label:{Image(systemName:"slider.horizontal.3").frame(width:35,height:45)}.accessibilityLabel("Course details")
                            Button{book.addPage();book.activeSheet=nil}label:{Label("Page",systemImage:"plus").padding(.horizontal,15).frame(height:40).foregroundStyle(ivory).background(navy,in:Capsule())}.accessibilityIdentifier("add-sheet")
                        }
                        if g.size.width<720 {
                            ScrollView(.horizontal,showsIndicators:false) {
                                HStack{
                                    ForEach(book.courses) { c in
                                        Button(c.title){book.switchCourse(c.id)}.buttonStyle(.bordered).tint(c.id==book.courseID ? rust:navy).accessibilityIdentifier("course."+c.title)
                                    }
                                    Button("New notebook",systemImage:"plus"){adding=true}.accessibilityIdentifier("add-course")
                                }
                            }
                        }
                        HStack {
                            Button{book.activeSheet = .sources}label:{
                                Label("\(book.index.sourceCount) sources",systemImage:"books.vertical").font(.subheadline)
                            }
                            Spacer()
                            if let exam=book.course.exam {Text(exam,format:.dateTime.month().day()).font(.subheadline);Image(systemName:"calendar")}
                            if book.needsCourseSetup {FolderConnectionButton(book:book)}
                            Button("Add files",systemImage:"tray.and.arrow.down"){choosing=true}.font(.subheadline.weight(.semibold)).foregroundStyle(rust)
                        }
                        if book.courseID=="Harbor" && book.needsCourseSetup {
                            ImportTip {choosing=true}
                        }
                        HStack {Image(systemName:"magnifyingglass");TextField("Search pages, typed notes and chats",text:$query).autocorrectionDisabled()}
                            .padding(12).background(ivory,in:RoundedRectangle(cornerRadius:14))
                        Picker("Pages",selection:$filter) {
                            ForEach(["All pages","Starred","Archived"],id:\.self){Text($0=="All pages" ? "Library" : $0).tag($0)}
                        }.pickerStyle(.segmented)
                        ScrollView {
                            let matching=book.pages.filter{ page in
                                if page.exercise && page.openedAt==nil && page.messages.isEmpty && page.id != book.page.id && page.archived != true && !FileManager.default.fileExists(atPath:book.directory.appendingPathComponent(page.id.uuidString+".drawing").path) {return false}
                                let matches=query.isEmpty || page.textForSearch.localizedCaseInsensitiveContains(query) || page.messages.contains(where:{$0.question.localizedCaseInsensitiveContains(query) || $0.answer.localizedCaseInsensitiveContains(query)})
                                return matches && (filter=="Archived" ? page.archived==true : page.archived != true && (filter != "Starred" || page.starred==true))
                            }
                            let grouped=query.isEmpty && filter=="All pages"
                            let visible=grouped ? matching.filter{!$0.isWorkbook} : matching
                            if grouped {
                                ForEach(Array(Set(matching.compactMap(\.workbookID))).sorted(),id:\.self) { key in
                                    let sheets=matching.filter{$0.workbookID==key}
                                    if let last=sheets.max(by:{($0.openedAt ?? .distantPast) < ($1.openedAt ?? .distantPast)}) {
                                        Button {
                                            if let i=book.pages.firstIndex(where:{$0.id==last.id}) {book.open(i);book.activeSheet=nil}
                                        } label: {
                                            HStack(spacing:14){
                                                Image(systemName:"book.closed").font(.title2).foregroundStyle(rust)
                                                VStack(alignment:.leading,spacing:4){
                                                    Text(last.workbookName ?? last.title).font(.headline).lineLimit(2)
                                                    Text("\(sheets.count) pages · Resume at \(last.shortPageName)").font(.subheadline).foregroundStyle(.secondary)
                                                }
                                                Spacer()
                                                Image(systemName:"chevron.right")
                                            }.padding(16).background(ivory,in:RoundedRectangle(cornerRadius:14))
                                        }.buttonStyle(.plain).accessibilityIdentifier("notebook-workbook")
                                    }
                                }
                                if !visible.isEmpty {Text("Notes").font(.headline).frame(maxWidth:.infinity,alignment:.leading).padding(.top,12)}
                            }
                            if matching.isEmpty {ContentUnavailableView("No matching pages",systemImage:"doc.text.magnifyingglass")}
                            LazyVGrid(columns:[GridItem(.adaptive(minimum:150,maximum:245),spacing:20)],alignment:.leading,spacing:24) {
                                ForEach(visible) {page in
                                    if let i=book.pages.firstIndex(where:{$0.id==page.id}) {tile(page,i)}
                                }
                            }.padding(5)
                        }
                    }.padding(22).background(cream)
                }.foregroundStyle(navy)
            }.navigationTitle("Notebooks").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("Done"){book.activeSheet=nil}}
        }
        .sheet(isPresented:$adding){CourseEditor(book:book,creating:true)}
        .sheet(isPresented:$settings){CourseEditor(book:book,creating:false)}
        .sheet(isPresented:$editing){PageEditor(book:book)}
        .harborPicker(isPresented:$choosing,allowedContentTypes:CourseImport.formats,allowsMultipleSelection:true){result in
            if case .success(let urls)=result {book.activeSheet=nil;book.importFiles(urls,asReadings:true)}
            if case .failure(let e)=result {book.error=e.localizedDescription}
        }
    }
    var courseList:some View {
        VStack(alignment:.leading,spacing:17) {
            Text("Courses").font(.system(size:24,weight:.medium,design:.serif)).padding(.horizontal,9)
            ScrollView {
                VStack(alignment:.leading,spacing:6){
                    ForEach(book.courses){c in
                        Button {book.switchCourse(c.id);filter="All pages";query=""}label:{
                            HStack(spacing:10) {
                                Image(systemName:c.id==book.courseID ? "book.closed.fill":"book.closed").foregroundStyle(rust)
                                Text(c.title).font(.body.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer()
                            }.padding(12).frame(minHeight:49).background(c.id==book.courseID ? cream:.clear,in:RoundedRectangle(cornerRadius:12))
                        }.accessibilityIdentifier("course."+c.title)
                    }
                }
            }
            Divider()
            Button("New notebook",systemImage:"plus"){adding=true}.accessibilityIdentifier("add-course").padding(8)
        }.padding(15).background(ivory)
    }
    func tile(_ page:NotePage,_ i:Int)->some View {
        VStack(alignment:.leading,spacing:8) {
            Button {
                if page.archived==true {book.setArchived(i)}
                book.open(i);book.activeSheet=nil
            } label:{
                PageThumb(book:book,page:page)
                    .overlay(RoundedRectangle(cornerRadius:6).stroke(page.id==book.page.id ? rust:navy.opacity(0.12),lineWidth:page.id==book.page.id ? 2:1))
                    .overlay(alignment:.topTrailing){if page.starred==true {Image(systemName:"bookmark.fill").foregroundStyle(rust).padding(.trailing,10)}}
                    .shadow(color:navy.opacity(0.06),radius:3,y:3)
            }.accessibilityLabel(page.title).accessibilityIdentifier("openpage."+page.title)
            HStack(spacing:4){
                VStack(alignment:.leading,spacing:3){
                    Text(page.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(page.section ?? (page.exercise ? "Practice":"Notes")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    if page.archived != true {
                        Button("Edit details"){book.open(i);editing=true}
                        Button(page.starred==true ? "Unstar":"Star"){book.pages[i].starred = !(page.starred ?? false);book.saveBook()}
                        Button("Move earlier"){book.move(page.id,by:-1)}.disabled(i==0)
                        Button("Move later"){book.move(page.id,by:1)}.disabled(i+1==book.pages.count)
                        Button("Duplicate"){book.open(i);book.duplicate()}
                    }
                    Button(page.archived==true ? "Restore":"Archive"){book.setArchived(i)}
                } label:{Image(systemName:"ellipsis").frame(width:32,height:38)}
            }
        }
    }
}
struct PageThumb:View {
    let book:Notebook
    let page:NotePage
    var reading=false
    @State private var photo:UIImage?
    var body:some View {
        Color.white.aspectRatio(760.0/1040,contentMode:.fit).overlay {
            if let photo {Image(uiImage:photo).resizable().scaledToFit()}
        }.clipShape(RoundedRectangle(cornerRadius:6)).onDisappear{if reading {photo=nil}}
            .task(id:page) {
                let renderer=ImageRenderer(content:PaperBackground(page:page,index:book.index,course:book.courseTitle))
                renderer.scale=reading ? 1.5:0.55
                let drawing:PKDrawing
                if page.id==book.page.id {drawing=book.canvas.drawing}
                else {
                    let url=book.directory.appendingPathComponent(page.id.uuidString+".drawing")
                    drawing=(try? PKDrawing(data:Data(contentsOf:url))) ?? PKDrawing()
                }
                let bg=renderer.uiImage
                let size=reading ? CGSize(width:1140,height:1560):CGSize(width:380,height:520)
                let fmt=UIGraphicsImageRendererFormat();fmt.scale=1
                photo=UIGraphicsImageRenderer(size:size,format:fmt).image { _ in
                    bg?.draw(in:CGRect(origin:.zero,size:size))
                    drawing.image(from:PageRenderer.full,scale:reading ? 1.5:0.5).draw(in:CGRect(origin:.zero,size:size))
                }
            }
    }
}
struct ImportTip: View {
    var pick:()->Void
    var body:some View {
        Button(action:pick){
            HStack(spacing:12){
                Image(systemName:"icloud.and.arrow.down").font(.title2).foregroundStyle(rust)
                VStack(alignment:.leading,spacing:4){
                    Text("Open the prepared Harbor library").font(.headline)
                    Text("Open the sample course or choose Pier readings.").font(.subheadline).multilineTextAlignment(.leading).foregroundStyle(.secondary)
                }
                Spacer();Image(systemName:"chevron.right").font(.caption)
            }.padding(14).background(ivory,in:RoundedRectangle(cornerRadius:13))
        }
    }
}
struct CourseEditor:View {
    let book:Notebook
    let creating:Bool
    @Environment(\.dismiss) var dismiss
    @State private var title=""
    @State private var guide=""
    @State private var scheduled=false
    @State private var date=Date.now.addingTimeInterval(604800)
    var body:some View {
        NavigationStack {
            Form {
                Section("Course") {TextField("Course name",text:$title).accessibilityIdentifier("course-title")}
                Section("What should the tutor remember?") {
                    TextField("Notation, exam scope, preferred methods…",text:$guide,axis:.vertical).lineLimit(5...12)
                    Text("These instructions stay with this course. Use the library to add source materials.").font(.footnote).foregroundStyle(.secondary)
                }
                Section{Toggle("Exam date",isOn:$scheduled);if scheduled {DatePicker("Exam",selection:$date,displayedComponents:.date)}}
            }.scrollContentBackground(.hidden).background(cream)
                .navigationTitle(creating ? "New notebook":"Course settings").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button(creating ? "Create":"Save"){
                        if creating {book.newCourse(title)}
                        var c=book.course
                        c.title=String(title.trimmingCharacters(in:.whitespacesAndNewlines).prefix(65));c.guide=String(guide.prefix(1400));c.exam=scheduled ? date:nil;book.updateCourse(c)
                        dismiss()
                    }.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || book.importing).accessibilityIdentifier("save-course")}
                }
        }.onAppear{if !creating {title=book.courseTitle;guide=book.course.guide;scheduled=book.course.exam != nil;date=book.course.exam ?? date}}
    }
}
struct PageEditor:View {
    let book:Notebook
    @Environment(\.dismiss) var dismiss
    @State private var title=""
    @State private var text=""
    @State private var section=""
    @State private var style="Dots"
    @State private var starred=false
    var body:some View {
        NavigationStack {
            Form {
                Section("Page") {
                    TextField("Page title",text:$title).accessibilityIdentifier("page-title")
                    TextField("Section",text:$section)
                    Toggle("Starred",isOn:$starred)
                }
                if book.page.annotation==nil {
                    Section("Paper") {Picker("Paper",selection:$style){ForEach(["Dots","Ruled","Grid","Plain"],id:\.self){Text($0)}}.pickerStyle(.segmented)}
                }
                Section(book.page.annotation != nil || book.page.exercise ? "Private notes for the tutor":"Type on this page") {
                    TextEditor(text:$text).frame(minHeight:200).font(.system(size:19,design:.serif)).accessibilityIdentifier("page-notes")
                    Text("The tutor can refer to these notes. They stay with this page.").font(.footnote).foregroundStyle(.secondary)
                }
            }.scrollContentBackground(.hidden).background(cream)
                .navigationTitle("Page details").navigationBarTitleDisplayMode(.inline)
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button("Save"){
                        var p=book.page;p.title=title;p.typed=text;p.section=section.isEmpty ? nil:section;p.ruling=style;p.starred=starred
                        book.pages[book.active]=p;book.saveBook();dismiss()
                    }.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).accessibilityIdentifier("save-page")}
                }
        }.onAppear{title=book.page.title;text=book.page.typed ?? "";style=book.page.ruling ?? "Dots";section=book.page.section ?? "";starred=book.page.starred==true}
    }
}
