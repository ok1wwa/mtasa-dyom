-- Run from the repository root. Mission traffic cars on the real GTA path map (client/paths/san_andreas):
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
function triggerServerEvent(name,_,ped,veh) if name == "dyom:trafficGone" then gone[veh] = true end end
function getScreenFromWorldPosition() return false end
local slope = 0
function isLineOfSightClear() return true end
function processLineOfSight() return false end
function getGroundPosition(x,y,z) return z-2.5+slope*x end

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

-- 1. red light: stops before the junction, waits, drives on at green
local a,b,lane,seg = findLane(true,120)
assert(seg,"a lane with a traffic light")
lightState = 4      -- red for every direction
local car = spawnCar(a,b,lane,seg,seg.len-55)
run(25)
local arc,dist = along(seg,car)
assert(dist < 0.5,"on the lane")
assert(speed(car) < 0.1 and arc < seg.len-3 and arc > seg.len-12,("waits at the red light (%.1f m before the end)"):format(seg.len-arc))
assert(car.driver.controls.handbrake == false and car.driver.controls.brake_reverse == 0,"no brakes locking the wheels")
local _,_,_,dx,dy = P.segPoint(seg,arc)
local laneHeading = (-math.deg(math.atan2(dx,dy)))%360
assert(math.abs(((car.rz-laneHeading+180)%360)-180) < 5,"faces along the lane")
lightState = 6      -- green
run(12)
assert(speed(car) > 3,"drives on at green")
assert(not gone[car],"still on the road")
local st = nil

-- riot mode: another driver takes the same red light without stopping, and faster than the usual traffic
do
    car.gone,car.driver.gone = true,true
    lightState = 4
    local wild = spawnCar(a,b,lane,seg,seg.len-55)
    wild.driver.traffic.riot = true
    local top = 0
    for _=1,12*50 do tick(); top = math.max(top,speed(wild)) end
    local stillThere = select(2,along(seg,wild)) < 0.5 and along(seg,wild) < seg.len-3
    assert(not stillThere,"a riot driver ignores the red light")
    wild.gone,wild.driver.gone = true,true
    lightState = 6
end

-- 2. a player standing on the lane: the car stops in front of them and honks
local car2,driver2 = car,car.driver
local playerOnRoad
do
    car2.gone,driver2.gone = true,true
    local a2,b2,lane2,seg2 = findLane(false)
    local c,d = spawnCar(a2,b2,lane2,seg2,5)
    local px,py,pz = P.segPoint(seg2,45)
    playerOnRoad = element("player",{x=px,y=py,z=pz+1})
    run(20)
    local arcC = along(seg2,c)
    local gap = 45-arcC-2.3
    assert(speed(c) < 0.1 and gap > 1.5 and gap < 8,("stops in front of the player (gap %.1f m)"):format(gap))
    local honked = false
    for _ = 1,200 do tick(); if d.controls.horn then honked = true end end
    assert(honked,"honks at a player in the way")
    playerOnRoad.gone = true
    run(6)
    assert(speed(c) > 2,"drives on when the player steps away")
    c.gone,d.gone = true,true
end

-- A player behind, or traffic on a different road level, must not block this lane.
for _,case in ipairs({{"player",-8,0},{"player",5,15},{"vehicle",5,-10},{"ped",5,12}}) do
    local c,d=spawnCar(a,b,lane,seg,15)
    local x,y,z=P.segPoint(seg,15+case[2])
    local obstacle=element(case[1],{x=x,y=y,z=z+1+case[3]})
    run(4)
    assert(along(seg,c)>25 and not d.controls.horn,"false obstacle: "..case[1])
    c.gone,d.gone,obstacle.gone=true,true,true
end

-- A crossing car still occupies the lane when its centre is off to the side.
do
    local c,d=spawnCar(a,b,lane,seg,15)
    local x,y,z,dx,dy=P.segPoint(seg,25)
    local side=element("vehicle",{x=x+dy*2.6,y=y-dx*2.6,z=z+0.6,rz=c.rz+90})
    run(12)
    assert(speed(c)<0.1 and along(seg,c)<24,"crossing vehicle ignored after a wait")
    side.gone=true
    run(4)
    assert(speed(c)>2)
    c.gone,d.gone=true,true
end

-- 3. flow: a queue at a red light keeps its distance and moves off together
lightState = 4
local queue = {}
for i = 1,3 do queue[i] = {spawnCar(a,b,lane,seg,seg.len-70-(i-1)*14)} end
run(30)
for i = 1,3 do assert(speed(queue[i][1]) < 0.1,"queue waits") end
for i = 2,3 do
    local front,back = queue[i-1][1],queue[i][1]
    local gapCars = math.sqrt((front.x-back.x)^2+(front.y-back.y)^2)-4.6
    assert(gapCars > 1.4 and gapCars < 6,("keeps a gap in the queue (%.1f m)"):format(gapCars))
end
lightState = 6
run(15)
for i = 1,3 do assert(speed(queue[i][1]) > 2,"the queue moves off") end
for i = 2,3 do
    local front,back = queue[i-1][1],queue[i][1]
    assert(math.sqrt((front.x-back.x)^2+(front.y-back.y)^2) > 5,"no car drives into the one ahead")
end

-- 4. a long drive: stays on its lanes through junctions for two minutes
local lead = queue[1][1]
local lost,maxTurn,lastH,maxSide = 0,0,lead.rz,0
for _ = 1,120*5 do
    for _ = 1,10 do
        tick()
        local turn = math.abs(((lead.rz-lastH+180)%360)-180)
        if turn > maxTurn then maxTurn = turn end
        lastH = lead.rz
    end
    local near = P.nearestCarLane(lead.x,lead.y,lead.rz)
    if not near then lost = lost+1 end
end
assert(lost < 10 and not gone[lead],("follows the road network (%d samples off a lane)"):format(lost))
assert(maxTurn < 2.0,("turns smoothly (at most %.2f degrees per frame)"):format(maxTurn))

-- 5. rammed: physics takes over for a moment, then the car drives on along its lane
local hit = queue[3][1]
-- The 2-D simulation does not apply gravity during the two-minute drive.
-- Put the test car on the current road surface before applying the impact.
local from,to,side=P.nearestCarLane(hit.x,hit.y,hit.rz)
local road=P.carSegment(from,to,side)
local at=P.segProject(road,hit.x,hit.y)
local _,_,height=P.segPoint(road,at)
hit.z=height+0.6
assert(not P.nearestCarLane(hit.x,hit.y,hit.rz,height+100),"acquired a lane far below the car")
for _,fn in ipairs(handlers.onClientVehicleCollision) do source = hit; fn(queue[2][1],600) end
local pr=math.rad(hit.rz)
local pushX,pushY=-math.sin(pr)*0.11,math.cos(pr)*0.11   -- the push: rear-ended, along its own lane
hit.vx,hit.vy = pushX,pushY
run(1)
assert(hit.vx == pushX and hit.vy == pushY,"while rammed the robot does not hold the car")
hit.vx,hit.vy,hit.az = 0,0,0
-- gravity and tyre friction, which this 2-D simulation lacks, keep the pushed car on the road (it may be on a
-- slope) and stop it spinning on with the turn rate it had when it was hit
-- (the lane at the car's own level: an elevated road may run right above or below)
from,to,side=P.nearestCarLane(hit.x,hit.y,hit.rz,hit.z)
if not from then from,to,side=P.nearestCarLane(hit.x,hit.y,hit.rz) end
road=P.carSegment(from,to,side)
_,_,height=P.segPoint(road,P.segProject(road,hit.x,hit.y))
hit.z=height+0.6
run(8)
assert(speed(hit) > 2 and P.nearestCarLane(hit.x,hit.y,hit.rz),"drives on along a lane afterwards")
print("Traffic robot: red lights, players, queues, two minutes of driving, smooth turns and rams passed.")
