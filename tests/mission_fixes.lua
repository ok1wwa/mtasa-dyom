-- Lua 5.1. Exercise the resource event handlers with a small MTA stub.
local events, timers = {}, {}
root,resourceRoot = {},{}
function addEvent() end
function addCommandHandler() end
function addEventHandler(name,element,fn) events[name]=fn end
function setTimer(fn,ms) timers[ms]=fn end
function getTickCount() return 5000 end
function isElement(e) return type(e)=="table" and not e[1] and not e.destroyed end
function destroyElement(e) e.destroyed=true end
function getElementType(e) return e.kind or "player" end
function getElementDimension() return 101 end
function getElementInterior() return 0 end
function getZoneName() return "Red County" end
function getElementAlpha() return 255 end
function getElementData(e,k) return e[k] end
function setElementData(e,k,v) e[k]=v end
function removeElementData(e,k) e[k]=nil end
function isPedDead() return false end
function getResourceFromName() return false end
function getElementPosition(e) return e.x,0,0 end
local flight,elapsed,recipients
local requests,vehicleRequest = {},nil
function triggerClientEvent(players,event,_,id,kind)
    if event=="dyom:flight" then flight,elapsed,recipients=id,kind,players end
    if event=="dyom:trafficFindSpawn" and kind=="vehicle" then vehicleRequest=id end
    if event=="dyom:trafficFindSpawn" then requests[#requests+1]=kind end
end
dofile("modules/traffic.lua")
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_traffic.lua")
local host,guest={x=200},{x=2}
DyomCore={running={[host]={m={objectives={{type="wait"},{type="setTraffic",trafficEnabled=false},
    {type="setTraffic",trafficEnabled=true,pedDensity=0}}}}}}
triggerClientEvent(host,"dyom:started",resourceRoot,host,{guest})
local function traffic(i,expected)
    requests={}
    triggerClientEvent(host,"dyom:objective",resourceRoot,"",0,i)
    timers[900]()
    assert(table.concat(requests,",")==expected)
end
traffic(1,"vehicle,ped")
assert(flight.dim==101 and recipients[1]==host and recipients[2]==guest and elapsed==0)
local first=flight
function getTickCount() return 5500 end
triggerClientEvent({host,guest},"dyom:partnerJoined",resourceRoot,guest)
assert(recipients==guest and flight==first and elapsed==500)
DyomTraffic.testEnabled(host,false)
assert(flight==false)
function getTickCount() return 6000 end
traffic(1,"")
DyomTraffic.testEnabled(host,true)
traffic(1,"vehicle,ped")
assert(flight and flight~=first)
traffic(2,"")
assert(flight==false)
function getTickCount() return 7000 end
traffic(3,"vehicle")
local car,driver,occupants
function createVehicle() car={kind="vehicle",x=0}; return car end
function createPed() driver={kind="ped"}; return driver end
function getDistanceBetweenPoints3D(x,_,_,y) return math.abs(x-y) end
function getVehicleOccupants() return occupants or {} end
function isVehicleBlown() return false end
local function noop() end
setElementInterior,setElementDimension,setElementSyncer,setVehicleEngineState=noop,noop,noop,noop
warpPedIntoVehicle,setElementVelocity=noop,noop
source,client=resourceRoot,host
events["dyom:trafficSpawnPoint"](vehicleRequest,0,0,0,0,1,2,1)
assert(car and driver)
timers[900]()
events["dyom:trafficGone"](driver,car)
assert(not car.destroyed,"car vanished next to guest")
guest.x=120
occupants={guest}
events["dyom:trafficGone"](driver,car)
assert(not car.destroyed,"occupied car vanished")
occupants={}
events["dyom:trafficGone"](driver,car)
assert(car.destroyed and driver.destroyed)
source,client=nil,nil
triggerClientEvent(host,"dyom:ended",resourceRoot)
assert(not host["dyom:trafficHost"])

DyomTraffic.editorPreview(host,true)
requests={}
timers[900]()
assert(table.concat(requests,",")=="vehicle,ped" and host["dyom:trafficHost"])
assert(flight==false)
DyomTraffic.editorPreview(host,false)
assert(not host["dyom:trafficHost"])
localPlayer=host
function guiGetScreenSize() return 1920,1080 end
function dxCreateTexture() return {} end
function dxGetMaterialSize() return 600,800 end
function decodeString() return "image" end
function triggerServerEvent() end
function tocolor() end
function dxDrawRectangle() end
local image
function dxDrawImage(x,y,w,h) image={x,y,w,h} end
dofile("modules/options.lua")
dofile("client/pictures.lua")
events["dyom:picturePreload"]("test","data")
events["dyom:picture"]("test","ready",{size=100,pos="bottomright"})
events.onClientRender()
assert(table.concat(image,",")=="0,0,1920,1080")
events["dyom:picture"]("test","ready",{size=25})
events.onClientRender()
assert(image[1]==720 and image[2]==220 and image[3]==480 and image[4]==640)

local phone,walking,animation
function createObject(id) assert(id==330); phone={}; return phone end
function getElementPosition() return 0,0,1 end
function isElementStreamedIn() return true end
function setElementCollisionsEnabled() end
function setElementInterior() end
function setElementDimension() end
function getPedAnimation() return "ped",animation end
function setPedAnimation(_,_,name) animation=name end
function isPedInVehicle() return false end
function isPedOnGround() return true end
function getPedControlState(_,key) return walking and key=="left" end
local turned,headY,missing=false,0,false
function getPedBonePosition(_,bone)
    if missing then return false end
    local x,y,z
    if bone==24 then x,y,z=0.15,0,1.55
    elseif bone==25 then x,y,z=0.15,0,1.65
    elseif bone==8 then x,y,z=0,headY,1.65
    else error("unexpected bone") end
    if turned then return -y,x,z end
    return x,y,z
end
function getElementMatrix() return {turned and {0,1,0} or {1,0,0}} end
function getElementBoundingBox() return -0.02,-0.01,-0.05,0.06,0.03,0.25 end
function setElementAlpha(e,a) e.alpha=a end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function setElementRotation(e,rx,ry,rz,order) e.tilt,e.yaw,e.order=ry,rz,order end
dofile("client/phone.lua")
source=host
host["dyom:anim"]={b="ped",a="phone_talk",i=true}
events.onClientElementDataChange("dyom:anim")
events.onClientPedsProcessed()
assert(phone.alpha==255 and animation=="phone_talk")
assert(phone.order=="ZYX" and phone.tilt<0 and math.abs(phone.yaw-90)<0.001)
-- Reconstruct the casing centre with a deliberately off-centre model origin.
local t=math.rad(phone.tilt)
assert(math.abs(phone.x-0.01-0.12)<0.0001)
assert(math.abs(phone.y+0.02*math.cos(t)+0.043*math.sin(t))<0.0001)
assert(math.abs(phone.z-0.02*math.sin(t)+0.043*math.cos(t)-1.61)<0.0001)
local x,y=phone.x,phone.y
turned=true
events.onClientPedsProcessed()
assert(math.abs(phone.x+y)<0.0001 and math.abs(phone.y-x)<0.0001)
turned,headY=false,0.08
events.onClientPedsProcessed()
assert(phone.yaw<90 and phone.yaw>45)
missing=true
events.onClientPedsProcessed()
assert(phone.alpha==0)
missing=false
walking=true
events.onClientPedsProcessed()
assert(not animation and phone.alpha==0)
walking=false
events.onClientPedsProcessed()
assert(animation=="phone_talk")
host["dyom:anim"].i=false
walking=true
events.onClientPedsProcessed()
assert(animation=="phone_talk" and phone.alpha==255)
host["dyom:anim"]=nil
events.onClientElementDataChange("dyom:anim")
assert(phone.destroyed)
print("Traffic defaults and overrides, picture sizing, and phone movement passed.")

local car,driver = {},{kind="ped"}
function isVehicleBlown() return false end
function isElementFrozen() return false end
function getVehicleOccupant() return driver end
function setElementVelocity() end
function setElementAngularVelocity() end
function setPedControlState(_,key,on) assert(type(on)=="boolean",key) end
function setPedAnalogControlState() end
function getVehicleType() return car.type end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.6 end
function processLineOfSight() return car.floor~=nil,0,0,car.floor end
DyomCarrec={
    decode=function() return {duration=1000,frames={{0,0,0,1}}} end,
    sample=function() return 0,0,1,0,0,0,0,0,0,0,0,1 end,
    hasFlag=function() return false end,
}
dofile("client/vehicle_routes.lua")
local function height(kind,legacy,floor,expected)
    car.type,car.floor=kind,floor
    events["dyom:carrecStart"](car,"recording",{groundRoute=legacy})
    events.onClientPreRender(16)
    assert(car.z==expected)
end
height("Bike",true,0,0.6)
height("Automobile",true,0,0.6)
height("Automobile",false,0,1)
height("Helicopter",true,0,1)
height("Bike",true,nil,1)
height("Bike",true,-10,1)
print("Legacy ground correction and unmodified aircraft and editor recordings passed.")

local ally={["dyom:group"]="follow"}
local goalX,goalY
function getElementsByType() return {ally} end
function getElementPosition(e) return e.x or 0,e.y or 0,1 end
function getPedOccupiedVehicle() return false end
function isElementSyncer() return true end
function isPedDucked() return false end
function getDistanceBetweenPoints2D(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end
getDistanceBetweenPoints3D=function(x,y,z,a,b,c) return getDistanceBetweenPoints2D(x,y,a,b) end
function isLineOfSightClear(x,y,z,a,b) return b==0 end
dofile("modules/options.lua")
function isElementAttached() return false end
dofile("client/combat_tactics.lua")
DyomCombat.moveTo=function(_,_,_,_,x,y) goalX,goalY=x,y end
dofile("client/actors.lua")
host.x,host.y=6,0
timers[200]()
assert(goalX==6 and goalY==0)
goalX,goalY=nil,nil
host.y=5
timers[200]()
assert(goalX==6 and goalY==0,"follow the visible corner before turning")
goalX,goalY=nil,nil
host.x=30
timers[200]()
assert(not goalX,"respect the author's follow radius")
print("Following around a corner and respecting the follow radius passed.")
