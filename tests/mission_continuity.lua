-- Lua 5.1. Run actual mission transitions, including a warp without an entry event.
local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
local nextId=0
local function start(m)
    nextId=nextId+1
    local h,g={name="host"..nextId},{name="guest"..nextId}
    m.start,m.name={},"Continuity"
    table.insert(m.objectives,{type="countdown",seconds=60})
    local clean,err=DyomCore.clean(m)
    assert(clean,err)
    clean.player.skin=7
    DyomCore.start(h,clean,false,{g})
    tm[1200]()
    return DyomCore.running[h],h,g
end
local function step(ms)
    clock.now=clock.now+(ms or 150)
    tm[ms or 150]()
end
local function rejoin(g)
    source=g
    ev.onPlayerQuit("Timed out")
    local back={name=g.name}
    cmd.dyomrejoin(back)
    return back
end
local s,h,g=start({vehicles={{model=411}},objectives={
    {type="warp",target=1,seat=0},{type="enter",target=1}}})
step()
assert(DyomCore.seatedIn(s,h,s.vehs[1],0) and DyomCore.seatedIn(s,g,s.vehs[1],1))
step()
assert(s.idx==3)
s,h,g=start({vehicles={{model=411}},objectives={
    {type="warp",target=1,warpPlayer=2,seat=0},{type="retryPoint"},{type="enter",target=1}}})
step()
step(100)
assert(s.idx==3 and g.car==s.vehs[1])
DyomCore.fail(s,"test")
client,source=h,resourceRoot
ev["dyom:retryDecision"](s.retryTicket,true,false)
step(100)
s=DyomCore.running[h]
assert(s.assignedCars[g]==s.vehs[1] and DyomCore.seatedIn(s,g,s.vehs[1],0))
step()
assert(s.idx==4)

s,h,g=start({objectives={{type="checkpoint",x=80,y=0,z=0,size=2}}})
g.x=80
step()
local back=rejoin(g)
assert(back.x<10 and s.idx==1)
h.x=80
step()
assert(s.idx==2,"Rejoining must preserve an earlier arrival at the current checkpoint")

local visible={}
function triggerClientEvent(to,name,_,shape,value)
    if name=="dyom:personalPickup" then visible[to]=value end
end
s,h,g=start({objectives={{type="collect",model=1240}}})
ev.onColShapeHit(g,true)
back=rejoin(g)
assert(visible[back]==false,"The one-time objective model must stay hidden")
ev.onColShapeHit(h,true)
step()
assert(s.idx==2)

s,h,g=start({pickups={{kind="health",amount=10,respawn=5}},objectives={{type="checkpoint",x=50}}})
ev.onColShapeHit(g,true)
back=rejoin(g)
assert(visible[back]==false)
back.hp=40
ev.onColShapeHit(back,true)
assert(back.hp==40,"Rejoining must not bypass a personal respawn timer")
step(5000)
assert(visible[back]==true)
ev.onColShapeHit(back,true)
assert(back.hp==50)
-- A guest absent from a successful collection can return after its item
-- has disappeared. Personal rewards stay available while still on the map.
s,h,g=start({pickups={{kind="health",amount=10,hide=2}},
    objectives={{type="collectSet",pickups="1"},{type="countdown",seconds=3},
        {type="checkpoint",x=0,y=0,z=0,size=5,pickups="1"}}})
source=g
ev.onPlayerQuit("Timed out")
ev.onColShapeHit(h,true)
step()
assert(s.idx==2)
back={name=g.name}
cmd.dyomrejoin(back)
assert(visible[back]==true and back.hp==50)
step(3000)
assert(s.idx==3 and not isElement(s.pickups[1]))
step()
assert(s.idx==4 and back.hp==50,"An expired prerequisite may not strand a returning player")

-- A guest joining a shot sees the current frame and is released at its end.
local messages={}
function triggerClientEvent(to,event,_,...)
    if to and to.name then messages[event]={to,...} end
end
s,h,g=start({music="https://example.org/music.ogg",musicMuteFrom=1,
    objectives={{type="cutscene",mode="linear",seconds=8,cx=15,cy=2,cz=5,lx=13,ly=2,lz=4,
        ex=25,ey=2,ez=5,elx=23,ely=2,elz=4,sound="https://example.org/ambient.ogg",soundLoop=true}}})
clock.now=clock.now+2500
back=rejoin(g)
local msg=assert(messages["dyom:cutscene"])
assert(msg[1]==back and msg[2].elapsed==2500 and msg[4]==h and not msg[2].loadFirst)
assert(s.parked[back] and getElementAlpha(back)==0 and back.x>15)
assert(messages["dyom:musicGate"][2]==true and messages["dyom:objectiveSound"][4]==true)
local stale=msg[2].ticket
tm[8000]()
assert(s.idx==2 and getElementAlpha(back)==255 and back.x<5)
-- A distant camera waits for the current host, even if a stale report
-- for the same objective index arrives during the loading window.
s,h,g=start({objectives={{type="cutscene",mode="static",seconds=6,cx=315,cy=2,cz=5,lx=313,ly=2,lz=4}}})
client,source=h,resourceRoot
ev["dyom:cutsceneReady"](1,stale)
assert(s.cutsceneLoaded)
clock.now=clock.now+1800
ev["dyom:cutsceneReady"](1,s.lastObjective.ticket)
assert(not s.cutsceneLoaded)
clock.now=clock.now+750
back=rejoin(g)
msg=messages["dyom:cutscene"]
assert(msg[1]==back and msg[2].elapsed==750 and not msg[2].loadFirst)
tm[6000]()
assert(s.idx==2 and back.x<5 and h.x<5)
s,h,g=start({objectives={{type="message",text="Look",seconds=5}}})
clock.now=clock.now+1250
back=rejoin(g)
msg=assert(messages["dyom:subtitle"])
assert(msg[1]==back and msg[2]=="Look" and msg[3]==3750)
print("Scripted seats, retry, individual progress and co-op cutscenes passed.")
