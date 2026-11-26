import Foundation
/// All persisted positions are in the 760 × 1040 paper coordinate system.
/// PencilKit reports its content offset in screen points, including centering insets.
struct PageProjection {
    let page: CGSize
    let window: CGSize
    let scale: CGFloat
    let offset: CGPoint

    var scaledSize: CGSize { CGSize(width: page.width * scale, height: page.height * scale) }
    var insetX: CGFloat { max(0, (window.width - scaledSize.width) / 2) }
    var insetY: CGFloat { max(0, (window.height - scaledSize.height) / 2) }
    var center: CGPoint { paperPoint(CGPoint(x: window.width / 2, y: window.height / 2)) }

    func paperPoint(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x + offset.x) / scale, y: (p.y + offset.y) / scale)
    }

    func displayRect(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX * scale - offset.x, y: r.minY * scale - offset.y,
               width: r.width * scale, height: r.height * scale)
    }

    func offsetKeeping(_ p: CGPoint, at focus: CGPoint? = nil) -> CGPoint {
        let x = p.x * scale - (focus?.x ?? window.width / 2)
        let y = p.y * scale - (focus?.y ?? window.height / 2)
        return CGPoint(x: max(-insetX, min(x, scaledSize.width - window.width + insetX)),
                       y: max(-insetY, min(y, scaledSize.height - window.height + insetY)))
    }
}
