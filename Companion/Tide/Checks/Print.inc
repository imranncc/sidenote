
var marked = first
try marked.ink(stroke)
let clean = try marked.render(pdf, layers: Layers(ink: false))
let written = try marked.render(pdf)
precondition(PDFDocument(data: written)?.pageCount == 1)
precondition(written != clean)
mustFail { _ = try marked.render(second) }
let scratchPrint = try notes.render(pdf)
precondition((PDFDocument(data: scratchPrint)?.string ?? "").isEmpty)
print("PASS Render a selected sheet with independent ink and paper layers")

func pixels(_ bytes: Data) -> [UInt8] {
    let page = CGPDFDocument(CGDataProvider(data: bytes as CFData)!)!
    var rgba = [UInt8](repeating: 255, count: 612 * 792 * 4)
    rgba.withUnsafeMutableBytes { storage in
        let canvas = CGContext(data: storage.baseAddress, width: 612, height: 792,
                               bitsPerComponent: 8, bytesPerRow: 612 * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        canvas.drawPDFPage(page.page(at: 1)!)
    }
    return rgba
}
let plainPixels = pixels(clean)
let inkPixels = pixels(written)
let shared = try marked.render(pdf, layers: Layers(tutor: true))
let cuePixels = pixels(shared)
let cue = (396 * 612 + 535) * 4
precondition(inkPixels != plainPixels && cuePixels[cue + 1] < 80 && inkPixels[cue + 1] > 180)
let onlyInk = try marked.render(pdf, layers: Layers(original: false))
precondition(pixels(onlyInk) == pixels(scratchPrint) && pixels(onlyInk) != inkPixels)
print("PASS raster layer controls")
