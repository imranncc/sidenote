import SwiftUI

extension PageText {
    var frame: CGRect {
        let font = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
        return CGRect(origin: origin, size: CGSize(width: width, height: ceil(max(font.lineHeight, measured.height)) + 4))
    }

    func fitted(to paper: CGRect) -> PageText {
        var item = self
        item.width = min(paper.width, max(75, width))
        let bounds = item.frame
        item.origin = CGPoint(x: max(paper.minX, min(paper.maxX - bounds.width, origin.x)),
                              y: max(paper.minY, min(paper.maxY - bounds.height, origin.y)))
        return item
    }
}

/// Shared by the editable viewport and PaperBackground's export/tutor render.
struct PlacedTextLayer: View {
    let items: [PageText]
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(items) { item in
                let bounds = item.frame
                Text(item.text)
                    .font(.system(size: item.size, weight: item.bold ? .bold : .regular))
                    .foregroundStyle(Color(ink: item.color))
                    .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
                    .position(x: bounds.midX, y: bounds.midY)
            }
        }
        .frame(width: 760, height: 1040, alignment: .topLeading)
        .clipped()
    }
}

