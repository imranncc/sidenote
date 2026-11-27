import SwiftUI
import UIKit
extension PageWhitespace {
    @MainActor init(page:NotePage,index:CourseIndex,course:String) {
        self.init(samples:Self.samples(page:page,index:index,course:course))
    }
    @MainActor private static func samples(page:NotePage,index:CourseIndex,course:String) -> [UInt8] {
        var plain=page
        plain.tutorNotes=nil;plain.pictures=nil;plain.textBoxes=nil
        let renderer=ImageRenderer(content:PaperBackground(page:plain,index:index,course:course))
        renderer.scale=0.5
        guard let bitmap=renderer.cgImage else{return []}
        var samples=[UInt8](repeating:255,count:380*520)
        let rendered=samples.withUnsafeMutableBytes { pixels -> Bool in
            guard let c=CGContext(data:pixels.baseAddress,width:380,height:520,bitsPerComponent:8,bytesPerRow:380,
                                  space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue) else{return false}
            c.draw(bitmap,in:CGRect(x:0,y:0,width:380,height:520))
            return true
        }
        return rendered ? samples : []
    }
}
