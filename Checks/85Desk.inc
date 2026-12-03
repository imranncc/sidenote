

precondition(DeskPolicy.home([],debug:true))
precondition(DeskPolicy.home(["-uitesting"],debug:false))
precondition(DeskPolicy.home(["-uitesting","-home"],debug:true))
precondition(!DeskPolicy.home(["-uitesting"],debug:true))
print("PASS Open Home by default outside the UI test harness")


precondition(!DeskPolicy.wide(CGSize(width:899,height:610)))
precondition(!DeskPolicy.wide(CGSize(width:900,height:900)))
precondition(DeskPolicy.wide(CGSize(width:900,height:700)))
precondition(DeskPolicy.rail(900,requested:-200) == 285)
precondition(DeskPolicy.rail(900,requested:999) == 555)
precondition(DeskPolicy.rail(1200,requested:410) == 410)
print("PASS Keep room for handwriting when resizing the tutor")
