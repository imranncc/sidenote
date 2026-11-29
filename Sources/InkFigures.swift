import SwiftUI
import PencilKit
extension InkFigure {
    func stroke(points: [CGPoint], width: CGFloat, color: UIColor) -> PKStroke? {
        guard let first = points.first, points.count >= 2 else { return nil }
        var samples = [first]
        // PencilKit smooths paths as B-splines. Duplicate vertices keep square
        // corners, and intermediate points keep a long line locally erasable.
        for (a, b) in zip(points, points.dropFirst()) {
            let n = max(1, Int(ceil(hypot(b.x - a.x, b.y - a.y) / 5)))
            for i in 1...n {
                let t = CGFloat(i) / CGFloat(n)
                samples.append(CGPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y)))
            }
            if self != .oval { samples.append(b); samples.append(b) }
        }
        let path = PKStrokePath(controlPoints: samples.enumerated().map { index, point in
            PKStrokePoint(location: point, timeOffset: Double(index) / 120, size: CGSize(width: width, height: width),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }, creationDate: Date())
        return PKStroke(ink: PKInk(.monoline, color: color), path: path)
    }
}

extension Notebook {
    func replaceInk(_ drawing: PKDrawing, action: String) {
        guard !locked else { return }
        let pageID = page.id
        let before = canvas.drawing
        canvas.drawing = drawing
        strokeCount = drawing.strokes.count
        handwritingRevision += 1
        saveInk()
        canvas.undoManager?.registerUndo(withTarget: self) { book in
            guard book.page.id == pageID else { return }
            book.replaceInk(before, action: action)
        }
        canvas.undoManager?.setActionName(action)
    }
}
