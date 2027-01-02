-- Run from the repository root with Lua 5.1: a plane or helicopter on a robotic route (drawn waypoints, Legacy
-- DYOM routes) or chase keeps flying while the host's game does not have it loaded: the server moves it along
-- its route, and hands it back when the host's game streams it in again.
local now = 0
function getTickCount() return now end
resourceRoot = {}
local handlers = {}
function addEvent() end
function addEventHandler(name, _, fn) handlers[name] = fn end
DyomGame = {on = function(name, _, fn) handlers[name] = fn end}
function isElement(e) return type(e) == "table" and not e.gone end
function getElementType(e) return e.kind end
function getElementSyncer(e) return e.syncer end
function getElementPosition(e) return e.x, e.y, e.z end
function setElementPosition(e, x, y, z) e.x, e.y, e.z = x, y, z end
function setElementRotation(e, _, _, h) e.h = h end
function setElementVelocity() end
function getElementDimension(e) return e.dim or 5 end
function getDistanceBetweenPoints3D(a, b, c, x, y, z) return math.sqrt((a - x) ^ 2 + (b - y) ^ 2 + (c - z) ^ 2) end
function isVehicleBlown() return false end
function isElementFrozen(e) return e.frozen end
function getElementData(e, k) return e[k] end
function getVehicleOccupant(v, seat) return seat == 0 and v.pilot or nil end
function isPedDead() return false end
function getPedOccupiedVehicle(p) return p.car end

local host = {kind = "player", x = 0, y = 0, z = 0}
local partner = {kind = "player", x = 5000, y = 0, z = 0}
local plane = {kind = "vehicle", x = 10, y = 0, z = 100, syncer = host, pilot = {kind = "ped"}}
local route = {robot = true, air = true, limit = 20, loop = false,
    points = {{0, 0, 100}, {100, 0, 100}, {100, 100, 100}}}
local s = {player = host, members = {partner}, vehicleRoutes = {[plane] = route}}
DyomCore = {running = {[host] = s}}
dofile("server/server_air_routes.lua")
local A = DyomAirRoutes

local function report(who, vehicle, streamedIn)
    source, client = resourceRoot, who
    handlers["dyom:airRouteStream"](vehicle, streamedIn)
end
local function run(seconds)
    for _ = 1, seconds * 10 do now = now + 100; A.advance(s, plane, route) end
end

-- loaded by the host: the host's game flies it, the server leaves it alone
run(2)
assert(plane.x == 10 and plane.y == 0, "the host's game flies it")
-- a partner far away streaming it out changes nothing
report(partner, plane, false)
run(1)
assert(plane.x == 10, "only the host's game counts")
-- the host's game streams it out: the server flies it on along the route at the route's speed
report(host, plane, false)
run(3)
assert(math.abs(plane.y) < 1e-6 and plane.x > 60 and plane.x < 75 and plane.z == 100, "on along the route: " .. plane.x)
assert(plane.h == 270, "facing along the route")
run(5)
assert(plane.x == 100 and plane.y > 0, "round the corner")
run(10)
assert(plane.x == 100 and plane.y == 100 and route.finished, "at the end of the route, which counts as finished")
print("A plane out of the host's draw distance flies on along its route and finishes it.")

-- streamed in again: handed back to the host's game where it is now
route.finished = nil
report(host, plane, true)
local x, y = plane.x, plane.y
run(2)
assert(plane.x == x and plane.y == y and not route.serverS, "the host's game has it again")

-- a loop with "wait for route completion" counts one full lap
local loop = {robot = true, air = true, limit = 50, loop = true, reportLap = true,
    points = {{0, 0, 80}, {100, 0, 80}, {100, 100, 80}, {0, 100, 80}}}
local heli = {kind = "vehicle", x = 0, y = 0, z = 80, syncer = host, pilot = {kind = "ped"}}
s.vehicleRoutes[heli] = loop
report(host, heli, false)
for _ = 1, 100 do now = now + 100; A.advance(s, heli, loop) end
assert(loop.completed and not loop.finished, "a lap of a loop counts; the loop goes on")
print("A looping helicopter route keeps going and its lap counts while nobody has it loaded.")

-- no syncer at all (an older server hands it to nobody): flown too
local free = {kind = "vehicle", x = 0, y = 0, z = 100, pilot = {kind = "ped"}}
local freeRoute = {robot = true, air = true, limit = 20, points = {{0, 0, 100}, {0, 500, 100}}}
s.vehicleRoutes[free] = freeRoute
for _ = 1, 20 do now = now + 100; A.advance(s, free, freeRoute) end
assert(free.y > 30, "no syncer: the server flies it")

-- a chase: towards the player, 25 m above them; following stops 20 m short
local target = {kind = "player", x = 0, y = 400, z = 10}
local chaser = {kind = "vehicle", x = 0, y = 0, z = 60, syncer = host, pilot = {kind = "ped"}}
local chase = {robot = true, air = true, chase = "follow", target = target, limit = 30}
s.vehicleRoutes[chaser] = chase
report(host, chaser, false)
for _ = 1, 300 do now = now + 100; A.advance(s, chaser, chase) end
assert(math.abs(chaser.y - 380) < 0.5 and math.abs(chaser.z - 35) < 0.5, "follows 20 m short, 25 m above")
print("A helicopter chase goes on towards the player while nobody has it loaded.")

-- a take-off straight up and a route with a single point start where the vehicle is
local lift = {kind = "vehicle", x = 50, y = 50, z = 10, syncer = host, pilot = {kind = "ped"}}
local up = {robot = true, air = true, limit = 20, from = {50, 50, 10}, points = {{50, 50, 60}}}
s.vehicleRoutes[lift] = up
report(host, lift, false)
for _ = 1, 10 do now = now + 100; A.advance(s, lift, up) end
assert(lift.x == 50 and lift.z > 20 and lift.z < 40 and not up.finished, "straight up")
for _ = 1, 30 do now = now + 100; A.advance(s, lift, up) end
assert(lift.z == 60 and up.finished)

-- a car: only when the mission waits for its route
local car = {kind = "vehicle", x = 0, y = 0, z = 13, syncer = host, pilot = {kind = "ped"}}
local drawn = {robot = true, limit = 10, from = {0, 0, 13}, points = {{0, 50, 13}}}
s.vehicleRoutes[car] = drawn
report(host, car, false)
for _ = 1, 80 do now = now + 100; A.advance(s, car, drawn) end
assert(car.y == 0 and not drawn.finished, "a car nobody waits for stays until a player is near")
drawn.unseen = true
for _ = 1, 80 do now = now + 100; A.advance(s, car, drawn) end
assert(car.y == 50 and drawn.finished, "a car the mission waits for arrives")
print("Take-offs, single points and cars the mission waits for get there unseen.")
