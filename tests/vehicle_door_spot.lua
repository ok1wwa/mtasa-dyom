-- Run from the repository root with Lua 5.1: where an actor stands after leaving a vehicle.
local function noop() end
resourceRoot = {}
addEvent,addEventHandler,triggerServerEvent = noop,noop,noop
dofile("vehicles/vehicle_doors.lua")
local handlers = {}
function addEventHandler(name,_,fn) handlers[name]=fn end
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

local now,speed = 0,0
function getElementVelocity() return speed,0,0 end
function getTickCount() return now end
function isElement(e) return type(e)=="table" end
function isElementStreamedIn() return true end
function isElementSyncer() return true end
function isPedDead() return false end
function getPedOccupiedVehicle(p) return p.car end
function getElementData(e,k) return e[k] end
function getElementPosition(p) return p.x,p.y,p.z end
function setElementPosition(p,x,y,z,warp) assert(warp==false); p.x,p.y,p.z=x,y,z end
function setElementRotation(_,_,_,heading) assert(heading==90) end
function isElementCollidableWith(p) return p.collision end
function setElementCollidableWith(p,_,enabled) p.collision=enabled end
kind="Automobile"
local render=handlers.onClientPreRender
for seat=2,3 do
    local sign=seat==2 and -1 or 1
    local side=seat==2 and "LHS" or "RHS"
    local p={x=0.4,y=1.8*sign,z=10.2,collision=true}
    source=p
    p[seat==2 and "dyom:followBoard" or "dyom:board"]={vehicle={},seat=seat}
    p["dyom:anim"]={b="ped",a="CAR_open_"..side,n=1,t=500}
    handlers.onClientElementDataChange("dyom:anim")
    now=now+500
    render()
    assert(not p.collision and p.x>0.6 and math.abs(p.y*sign-1.65)<0.001)
    p["dyom:anim"]={b="ped",a="CAR_getin_"..side,n=2,t=850}
    handlers.onClientElementDataChange("dyom:anim")
    local last=p.y*sign
    for frame=1,50 do
        now=now+17
        render()
        assert(p.x>0.6 and p.y*sign<=last and last-p.y*sign<0.05)
        last=p.y*sign
    end
    assert(last<0.6)
    if seat==3 then p.car={} else speed=0.1 end
    render()
    speed=0
    assert(p.collision and (seat==2 and p.y < -1.6 or seat==3 and p.y==last))
end
