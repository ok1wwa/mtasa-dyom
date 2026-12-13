-- Lua 5.1 regression tests for a guest watching a host-synced actor.
resourceRoot,root,localPlayer = {},{},{}
local ped,host = {},{}
local handlers,timers,events = {},{},{}
function addEvent() end
function addEventHandler(name,element,fn)
    handlers[name] = handlers[name] or {}
    table.insert(handlers[name],fn)
end
local function emit(name,...)
    for _,fn in ipairs(handlers[name]) do fn(...) end
end
function setTimer(fn,ms) timers[ms] = fn end
function getElementsByType() return {ped} end
function getTickCount() return 5000 end
function isElement(e) return type(e)=="table" end
function getElementType(e) return e==ped and "ped" or "player" end
function getElementDimension() return 1 end
function getElementInterior() return 0 end
function getElementData(e,key) return e[key] or false end
function isElementSyncer() return false end
function isElementStreamedIn() return true end
function isPedDead() return false end
function isPedInVehicle() return false end
function getPedOccupiedVehicle() return false end
function getPedWeapon() return 0 end
function setPedControlState(e,key,on) e[key]=on end
function getPedAnimation(e) return e.block,e.name end
function setPedAnimation(e,block,name) e.block,e.name=block,name return true end
function triggerServerEvent(name) table.insert(events,name) end
function cancelEvent() end
DyomOptions={attackRadius={default=30}}
ped["dyom:group"]="enemy"
source=ped
dofile("client/actors.lua")
emit("dyom:started",host,{localPlayer})
emit("dyom:pedMovement",host,{[ped]=2})
assert(ped.name=="run_civi")
ped["dyom:actorClip"]={block="TEST",name="wave",duration=2000,loop=false}
emit("onClientElementDataChange","dyom:actorClip")
timers[200]()
assert(ped.name=="wave")
emit("dyom:pedMovement",host,{[ped]=3})
assert(ped.name=="wave")
setPedAnimation(ped)
timers[200]()
assert(not ped.name,"one-shot restarted")
emit("onClientElementStreamOut")
timers[200]()
assert(ped.name=="wave","missing clip after stream-in")
ped["dyom:actorClip"]=nil
setPedAnimation(ped)
emit("dyom:pedMovement",host,{[ped]=10})
assert(ped.fire)
emit("dyom:pedMovement",host,{})
assert(not ped.fire)
dofile("client/coop_combat.lua")
dofile("client/actor_flags.lua")
ped["dyom:headshot"]="instant"
emit("onClientPedDamage",localPlayer,24,9,40)
assert(#events==1 and events[1]=="dyom:headshotKill")
ped["dyom:headshot"]="immune"
emit("onClientPedDamage",localPlayer,24,9,40)
assert(#events==1)
ped["dyom:headshot"]=nil
emit("onClientPedDamage",localPlayer,24,9,40)
assert(#events==2 and events[2]=="dyom:coopPedHit")
print("Guest animation, streaming, melee and headshot relay checks passed.")

local markers,now,visible = {},10000,true
function getTickCount() return now end
function addCommandHandler() end
function createMarker(x,y,z)
    local marker={x=x,y=y,z=z}
    table.insert(markers,marker)
    return marker
end
function setElementInterior(e,i) e.int=i end
function getElementInterior(e) return e.int or 0 end
function setElementDimension() end
function isElementFrozen() return false end
function getElementPosition(e) return e.x,e.y,e.z end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function setElementRotation() end
function setCameraTarget() end
function fadeCamera(e,on) visible=on end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
DyomEnexData={{"a",1,2,3,0,0,10,20,30,90,4},{"b",4,5,6,0,0,10,20,30,90,4}}
dofile("server_enex.lua")
DyomEnex.start({dim=1})
local function enter(marker)
    now=now+4000
    source=marker
    emit("onMarkerHit",localPlayer,true)
    assert(not visible)
end
setElementPosition(localPlayer,4,5,6)
enter(markers[2])
timers[450]()
assert(visible and localPlayer.int==4 and localPlayer.x==10 and localPlayer.y==20)
enter(markers[3])
timers[450]()
assert(visible and localPlayer.int==0 and localPlayer.x==4)
enter(markers[2])
setElementPosition(localPlayer,100,100,100)
timers[450]()
assert(visible and localPlayer.x==100 and localPlayer.int==0)
print("Mapped doorway, shared exit and interrupted fade checks passed.")
