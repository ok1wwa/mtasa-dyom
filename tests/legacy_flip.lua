-- Run from the repository root with Lua 5.1: a Legacy driven car on its roof stays there with an enemy inside, and
-- is turned back over out of sight with friends inside.
local car = {x = 0, y = 0, z = 1, rx = 0, ry = 180, rz = 0, health = 1000}
local driver = {kind = "ped", ["dyom:group"] = "friend"}
local now = 0
root, resourceRoot = {}, {}
function addEventHandler() end
function getTickCount() return now end
function isElement(e) return type(e) == "table" end
function getElementType(e) return e.kind or "vehicle" end
function getElementData(e, key) return e[key] end
function getElementPosition(e) return e.x, e.y, e.z end
function setElementPosition(e, x, y, z) e.x, e.y, e.z = x, y, z end
function getElementRotation(e) return e.rx, e.ry, e.rz end
function setElementRotation(e, rx, ry, rz) e.rx, e.ry, e.rz = rx, ry, rz end
function setElementVelocity() end
function setElementAngularVelocity() end
function getElementVelocity() return 0, 0, 0 end
function getElementAngularVelocity() return 0, 0, 0 end
function getElementHealth(e) return e.health end
function getVehicleOccupant() return driver end
function getVehicleOccupants() return {[0] = driver} end
function setPedAnalogControlState() end
DyomOptions = {enemy = function(group) return group == "enemy1" and group or nil end}
local looking = false
DyomPursuitRecover = {seen = function() return looking end}
dofile("client/legacy_robot.lua")
local r = {route = {points = {{0, 50, 0}}, limit = 20, drive = true}, poly = {{0, 0, 0}, {0, 50, 0}}, cum = {0, 50},
    total = 50, s = 0, v = 0, w = 0, base = 0.6, drive = true}
local function frames(n) for _ = 1, n do now = now + 50; DyomLegacyRobot.driveCar(car, r, 0.05) end end

-- an enemy at the wheel: it stays on its roof
driver["dyom:group"] = "enemy1"
frames(100)
assert(car.ry == 180, "an enemy's car stays on its roof")
-- friends: turned back over, but not while someone looks
driver["dyom:group"] = "friend"
looking = true
frames(100)
assert(car.ry == 180, "not while it is seen")
looking = false
frames(5)
assert(car.ry == 0 and car.rx == 0 and car.z > 1.5, "a friend's car is turned back over")
print("Legacy driven cars: enemies stay on the roof, friends are turned back over out of sight.")
