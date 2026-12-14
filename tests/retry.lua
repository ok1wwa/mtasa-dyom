dofile("server_retry.lua")
local R=DyomRetry
local steps={{kind="move"},{kind="animation",seconds=8}}
local live={steps=steps,current=steps[1],index=1,points={{1},{2},{3}},point=2,deadline=9000}
local saved=R.captureAction(live,5000)
live.point=3
local a=R.resumeAction(saved,11000)
assert(a.point==2 and a.deadline==15000 and not a.sentPoint)
a.point=3
assert(R.resumeAction(saved,20000).point==2)
local clip=R.captureAction({steps=steps,current=steps[2],index=2,deadline=8000},5500)
local b=R.resumeAction(clip,12000)
assert(b.index==1 and b.steps[2].seconds==2.5 and steps[2].seconds==8)
local old,p,q={},{},{}
local point={players={[old]={health=75}},items={{carrier=old}},collected={{[old]=true},true}}
local s={guestSkins={},collected={{[old]=true}},retryPoint=point}
R.rebind(s,old,p)
R.rebind(s,p,q)
assert(point.players[q].health==75 and not point.players[p] and not point.players[old])
assert(point.items[1].carrier==q and point.collected[1][q] and s.collected[1][q])
print("Repeated checkpoints, timed actions and reconnects passed.")
