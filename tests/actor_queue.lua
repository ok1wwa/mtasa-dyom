-- Lua 5.1. Simulate a syncing client receiving one route point per server update.
resourceRoot,root,localPlayer = {},{},{}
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
function isPedDead() return false end
isPedInVehicle,isPedDucked,isElementFrozen,getPedOccupiedVehicle=isPedDead,isPedDead,isPedDead,isPedDead
function setPedControlState(e,key,on) e[key]=on end
local plays=0
function getPedAnimation(e) return e.block,e.name end
function setPedAnimation(e,b,a) e.block,e.name=b,a; plays=plays+1 end
dofile("options.lua")
dofile("client/actors.lua")
dofile("client/anim_sync.lua")

-- Run the real server queue, including its 150 ms tick and the data-change
-- events delivered to the client. Simulate a missing native animation packet.
local position=0
function getElementPosition() return position,0,0 end
DyomPackages={}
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
local loadServer=assert(loadfile("server.lua","t",server))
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
