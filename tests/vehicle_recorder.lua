-- Simulate Enter near a vehicle while saving an editor route.
root,resourceRoot,localPlayer={},{},{}
local events,vehicle={},{}
local held,now,enabled,cancelled=nil,0,true,false
local function noop() end
addEvent,triggerServerEvent,outputChatBox=noop,noop,noop
function addEventHandler(name,_,fn) events[name]=fn end
function guiGetScreenSize() return 1280,720 end
function dyomEditorMenuKey() return "u" end
function isControlEnabled(key) assert(key=="enter_exit"); return enabled end
function toggleControl(key,value)
    assert(key=="enter_exit" and not (held and value))
    enabled=value
end
function cancelEvent() cancelled=true end
function getKeyState(key) return key==held end
function getTickCount() return now end
function getVehicleType() return "Automobile" end
function isElement(e) return e==vehicle end
function getPedOccupiedVehicle() return vehicle end
function getElementPosition() return now/100,0,10 end
function getElementRotation() return 0,0,0 end
getElementVelocity=getElementRotation
getPedAnalogControlState,getPedControlState=noop,noop
isMTAWindowActive,guiGetInputEnabled=noop,noop

dofile("modules/carrec.lua")
dofile("client/vehicle_recorder.lua")
for _,key in ipairs({"enter","num_enter"}) do
    local saved
    assert(dyomStartVehicleRecord({model=400},{},function(route)
        assert(not held and not saved)
        saved=assert(DyomCarrec.decode(route))
    end))
    assert(not enabled)
    events["dyom:recReady"](vehicle)
    events.onClientKey("r",true)
    now=now+500
    cancelled,held=false,key
    events.onClientKey(key,true)
    assert(cancelled)
    now=now+1000
    events.onClientPreRender()
    assert(dyomCarrecBusy() and not enabled and not saved)
    held=nil
    events.onClientKey(key,false)
    events.onClientPreRender()
    assert(enabled and not dyomCarrecBusy() and saved.duration==500)
    cancelled=false
    events.onClientKey(key,true)
    assert(not cancelled)
end
enabled=false
assert(dyomStartVehicleRecord({model=400}))
dyomStopVehicleRecord()
assert(not enabled)
print("Recorder saves at key-down and restores vehicle controls only after release.")

-- A stationary tank can turn and fire between samples. Store confirmed hits
-- from the local driver only, with pause time removed from the shot clock.
local saved,yaw,pitch
function getVehicleTurretPosition() return yaw,pitch end
function getElementPosition() return 1,2,3 end
assert(dyomStartVehicleRecord({model=432},{},function(route)
    assert(route:sub(1,4)=="cr2|")
    saved=assert(DyomCarrec.decode(route))
end))
events["dyom:recReady"](vehicle)
yaw,pitch=0,0
source=localPlayer
events.onClientKey("r",true)
events.onClientExplosion(1,2,3,10)
events.onClientKey("backspace",true)
events.onClientKey("r",true)
now=now+100
yaw,pitch=0.25,0.12
events.onClientPreRender()
events.onClientKey("r",true)
now=now+2000
events.onClientExplosion(5,6,7,10)
events.onClientKey("r",true)
source={}
events.onClientExplosion(7,8,9,10)
source=localPlayer
events.onClientExplosion(7,8,9,4)
now=now+73
yaw,pitch=0.37,0.15
events.onClientExplosion(10,20,30,10)
now=now+100
events.onClientKey("enter",true)
events.onClientPreRender()
assert(saved.duration==273 and #saved.shots==1)
assert(saved.shots[1].time==173 and saved.shots[1].y==20)
assert(saved.frames[2][13]==0.25 and saved.frames[2][14]==0.12)
local a,b=select(13,DyomCarrec.sample(saved,173))
assert(math.abs(a-0.37)<0.0001 and b==0.15)
print("Rhino turret, shot timing, source, reset and pause passed.")

local preview
function dyomPreviewTake(row,decoded)
    preview=decoded
    return row~=nil
end
function getVehicleAdjustableProperty() return 2300 end
function getProjectileType(e) return e.kind end
local function start(model)
    saved=nil
    assert(dyomStartVehicleRecord({model=model},{},function(route)
        saved=assert(DyomCarrec.decode(route))
    end))
    events["dyom:recReady"](vehicle)
    events.onClientKey("r",true)
end
local function finish()
    now=now+300
    events.onClientKey("g",true)
    assert(preview and not saved)
    now=now+500
    events.onClientKey("enter",true)
    events.onClientPreRender()
    assert(saved and not preview)
end
for _,model in ipairs({520,425}) do
    start(model)
    now=now+100
    for _,kind in ipairs({19,20}) do
        source={kind=kind}
        events.onClientProjectileCreation(vehicle)
    end
    now=now+400
    source=localPlayer
    events.onClientExplosion(1,30,3,2)
    events.onClientExplosion(1,32,3,3)
    events.onClientExplosion(1,35,3,2)
    finish()
    assert(saved.aircraft==model and #saved.shots==2 and saved.duration==800)
    assert(saved.shots[1].launch==100 and saved.shots[2].time==500)
    if model==520 then assert(saved.frames[1][13]==2300) end
end
for _,model in ipairs({425,447}) do
    start(model)
    source=vehicle
    now=now+200
    events.onClientVehicleWeaponHit(model==425 and 38 or 31,nil,1,50,3)
    events.onClientKey("g",true)
    assert(preview and #preview.shots==1)
    events.onClientKey("backspace",true)
    assert(not preview)
    events.onClientKey("r",true)
    now=now+200
    events.onClientKey("g",true)
    events.onClientKey("r",true)
    assert(not preview)
    events.onClientVehicleWeaponHit(31,nil,1,60,3)
    finish()
    assert(saved.aircraft==model and #saved.shots==1 and saved.shots[1].y==60)
end
print("Aircraft recording, paired rockets and draft ghost preview passed.")

local position
for _,key in ipairs({"backspace","enter"}) do
    assert(dyomStartVehicleRecord({model=411},{positioning=true},function(result) position=result end))
    events["dyom:recReady"](vehicle)
    events.onClientKey(key,true)
    events.onClientKey(key,false)
    events.onClientPreRender()
    assert(not enabled and not dyomCarrecBusy(),"preserve disabled enter/exit")
    if key=="backspace" then assert(not position)
    else assert(position.x==1 and position.z==3 and position.rot==0) end
end

local bound
DyomMissionModels={
    carrecVehicle=function(e,spec) assert(e==vehicle); bound=spec.customModel end,
    unbindVehicle=function(e) assert(e==vehicle); bound=nil end,
}
assert(dyomStartVehicleRecord({model=411,customModel="411_blue"}))
events["dyom:recReady"](vehicle)
assert(bound=="411_blue")
function dyomEditorMenuKey() return "f6" end
cancelled=false
events.onClientKey("F6",true)
assert(cancelled and not bound and not dyomCarrecBusy())
print("Carrec applies the selected variant to the recording car and releases it on cancel.")

-- A failed preview element or a workshop model must never consume a
-- mission ID. Clearing/replacing a recorded route updates the next frame.
local recording=assert(DyomCarrec.encode({{0,1,2,3},{1000,4,5,6}}))
local first,second={model=400},{model=411,routeRec=recording}
local objective={type="vehicleRoute",routeAction="drive",target=1,routeRec=recording}
local m={vehicles={first,second},objectives={objective}}
assert(dyomSyncCarrecPreviews(m,true,{[2]=vehicle})==2)
assert(dyomGetTrackedVehicle(1)==first and dyomGetTrackedVehicle(2)==second)
local count,cars,active,live=dyomCarrecPreviewStats()
assert(count==2 and cars==2 and active and live)
local guides,lines=true,0
DyomEditorApi={guides=function() return guides end}
function getElementInterior() return 0 end
function getDistanceBetweenPoints3D() return 200 end
function dxDrawLine3D() lines=lines+1 end
function tocolor() return 1 end
local function render(expected)
    lines=0
    events.onClientRender()
    assert(lines==expected,"Expected "..expected.." route lines, got "..lines)
end
render(2)
guides=false
render(0)
guides=true
dyomRemoveCarrecPreview(second)
assert(dyomCarrecPreviewStats()==1)
render(1)
dyomAddCarrecPreview(second,recording,0,"Changed",true)
dyomAddCarrecPreview({model=411},recording,0,"Workshop",true)
render(3)
m.vehicles={second,first}
assert(dyomSyncCarrecPreviews(m,true)==2 and dyomGetTrackedVehicle(1)==second)
dyomSyncCarrecPreviews(nil,false)
assert(not dyomGetTrackedVehicle(1) and dyomCarrecPreviewStats()==0)
render(0)
print("Recording target IDs, replacement, clearing, guides and session reset passed.")
