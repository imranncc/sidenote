import SwiftUI
import PencilKit
import ImageIO


struct TutorWriting:View {
    let item:TutorMark
    var body:some View {
        VStack(alignment:.leading,spacing:4){
            HStack(spacing:6) {
                Image(systemName:"pencil.line")
                Text("TUTOR").tracking(1.6)
            }.font(.system(size:11,weight:.bold))
            Text(verbatim:item.text)
                .font(.custom("Georgia-Italic",fixedSize:25))
                .lineLimit(4).minimumScaleFactor(0.68).multilineTextAlignment(.leading)
        }.foregroundStyle(rust).padding(.horizontal,13).padding(.vertical,9)
         .frame(width:item.width,alignment:.leading)
         .background(Color(red:1,green:0.972,blue:0.897).opacity(0.96),in:RoundedRectangle(cornerRadius:7))
         .overlay(alignment:.leading){RoundedRectangle(cornerRadius:2).fill(rust).frame(width:2)}
    }
}

struct PaperLayers:View {
    let page:NotePage
    let index:CourseIndex
    var previewDirectory:URL? = nil
    var body:some View {
        ZStack(alignment:.topLeading) {
            ForEach(page.pictures ?? []){pic in
                if let content=UIImage(contentsOfFile:(previewDirectory?.appendingPathComponent("Media/"+pic.asset.uuidString+".jpg") ?? index.pictureURL(pic.asset)).path) {
                    Image(uiImage:content).resizable().scaledToFit().frame(width:pic.frame.width,height:pic.frame.height)
                        .position(x:pic.frame.midX,y:pic.frame.midY)
                }
            }
            if page.hideTutorNotes != true {
                ForEach(page.tutorNotes ?? []){note in
                    TutorWriting(item:note).offset(x:note.origin.x,y:note.origin.y)
                }
            }
            PlacedTextLayer(items:page.textBoxes ?? [])
        }.frame(width:760,height:1040,alignment:.topLeading).clipped().allowsHitTesting(false)
    }
}

extension Notebook {
    func replaceOverlays(_ notes:[TutorMark],_ pictures:[PaperPicture],action:String){
        let old=page,oldNotes=old.tutorNotes ?? [],oldPictures=old.pictures ?? []
        guard !locked,oldNotes != notes || oldPictures != pictures else{return}
        canvas.undoManager?.registerUndo(withTarget:self) { book in
            guard book.page.id==old.id else{return}
            book.replaceOverlays(oldNotes,oldPictures,action:action)
        }
        canvas.undoManager?.setActionName(action)
        pages[active].tutorNotes=notes.isEmpty ? nil:notes
        pages[active].pictures=pictures.isEmpty ? nil:pictures
        handwritingRevision+=1;saveBook()
    }
    func putOnPage(_ exchange:Exchange,manual:Bool=false) {
        let text=exchange.answer.replacingOccurrences(of:"**",with:"").trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else{return}
        let excerpt=text.count>163 ? String(text.prefix(160))+"…":text
        var notes=page.tutorNotes ?? []
        guard !notes.contains(where:{$0.exchange==exchange.id}) else{
            pages[active].hideTutorNotes=false;saveBook();notice="Already on this page";return
        }
        let frame=canvas.drawing.strokes.last?.renderBounds
        let x:CGFloat=(frame?.midX ?? 100)>390 ? 36:320
        let y:CGFloat=min(883,max(42,(frame?.maxY ?? (page.isWorkbook ? 575:225))+19))
        let rects=notes.map(\.frame)+(page.textBoxes ?? []).map(\.frame)+(page.pictures ?? []).map(\.frame)+canvas.drawing.strokes.map(\.renderBounds)
        let clearSpace=PageWhitespace(page:page,index:index,course:courseTitle)
        let origin=clearSpace.spot(near:CGPoint(x:x,y:y),avoiding:rects)
        if origin==nil && !manual {
            notice="No clear space here. Your hint is in the conversation."
            return
        }
        if origin==nil {
            let note=TutorMark(text:excerpt,origin:CGPoint(x:x,y:y),exchange:exchange.id)
            proposedMark=note
            activeSheet = .layers
            return
        }
        guard let origin else{return}
        notes.append(TutorMark(text:excerpt,origin:origin,exchange:exchange.id))
        pages[active].hideTutorNotes=false
        replaceOverlays(notes,page.pictures ?? [],action:"Add tutor note")
        revealTutorNote=notes.last?.id
        notice="Added to paper · Edit in Layers"
    }
    func preparedHint(){
        guard let prompt=workbookProblem, !prompt.hints.isEmpty else{return}
        let hint=page.writtenHints ?? 0
        guard prompt.hints.indices.contains(hint) else{notice="All prepared hints are in this conversation.";return}
        let item=Exchange(question:"Give me a hint for \(page.shortPageName).",answer:prompt.hints[hint],references:prompt.sources.compactMap{index.reference($0.title,$0.section)?.id},generated:false,engine:"prepared",chatID:chatTag)
        pages[active].messages.append(item)
        pages[active].writtenHints=hint+1
        putOnPage(item);saveBook()
    }
    func insertPicture(_ url:URL){
        guard permitsFixture(url) else {error="Use only the bundled Harbor exercise.";return}
        let scope=url.startAccessingSecurityScopedResource(),pageID=page.id
        let asset=UUID(),dest=index.pictureURL(asset)
        Task {
            defer {if scope {url.stopAccessingSecurityScopedResource()}}
            do {
                let size=try await Task.detached(priority:.userInitiated) {()->CGSize in
                    let data=try WorkbookInput.read(url,limit:48_000_000)
                    let options:[CFString:Any]=[kCGImageSourceThumbnailMaxPixelSize:2400,kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true]
                    guard let input=CGImageSourceCreateWithData(data as CFData,nil),
                          let cg=CGImageSourceCreateThumbnailAtIndex(input,0,options as CFDictionary),
                          let encoded=UIImage(cgImage:cg).jpegData(compressionQuality:0.9) else{throw CourseFailure("Choose a still image from Files.")}
                    try FileManager.default.createDirectory(at:dest.deletingLastPathComponent(),withIntermediateDirectories:true)
                    try encoded.write(to:dest,options:.atomic)
                    let factor=min(405/CGFloat(cg.width),465/CGFloat(cg.height))
                    return CGSize(width:CGFloat(cg.width)*factor,height:CGFloat(cg.height)*factor)
                }.value
                guard pageID==page.id,!locked else{return}
                let picture=PaperPicture(asset:asset,frame:CGRect(origin:CGPoint(x:(760-size.width)/2,y:270),size:size))
                replaceOverlays(page.tutorNotes ?? [],(page.pictures ?? [])+[picture],action:"Insert picture")
                activeSheet = .layers
            }catch {self.error=error.localizedDescription}
        }
    }
}

/// Edits are held in the sheet until Save. A student can reposition and hide
/// a suggestion without modifying PencilKit strokes or the underlying PDF.
struct LayerEditor:View {
    let book:Notebook
    @State var notes:[TutorMark]
    @State var pictures:[PaperPicture]
    @State var editing:UUID?
    @State private var seed:CGPoint?
    @State private var background:UIImage?
    @State private var hidden:Bool
    @Environment(\.dismiss) var dismiss
    init(book:Notebook){
        self.book=book
        var contents=book.page.tutorNotes ?? []
        if let pending=book.proposedMark {contents.append(pending)}
        _notes=State(initialValue:contents)
        _pictures=State(initialValue:book.page.pictures ?? [])
        _editing=State(initialValue:contents.last?.id ?? book.page.pictures?.last?.id)
        _hidden=State(initialValue:book.proposedMark==nil && book.page.hideTutorNotes==true)
    }
    func drag(id:UUID,point:CGPoint,size:CGSize,scale:CGFloat)->some Gesture {
        DragGesture(minimumDistance:1,coordinateSpace:.named("layers")).onChanged{value in
            editing=id
            if seed==nil {seed=point}
            guard let seed else{return}
            let p=CGPoint(x:max(0,min(760-size.width,seed.x+value.translation.width/scale)),
                          y:max(0,min(1040-size.height,seed.y+value.translation.height/scale)))
            if let n=notes.firstIndex(where:{$0.id==id}) {notes[n].origin=p}
            if let n=pictures.firstIndex(where:{$0.id==id}){pictures[n].frame.origin=p}
        }.onEnded{_ in seed=nil}
    }
    var body:some View {
        NavigationStack {
            VStack(spacing:12){
                if !notes.isEmpty {Toggle("Show tutor writing",isOn:Binding(get:{!hidden},set:{hidden = !$0})).padding(.horizontal)}
                GeometryReader{ proxy in
                    let scale=min(proxy.size.width/760,proxy.size.height/1040)
                    ZStack(alignment:.topLeading){
                        if let background {Image(uiImage:background).resizable().frame(width:760,height:1040)}
                        ForEach(pictures){pic in
                            if let img=UIImage(contentsOfFile:book.index.pictureURL(pic.asset).path) {
                                Image(uiImage:img).resizable().scaledToFit().frame(width:pic.frame.width,height:pic.frame.height)
                                    .overlay(Rectangle().stroke(editing==pic.id ? rust:Color.clear,lineWidth:3))
                                    .position(x:pic.frame.midX,y:pic.frame.midY)
                                    .onTapGesture{editing=pic.id}
                                    .gesture(drag(id:pic.id,point:pic.frame.origin,size:pic.frame.size,scale:scale))
                            }
                        }
                        if !hidden {ForEach(notes){note in
                            TutorWriting(item:note).overlay(Rectangle().stroke(editing==note.id ? rust:Color.clear,lineWidth:2))
                                .offset(x:note.origin.x,y:note.origin.y)
                                .onTapGesture{editing=note.id}
                                .gesture(drag(id:note.id,point:note.origin,size:note.frame.size,scale:scale))
                        }}
                    }.frame(width:760,height:1040,alignment:.topLeading).clipped().shadow(radius:2)
                    .scaleEffect(scale,anchor:.topLeading).frame(width:760*scale,height:1040*scale)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                }.coordinateSpace(name:"layers")
                Text("Drag a picture or tutor note to move it.").font(.footnote).foregroundStyle(.secondary)
                HStack{
                    if let i=notes.firstIndex(where:{$0.id==editing}) {
                        TextField("Tutor note",text:Binding(get:{notes.indices.contains(i) ? notes[i].text:""},set:{if notes.indices.contains(i){notes[i].text=String($0.prefix(163))}}),axis:.vertical)
                            .lineLimit(1...3).textFieldStyle(.roundedBorder)
                    }else if let i=pictures.firstIndex(where:{$0.id==editing}){
                        Image(systemName:"photo")
                        Slider(value:Binding(get:{pictures.indices.contains(i) ? max(pictures[i].frame.width,pictures[i].frame.height):300},set:{value in
                            guard pictures.indices.contains(i) else{return}
                            var f=pictures[i].frame
                            let ratio=value/max(f.width,f.height)
                            f.size=CGSize(width:f.width*ratio,height:f.height*ratio)
                            f.origin=CGPoint(x:min(760-f.width,f.minX),y:min(1040-f.height,f.minY))
                            pictures[i].frame=f
                        }),in:65...720)
                    }
                    if editing != nil {
                        Button("Remove",systemImage:"trash",role:.destructive){
                            notes.removeAll{$0.id==editing};pictures.removeAll{$0.id==editing}
                            editing=notes.last?.id ?? pictures.last?.id
                        }.accessibilityIdentifier("remove-layer")
                    }
                }.padding(.horizontal)
            }.padding().background(cream).navigationTitle("Layers").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Save"){
                    book.replaceOverlays(notes,pictures,action:"Edit layers")
                    book.pages[book.active].hideTutorNotes=hidden
                    if !hidden {book.revealTutorNote=book.proposedMark?.id}
                    book.saveBook();dismiss()
                }.accessibilityIdentifier("save-layers")}
            }
            .onDisappear {book.proposedMark=nil}
            .task {
                var base=book.page;base.pictures=nil;base.tutorNotes=nil
                background=PageRenderer.fragment(page:base,index:book.index,drawing:book.canvas.drawing,region:PageRenderer.full,course:book.courseTitle)
            }
        }
    }
}
