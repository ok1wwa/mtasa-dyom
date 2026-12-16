-- Run from the repository root with Lua 5.1: where an actor stands after leaving a vehicle.
local function noop() end
resourceRoot = {}
addEvent,addEventHandler,triggerServerEvent = noop,noop,noop
dofile("vehicles/vehicle_doors.lua")
dofile("client/vehicle_exit.lua")
local kind = "Automobile"
function getVehicleType() return kind end
-- Car at (0,0,10) heading west: forward is -x, right is +y.
function getElementMatrix() return {{0,1,0},{-1,0,0},{0,0,1},{0,0,10}} end
function getElementBoundingBox() return -1.1,-2.4,-0.8,1.1,2.4,0.9 end
local doors = {door_lf_dummy={-0.9,0.9,0},door_rr_dummy={0.9,-0.4,0}}
function getVehicleComponentPosition(_,name) local d=doors[name]; if d then return d[1],d[2],d[3] end end
local blockedSide
function processLineOfSight(_,y1,_,_,y2) return blockedSide and (y2-y1)*blockedSide > 0 end
function getGroundPosition() return 9.2 end

local x,y,z,rot = DyomDoors.spot({},0)
assert(math.abs(y+1.65) < 1e-6, "driver stands on the car's left (-y)")
assert(math.abs(x+0.45) < 1e-6, "by the middle of the front door")
assert(math.abs(z-10.2) < 1e-6 and math.abs(rot-90) < 1e-6)
x,y = DyomDoors.spot({},3)
assert(y > 1.6 and math.abs(x-0.85) < 1e-6, "rear right passenger by the rear right door")
x,y = DyomDoors.spot({},1)   -- no dummy: the front row estimate
assert(y > 1.6 and math.abs(x+0.25) < 1e-6)
blockedSide = -1
x,y = DyomDoors.spot({},0)
assert(y > 1.6, "a wall at the driver's door: out of the other side")
blockedSide = nil
kind = "Bike"
x,y = DyomDoors.spot({},1)
assert(y < 0, "pillion gets off on the left")
print("Vehicle door spots passed.")
