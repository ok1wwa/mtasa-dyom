local events,_,timers=dofile("tests/support/coop_server.lua")
dofile("modules/carrec.lua")
dofile("server/server_carrec.lua")
local C=DyomCarrec
local frames={{0,0,0,100,0,0,0,0,0,0,0,0,0},{1000,0,0,100,0,0,0,0,0,0,0,0,4000}}
local rocket={launch=100,time=500,kind=2,sx=0,sy=1,sz=100,x=0,y=70,z=80}
local gun={time=500,kind=0,x=0,y=20,z=85}
local jet=assert(C.encode(frames,520,{rocket,rocket}))
local hunter=assert(C.encode(frames,425,{gun,rocket}))
local sea=assert(C.encode(frames,447,{gun}))
assert(not C.validate(jet,425) and not C.encode(frames,447,{rocket}))
assert(not C.encode(frames,520,{gun}) and not C.encode(frames,425,{gun,gun}))
assert(not C.decode(jet.."|bad") and not C.decode(jet:gsub("cr3|520","cr3|411")))
assert(select(13,C.sample(assert(C.decode(jet)),500))==2000)
local driver,viewer={},{}
local vehicle={model=520,[0]=driver}
local now,calls=0,{}
local function noop() end
function getElementData(e,key) return e[key] end
function getElementModel(e) return e.model end
function getElementType(e) return e==driver and "ped" or "player" end
function getElementsByType() return {viewer} end
function getTickCount() return now end
setVehicleEngineState=noop
function triggerClientEvent(_,name,_,v,x,y,z,k)
    if name=="dyom:carrecShot" then calls[#calls+1]={v,x,y,z,k} end
end
for model,raw in pairs({[520]=jet,[425]=hunter,[447]=sea}) do
    calls={}
    vehicle.model=model
    vehicle["dyom:boarding"]=true
    assert(C.startPlayback(vehicle,{routeRec=raw,routeLoop=true}))
    now=now+2000
    timers[50]()
    timers[250]()
    assert(#calls==0 and not C.completedLap(vehicle))
    vehicle["dyom:boarding"]=nil
    source=vehicle
    events.onElementDataChange("dyom:boarding",true,nil)
    now=now+500
    timers[50]()
    timers[50]()
    assert(not C.completedLap(vehicle))
    assert(#calls==(model==447 and 1 or 2))
    assert(calls[1][5]==(model==520 and 2 or 0))
    now=now+1000
    timers[50]()
    assert(#calls==(model==447 and 2 or 4))
    assert(C.completedLap(vehicle))
    C.stopPlayback(vehicle,false,false)
end
-- slow motion in a cutscene: the recording runs on from the same place at the slower speed, then as before
do
    vehicle.model=447
    local rate
    local send=triggerClientEvent
    function triggerClientEvent(to,name,_,v,scale) if name=="dyom:carrecRate" then rate=scale end end
    function getElementDimension() return 7 end
    assert(C.startPlayback(vehicle,{routeRec=sea}))
    local function elapsed() return C.capturePlayback(vehicle).elapsed end
    now=now+400
    C.timeRate(7,0.35)
    assert(rate==0.35 and math.abs(elapsed()-400)<1e-6)
    now=now+1000
    assert(math.abs(elapsed()-750)<1e-6)
    assert(math.abs(C.capturePlayback(vehicle).routeScale-100)<1e-6,"a checkpoint keeps the author's speed")
    C.timeRate(8,0.2)
    assert(math.abs(elapsed()-750)<1e-6,"another mission's slow motion does not count")
    C.timeRate(7,1)
    now=now+100
    assert(rate==1 and math.abs(elapsed()-850)<1e-6)
    C.stopPlayback(vehicle,false,false)
    triggerClientEvent=send
end
print("Recorded vehicles follow slow motion.")

localPlayer=viewer
local blasts,bullets=0,0
function isElementStreamedIn() return true end
function C.gunOrigin() return 0,1,100 end
function createWeapon(name) assert(name=="m4" or name=="minigun"); return {} end
function setWeaponTarget(_,x,y,z) assert(y==20) end
function fireWeapon() bullets=bullets+1 end
setElementAlpha,destroyElement,setWeaponFlags=noop,noop,noop
function createExplosion(x,y,z,k) assert(k==2 and y==70); blasts=blasts+1 end
dofile("client/vehicle_routes.lua")
for _,model in ipairs({520,425,447}) do
    vehicle.model=model
    events["dyom:carrecShot"](vehicle,0,20,85,0)
    events["dyom:carrecShot"](vehicle,0,70,80,2)
end
assert(blasts==2 and bullets==2)
print("Aircraft validation, gun and missile playback and loop timing passed.")

-- Preview uses a local copy and visual traces only, even when the editor's
-- general ghost toggle is off and the route recorder owns the controls.
local ghost,lines,nozzles=nil,0,nil
DyomMissionModels={id=function(_,model) return model end}
function createVehicle(model) ghost={model=model}; return ghost end
function destroyElement(el) assert(el==ghost); ghost=nil end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 1 end
setVehicleColor,setVehicleDamageProof,setElementCollisionsEnabled=noop,noop,noop
function setVehicleAdjustableProperty(_,value) nozzles=value end
function dxDrawLine3D() lines=lines+1 end
tocolor=noop
dofile("client/carrec_ghost.lua")
assert(dyomPreviewTake({model=520,driverHidden=true},C.decode(jet),true))
now=now+250
events.onClientPreRender()
assert(ghost and lines==4 and nozzles==1000 and blasts==2 and bullets==2)
assert(not dyomPreviewTake(nil) and not ghost)
print("Ghost Preview renders paired missile trails without live fire.")

-- The take replaces its own old route, including Drive objectives.
local owner={model=520,routeRec=jet,driverHidden=true}
local other={model=520,routeRec=jet,driverHidden=true,routeScale=50}
local third={model=520,driverHidden=true}
function dyomEditorMission()
    return {vehicles={owner,other,third},objectives={
        {type="vehicleRoute",routeAction="drive",target=1,routeRec=jet},
        {type="vehicleRoute",routeAction="drive",target=3,routeRec=jet,routeScale=150}
    }}
end
local copies={}
function createVehicle(model)
    local copy={model=model}
    copies[#copies+1]=copy
    return copy
end
function destroyElement(el) el.gone=true end
function setVehicleAdjustableProperty(el,value) el.setting=value end
assert(dyomPreviewTake({model=520,driverHidden=true},C.decode(jet),true,owner,100))
now=now+200
events.onClientPreRender()
assert(#copies==3 and copies[1].setting==800 and copies[2].setting==400 and copies[3].setting==1200)
dyomPreviewTake(nil)
for _,copy in ipairs(copies) do assert(copy.gone) end
print("Draft and other Carrec vehicles share a start time and retain individual speeds.")

copies={}
local clock=200
function dyomCarrecRecordingClock()
    if clock then return owner,clock end
end
events.onClientPreRender()
assert(#copies==2 and copies[1].setting==400 and copies[2].setting==1200)
now=now+1000
events.onClientPreRender()
assert(copies[1].setting==400)
clock=6000
events.onClientPreRender()
assert(copies[1].setting==4000 and copies[2].setting==4000)
clock=nil
events.onClientPreRender()
assert(copies[1].gone and copies[2].gone)
print("Live recording shows only other vehicles, respects pause and holds non-looping endpoints.")

function DyomMissionModels.carrecVehicle(e,row) e.variant=row.customModel end
other.customModel,third.customModel="520_red","520_blue"
copies,clock={},100
events.onClientPreRender()
assert(copies[1].variant=="520_red" and copies[2].variant=="520_blue")
clock=nil
events.onClientPreRender()
print("Carrec live ghosts preserve direct and objective vehicle variants.")
