-- Lua 5.1. Feed real server pickup events to the client for the host.
dofile("modules/options.lua")
local events,timers={},{}
local host,guest={kind="player"},{kind="player"}
local model,session
function guiGetScreenSize() return 800,600 end
function addEvent() end
function addEventHandler(name,target,fn) events[name]=fn end
function getElementType(e) return e.kind end
function isElement(e) return e and not e.dead end
function destroyElement(e) e.dead=true end
function getElementDimension() return 2 end
function getElementInterior() return 0 end
function getElementPosition() return 1,2,3 end
function setElementDimension() end
function setElementInterior() end
function setElementRotation() end
function setElementFrozen(e,state) e.frozen=state end
function setElementCollisionsEnabled(e,state) e.collisions=state end
function setObjectScale(e,scale) e.scale=scale end
function createObject(id) model={kind="object",id=id}; return model end
function createColSphere(x,y,z,r) assert(r==1.35); return {} end
function track(s,list,e) return e end
function eachParticipant(s,fn) fn(host); if s.personalPickups then fn(guest) end end
function activeMember() return true end
function busy() return session end
function isPedInVehicle() return false end
function isElementWithinColShape() return false end
function after(s,ms,fn) timers[ms]=fn end
pickupModels={}
function triggerClientEvent(player,name,root,...)
    if player==host then events[name](...) end
end
dofile("client/mission_effects.lua")
local src=assert(io.open("server/server.lua")):read("*a")
local code=assert(src:match("(local function pickupEffect.-)local function setStartHealth"))
local start=assert(loadstring(code.."return startPickup"))()
for _,coop in ipairs({false,true}) do
    session={player=host,personalPickups=coop,marks={pickups={}},pickupPointers={},collected={},all={}}
    local row={}
    assert(DyomOptions.apply(DyomOptions.pickups,{scale=1.75,respawn=2},row))
    row.interior=0
    start(session,row,1)
    assert(model.id==1274 and model.scale==1.75 and model.frozen and model.collisions==false)
    local first=model
    events.onColShapeHit(host,true)
    assert(first.dead)
    if coop then assert(session.collected[1][host] and not session.collected[1][guest])
    else assert(session.collected[1]==true) end
    timers[2000]()
    assert(model~=first and model.scale==1.75 and isElement(model))
    events["dyom:ended"]()
    assert(model.dead)
end
print("Scaled solo and co-op pick-ups, collection, respawn and cleanup passed.")

local take,granted
function offerWeapon(s,shape,id,fn) assert(id==24); take=fn end
function getSlotFromWeapon(id) assert(id==24); return 2 end
function giveWeapon(p,id,ammo) assert(id==24 and ammo==40); return true end
DyomTrunk={replaceVariant=function(p,slot,id) assert(slot==2); granted={p,id} end}
DyomMissionModels={pickup=function(e,id) e.variant=id end}
for _,coop in ipairs({false,true}) do
    session={player=host,personalPickups=coop,marks={pickups={}},pickupPointers={},collected={},all={}}
    start(session,{kind="weapon",weapon=24,customWeapon="24_blue",ammo=40,interior=0,respawn=0},1)
    assert(model.id==348 and model.variant=="24_blue" and model.scale==1 and not model.dead)
    take(host)
    assert(model.dead and granted[1]==host and granted[2]=="24_blue")
    if coop then
        take(guest)
        assert(granted[1]==guest and granted[2]=="24_blue")
    end
end
print("Custom pick-up display and collection passed.")
