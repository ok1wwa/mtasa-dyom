-- Run from the repository root. Second routes for aircraft: what was held at the end of a route is let go again, and
-- a route straight up or down keeps its points; for a car, points on one spot count once.
local events,_,_,clock,all=dofile("tests/support/mission_sim.lua")
local data,frozen={},{}
function getVehicleType(m) return m==487 and "Helicopter" or "Automobile" end
function getElementData(e,k) return data[e] and data[e][k] end
function setElementData(e,k,v) data[e]=data[e] or {}; data[e][k]=v; return true end
function removeElementData(e,k) if data[e] then data[e][k]=nil end; return true end
function setElementFrozen(e,v) frozen[e]=v; return true end
function isElementFrozen(e) return frozen[e]==true end
DyomPedSync={initial=function() end}
local published={}
DyomData.set=function(e,k,v) if k=="dyom:vehiclePath" then published[e]=v end; return setElementData(e,k,v) end
DyomData.remove=function(e,k) return removeElementData(e,k) end
local s={all={},vehicleRoutes={},routeDrivers={},peds={},vehs={},m={peds={},objectives={}},player={kind="player"}}
local function vehicle(model) return {kind="vehicle",model=model,x=0,y=0,z=10} end
local heli,car=vehicle(487),vehicle(426)
local up={drivePath="0,0,40;30,0,40;30,0,12",routeSpeed=40,driverSkin=7}
assert(DyomCore.setVehicleRoute(s,heli,up))
assert(#published[heli].points==3,"the landing straight down stays")
assert(DyomCore.setVehicleRoute(s,car,up) and #published[car].points==2,"one spot on the ground counts once")
-- the end of the route holds the helicopter; the next route lets go
setElementData(heli,"dyom:airHold",true); setElementFrozen(heli,true)
assert(DyomCore.setVehicleRoute(s,heli,nil) and isElementFrozen(heli),"stopping a route does not drop it")
assert(DyomCore.setVehicleRoute(s,heli,up) and not isElementFrozen(heli) and not getElementData(heli,"dyom:airHold"))
-- a vehicle frozen for another reason is left alone
setElementFrozen(car,true); DyomCore.releaseAircraft(car); assert(isElementFrozen(car))
-- cars the mission waits for, and only those, may be moved out of sight
local wait={}
assert(DyomCore.setVehicleRoute(s,car,up,wait) and wait.route.unseen and published[car].unseen)
assert(DyomCore.setVehicleRoute(s,car,up) and not published[car].unseen)
print("Second aircraft routes, vertical points and cars that are waited for passed.")
