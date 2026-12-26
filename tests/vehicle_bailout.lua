-- Run from the repository root with Lua 5.1: mission actors in a burning car get out by their own doors, beside
-- the car where it is now (not where they got in), and a route the driver was on ends. Not out of an aircraft in
-- the air, not out of a healthy or an already blown car.
local events,_,timers,_,scheduled = dofile("tests/support/coop_server.lua")
dofile("vehicles/vehicle_doors.lua")
dofile("server/server_vehicle_exit.lua")
local exits = {}
DyomPedSync = {animateExit = function(p, v, seat) exits[p] = seat end}
local host = {name = "host"}
local car = {kind = "vehicle", health = 200, x = 100, y = 200, z = 10}
local driver, passenger = {kind = "ped", x = -500, y = -500, z = 3}, {kind = "ped", x = -500, y = -500, z = 3}
local s = {player = host, peds = {driver, passenger}, vehicleRoutes = {}, m = {peds = {{}, {}}}}
DyomCore.running[host] = s
function getElementType(e) return e == host and "player" or e.kind end
function isPedDead(p) return p.dead end
function getElementHealth(e) return e.health end
function isVehicleBlown(v) return v.blown end
function isVehicleOnGround(v) return not v.flying end
local vehicleType = "Automobile"
function getVehicleType() return vehicleType end
-- the car now: at (100,200,10) facing north (where they got in was far away at -500,-500)
function getElementMatrix(v) return {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}, {v.x, v.y, v.z}} end
function getElementPosition(e) return e.x, e.y, e.z end
function getElementSyncer() return nil end   -- nobody answers: the server's own spot beside the door
local placed = {}
function setElementPosition(e, x, y, z) e.x, e.y, e.z = x, y, z; placed[e] = true end
local stopped
DyomCore.stopVehicleRoute = function(_, vehicle) stopped = vehicle; s.vehicleRoutes[vehicle] = nil end
local check = assert(timers[400], "the burning-car check runs")
function triggerClientEvent() end
-- the check, then the 0.7 s wait for the host's door spot (no answer here: the server's own spot)
local function bail()
    scheduled[700] = {}
    check()
    for _, t in ipairs(scheduled[700] or {}) do t.callback() end
end

local function board()
    warpPedIntoVehicle(driver, car, 0)
    warpPedIntoVehicle(passenger, car, 1)
    driver.x, driver.y, passenger.x, passenger.y = -500, -500, -500, -500
end

-- a healthy car: they stay
board()
car.health = 900
bail()
assert(driver.car == car and passenger.car == car, "a healthy car: nobody gets out")

-- on fire: out by their own doors, beside the car where it is
car.health = 200
s.vehicleRoutes[car] = {robot = true}
bail()
assert(not driver.car and not passenger.car, "both get out of the burning car")
assert(exits[driver] == 0 and exits[passenger] == 1, "by their own doors")
assert(math.abs(driver.x - 100) < 2.5 and math.abs(driver.y - 200) < 3, "beside the car where it is now")
assert(driver.x < 100 and passenger.x > 100, "driver on the left, passenger on the right")
assert(stopped == car, "the route the driver was on ends")
print("Mission actors get out of a burning car beside it, by their own doors.")

-- a blown car, a burning helicopter in the air: nobody jumps
board()
car.blown = true
bail()
assert(driver.car == car, "blown already: too late")
car.blown, car.flying, vehicleType = nil, true, "Helicopter"
bail()
assert(driver.car == car and passenger.car == car, "nobody jumps out of a helicopter in the air")
car.flying = nil
bail()
assert(not driver.car, "a burning helicopter on the ground: out")
print("Not out of a blown car or an aircraft in the air.")
