

precondition(DeskPolicy.home([],debug:true))
precondition(DeskPolicy.home(["-uitesting"],debug:false))
precondition(DeskPolicy.home(["-uitesting","-home"],debug:true))
precondition(!DeskPolicy.home(["-uitesting"],debug:true))
print("PASS Open Home by default outside the UI test harness")
