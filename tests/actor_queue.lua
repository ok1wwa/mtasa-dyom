-- Lua 5.1. Simulate a syncing client receiving one route point per server update.
resourceRoot,root,localPlayer = {},{},{}
DyomPedSync={isExiting=function() return false end}
local ped = {["dyom:group"]="neutral"}
local events,timers = {},{}
function addEvent() end
function addEventHandler(name,element,fn)
    events[name]=events[name] or {}
    table.insert(events[name],fn)
end
function setTimer(fn,ms) timers[ms]=fn end
local function change(key,value)
    local old=ped[key]
    ped[key]=value
    source=ped
    for _,fn in ipairs(events.onClientElementDataChange) do fn(key,old,value) end
end
function getElementsByType() return {ped} end
function isElement(e) return type(e)=="table" end
function getElementType() return "ped" end
function isElementStreamedIn() return true end
function isElementSyncer() return true end
function getElementDimension() return 100 end
function getElementInterior() return 0 end
function getDistanceBetweenPoints2D(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end
function getTickCount() return 1000 end
function getElementData(e,key) return e[key] end
function setElementRotation() end
function processLineOfSight() return false end
function getElementVelocity() return 0,0,0 end
function setElementVelocity() end
function isPedDead() return false end
isPedInVehicle,isPedDucked,isElementFrozen,getPedOccupiedVehicle=isPedDead,isPedDead,isPedDead,isPedDead
function setPedControlState(e,key,on) assert(type(on)=="boolean",key); e[key]=on end
local plays=0
function getPedAnimation(e) return e.block,e.name end
function setPedAnimation(e,b,a) e.block,e.name=b,a; plays=plays+1 end
dofile("modules/options.lua")
function isElementAttached() return false end
dofile("client/combat_tactics.lua")
dofile("client/actors.lua")
dofile("client/anim_sync.lua")

-- Run the real server queue, including its 150 ms tick and the data-change
-- events delivered to the client. Simulate a missing native animation packet.
local position=0
function getElementPosition() return position,0,0 end
DyomPackages={}
dofile("server/server_data.lua")
dofile("server/server_library.lua")
function getValidPedModels() return {} end
function getThisResource() end
function getResourceInfo() return "test" end
function addCommandHandler() end
function setElementData(e,key,v) if e==ped then change(key,v) end end
function removeElementData(e,key) setElementData(e,key,nil) end
local server=setmetatable({setPedAnimation=function(_,b,a,t,l)
    change("dyom:anim",{b=b,a=a,n=1,s=1000,t=t,l=l})
    return true
end},{__index=_G})
dofile("tests/support/session.lua")
local loadServer=assert(loadfile("server/server.lua","t",server))
if setfenv then setfenv(loadServer,server) end
loadServer()
local queue={index=0,steps={
    {kind="move",path="2,0,0;4,0,0",speed="run",timeout=0},
    {kind="animation",block="TEST",anim="wave",seconds=2,loop=false}
}}
server.DyomCore.running[localPlayer]={peds={},actorActions={[ped]=queue}}
timers[150]()
timers[200]()
assert(ped.forwards and not ped.walk,"slowed to a walk at an intermediate point")
position=2
timers[150]()
timers[200]()
assert(ped.forwards and ped.walk,"must brake at the end")
-- Server finishes the route between two AI ticks.
position=4
timers[150]()
assert(queue.current.kind=="animation")
assert(not ped.forwards and not ped.walk,"stale movement controls at the animation boundary")
local function clip(serial)
    change("dyom:anim",{b="TEST",a="wave",n=serial,s=1000,t=2000,l=false})
    change("dyom:actionStep",{kind="animation"})
end
timers[50]()
assert(plays==1 and ped.name=="wave","missed clip was not recovered")
clip(2)
timers[50]()
assert(plays==1,"restarted an active clip")
ped.block,ped.name=nil,nil
clip(3)
change("dyom:actionStep",nil)
change("dyom:anim",nil)
timers[50]()
assert(plays==1,"restarted a cancelled action")
print("Actor queue pace, movement release and animation handoff passed.")

-- Two short legs through a doorway. Both points used to fit inside the
-- sprint arrival radius, so the server started the animation at the spawn.
local interior,y,z=0,0,0
function getElementInterior() return interior end
function getElementPosition() return position,y,z end
local function startRoute(path)
    position,y,z=0,0,0
    queue={index=0,steps={
        {kind="move",path=path,speed="sprint",timeout=0},
        {kind="animation",block="TEST",anim="wave",seconds=2,loop=false}
    }}
    server.DyomCore.running[localPlayer].actorActions[ped]=queue
    timers[150]()
    timers[150]()
    timers[200]()
end
for _,room in ipairs({0,3}) do
    interior=room
    startRoute("1,0,0;1,1,0")
    assert(queue.point==1 and ped.forwards,"skipped the doorway")
    position=1
    timers[150]()
    timers[200]()
    assert(queue.point==2 and ped.forwards,"skipped the turn")
    y=1
    timers[150]()
    assert(queue.current.kind=="animation" and not ped.forwards)
end
startRoute("1,0,0")
assert(queue.point==1 and ped.forwards,"skipped a single indoor point")
startRoute("1,0,3")
position=1
timers[150]()
timers[200]()
assert(queue.point==1 and not ped.forwards,"accepted or walked away from a point on another floor")
z=3
timers[150]()
assert(queue.current.kind=="animation")
interior=0
startRoute("1,0,0;12,0,0")
assert(queue.point==2 and ped.sprint,"changed the arrival radius on an open route")
local loop={{0,0,0},{10,0,0},{0,1,0}}
assert(DyomOptions.tightActorPoint(loop,1,true,0) and DyomOptions.tightActorPoint(loop,3,true,0))
assert(not DyomOptions.tightActorPoint(loop,2,true,0))
print("Short turns, indoor stops, floor separation and open routes passed.")

-- The actor's game has the whole route: at an intermediate point it walks straight on to the next one, without
-- waiting for the server (which sees the actor only a few times a second) to notice and send the next point.
interior=0
startRoute("5,0,0;10,0,0;15,0,0")
assert(ped.forwards and ped.sprint)
position=5
timers[200]()   -- the actor's game only: no server tick in between
assert(ped.forwards and ped.sprint,"stopped at an intermediate point")
timers[150]()   -- the server sees it pass the point later
position=10
timers[200]()
assert(ped.forwards,"stopped at the second point")
timers[150]()
position=15
timers[200]()
assert(not ped.forwards,"stops at the end")
timers[150]()
assert(queue.current.kind=="animation")
-- a looping route goes round without stopping
position,y,z=0,0,0
queue={index=0,steps={{kind="move",path="5,0,0;5,5,0;0,5,0",speed="walk",timeout=0,loop=true}}}
server.DyomCore.running[localPlayer].actorActions[ped]=queue
timers[150]()
timers[200]()
for _,p in ipairs({{5,0},{5,5},{0,5},{5,0},{5,5}}) do
    position,y=p[1],p[2]
    timers[200]()
    assert(ped.forwards,"a loop stopped at a point")
end
print("Whole routes: no stop at intermediate points, loops go round.")
