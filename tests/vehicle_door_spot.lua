-- Run from the repository root with Lua 5.1: where an actor stands after leaving a vehicle.
local function noop() end
resourceRoot = {}
addEvent,addEventHandler,triggerServerEvent = noop,noop,noop
dofile("vehicles/vehicle_doors.lua")
local handlers = {}
function addEventHandler(name,_,fn) handlers[name]=fn end
dofile("client/vehicle_exit.lua")
local kind = "Automobile"
local players={}
function getElementsByType() return players end
function getElementDimension() return 0 end
function getElementInterior() return 0 end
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

-- The front passenger's clip carries the pelvis toward the bonnet. Both
-- viewers should see the same correction without moving the network root.
local bones={}
function getElementBonePosition(ped,id)
    if ped==source and bones[id] then return unpack(bones[id]) end
end
function setElementBonePosition(_,id,x,y,z) bones[id]={x,y,z} end
local pose=handlers.onClientPedsProcessed
for _,owner in ipairs({true,false}) do
    function isElementSyncer() return owner end
    source={x=0,y=0.5,z=10,collision=true,["dyom:board"]={vehicle={},seat=1},
        ["dyom:anim"]={b="ped",a="CAR_getin_RHS",t=850,n=3}}
    handlers.onClientElementDataChange("dyom:anim")
    bones={[1]={-0.9,0.5,9.8},[5]={-1.1,0.6,10.3}}
    pose()
    assert(math.abs(bones[1][1]+0.06)<0.001 and math.abs(bones[5][1]+0.26)<0.001)
    assert(bones[5][3]==10.3 and source.x==0 and source.collision~=owner)
    pose()
    assert(math.abs(bones[1][1]+0.06)<0.001)
    source.car={}
    bones[1][1]=-0.9
    pose()
    render()
    assert(bones[1][1]==-0.9 and source.collision)
end

-- Exit has no boarding task. The network root remains at the safe spot.
for _,sign in ipairs({-1,1}) do
    local side=sign<0 and "LHS" or "RHS"
    source={x=0,y=sign*1.55,z=10,["dyom:anim"]={b="ped",a="CAR_getout_"..side,
        n=4,t=850,exitOffset={0,-sign*1.07}}}
    handlers.onClientElementDataChange("dyom:anim")
    for step=0,2 do
        bones={[1]={0.3,sign*1.55,9.8}}
        pose()
        assert(math.abs(bones[1][2]*sign-(0.48+step*0.535))<0.061)
        assert(source.y==sign*1.55 and bones[1][3]==9.8)
        now=now+425
    end
    source["dyom:anim"]={b="ped",a="CAR_close_"..side,n=5,t=550,exitOffset={0,0}}
    handlers.onClientElementDataChange("dyom:anim")
    bones[1][1]=0.5
    pose()
    assert(math.abs(bones[1][1]-0.06)<0.001)
    source["dyom:anim"]={b="ped",a="wave",n=6}
    bones[1][1]=0.5
    pose()
    assert(bones[1][1]==0.5)
end

-- Driver stands close to the rear door. Move the rear passenger back,
-- keeping the same side and the original seat as the start of the exit.
players={{x=0.1,y=-1.65,z=10.2}}
x,y=DyomDoors.spot({},2)
assert(x>1.1 and y<0)
function getVehicleDummyPosition(_,name)
    assert(name=="seat_rear")
    return 0.43,-0.88,0
end
source={x=x,y=y,z=10.2,car={},["dyom:anim"]={b="ped",a="CAR_getout_LHS",t=850,n=7,
    exitOffset={0,1.4,car={},seat=2,side=-1}}}
handlers.onClientElementDataChange("dyom:anim")
bones={[1]={x,y,10}}
pose()
now=now+50
source.car=nil
pose()
assert(math.abs(bones[1][1]-0.88)<0.07 and math.abs(bones[1][2]+0.43)<0.07)
now=now+850
pose()
assert(math.abs(bones[1][1]-x)<0.07 and math.abs(bones[1][2]-y)<0.07)

function isElementSyncer() return true end
source={x=0.85,y=-1.65,z=10.2,collision=true,["dyom:followBoard"]={vehicle={},seat=2},
    ["dyom:anim"]={b="ped",a="CAR_getin_LHS",t=850,n=8}}
handlers.onClientElementDataChange("dyom:anim")
now=now+850
render()
assert(math.abs(source.x-0.88)<0.001 and math.abs(source.y+0.43)<0.001)
