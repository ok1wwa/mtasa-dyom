-- Run from the repository root with Lua 5.1: traffic only spawns on roads GTA puts traffic on, peds stand on the
-- pavement (not in it), and cars stay off walls (slow down for one ahead, back off or are put back on the lane).
-- robotic movement along the lanes, red lights, pedestrians and players in the way, the car ahead,
-- and leaving robot mode after a crash.
root,resourceRoot = {},{}
local now = 0
local timers = {}
function setTimer(fn,ms,times,...) local t = {fn=fn,args={...},times=times}; timers[#timers+1] = t; return t end
function isTimer() return false end
function killTimer() end
function outputDebugString() end
function getTickCount() return now end
function fileExists(p) local f = io.open(p,"rb"); if f then f:close() end; return f ~= nil end
function fileOpen(p) return io.open(p,"rb") end
function fileGetSize(f) local cur = f:seek(); local size = f:seek("end"); f:seek("set",cur); return size end
function fileRead(f,n) return f:read(n) end
function fileClose(f) f:close() end
local lightState = 6
function getTrafficLightState() return lightState end

local handlers = {}
function addEvent() end
function addEventHandler(event,_,fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event],fn) end
local elements = {}
local function element(kind,props) local e = {kind=kind,dim=500,x=0,y=0,z=0,rx=0,ry=0,rz=0,vx=0,vy=0,vz=0,health=1000,controls={}}
    for k,v in pairs(props or {}) do e[k] = v end; elements[#elements+1] = e; return e end
localPlayer = element("player",{x=0,y=0,z=-50})
function getElementsByType(kind) local list = {}; for _,e in ipairs(elements) do if e.kind == kind and not e.gone then list[#list+1] = e end end; return list end
function getElementType(e) return e.kind end
function getElementDimension(e) return e.dim end
function getElementInterior() return 0 end
function getElementPosition(e) return e.x,e.y,e.z end
function setElementPosition(e,x,y,z) e.x,e.y,e.z = x,y,z end
function getElementRotation(e) return e.rx,e.ry,e.rz end
function setElementRotation(e,x,y,z) e.rx,e.ry,e.rz = x,y,z end
function getElementVelocity(e) return e.vx,e.vy,e.vz end
function setElementVelocity(e,x,y,z) e.vx,e.vy,e.vz = x,y,z end
function setElementAngularVelocity(e,x,y,z) e.az = z end
function getElementAngularVelocity(e) return 0,0,e.az or 0 end
function getElementHealth(e) return e.health end
function getElementBoundingBox() return -1,-2.3,-0.8,1,2.3,0.8 end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.6 end
function getVehicleOccupant(v,seat) return seat == 0 and v.driver or nil end
function getPedOccupiedVehicle(p) return p.vehicle end
function getElementData(e,key) return key == "dyom:traffic" and e.traffic or nil end
function isPedDead() return false end
function isElement(e) return type(e) == "table" and not e.gone end
function isElementSyncer() return true end
function isVehicleBlown() return false end
function isElementFrozen() return false end
function isElementOnScreen() return true end
source = nil
function setPedControlState(p,c,v) p.controls[c] = v end
function setPedAnalogControlState(p,c,v) p.controls[c] = v end
local gone = {}
sent = {}
function triggerServerEvent(name,_,ped,veh,...) if name == "dyom:trafficGone" then gone[veh] = true end
    if name == "dyom:trafficSpawnPoint" then sent[#sent+1] = {name,ped,veh,...} end end
function getScreenFromWorldPosition() return false end
local slope = 0
function isLineOfSightClear() return true end
function processLineOfSight() return false end
function getGroundPosition(x,y,z) return z-2.5+slope*x end

local zone = "Fort Carson"
function getZoneName() return zone end
dofile("modules/traffic.lua")
dofile("client/traffic_paths.lua")
dofile("client/traffic_ai.lua")
local P = DyomPaths
for _,fn in ipairs(handlers["dyom:started"]) do fn() end
local guard = 0
while not P.isReady and #timers > 0 and guard < 100000 do
    guard = guard+1
    local t = table.remove(timers,1)
    t.fn((table.unpack or unpack)(t.args))
    if t.times == 0 and not P.isReady then timers[#timers+1] = t end
end
assert(P.isReady,"path map loaded")
local frame = handlers.onClientPreRender[1]
-- the game's part: velocity moves the cars, angular velocity turns them, the road holds them up
local function physics(dt)
    for _,e in ipairs(elements) do
        if e.kind == "vehicle" and not e.gone then
            e.x,e.y = e.x+e.vx*50*dt,e.y+e.vy*50*dt
            e.rz = (e.rz+math.deg((e.az or 0)*50*dt))%360
        end
    end
end
local function tick() now = now+20; frame(20); physics(0.02) end
local function run(seconds)
    for _ = 1,math.floor(seconds*50) do tick() end
end

-- a lane with a traffic light at its end, long enough to approach it
local function findLane(wantLight,minLength)
    for _,a in ipairs(P.nodesInRing("cars",1500,-1700,0,1500)) do
        for b in pairs(P.carExits(a) or {}) do
            local lanes = P.laneCount(a,b)
            local lane = lanes > 0 and 1 or 0
            local seg = P.carSegment(a,b,lane)
            if seg and seg.len > (minLength or 60) and seg.len < 250 and (not wantLight or seg.light) and P.nextCarNode(a,b) then
                return a,b,lane,seg
            end
        end
    end
end
local function spawnCar(a,b,lane,seg,at)
    local x,y,z,dx,dy = P.segPoint(seg,at)
    local h = (-math.deg(math.atan2(dx,dy)))%360
    local car = element("vehicle",{x=x,y=y,z=z+0.6,rz=h})
    local driver = element("ped",{vehicle=car,traffic={kind="driver",curNode=a,nextNode=b,lane=lane}})
    car.driver = driver
    return car,driver
end
local function along(seg,car) local arc,lat,dist = P.segProject(seg,car.x,car.y); return arc,dist end
local function speed(car) return math.sqrt(car.vx^2+car.vy^2)*50 end

-- 1. spawns: never on a dirt track / forest road (GTA density ~0.003); towns and highways still get cars
local function ask(kind,x,y,z)
    localPlayer.x,localPlayer.y,localPlayer.z = x,y,z
    local before = #sent
    for _,fn in ipairs(handlers["dyom:trafficFindSpawn"]) do fn(1,kind) end
    return sent[#sent] ~= nil and #sent > before and sent[#sent] or nil
end
function getScreenFromWorldPosition() return false end
local spawnRay
function processLineOfSight(x,y,z1,x2,y2,z2) if spawnRay then return spawnRay(x,y,z1,x2,y2,z2) end return false end
spawnRay = function(x,y,z1,_,_,z2) local gz = z1-1.2; if gz>=z2 then return true,x,y,gz end return false end
local low,good = 0,0
math.randomseed(3)
for _,place in ipairs({{-150,1100},{2300,40},{-2150,-2400},{-200,-500}}) do
    local n = P.nodesInRing("cars",place[1],place[2],0,40)[1]
    local _,_,z = P.nodePos(n)
    for _=1,25 do
        local s = ask("vehicle",place[1],place[2],z)
        if s then
            local d = P.carDensity(s[7],s[8])
            if d < P.MIN_SPAWN_DENSITY then low = low+1 else good = good+1 end
        end
    end
end
assert(low == 0,"a car spawned on a road GTA keeps empty")
assert(good > 0,"towns still get traffic")
zone = "Las Brujas"
assert(not ask("vehicle",-390,2230,40) and not ask("ped",-390,2230,40),"no traffic in an abandoned town")
zone = "Fort Carson"
print("Traffic only spawns on roads GTA puts traffic on, not on dirt tracks, forest roads or in abandoned towns.")

-- 2. peds: on the pavement found under / over the path node, with head room
local G = DyomTrafficSpawn
spawnRay = function(x,y,z1,_,_,z2) return true,x,y,10.8 end          -- pavement 0.8 m above the node
assert(math.abs(G.pedGround(5,5,10) - 10.85) < 1e-6,"stands on the pavement above a low node")
spawnRay = function() return false end
getGroundPosition = function() return 0 end
assert(G.pedGround(5,5,10) == nil,"no ground: not spawned (it would fall through)")
spawnRay = function(x,y,z1) return true,x,y,9.5 end
isLineOfSightClear = function() return false end
assert(G.pedGround(5,5,10) == nil,"no head room (inside a building's edge or under a slab): not spawned")
isLineOfSightClear = function() return true end
print("Traffic peds are put on the pavement with head room, never into the ground.")

-- 3. walls
spawnRay = nil
local a,b,lane,seg = findLane(false,80)
local car = spawnCar(a,b,lane,seg,10)
run(4)
assert(speed(car) > 5,"drives")
-- a wall 4 m ahead of the bumper (steep surface): slows right down
processLineOfSight = function(x,y,z,x2,y2) local l=math.sqrt((x2-x)^2+(y2-y)^2); if l>4 then local f=4/l return true,x+(x2-x)*f,y+(y2-y)*f,z,nil,1,0,0 end return false end
run(2)
assert(speed(car) < 5,"slows down for a wall ahead: "..speed(car))
-- an uphill road is not a wall
processLineOfSight = function(x,y,z,x2,y2) return true,x2,y2,z,nil,0,0.3,0.95 end
run(3)
assert(speed(car) > 5,"a road going uphill is not a wall")
processLineOfSight = function() return false end
-- pushing against something that does not give: the game holds the car still
local frozenPhysics = true
local savedPhysics = physics
physics = function() end
local held = {car.x,car.y}
isElementOnScreen = function() return true end
localPlayer.x,localPlayer.y,localPlayer.z = car.x+20,car.y,car.z
for _=1,100 do now = now+20; frame(20); car.vx,car.vy = 0,0 end
assert(car.driver.controls.brake_reverse and car.driver.controls.brake_reverse > 0,"in sight: backs off")
-- out of sight: put back on the lane a few metres on
for _=1,80 do now = now+20; frame(20) end
isElementOnScreen = function() return false end
do local _,_,_,dx,dy = P.segPoint(seg,along(seg,car)); local l=math.sqrt(dx*dx+dy*dy); car.x,car.y = car.x+dy/l*3,car.y-dx/l*3 end
assert(select(2,along(seg,car)) > 2.5)
localPlayer.x,localPlayer.y = car.x+300,car.y
for _=1,100 do now = now+20; frame(20); car.vx,car.vy = 0,0 end
local _,dist = along(seg,car)
assert(dist < 1.5,"back on its lane")
physics = savedPhysics
print("Traffic cars slow down for walls ahead and are freed when they push against one.")
