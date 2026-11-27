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

