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
function setElementAngularVelocity() end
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
function setPedControlState(p,c,v) p.controls[c] = v end
function setPedAnalogControlState(p,c,v) p.controls[c] = v end
local gone = {}
function triggerServerEvent(name,_,ped,veh) if name == "dyom:trafficGone" then gone[veh] = true end end
function getScreenFromWorldPosition() return false end
local slope = 0
function getGroundPosition(x,y,z) return z-2.5+slope*x end

dofile("client/traffic_paths.lua")
dofile("client/traffic_ai.lua")
local P = DyomPaths
for _,fn in ipairs(handlers["dyom:started"]) do fn() end
local guard = 0
while not P.isReady and #timers > 0 and guard < 100000 do
    guard = guard+1
    local t = table.remove(timers,1)
    t.fn(table.unpack(t.args))
    if t.times == 0 and not P.isReady then timers[#timers+1] = t end
end
assert(P.isReady,"path map loaded")
local frame = handlers.onClientPreRender[1]
local function run(seconds)
    for _ = 1,math.floor(seconds*50) do now = now+20; frame(20) end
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
local _,_,laneZ = P.segPoint(seg,arc)
assert(math.abs(car.z-(laneZ+0.6)) < 0.2,"wheels on the road")
local _,_,_,dx,dy = P.segPoint(seg,arc)
local laneHeading = (-math.deg(math.atan2(dx,dy)))%360
assert(math.abs(((car.rz-laneHeading+180)%360)-180) < 5,"faces along the lane")
lightState = 6      -- green
run(12)
assert(speed(car) > 3,"drives on at green")
assert(not gone[car],"still on the road")
local st = nil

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
    for _ = 1,200 do now = now+20; frame(20); if d.controls.horn then honked = true end end
    assert(honked,"honks at a player in the way")
    playerOnRoad.gone = true
    run(6)
    assert(speed(c) > 2,"drives on when the player steps away")
    c.gone,d.gone = true,true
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
local lost = 0
for _ = 1,120*5 do
    run(0.2)
    local near = P.nearestCarLane(lead.x,lead.y,lead.rz)
    if not near then lost = lost+1 end
end
assert(lost < 10 and not gone[lead],("follows the road network (%d samples off a lane)"):format(lost))

-- 5. a hard hit: physics takes over
local hit = queue[3][1]
local x0,y0 = hit.x,hit.y
hit.health = hit.health-200
run(1)
assert(math.abs(hit.x-x0) < 0.01 and math.abs(hit.y-y0) < 0.01,"after a crash the robot lets go")
print("Traffic robot: red lights, players, queues, two minutes of driving and crashes passed.")
