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
function getElementHealth() return 100 end
function isPedInVehicle() return false end
function getPedOccupiedVehicle() return false end
function getPedWeapon() return 0 end
function setPedControlState(e,key,on) assert(type(on)=="boolean",key); e[key]=on end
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
-- a server animation (stored as "dyom:anim", client/anim_sync.lua) is played when the actor comes into view
function getPedAnimationProgress() return 0 end
function setPedAnimationProgress() end
dofile("client/anim_sync.lua")
ped["dyom:anim"]={b="TEST",a="wave",t=2000,l=false,u=false,i=false,f=false,s=4000}
emit("onClientElementStreamIn")
assert(ped.name=="wave")
emit("dyom:pedMovement",host,{[ped]=3})
assert(ped.name=="wave","walk copy must not replace a mission animation")
setPedAnimation(ped)
timers[1000]()
assert(not ped.name,"one-shot restarted")
emit("onClientElementStreamIn")
assert(ped.name=="wave","missing clip after stream-in")
-- a looping clip that went missing is put back
ped["dyom:anim"]={b="TEST",a="idle",t=-1,l=true,u=false,i=false,f=true,s=4000}
setPedAnimation(ped)
timers[1000]()
assert(ped.name=="idle","looping clip repaired")
ped["dyom:anim"]=nil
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
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
DyomEnexData={{"a",1,2,3,0,0,10,20,30,90,4},{"b",4,5,6,0,0,10,20,30,90,4}}
function setElementData() end
function addEvent() end
dofile("tests/support/session.lua")
local landing
function setElementVelocity() end
function triggerClientEvent(p,event,element,...)
    assert(p==localPlayer and element==resourceRoot)
    if event=="dyom:doorFade" then
        local on,ms=...
        assert(ms==450 and on==not visible)
        visible=on
        return
    end
    assert(event=="dyom:doorLanding" and not visible)
    landing={...}
end
dofile("server/server_data.lua")
dofile("server/server_enex.lua")
DyomEnex.start({dim=1})
-- standing in the arrow and pressing E (client/enex.lua sends dyom:enexUse)
function getDistanceBetweenPoints2D(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end
function setElementData() end
local function enter(marker)
    now=now+4000
    localPlayer.x,localPlayer.y,localPlayer.z = marker.x,marker.y,marker.z-1.25
    client,source=localPlayer,resourceRoot
    emit("dyom:enexUse",marker)
    assert(not visible)
end
enter(markers[2])
timers[450]()
assert(visible and localPlayer.int==4 and localPlayer.x==10 and localPlayer.y==20)
enter(markers[3])
timers[450]()
assert(visible and localPlayer.int==0 and localPlayer.x==4)
assert(landing[1]==4 and landing[3]==6 and landing[4]==0 and landing[5]==1)
enter(markers[2])
setElementPosition(localPlayer,100,100,100)
timers[450]()
assert(visible and localPlayer.x==100 and localPlayer.int==0)
print("Mapped doorway, shared exit and interrupted fade checks passed.")

-- The host's current action packet must supersede an earlier gait without
-- cancelling a mission clip that replaced it between packets.
now=50000
local seated=false
function isPedInVehicle() return seated end
function isPedDucked() return false end
function setPedDoingGangDriveby(e,v) e.driveby=v end
function setPedAimTarget(e,x,y,z) e.aim={x,y,z} end
dofile("client/ped_acts.lua")
local function action(t,gait,side,fire)
    emit("dyom:pedActs",host,t,{ped,{gait,0,0,0,0,1,2,3,side,fire,1,2,3,0}})
end
action(1,2,0,0)
assert(ped.forwards and not ped.walk and not ped.sprint, "the copy runs with GTA's own run")
setPedAnimation(ped,"TEST","wave")
ped["dyom:anim"]={b="TEST",a="wave"}
action(2,0,0,0)
assert(ped.name=="wave")
ped["dyom:anim"]=nil
seated=true
action(3,0,-1,1)
assert(ped.driveby and ped.vehicle_fire and ped.vehicle_look_left and ped.aim[3]==3)
action(2,0,0,0)
assert(ped.driveby)
seated=false
action(4,0,0,0)
assert(not ped.driveby and not ped.vehicle_fire and not ped.vehicle_look_left)
print("Remote gait, scripted animation and drive-by handoff passed.")

emit("dyom:clock",5000)
source=ped
ped["dyom:anim"]={b="TEST",a="expired",t=1000,l=true,s=3000}
setPedAnimation(ped)
timers[1000]()
assert(not ped.name,"expired finite loop restarted")

-- The host can also lose a clip when a mission skin replaces the GTA ped.
function isElementSyncer() return true end
ped["dyom:missionModel"]={1,"detective",7}
ped["dyom:anim"]={b="TEST",a="wave",n=5,t=2000,l=false,s=4500}
local plays=0
function setPedAnimation(e,b,a,time)
    plays=plays+1
    e.block,e.name,e.time=b,a,time
end
emit("onClientElementModelChange",7,20001)
timers[50]()
assert(ped.name=="wave" and ped.time==1500)
emit("onClientElementDataChange","dyom:anim")
timers[50]()
assert(plays==1,"an active clip restarted")
emit("onClientElementModelChange",20001,7)
ped["dyom:anim"]={b="TEST",a="idle",n=6,t=-1,l=true,s=5000}
ped.name=nil
timers[50]()
assert(not ped.name,"stale animation callback")
timers[1000]()
assert(ped.name=="idle","custom syncer loop was not repaired")
ped.name=nil
ped["dyom:missionModel"]=nil
timers[1000]()
assert(not ped.name,"standard syncer should be left alone")
print("Custom actor animation recovery on the syncing client passed.")

-- Replay the very same hit on the shooter's client, the syncer and the server.
local guest=localPlayer
local cancelled=false
function cancelEvent() cancelled=true end
function getElementPosition() return 1,1,1 end
function getElementAlpha() return 255 end
function getElementSyncer() return host end
function getElementHealth(e) return e.hp end
function setElementHealth(e,hp) e.hp=hp end
function triggerClientEvent() end
function getTickCount() return now end
localPlayer,source,ped.hp=host,ped,100
local before=#events
emit("onClientPedDamage",guest,24,3,20)
assert(cancelled and #events==before and ped.hp==100,"the syncer's copy must be cancelled")
dofile("tests/support/session.lua")
dofile("server/server_coop_combat.lua")
client,source=guest,resourceRoot
emit("dyom:coopPedHit",ped,24,3,20)
assert(ped.hp==80,"a guest shot is applied only once")
ped["dyom:ai"]={combatMode="Enhanced"}
emit("dyom:coopPedHit",ped,9,3,10)
now=now+249
emit("dyom:coopPedHit",ped,9,3,10)
assert(ped.hp==70)
now=now+1
emit("dyom:coopPedHit",ped,9,3,10)
assert(ped.hp==60)
print("Partner damage, cancellation and server saw interval passed.")
