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
