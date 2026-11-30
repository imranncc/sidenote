import SwiftUI
import PencilKit
import Vision
import CoreImage

/// A temporary index for a user's explicit Find command. The resulting
/// strings stay inside the page picker and never enter a tutor request.
@MainActor @Observable final class InkLookup {
    private(set) var text:[UUID:String]=[:]
    private(set) var progress:String?
    private(set) var status:String?
    func scan(_ ids:[UUID],folder:URL)async {
        text=[:];status=nil;progress="Checking written pages…"
        defer {progress=nil}
        var written=0,failures=0
        for (i,id) in ids.enumerated() {
            guard !Task.isCancelled else{return}
            let url=folder.appendingPathComponent(id.uuidString+".drawing")
            guard FileManager.default.fileExists(atPath:url.path) else{continue}
            do {
                guard let image=try Self.render(url) else{continue}
                written+=1;progress="Reading handwriting · \(i+1) of \(ids.count)"
                let value=try await Task.detached(priority:.utility){try Self.candidates(image)}.value
                guard !Task.isCancelled else{return}
                if !value.isEmpty {text[id]=value}
            }catch{failures+=1}
        }
        if failures>0 {status="Some ink couldn’t be read. You can still search the printed and typed text."}
        else if written==0 {status="No handwriting yet."}
        else if text.isEmpty {status="No words recognized. Handwriting search may miss formulas or symbols."}
        else {status="Searching handwriting on this iPad. Close word matches are labeled. Symbols and formulas can be missed."}
    }
    /// Keep likely alternatives for ambiguous letters and separately detected
    /// fragments. No transcription is substituted for the actual writing.
    private nonisolated static func candidates(_ image:CGImage)throws ->String {
        let words=try recognize(image)
        guard words.isEmpty else {return words}
        // Thin strokes on a blank page can be missed by both Vision passes.
        // Retry once on a bolder copy, leaving the student's drawing untouched.
        let source=CIImage(cgImage:image)
        let bold=source.clampedToExtent().applyingFilter("CIMorphologyMinimum",parameters:[kCIInputRadiusKey:2])
        guard let copy=CIContext().createCGImage(bold,from:source.extent) else{return words}
        return try recognize(copy)
    }
    private nonisolated static func recognize(_ image:CGImage)throws ->String {
        let exact=VNRecognizeTextRequest()
        exact.recognitionLevel = .accurate
        exact.usesLanguageCorrection=true
        exact.recognitionLanguages=["en-US"]
        let shapes=VNRecognizeTextRequest()
        shapes.recognitionLevel = .fast
        shapes.usesLanguageCorrection=false
        try VNImageRequestHandler(cgImage:image).perform([exact,shapes])
        var candidates=[String]()
        for pass in [exact,shapes] {
            let rows=(pass.results ?? []).map{$0.topCandidates(5).map(\.string)}
            candidates += rows.flatMap{$0}
            candidates.append(rows.compactMap(\.first).joined())
        }
        return candidates.filter{!$0.isEmpty}.joined(separator:"\n")
    }
    typealias Match = InkText.Match
    func match(_ query:String,on id:UUID)->Match {
        InkText(text:text).match(query,on:id)
    }

    private static func render(_ file:URL)throws -> CGImage? {
        let drawing=try PKDrawing(data:Data(contentsOf:file))
        guard !drawing.strokes.isEmpty else{return nil}
        let rect=drawing.bounds.insetBy(dx:-20,dy:-20).intersection(PageRenderer.full)
        guard !rect.isEmpty else{return nil}
        let format=UIGraphicsImageRendererFormat()
        format.opaque=true;format.scale=2
        return UIGraphicsImageRenderer(size:rect.size,format:format).image { ctx in
            let bounds=CGRect(origin:.zero,size:rect.size)
            UIColor.white.setFill();ctx.fill(bounds)
            drawing.image(from:rect,scale:2).draw(in:bounds)
        }.cgImage
    }
}

extension InkLookup {
    func clear(){text=[:];status=nil;progress=nil}
}
struct InkLookupControls:View {
    let book:Notebook
    let lookup:InkLookup
    @State private var active=false
    var body:some View {
        VStack(alignment:.leading,spacing:6){
            HStack {
                Button(active ? "Stop searching ink":"Search handwriting",systemImage:active ? "xmark.circle":"pencil.and.scribble") {
                    active.toggle()
                }.accessibilityIdentifier("find-ink")
                Spacer()
                if active,let progress=lookup.progress {
                    ProgressView().controlSize(.small);Text(progress).foregroundStyle(.secondary)
                }
            }.font(.subheadline.weight(.medium))
            if active,let status=lookup.status {Text(status).font(.footnote).foregroundStyle(.secondary)}
        }.task(id:active){
            if active {
                book.saveInk()
                await lookup.scan(book.pages.filter{$0.workbookID==book.page.workbookID}.map(\.id),folder:book.directory)
            }else{lookup.clear()}
        }
    }
}
