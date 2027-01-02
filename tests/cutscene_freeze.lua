-- Run from the repository root. The host on a bike goes through two cutscenes filmed far away (parked at the
-- camera) and must be able to move afterwards, on the bike and on foot.
local src = io.open("server/server.lua"):read("*a")
local function cut(from, to)
    local a = assert(src:find(from, 1, true), from)
    local b = assert(src:find(to, a, true), to)
    return src:sub(a, b - 1)
end
local chunk = "local running, HOST_PARK_RANGE = ...\n"
    .. "local DyomCore = {releaseAircraft=function() end}\n"
    .. cut("function DyomCore.warpPlayer", "local function seatGuests")
    .. cut("local HOST_PARK_RANGE", "local function returnParkedGuests")
    .. cut("local function releaseCutsceneMotion", "local function failForActor")
    .. "\nreturn parkHostAtCamera, returnHost, stopCutsceneMotion, releaseCutsceneMotion"

local frozen, inVehicle = {}, {}
local player = {kind = "player", pos = {0, 0, 0}}
local bike = {kind = "vehicle", pos = {0, 0, 0}}
local occupant = {}
local timers = {}
_G.isElement = function(e) return type(e) == "table" end
_G.isPedDead = function() return false end
_G.isElementFrozen = function(e) return frozen[e] or false end
_G.setElementFrozen = function(e, v) frozen[e] = v and true or nil end
_G.getPedOccupiedVehicle = function(p) return inVehicle[p] end
_G.getVehicleController = function(v) return occupant[v] end
_G.getVehicleOccupant = function(v) return occupant[v] end
_G.getPedOccupiedVehicleSeat = function() return 0 end
_G.removePedFromVehicle = function(p) occupant[inVehicle[p]] = nil; inVehicle[p] = nil end
_G.warpPedIntoVehicle = function(p, v) inVehicle[p] = v; occupant[v] = p; return true end
_G.isVehicleBlown = function() return false end
_G.getElementPosition = function(e) return e.pos[1], e.pos[2], e.pos[3] end
_G.setElementPosition = function(e, x, y, z) e.pos = {x, y, z} end
_G.getElementRotation = function() return 0, 0, 0 end
_G.setElementRotation = function() end
_G.getElementInterior = function() return 0 end
_G.setElementInterior = function() end
_G.getElementAlpha = function() return 255 end
_G.setElementAlpha = function() end
_G.isPlayerNametagShowing = function() return true end
_G.setPlayerNametagShowing = function() end
_G.getPedWeaponSlot = function() return 0 end
_G.setPedWeaponSlot = function() end
_G.setElementData = function() end
_G.removeElementData = function() end
dofile("server/server_data.lua")
_G.setElementCollisionsEnabled = function() end
_G.getElementVelocity = function() return 0, 0, 0 end
_G.getElementAngularVelocity = function() return 0, 0, 0 end
_G.setElementVelocity = function() end
_G.setElementAngularVelocity = function() end
_G.getDistanceBetweenPoints3D = function(a, b, c, d, e, f) return math.sqrt((a-d)^2 + (b-e)^2 + (c-f)^2) end
_G.setTimer = function(fn, ms, times) timers[#timers + 1] = {fn = fn, times = times}; return timers[#timers] end
local function flush()
    local list = timers; timers = {}
    for _, t in ipairs(list) do for _ = 1, t.times or 1 do t.fn() end end
end

local s = {player=player,idx=2,objTimers={},enteredVehicles={},vehicleRules={}}
local driveby=false
function setPedDoingGangDriveby(_,value) driveby=value end
s.vehicleRules[player]={vehicle=bike,driveby=true,stay=true,expires=math.huge}
local running = {[player] = s}
local park, returnHost, stop, release = assert((loadstring or load)(chunk, "server/server.lua parts", "t", _G))(running, 80)

local function finish() returnHost(s); release(s) end

-- 1. on a bike, two cutscenes filmed 500 m away
warpPedIntoVehicle(player, bike)
stop(s); flush(); park(s, 500, 0, 10, 0)
s.vehicleRules[player]=nil -- onVehicleExit clears this when parking
stop(s); flush(); park(s, 520, 0, 10, 0)
finish()
assert(inVehicle[player] == bike and s.enteredVehicles[player]==bike, "back on the bike")
assert(driveby and s.vehicleRules[player].stay,"parking cannot cancel a Legacy drive-by")
assert(not frozen[player] and not frozen[bike], "the host and the bike can move after the cutscenes")
removePedFromVehicle(player)
assert(not frozen[player], "can walk away from the bike")

-- 2. the same on foot
player.pos = {0, 0, 0}
stop(s); park(s, 500, 0, 10, 0)
stop(s); park(s, 520, 0, 10, 0)
finish()
assert(not frozen[player], "on foot")

-- 3. a host who was frozen before the cutscenes stays frozen
frozen[player] = true
stop(s); park(s, 500, 0, 10, 0); stop(s)
finish()
assert(frozen[player], "a freeze from before the cutscenes is kept")

-- 4. a nearby cutscene (no parking) still freezes the bike and releases it
frozen[player] = nil
warpPedIntoVehicle(player, bike)
stop(s); flush()
assert(frozen[bike], "the bike stops for the cutscene")
stop(s); finish()
assert(not frozen[bike] and not frozen[player], "and moves again")
print("Cutscene freeze: parked host on a bike or on foot moves again after several cutscenes passed.")
