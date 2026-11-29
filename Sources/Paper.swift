import SwiftUI
import PDFKit
import PencilKit

struct ExerciseUnderlay: View {
    var body: some View {
        VStack(alignment:.leading, spacing:18) {
            Text("HARBOR FIELD SCHOOL").font(.caption.bold()).foregroundStyle(rust)
            Text("When can the boat launch?").font(.largeTitle.bold())
            Text("At dawn the dock reads 2 m. At noon it reads 5 m. Plot both readings.")
            Text("The boat needs 3 m of water. Mark one possible departure time.")
        }.padding(48).frame(width:760,height:1040,alignment:.topLeading)
    }
}
struct PaperBackground:View {
    let page:NotePage
    let index:CourseIndex
    let course:String
    var body:some View {
        ZStack(alignment:.topLeading) {
            cream
            if let reference=page.annotation {
                if let hit=index.hit(reference), let url=hit.pdf,
                   let original=PDFDocument(url:url)?.page(at:(hit.number ?? 1)-1) {
                    Image(uiImage:original.thumbnail(of:CGSize(width:1800,height:2500),for:.cropBox)).resizable().scaledToFit().frame(width:760,height:1040)
                } else {
                    Text("Restore the original source in the library to see this page.").padding(35)
                }
            } else {
                Canvas { context, size in
                    let style=page.ruling ?? "Dots"
                    var path=Path()
                    if style=="Dots" {
                        for y in stride(from:16,through:1040,by:24) {
                            for x in stride(from:16,through:748,by:24) {
                                path.addEllipse(in:CGRect(x:CGFloat(x),y:CGFloat(y),width:1.7,height:1.7))
                            }
                        }
                        context.fill(path,with:.color(navy.opacity(0.14)))
                    } else if style=="Ruled" || style=="Grid" {
                        let interval=style=="Ruled" ? 34:24
                        for y in stride(from:138,through:1040,by:interval) {
                            path.move(to:CGPoint(x:0,y:y));path.addLine(to:CGPoint(x:760,y:y))
                        }
                        if style=="Grid" {
                            for x in stride(from:20,through:760,by:interval) {
                                path.move(to:CGPoint(x:x,y:138));path.addLine(to:CGPoint(x:x,y:1040))
                            }
                        }
                        context.stroke(path,with:.color(blueInk.opacity(0.17)),lineWidth:0.8)
                    }
                }
                if page.exercise {ExerciseUnderlay()}
                else {
                    VStack(alignment:.leading,spacing:12) {
                        Text(course.uppercased()+"   /   "+(page.section ?? "Personal notes").uppercased()).font(.system(size:12,weight:.semibold)).tracking(1.6).foregroundStyle(rust).lineLimit(1)
                        Text(page.title).font(.system(size:33,weight:.medium,design:.serif)).lineLimit(2).minimumScaleFactor(0.7)
                        Divider()
                        if let prompt=page.prompt {
                            Text(prompt).font(.system(size:20,design:.serif)).lineSpacing(5).padding(18).frame(maxWidth:.infinity,alignment:.leading)
                                .background(ivory,in:RoundedRectangle(cornerRadius:10)).overlay(RoundedRectangle(cornerRadius:10).stroke(rust.opacity(0.2)))
                        }
                        if let typed=page.typed {
                            Text(typed).font(.system(size:21,design:.serif)).lineSpacing(8).padding(.top,6)
                        }
                    }.padding(40)
                }
            }
            PaperLayers(page:page,index:index)
        }.frame(width:760,height:1040,alignment:.topLeading).foregroundStyle(navy).clipped()
    }
}
@MainActor enum PageRenderer {
    static let full=CGRect(x:0,y:0,width:760,height:1040)
    static func fragment(page:NotePage,index:CourseIndex,drawing:PKDrawing,region:CGRect,course:String="") -> UIImage? {
        let area=region.intersection(full)
        guard !area.isNull,area.width>1,area.height>1 else {return nil}
        let bg=ImageRenderer(content:PaperBackground(page:page,index:index,course:course))
        bg.scale=2
        guard let image=bg.uiImage else{return nil}
        let fmt=UIGraphicsImageRendererFormat();fmt.scale=2;fmt.opaque=true
        return UIGraphicsImageRenderer(size:area.size,format:fmt).image { c in
            image.draw(at:CGPoint(x:-area.minX,y:-area.minY))
            drawing.image(from:area,scale:2).draw(at:.zero)
        }
    }
    static func export(book:Notebook,all:Bool,includeTutor:Bool=true) throws -> URL {
        book.saveInk()
        let pages=all ? (book.page.isWorkbook ? book.activeWorkbookPages : book.pages.filter{$0.archived != true && !$0.exercise && !$0.isWorkbook}) : [book.page]
        guard !pages.isEmpty else{throw CourseFailure("Add a page before sharing this notebook.")}
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let cleaned=String((book.page.workbookName ?? "Sidenote notebook").prefix(64)).replacingOccurrences(of:"/",with:"–").replacingOccurrences(of:":",with:"–")
        let url=folder.appendingPathComponent(all ? cleaned+".pdf":"Sidenote page.pdf")
        var failed=false
        try UIGraphicsPDFRenderer(bounds:full).writePDF(to:url) { pdf in
            for source in pages {
                autoreleasepool {
                    let page=source.forExport(includeTutor:includeTutor)
                    pdf.beginPage()
                    let key=book.directory.appendingPathComponent(page.id.uuidString+".drawing")
                    let ink:PKDrawing
                    if page.id==book.page.id {ink=book.canvas.drawing}
                    else if FileManager.default.fileExists(atPath:key.path) {
                        guard let data=try? Data(contentsOf:key),let decoded=try? PKDrawing(data:data) else{failed=true;return}
                        ink=decoded
                    } else {ink=PKDrawing()}
                    if let key=page.annotation {
                        guard let hit=book.index.hit(key),let sourceURL=hit.pdf,
                              let doc=PDFDocument(url:sourceURL),let original=doc.page(at:(hit.number ?? 1)-1),
                              let reference=original.pageRef else {failed=true;return}
                        let cg=pdf.cgContext
                        cg.saveGState()
                        cg.translateBy(x:0,y:full.height)
                        cg.scaleBy(x:1,y:-1)
                        // Quartz shrinks large pages but won't always enlarge a smaller
                        // source. Apply the same centered aspect fit as the live sheet.
                        let box=reference.getBoxRect(.cropBox).intersection(reference.getBoxRect(.mediaBox))
                        guard !box.isEmpty else {cg.restoreGState();failed=true;return}
                        let rotated=abs(Int(reference.rotationAngle))%180==90
                        let size=rotated ? CGSize(width:box.height,height:box.width) : box.size
                        let fit=min(full.width/size.width,full.height/size.height)
                        cg.translateBy(x:(full.width-size.width*fit)/2,y:(full.height-size.height*fit)/2)
                        cg.scaleBy(x:fit,y:fit)
                        cg.concatenate(reference.getDrawingTransform(.cropBox,rect:CGRect(origin:.zero,size:size),rotate:0,preserveAspectRatio:true))
                        cg.drawPDFPage(reference)
                        cg.restoreGState()
                        if page.textBoxes != nil || page.pictures != nil || page.tutorNotes != nil {
                            let layers=ImageRenderer(content:PaperLayers(page:page,index:book.index))
                            layers.scale=2
                            guard let rendered=layers.uiImage else{failed=true;return}
                            rendered.draw(in:full)
                        }
                        if !ink.strokes.isEmpty {ink.image(from:full,scale:2).draw(in:full)}
                    }else {
                        guard let image=fragment(page:page,index:book.index,drawing:ink,region:full,course:book.courseTitle) else{failed=true;return}
                        image.draw(in:full)
                    }
                }
            }
        }
        if failed {throw CourseFailure("Could not render every page. Your original notebook is unchanged.")}
        return url
    }
}
struct ShareDocument:UIViewControllerRepresentable {
    var url:URL
    func makeUIViewController(context:Context)->UIActivityViewController {UIActivityViewController(activityItems:[url],applicationActivities:nil)}
    func updateUIViewController(_ uiViewController:UIActivityViewController,context:Context){}
}
