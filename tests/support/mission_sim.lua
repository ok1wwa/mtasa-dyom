-- Shared deterministic MTA doubles for server integration tests.
function getValidPedModels() return {0,7,23} end
local ev,cmd,tm,listeners,scheduled=dofile("tests/support/coop_server.lua")
local function noop() end
local function no() return false end
function isElement(e) return type(e)=="table" and (e.kind or not e[1]) and not e.removed end
function getElementType(e) return e.kind or "player" end
function getElementAlpha(e) return e.alpha or 255 end
function setElementAlpha(e,a) e.alpha=a end
function setElementDimension(e,d) e.dim=d end
function getDistanceBetweenPoints2D(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
function setElementHealth(e,h) e.hp=h end
function getElementHealth(e) return e.hp or 100 end
function setPedWearingJetpack(e,j) e.jet=j end
function setPedArmor(e,a) e.armor=a end
function getPedArmor(e) return e.armor or 0 end
function getPedStat(p,i) if i==24 then return p.stat24 or 569 end return 0 end
function setPedStat(p,i,value) if i==24 then p.stat24=value end end
function toggleAllControls(e,a) e.control=a end
function attachElements(e,a) e.parent=a end
function detachElements(e) e.parent=nil end
function isElementAttached(e) return e.parent~=nil end
function createMarker() return {kind="marker"} end
function createBlip() return {kind="blip"} end
function createColSphere() return {kind="colshape"} end
function createPickup() return {kind="pickup"} end
function destroyElement(e) e.removed=true end
function getElementColShape() return {} end
function isPlayerNametagShowing() return true end
function setElementData(e,k,v) e[k]=v return true end
function getElementData(e,k) return e[k] end
function removeElementData(e,k) e[k]=nil end
createBlipAttachedTo=createBlip
isElementWithinColShape=no
setElementVisibleTo,setElementCollisionsEnabled,setPlayerNametagShowing=noop,noop,noop
setPedAnimation,setElementModel,triggerClientEvent=noop,noop,noop
DyomObjects.captureRunState=function() return {} end
local clock={now=1000}

function getTickCount() return clock.now end
local function zero() return 0 end
function getElementModel(e) return e.model or 7 end
function getVehicleType() return "Automobile" end
function getVehicleColor() return 10,20,30,40,50,60 end
function getVehicleWheelStates() return 0,0,0,0 end
setVehicleEngineState,setVehicleLocked,setVehicleDamageProof=noop,noop,noop
setVehicleColor,setVehiclePaintjob,setVehiclePanelState,setVehicleDoorState,setVehicleWheelStates=noop,noop,noop,noop,noop
getVehicleEngineState,isVehicleLocked,getVehiclePaintjob,getVehiclePanelState,getVehicleDoorState=no,no,zero,zero,zero
getElementVelocity,setElementVelocity=getElementPosition,noop
DyomPedSync={initial=noop}
dofile("vehicles/vehicle_customization.lua")
setVehicleDoorOpenRatio=noop
dofile("modules/carrec.lua")
dofile("modules/carrec_build.lua")
dofile("vehicles/vehicle_colors.lua")
dofile("legacy/legacy_data.lua")
dofile("modules/race_course.lua")
function getVehicleNameFromModel(id) return "car"..id end
function getVehicleMaxPassengers(v)
    local model = type(v)=="number" and v or v.model
    if model==411 then return 1 end
    if model==481 then return 0 end
    return 3
end
utf8={len=string.len}
function hash(_,s) return #s end
function getElementPosition(e) e=e.car or e; return e.x or 0,e.y or 0,e.z or 0 end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function setElementInterior(e,i,x,y,z) e.int=i; if x then setElementPosition(e,x,y,z) end end
function getElementInterior(e) return e.int or 0 end
function spawnPlayer(e,x,y,z,rot,skin,int,dim) e.dim,e.int=dim,int; setElementPosition(e,x,y,z); return true end
function createVehicle(model,x,y,z) return {kind="vehicle",model=model,x=x,y=y,z=z} end
function createPed(model,x,y,z) return {kind="ped",model=model,x=x,y=y,z=z} end
function getVehicleController(e) return e[0] end
function getPedRotation(e) return 0 end
function setElementSyncer() end

local put=warpPedIntoVehicle
function warpPedIntoVehicle(p,car,seat)
    if p.rejectOnce then p.rejectOnce=false; return false end
    if car[seat] or p.car or seat>getVehicleMaxPassengers(car) then return false end
    return put(p,car,seat)
end
DyomPedSync.boardActor=warpPedIntoVehicle
DyomPedSync.atDoor,DyomPedSync.readyToBoard,DyomPedSync.cancelBoard=no,no,noop
function getPedClothes() return false end
function getMarkerType() return "cylinder" end
function setMarkerIcon() end
return ev,cmd,tm,clock,listeners,scheduled
