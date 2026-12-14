-- Lua 5.1. Exercise the resource event handlers with a small MTA stub.
local events, timers = {}, {}
root,resourceRoot = {},{}
function addEvent() end
function addCommandHandler() end
function addEventHandler(name,element,fn) events[name]=fn end
function setTimer(fn,ms) timers[ms]=fn end
function getTickCount() return 5000 end
function isElement(e) return type(e)=="table" and not e.destroyed end
function destroyElement(e) e.destroyed=true end
function getElementType(e) return e.kind or "player" end
function getElementDimension() return 101 end
function getElementInterior() return 0 end
function getElementAlpha() return 255 end
function getElementData(e,k) return e[k] end
function setElementData(e,k,v) e[k]=v end
function removeElementData(e,k) e[k]=nil end
function isPedDead() return false end
function getResourceFromName() return false end
local requests = {}
function triggerClientEvent(_,event,_,_,kind)
    if event=="dyom:trafficFindSpawn" then requests[#requests+1]=kind end
end
dofile("traffic.lua")
dofile("server_traffic.lua")
local host={}
DyomTraffic._onMissionValidated({objectives={{type="wait"},{type="setTraffic",trafficEnabled=false},
    {type="setTraffic",trafficEnabled=true,pedDensity=0}}})
triggerClientEvent(host,"dyom:started",resourceRoot,host)
local function traffic(i,expected)
    requests={}
    triggerClientEvent(host,"dyom:objective",resourceRoot,"",0,i)
    timers[900]()
    assert(table.concat(requests,",")==expected)
end
traffic(1,"vehicle,ped")
traffic(2,"")
function getTickCount() return 7000 end
traffic(3,"vehicle")
triggerClientEvent(host,"dyom:ended",resourceRoot)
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
dofile("client/pictures.lua")
events["dyom:picturePreload"]("test","data")
events["dyom:picture"]("test","ready",{size=100,pos="bottomright"})
events.onClientRender()
assert(table.concat(image,",")=="0,0,1920,1080")
events["dyom:picture"]("test","ready",{size=25})
events.onClientRender()
assert(table.concat(image,",")=="720,220,480,640")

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
function getPedBonePosition(_,bone) assert(bone==24); return 1,2,3 end
function getPedRotation() return 0 end
function setElementAlpha(e,a) e.alpha=a end
function setElementPosition(e,x,y,z) e.z=z end
function setElementRotation() end
dofile("client/phone.lua")
source=host
host["dyom:anim"]={b="ped",a="phone_talk",i=true}
events.onClientElementDataChange("dyom:anim")
events.onClientPedsProcessed()
assert(phone.z==3 and phone.alpha==255 and animation=="phone_talk")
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
function setPedControlState() end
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
DyomOptions={attackRadius={default=30},enemy=function() return false end}
DyomCombat={moveTo=function(_,_,_,_,x,y) goalX,goalY=x,y end}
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
