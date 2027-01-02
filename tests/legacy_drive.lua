-- Run from the repository root. Legacy route cars are driven like the traffic: velocity and turn rate, round
-- turns, slower in bends, a stop on the last point, physics after a ram, and a car held up is put back on its route.
root,resourceRoot = {},{}
local handlers = {}
function addEventHandler(event,_,fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event],fn) end
function addEvent() end
local now = 0
function getTickCount() return now end
local car = {kind="vehicle",x=0,y=0,z=1,h=0,vx=0,vy=0,vz=0,wz=0,hp=1000}
local driver = {kind="ped"}
local data = {}
function isElement(e) return type(e) == "table" end
function getElementType(e) return e.kind end
function getElementData(e,k) return data[k] end
function getElementPosition(e) return e.x,e.y,e.z end
function getElementRotation(e) return 0,0,e.h end
function setElementRotation(e,_,_,h) e.h = h % 360 end
function setElementPosition(e,x,y,z) e.x,e.y,e.z = x,y,z end
function getElementVelocity(e) return e.vx,e.vy,e.vz end
function setElementVelocity(e,x,y,z) e.vx,e.vy,e.vz = x,y,z end
function getElementAngularVelocity(e) return 0,0,e.wz end
function setElementAngularVelocity(e,_,_,z) e.wz = z end
function getElementHealth(e) return e.hp end
function getVehicleOccupant() return driver end
function getVehicleType() return "Automobile" end
function setPedAnalogControlState() end
function setPedControlState(_,key,on) assert(type(on)=="boolean",key) end
function isElementSyncer() return true end
function isElementStreamedIn() return true end
function isVehicleBlown() return false end
function isElementFrozen() return false end
function getGroundPosition() return 0 end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.6 end
function getElementsByType() return {} end
function processLineOfSight() return false end
local finished
function triggerServerEvent(name) if name == "dyom:robotFinished" then finished = now end end
dofile("client/legacy_robot.lua")

local function start(points,loop,limit)
    car.x,car.y,car.h,car.vx,car.vy,car.wz = 0,0,0,0,0,0
    finished = nil
    data["dyom:vehiclePath"] = {robot=true,drive=true,points=points,loop=loop,limit=limit,startedAt=1}
    source = car
    for _,fn in ipairs(handlers.onClientElementDataChange) do fn("dyom:vehiclePath") end
end
-- GTA, simplified: velocity moves the car (MTA units per 1/50 s), angular velocity turns it
local trace = {}
local function run(seconds,hook)
    local dt = 1/60
    for _ = 1, math.floor(seconds/dt) do
        now = now + 16
        for _,fn in ipairs(handlers.onClientPreRender) do fn(16) end
        car.x, car.y = car.x + car.vx*50*dt, car.y + car.vy*50*dt
        car.h = (car.h + math.deg(car.wz*50*dt)) % 360
        trace[#trace+1] = {car.x,car.y,math.sqrt(car.vx^2+car.vy^2)*50,car.wz*50}
        if hook then hook() end
        if finished and now - finished > 2000 then break end
    end
end
local function distToPath(x,y,pts)
    local best = math.huge
    for i = 2,#pts do
        local a,b = pts[i-1],pts[i]
        local dx,dy = b[1]-a[1],b[2]-a[2]
        local u = math.max(0,math.min(1,((x-a[1])*dx+(y-a[2])*dy)/(dx*dx+dy*dy)))
        best = math.min(best,math.sqrt((a[1]+dx*u-x)^2+(a[2]+dy*u-y)^2))
    end
    return best
end

-- 1. an L-shaped street at 72 km/h: north 120 m, then a right turn, east 100 m
local L = {{0,0,0},{0,120,0},{100,120,0}}
start({{0,120,0},{100,120,0}},false,20)
run(40)
assert(finished,"reached the end and told the server")
assert(math.abs(car.x-100) < 3 and math.abs(car.y-120) < 3,("stops on the last point (%.1f, %.1f)"):format(car.x,car.y))
local top,corner,worst,jerk = 0,math.huge,0,0
for i,t in ipairs(trace) do
    top = math.max(top,t[3])
    if math.abs(t[1]) < 15 and math.abs(t[2]-120) < 15 then corner = math.min(corner,t[3]) end
    if t[1] > 2 and t[1] < 98 or t[2] > 2 and t[2] < 118 then worst = math.max(worst,distToPath(t[1],t[2],L)) end
    if i > 1 then jerk = math.max(jerk,math.abs(t[4]-trace[i-1][4])) end
end
assert(top > 18 and top <= 20.5,("drives at the route's speed (%.1f)"):format(top))
assert(corner < 13,("slows down for the bend (%.1f m/s)"):format(corner))
assert(worst < 6,("stays on the street, %.1f m off at most"):format(worst))
assert(jerk < 0.1,"the steering eases in and out (no snapping)")

-- 2. a loop keeps going round
trace = {}
start({{0,60,0},{60,60,0},{60,0,0},{0,0,0}},true,15)
run(60)
assert(not finished,"a loop never finishes")
local laps,prev = 0,nil
for _,t in ipairs(trace) do
    local near = t[1] < 8 and t[2] > 25 and t[2] < 35
    if near and not prev then laps = laps + 1 end
    prev = near
end
assert(laps >= 2,("drives round the loop (%d laps)"):format(laps))

-- 3. rammed: physics for a moment, then it drives on
trace = {}
start({{0,200,0}},false,20)
run(4)
car.hp = car.hp - 100
local before = car.vy
run(0.5)
assert(car.vy == before,"left to physics after the hit")
run(30)
assert(finished,"drives on to the end afterwards")

-- 4. held up by a wall: put back on the route a bit further on
trace = {}
start({{0,300,0}},false,20)
local wall = true
run(20,function() if wall and car.y > 50 and car.y < 53 then car.y, car.vy = 50, 0 end end)
assert(car.y > 52,"got past the obstacle after a while")
-- DYOM's fast style (40 = 144 km/h) on a long road with a right-angle corner after 200 m: it gets well up to
-- speed, goes round the corner as a curve (not a stop at the point), and is quick again after it
start({{0,200,0},{200,200,0}},false,40)
trace = {}
run(30)
local top, cornerLow, after = 0, 99, 0
for _,t in ipairs(trace) do
    if t[2] < 170 then top = math.max(top, t[3]) end
    if t[2] > 185 and t[1] < 15 then cornerLow = math.min(cornerLow, t[3]) end
    if t[1] > 60 and t[1] < 120 then after = math.max(after, t[3]) end
end
assert(top > 30, "fast style on the straight: "..top)
assert(cornerLow > 8, "round the corner, not to a crawl: "..cornerLow)
assert(after > 20, "quick again after the corner: "..after)
print("Legacy driven routes: speed, bends, smooth steering, the end, loops, rams and obstacles passed.")
