-- Lua 5.1. A route can finish next to its starting point. Only the host
-- should report completion, after the last segment, and only once.
local car={x=0,y=0,z=1}
local handlers,owner,reports={},false,0
local route={robot=true,startedAt=42,limit=15,points={{0,12,0},{5,12,0},{1,0,0}}}
root,resourceRoot={},{}
function addEventHandler(event,_,fn) handlers[event]=fn end
function getElementsByType() return {car} end
function isElement(e) return e==car end
function getElementData(_,key) if key=="dyom:vehiclePath" then return route end return car.waiting end
function getElementType() return "vehicle" end
function getElementPosition() return car.x,car.y,car.z end
function setElementPosition(_,x,y,z) car.x,car.y,car.z=x,y,z end
function getElementRotation() return 0,0,0 end
function setElementRotation() end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.6 end
function getTickCount() return 5000 end
function isElementStreamedIn() return true end
function isElementSyncer() return owner end
function isVehicleBlown() return false end
isElementFrozen=isVehicleBlown
function getVehicleOccupant() end
function getGroundPosition() return 0 end
function processLineOfSight() return false end
function getElementBoundingBox() end
local kind="Automobile"
function getVehicleType() return kind end
function getWaterLevel() return 3 end
function setElementVelocity() end
function setElementAngularVelocity() end
function triggerServerEvent(event,_,vehicle,tick)
    assert(event=="dyom:robotFinished" and vehicle==car and tick==42)
    reports=reports+1
end
dofile("client/legacy_robot.lua")
handlers.onClientResourceStart()
local function frames(n)
    for i=1,n do handlers.onClientPreRender(50) end
end
frames(50)
assert(car.y==0 and reports==0)
owner=true
car.waiting=true
frames(30)
assert(car.y==0 and reports==0)
car.waiting=nil
frames(30)
assert(car.y>0 and reports==0)
frames(300)
assert(car.x==1 and car.y==0 and reports==1)
route.loop=true
handlers.onClientResourceStart()
frames(500)
assert(reports==1)
route.reportLap=true
handlers.onClientResourceStart()
frames(500)
assert(reports==2, "only the first full lap should be reported")
-- a boat on a route whose points lie on the sea bed (ground 0) rides on the water (surface 3)
kind="Boat"
frames(20)
assert(math.abs(car.z-3.5) < 1e-6, car.z)
print("Host-only U-shaped and looped robot routes passed; boats ride on the water.")
