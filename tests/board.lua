local b=require("board")
local t=b.empty()
t[1],t[2],t[3],t[4]=1,1,1,1
local o,path,merged,gain=b.move(t,"left")
assert(o[1]==2 and o[2]==2 and o[3]==0 and gain==8 and path[4]==2 and merged[1] and merged[2])
assert(t[1]==1 and t[4]==1)
t[1],t[2],t[3],t[4]=2,1,0,1
o,path,merged,gain=b.move(t,"right")
assert(o[4]==2 and o[3]==2 and gain==4 and not merged[3])
assert(not b.move(t,"up"))
o=b.move(t,"down")
assert(o[13]==2 and o[16]==1)
assert(not b.can_move({1,2,1,2, 2,1,2,1, 1,2,1,2, 2,1,2,1}))
assert(b.can_move({1,2,1,2, 2,1,2,1, 1,2,1,2, 2,1,2,2}))
