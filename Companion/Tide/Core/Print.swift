
import Foundation
import CoreGraphics

struct Layers {
    var original = true
    var ink = true
    var tutor = false
}

extension Book {
    func render(_ bytes: Data, layers: Layers = Layers()) throws -> Data {
        guard CourseImport.key(bytes) == digest,
              let provider = CGDataProvider(data: bytes as CFData),
              let document = CGPDFDocument(provider), let source = document.page(at: page)
        else { throw CourseFailure("Restore the original") }
        var rect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &rect, nil)
        else { throw CourseFailure("Cannot create sheet") }
        context.beginPDFPage(nil)
        if layers.original && scratch == 0 {
            context.saveGState()
            context.concatenate(source.getDrawingTransform(.mediaBox, rect: rect, rotate: 0, preserveAspectRatio: true))
            context.drawPDFPage(source)
            context.restoreGState()
        }
        if layers.ink {
            context.setLineWidth(4)
            for path in lines[sheet] ?? [] {
                context.addLines(between: path.map { CGPoint(x: $0.x, y: 792 - $0.y) })
                context.strokePath()
            }
        }
        if layers.tutor {
            context.setFillColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1)
            context.fill(CGRect(x: 520, y: 390, width: 30, height: 12))
        }
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
