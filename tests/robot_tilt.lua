-- Run from the repository root with Lua 5.1: robotic route cars lie on the ground (up a slope, the right way up
-- even when tipped over before the route), give way to a car on the route, pass beside it after a while, and carry
-- on after 15 s; chases lie on the ground too.
local car = {x = 0, y = 0, z = 0.65, rx = 0, ry = 180, rz = 0}
local handlers = {}
local now = 0
local route = {robot = true, startedAt = 1, limit = 10, points = {{0, 200, 0}}}
root, resourceRoot = {}, {}
function addEventHandler(event, _, fn) handlers[event] = fn end
function getElementsByType() return {car} end
function isElement(e) return type(e) == "table" end
function getElementData(_, key) if key == "dyom:vehiclePath" then return route end end
function getElementType(e) return e.kind or "vehicle" end
function getElementPosition(e) return e.x, e.y, e.z end
function setElementPosition(e, x, y, z) e.x, e.y, e.z = x, y, z end
function getElementRotation(e) return e.rx, e.ry, e.rz end
function setElementRotation(e, rx, ry, rz) e.rx, e.ry, e.rz = rx, ry, rz end
function setElementMatrix(e, m) e.m = m; e.x, e.y, e.z = m[4][1], m[4][2], m[4][3] end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.6 end
function getElementBoundingBox() return -1, -2.5, -0.6, 1, 2.5, 0.8 end
function getTickCount() return now end
function isElementStreamedIn() return true end
function isElementSyncer() return true end
function isVehicleBlown() return false end
isElementFrozen = isVehicleBlown
function getVehicleOccupant() end
function getVehicleType() return "Automobile" end
function getWaterLevel() return nil end
function setElementVelocity() end
function setElementAngularVelocity() end
function triggerServerEvent() end
-- the ground: flat, or a slope rising 1 m per 4 m northwards from y = 50
local slope = false
local function groundZ(x, y) return (slope and y > 50) and (y - 50) / 4 or 0 end
function getGroundPosition(x, y) return groundZ(x, y) end
local blocker
function processLineOfSight(sx, sy, sz, ex, ey, ez, buildings, vehicles)
    if buildings and not vehicles and math.abs(sx - ex) < 1e-6 and math.abs(sy - ey) < 1e-6 then
        return true, sx, sy, groundZ(sx, sy)   -- a ground probe straight down
    end
    if vehicles and blocker then
        -- a car standing across the route (x within 1.5 m of the route, at y = blocker)
        if ey >= blocker and sy < blocker and math.abs(sx) < 1.5 and math.abs(ex) < 1.5 then
            return true, sx, blocker, sz, {kind = "vehicle"}
        end
    end
    return false
end
dofile("client/legacy_robot.lua")
handlers.onClientResourceStart()
local function frames(n) for _ = 1, n do now = now + 50; handlers.onClientPreRender(50) end end

frames(2)
local m = car.m
assert(m and m[3][3] > 0.99, "tipped over before the route: now the right way up")
assert(math.abs(m[2][2] - 1) < 1e-6, "facing along the route")

-- up the slope: the nose points up the hill (forward vector rising 1 in 4)
slope = true
while car.y < 70 do frames(1) end
frames(10)
local fz = car.m[2][3] / math.sqrt(car.m[2][1] ^ 2 + car.m[2][2] ^ 2)
assert(math.abs(fz - 0.25) < 0.03, "pitched with the slope: " .. fz)
assert(car.m[3][3] > 0.9, "still upright on the slope")
slope = false

-- a car across the route ahead: it stops and waits
blocker = car.y + 8
frames(40)
local stoppedAt = car.y
assert(stoppedAt < blocker - 2, "stopped short of the car ahead")
frames(10)
assert(math.abs(car.y - stoppedAt) < 0.05, "waits while it is there")
-- after 3 s it passes beside it
frames(60)
assert(math.abs(car.x) > 1, "moved beside the route to pass")
blocker = nil
frames(200)
assert(math.abs(car.x) < 0.01, "back on the route after passing")
print("Robotic routes lie on the ground the right way up, give way and pass beside.")

-- given up after 15 s when both sides are blocked too: carries on
car.x, car.y = 0, 0
route = {robot = true, startedAt = 2, limit = 10, points = {{0, 300, 0}}}
handlers.onClientResourceStart()
frames(5)
blocker = car.y + 8
local real = processLineOfSight
processLineOfSight = function(sx, sy, sz, ex, ey, ez, buildings, vehicles, ...)
    if vehicles and buildings then return true end   -- nothing free beside it
    if vehicles and ey > sy and ey >= blocker and sy < blocker then return true, sx, blocker, sz, {kind = "vehicle"} end
    return real(sx, sy, sz, ex, ey, ez, buildings, vehicles, ...)
end
frames(60)
local held = car.y
frames(200)
assert(math.abs(car.y - held) < 0.05, "still waiting before 15 s")
frames(120)
assert(car.y > held + 3, "carries on after 15 s")
print("A robotic car held up for 15 s carries on.")
