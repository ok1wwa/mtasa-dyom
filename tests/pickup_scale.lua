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
pickupModels={jetpack=370}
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

-- Exercise the editor's live replacement path while no mission is running.
local tick=512
function getTickCount() return tick end
function setElementRotation(e,x,y,z) e.angle=z end
function createPickup(x,y,z,kind,id)
    assert(kind==3 and x==1 and y==2 and z==3)
    return {kind="pickup",id=id}
end
function destroyElement(e)
    local previous=source
    source=e
    events.onClientElementDestroy()
    source=previous
    e.dead=true
end
editor={arrows={},previewArrow=function(group,e,row)
    if row.arrow then editor.arrows[e]={} end
end}
previewElements={pickups={}}
gui={pickupRow=function(row) return row end}
local editorSrc=assert(io.open("client/editor.lua")):read("*a")
assert(loadstring(assert(editorSrc:match("(function editor.previewPickup.-\nend)"))))()
local row={x=1,y=2,z=3,interior=0,kind="weapon",model=348,arrow=true}
editor.previewPickup(1,row)
local native=previewElements.pickups[1]
local arrow=editor.arrows[native]
assert(native.kind=="pickup" and native.id==348)
events.onClientRender()
assert(not native.angle)
row.scale=1.5
editor.previewPickup(1,row)
local scaled=previewElements.pickups[1]
assert(native.dead and arrow.dead and not editor.arrows[native])
assert(scaled.scale==1.5 and scaled.frozen and scaled.collisions==false)
events.onClientRender()
assert(scaled.angle==90)
row.scale,row.customWeapon=1,"24_blue"
editor.previewPickup(1,row)
local custom=previewElements.pickups[1]
tick=1024
events.onClientRender()
assert(scaled.dead and custom.variant=="24_blue" and custom.angle==180)
row.customWeapon=nil
editor.previewPickup(1,row)
assert(custom.dead and previewElements.pickups[1].kind=="pickup")
print("Native editor pick-ups, animated scale and weapon changes, and arrow cleanup passed.")

-- A standard-size jetpack uses the object renderer even if native pickup
-- creation succeeds. Personal visuals disappear on collection or cleanup.
function isPedWearingJetpack(p) return p.jet end
function setPedWearingJetpack(p,state) p.jet=state; return true end
for _,coop in ipairs({false,true}) do
    session={player=host,personalPickups=coop,marks={pickups={}},pickupPointers={},collected={},all={}}
    host.jet=false
    local zone=start(session,{kind="jetpack",model=370,scale=1,interior=0,respawn=0},1)
    local jet=model
    assert(jet.kind=="object" and jet.id==370 and jet.scale==1 and jet.frozen and jet.collisions==false)
    events.onClientRender()
    assert(jet.angle==180 and not host.jet)
    events.onColShapeHit(host,true)
    assert(host.jet and jet.dead)
    events["dyom:personalPickup"](zone,true,3,370)
    assert(model~=jet and not model.dead)
    destroyElement(zone)
    assert(model.dead)
end
function createObject() return false end
local fallback=dyomCreatePickupVisual(370,1,2,3)
assert(fallback.kind=="pickup" and fallback.id==370)
print("Jetpack model, fallback, pickup and cleanup passed.")
