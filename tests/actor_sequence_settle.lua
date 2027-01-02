-- Lua 5.1: the actor sequence. An animation after a walk waits until the actor has stopped; the actor's game
-- plays a sequence animation again if GTA dropped it; an enemy that notices a player keeps the steps scheduled
-- for an objective still to come (and the steps after them).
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
now=1000
function getTickCount() return now end
function getElementData(e,key) return e[key] end
function setElementRotation() end
function processLineOfSight() return false end
velocity=0
function getElementVelocity() return velocity,0,0 end
local zeroed
function setElementVelocity(e,x,y,z) velocity=x; zeroed=true end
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
local mission={peds={},actorActions={},idx=1,alerted={},groupNow={}}
server.DyomCore.running[localPlayer]=mission
local function tick(ms) now=now+(ms or 150); timers[150](); timers[200]() end

-- 1. walk, then an animation: it waits while the actor still runs, then stops it and plays
local queue={index=0,steps={
    {kind="move",path="2,0,0",speed="run",timeout=0},
    {kind="animation",block="TEST",anim="wave",seconds=2,loop=false}}}
mission.actorActions[ped]=queue
position=0
tick()
position=2
velocity=0.08          -- 4 m/s: still running when the server sees the last point
zeroed=false
tick()
assert(not (queue.current and queue.current.kind=="animation"),"waits while the actor still runs")
velocity=0.005
tick()
assert(queue.current and queue.current.kind=="animation" and zeroed,"stopped, then the animation")
assert(not ped.forwards,"no walking under the animation")
print("An animation after a walk starts once the actor has stopped.")

-- an actor that keeps sliding does not hold the animation up for more than 0.8 s
queue={index=0,steps={
    {kind="move",path="2,0,0",speed="run",timeout=0},
    {kind="animation",block="TEST",anim="wave",seconds=2,loop=false}}}
mission.actorActions[ped]=queue
position=0
tick()
position=2
velocity=0.08
for _=1,7 do tick() end
assert(queue.current and queue.current.kind=="animation","plays after 0.8 s at the latest")

-- 2. GTA dropped the clip: the actor's game plays it again (a one-shot only in its first second)
ped.block,ped.name=nil,nil
local before=plays
tick(100)
assert(plays>before and ped.name=="wave","a dropped clip is played again")
ped.block,ped.name=nil,nil
before=plays
now=now+1500
timers[200]()
assert(plays==before,"a one-shot is not restarted after its first second")
print("A sequence animation GTA dropped is played again.")

-- 3. an enemy noticing a player keeps the steps scheduled for a later objective, and those after them
mission.actorActions[ped]=nil
local alerting={index=0,steps={
    {kind="move",path="50,0,0",speed="walk",timeout=0},
    {kind="animation",block="TEST",anim="point",seconds=1,loop=false,objective=3},
    {kind="animation",block="TEST",anim="wave",seconds=1,loop=false}}}
mission.actorActions[ped]=alerting
position=0
tick()
assert(alerting.current and alerting.current.kind=="move")
server.DyomCore.alertActor(mission,ped)
assert(mission.actorActions[ped]==alerting and alerting.index==1 and not alerting.current,"the scheduled steps stay")
tick()
assert(not alerting.current,"they wait for their objective")
mission.idx=3
tick()
assert(alerting.current and alerting.current.anim=="point","the scheduled step plays at its objective")
now=now+1200
tick()
assert(alerting.current and alerting.current.anim=="wave","and the step after it follows")
print("An enemy that notices a player still does the steps scheduled for later objectives.")
