-- Run from the repository root with Lua 5.1: walkers on a route hop a low obstacle, walk round a wall, and walk
-- straight at tight (indoor) points.
local now = 0
function getTickCount() return now end
local timers = {}
function setTimer(fn) timers[#timers + 1] = fn end
function addEventHandler() end
function addEvent() end
root, resourceRoot = {}, {}
function isElement(e) return type(e) == "table" end
function isElementSyncer() return true end
function getElementType(e) return e.kind or "ped" end
localPlayer = {kind = "player"}
local ped = {kind = "ped", x = 0, y = 0, z = 0}
function getElementPosition(e) return e.x, e.y, e.z end
function setElementRotation(e, _, _, rz) e.rot = rz end
function setPedControlState(e, key, on) e[key] = on end
local wall = {}   -- {low = true / false, high = true / false} for the feelers straight ahead
function processLineOfSight(x, y, z, ex, ey, ez)
    local ahead = math.abs(ex - x) < 0.3 and ey > y   -- the straight-ahead feeler (north)
    if not ahead then return false end
    local low = ez < 0      -- the knee-height feeler (the walker stands at z = 0)
    if (low and wall.low) or (not low and wall.high) then return true, ex, ey, ez, nil end
    return false
end
dofile("client/combat_tactics.lua")
local C = DyomCombat

-- a low wall straight ahead: hop over it
wall = {low = true, high = false}
C.moveTo(ped, {}, 0, 0, 0, 10, false, false, false)
assert(ped.jump and ped.forwards, "a low obstacle is hopped")
assert(math.abs(ped.rot) < 1 or math.abs(ped.rot - 360) < 1, "keeps heading at the point")
timers[#timers]()
assert(not ped.jump, "the jump control is let go")

-- a high wall: walk round it (a heading off to one side), no jump
ped.jump, timers = nil, {}
wall = {low = true, high = true}
local st = {}
C.moveTo(ped, st, 0, 0, 0, 10, false, false, false)
assert(not ped.jump and st.detour and math.abs(((ped.rot + 180) % 360) - 180) >= 30, "a wall is walked round")

-- crouching never hops
ped.jump, ped.rot = nil, nil
wall = {low = true, high = false}
now = 5000
C.moveTo(ped, {}, 0, 0, 0, 10, true, false, true)
assert(not ped.jump, "a crouching walker does not hop")

-- the player is walked too: the jump is let go for the local player as well
local me = {kind = "player", x = 0, y = 0, z = 0}
localPlayer = me
timers = {}
now = 9000
C.moveTo(me, {}, 0, 0, 0, 10, false, false, false)
assert(me.jump)
timers[#timers]()
assert(not me.jump, "the player's jump is let go")
print("Route walkers hop low obstacles, walk round walls, and let go of the jump.")
