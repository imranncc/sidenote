import Foundation
/// Estimate free paper locally. A low-resolution luminance map also works
/// for scans, charts and worksheets with no selectable text. No OCR.
struct PageWhitespace {
    private let stride=381
    private var dark=[Int](repeating:0,count:381*521)
    private var ready=false
    init(samples:[UInt8]) {
        guard samples.count == 380*520 else{return}
        for y in 0..<520 {
            var row=0
            for x in 0..<380 {
                if samples[y*380+x]<188 {row+=1}
                dark[(y+1)*stride+x+1]=dark[y*stride+x+1]+row
            }
        }
        ready=true
    }
    private func content(in rect:CGRect)->Int {
        let x=max(0,Int(rect.minX/2)),y=max(0,Int(rect.minY/2))
        let r=min(380,Int(ceil(rect.maxX/2))),b=min(520,Int(ceil(rect.maxY/2)))
        return dark[b*stride+r]-dark[y*stride+r]-dark[b*stride+x]+dark[y*stride+x]
    }
    func spot(near point:CGPoint,avoiding occupied:[CGRect])->CGPoint? {
        guard ready, point.x.isFinite, point.y.isFinite else{return nil}
        let point = CGPoint(x:min(350,max(8,point.x)),y:min(1040,max(0,point.y)))
        var closest:CGPoint?,best=CGFloat.infinity
        let taken=occupied.filter{!$0.isNull && !$0.isInfinite}
        for y in Swift.stride(from:CGFloat(32),through:880,by:14) {
            for x in [point.x,CGFloat(179),point.x==36 ? 320:36] {
                let p=CGPoint(x:x,y:y)
                let region=CGRect(origin:p,size:CGSize(width:402,height:138)).insetBy(dx:-8,dy:-6)
                let printed=content(in:region)
                guard printed<15 else{continue}
                let cost=abs(point.y-y)+0.2*abs(point.x-x)+CGFloat(printed)*2+(y<point.y-10 ? 50:0)
                if cost<best && !taken.contains(where:{$0.intersects(region)}) {best=cost;closest=p}
            }
        }
        return closest
    }
}
