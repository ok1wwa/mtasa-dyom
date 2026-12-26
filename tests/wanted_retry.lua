local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
local function no() return false end
local D=DyomOptions
function setPlayerWantedLevel(p,n) p.stars=n end
local reports={}
local signals=0
function triggerClientEvent(to,event,_,stars,lock,disabled)
    if event=="dyom:wantedAdvance" then signals=signals+1 end
    if event=="dyom:wantedSync" then reports[#reports+1]={stars,lock,disabled} end
end
getResourceFromName=no
dofile("modules/objects.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")
dofile("server/server_objects.lua")
dofile("server/server_wanted.lua")
dofile("server/server_traffic.lua")
local function run(h,level)
    local m={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,armour=0,weapon=0,weapons=""},
      peds={},pickups={},vehicles={},objectives={level,{type="retryPoint",timeLimit=0,retryName="X"},{type="countdown",timeLimit=0,seconds=300}}}
    source,client=resourceRoot,h
    assert(D.checkMission(m))
    DyomCore.start(h,m,false)
    tm[1200]()
    tm[150]()
    tm[100]()
    return DyomCore.running[h],m
end
local h={name="X"}
local s,m=run(h,{type="setWantedLevel",stars=3,lockWanted=true,timeLimit=0})
assert(s.idx==3 and h.stars==3 and reports[#reports][2])
clock.now=clock.now+5000
DyomCore.fail(s,"test")
ev["dyom:retryDecision"](s.retryTicket,true,false)
tm[100]()
assert(DyomCore.running[h].idx==3 and h.stars==3 and reports[#reports][2])
local p={name="Y"}
local t=run(p,{type="setWantedLevel",stars=1,maxStars=1,timeLimit=0})
assert(p.stars==1)
assert(DyomWanted.bribe(p))
assert(p.stars==0)
for i=1,15 do
    clock.now=clock.now+3000
    ev["dyom:wantedCrime"]("explosion")
end
assert(p.stars==1)
for _,delay in ipairs({50,150}) do
    local q={name="Z"..delay}
    local u,mq=run(q,{type="setWantedLevel",stars=2,lockWanted=true,timeLimit=0})
    clock.now=clock.now+2500
    DyomCore.fail(u,"test")
    client=p
    assert(D.checkMission({objectives={{type="countdown",timeLimit=0,seconds=60}},peds={},vehicles={},pickups={}}))
    clock.now=clock.now+delay
    client=q
    tm[150]=nil
    signals=0
    ev["dyom:retryDecision"](u.retryTicket,true,true)
    tm[1200]()
    if tm[150] then tm[150]() end
    assert(q.stars==2 and DyomCore.running[q].idx==2 and signals==0)
end
print("Wanted state, bribe limits and concurrent restart passed.")
-- Two hosts can play the same cached mission. Neither module may
-- temporarily turn the objective into a cutscene or advance the other run.
local a,b={name="a"},{name="b"}
local _,shared=run(a,{type="setTraffic",trafficEnabled=false,timeLimit=0})
DyomCore.start(a,shared,false)
tm[1200]()
local first=tm[150]
DyomCore.start(b,shared,false)
tm[1200]()
local second=tm[150]
first()
assert(DyomCore.running[a].idx==2 and DyomCore.running[b].idx==1)
assert(shared.objectives[1].type=="setTraffic")
second()
assert(DyomCore.running[b].idx==2)
local stale=tm[100]
DyomCore.start(b,shared,false)
tm[1200]()
stale()
assert(DyomCore.running[b].idx==1 and DyomObjects._session(b).run==DyomCore.running[b])

local objectHost={name="Object"}
local objectMission={start=shared.start,player=shared.player,vehicles={},peds={},pickups={},
    objectives={{type="destroyObject",target=1,timeLimit=0},shared.objectives[3]}}
DyomCore.start(objectHost,objectMission,false)
DyomObjects._session(objectHost).objects[1]={broken=true}
tm[1200]()
tm[150]();tm[50]()
assert(DyomCore.running[objectHost].idx==2 and objectMission.objectives[1].type=="destroyObject")
print("Server-side traffic and object completion is confined to the active session.")
