-- Run from the repository root with Lua 5.1: a mission driver chasing the player in a car.
local function noop() end
resourceRoot,root,localPlayer={},{},{}
DyomWanted,DyomCombat={},{}
function guiGetScreenSize() return 1920,1080 end
addEvent,addEventHandler,setTimer,addCommandHandler=noop,noop,noop,noop
dofile("client/wanted_ai.lua")
local car={x=0,y=0,z=10,h=0,vel={0,0,0},ground=true}
local player={x=0,y=200,z=10,kind="ped"}
local walls={}            -- [heading rounded to 10] = true: blocked that way
local drop=false
function getElementPosition(e) return e.x,e.y,e.z end
function getPedOccupiedVehicle() return nil end
function getElementVelocity(e) if e==car then return unpack(car.vel) end return 0,0,0 end
function getElementRotation(e) return 0,0,e.h or 0 end
function setElementRotation(e,_,_,h) e.h=h end
function setElementVelocity(e,x,y,z) e.vel={x,y,z} end
function getElementAngularVelocity() return 0,0,0 end
function setElementAngularVelocity() end
function getElementType(e) return e.kind or "vehicle" end
function isVehicleOnGround(v) return v.ground end
function setPedControlState() end
function setPedAnalogControlState() end
function getVehicleEngineState() return true end
function processLineOfSight(x1,y1,_,x2,y2)
    local h=(-math.deg(math.atan2(x2-x1,y2-y1)))%360
    for blocked in pairs(walls) do if math.abs(((h-blocked+180)%360)-180) < 5 then return true,x2,y2,0,{} end end
    return false
end
function getGroundPosition() return drop and 0.5 or 9.4 end
function getWaterLevel() return false end
local function frames(n) for _=1,n do dyomPursuitDrive({},car,player,200,"ram",50) end end
local function kmh() local vx,vy=unpack(car.vel); return math.sqrt(vx*vx+vy*vy)*180 end
frames(100)
assert(kmh() > 115, "far behind: flat out, "..kmh())
-- in the air it is left alone
car.ground=false; car.vel={0.3,0.4,-0.2}
frames(5)
assert(car.vel[3]==-0.2 and car.vel[1]==0.3)
car.ground=true
-- a wall straight ahead (north): it takes the nearest clear way round
car.h=0; walls[0]=true
frames(1)
assert(car.h ~= 0, "turned away from the wall")
walls={}
-- a ledge everywhere ahead: it brakes instead of driving off
drop=true
car.vel={0,0.7,0}
for _=1,40 do dyomPursuitDrive({},car,player,200,"ram",50) end
assert(kmh() <= 13, "stopped at the ledge, "..kmh())
drop=false
-- at speed it cannot pivot: the turn per frame is limited by grip
car.h=0; player.x,player.y=0,200
frames(100)                 -- back up to speed heading north
local before=car.h
player.x,player.y=200,0     -- the target is due east now
dyomPursuitDrive({},car,player,200,"ram",50)
local turned=math.abs(((car.h-before+180)%360)-180)
assert(turned > 0 and turned < 2, "at speed about 1 degree in 50 ms, "..turned)
print("Mission drivers chase hard, steer round walls, stop at ledges and keep off the air.")
