
let projection = PageProjection(page: CGSize(width:760,height:1040), window:CGSize(width:800,height:900),
                                scale:2,offset:CGPoint(x:212,y:140))
let region = CGRect(x:160,y:190,width:50,height:110)
let display = projection.displayRect(region)
precondition(projection.paperPoint(display.origin) == region.origin)
precondition(display.size == CGSize(width:100,height:220))
let small = PageProjection(page:projection.page,window:projection.window,scale:0.5,offset:.zero)
precondition(small.offsetKeeping(.zero) == CGPoint(x:-210,y:-190))
precondition(projection.offsetKeeping(projection.center) == projection.offset)
print("PASS Map a zoomed selection back to stored pen coordinates")
