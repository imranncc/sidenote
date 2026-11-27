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
}
