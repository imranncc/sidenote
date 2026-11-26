import Foundation
/// Shapes become ordinary, editable PencilKit strokes. The preview, persisted
/// drawing, eraser and lasso all use the same paper-space geometry.
enum InkFigure: String, CaseIterable, Codable {
    case line = "Line", arrow = "Arrow", rectangle = "Rectangle", oval = "Oval", triangle = "Triangle"

    var icon: String {
        switch self {
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .oval: "oval"
        case .triangle: "triangle"
        }
    }

    func points(from start: CGPoint, to end: CGPoint, width: CGFloat) -> [CGPoint] {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length >= 4 else { return [] }
        switch self {
        case .line: return [start, end]
        case .arrow:
            let angle = atan2(dy, dx)
            let head = min(length * 0.4, max(14, width * 4.5))
            func point(_ direction: CGFloat) -> CGPoint {
                let heading = angle + direction * .pi / 6
                return CGPoint(x: end.x - head * cos(heading), y: end.y - head * sin(heading))
            }
            return [start, end, point(-1), end, point(1)]
        case .rectangle, .oval, .triangle:
            guard abs(dx) > 3, abs(dy) > 3 else { return [] }
            let rect = CGRect(x: start.x, y: start.y, width: dx, height: dy).standardized
            if self == .oval {
                let samples = max(40, Int(max(rect.width, rect.height) * .pi / 5))
                return (0...samples).map { i in
                    let angle = 2 * CGFloat.pi * CGFloat(i) / CGFloat(samples)
                    return CGPoint(x: rect.midX + rect.width * 0.5 * cos(angle),
                                   y: rect.midY + rect.height * 0.5 * sin(angle))
                }
            }
            if self == .triangle {
                let apex = CGPoint(x: rect.midX, y: rect.minY)
                return [apex, CGPoint(x: rect.maxX, y: rect.maxY),
                        CGPoint(x: rect.minX, y: rect.maxY), apex]
            }
            return [start, CGPoint(x: end.x, y: start.y), end, CGPoint(x: start.x, y: end.y), start]
        }
    }

}
