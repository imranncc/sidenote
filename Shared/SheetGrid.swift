import Foundation
enum WorkbookLayout:String, Codable, CaseIterable {
    case vertical, horizontal, single
    var title:String {switch self {case .vertical:"Continuous vertical";case .horizontal:"Continuous horizontal";case .single:"Single page"}}
    var icon:String {switch self {case .vertical:"arrow.up.and.down";case .horizontal:"arrow.left.and.right";case .single:"document"}}
}

struct SheetGrid {
    let axis: WorkbookLayout
    let paper: CGSize
    let gap: CGFloat
    let count: Int
    private var vertical:Bool {axis == .vertical}
    private var stride:CGFloat {(vertical ? paper.height:paper.width)+gap}
    func rect(_ pos:Int)->CGRect {
        let lead=CGFloat(pos)*stride
        return CGRect(origin:CGPoint(x:vertical ? 0:lead,y:vertical ? lead:0),size:paper)
    }
    func position(_ p:CGPoint)->Int {
        min(max(0,Int(floor(((vertical ? p.y:p.x)+gap/2)/stride))),max(0,count-1))
    }
}

extension SheetGrid {
    func previews(from a: Int, to b: Int) -> [Int] {
        guard count > 0 else { return [] }
        let start = max(0,min(count - 1,min(a,b)))
        let end = max(0,min(count - 1,max(a,b)))
        return Array(max(0,start - 1)...min(count - 1,end + 1))
    }
}
