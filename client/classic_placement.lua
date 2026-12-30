-- Placing and moving things from the keyboard, for the classic menu: the arrow keys move the actor, vehicle, pick-up,
-- objective or waypoint, Q / E turn it, Page Up / Page Down lift it, Space confirms and F goes back. editor.lua draws
-- the preview and asks update() where it belongs. Objects have a mode of their own (objects_editor.lua) with the
-- same keys.
DyomClassicPlacement = {}
local K = DyomClassicPlacement
local s                         -- {x,y,z = the point on the ground, lift = above it, keys = since when a key is down}
local HOLD_MS = 220             -- a tap is one exact step; held longer, it glides
local NEAR = 60                 -- metres: a thing further away is brought to the player when it is moved
-- step of a tap, speed when held: normal, Shift, Alt
local MOVE = {{0.25, 5}, {1, 18}, {0.05, 0.6}}
local TURN = {{5, 90}, {15, 180}, {1, 15}}
local LIFT = {{0.1, 2}, {0.5, 6}, {0.02, 0.3}}
local KEYS = {arrow_u = true, arrow_d = true, arrow_l = true, arrow_r = true, q = true, e = true, pgup = true, pgdn = true}

function K.reset() s = nil end
function K.active() return s ~= nil end

local function pace(values)
    if getKeyState("lalt") or getKeyState("ralt") then return values[3] end
    if getKeyState("lshift") or getKeyState("rshift") then return values[2] end
    return values[1]
end

-- how far a key has pushed since the last frame
local function push(key, values, now, dt)
    if not getKeyState(key) then s.keys[key] = nil; return 0 end
    local step = pace(values)
    if not s.keys[key] then s.keys[key] = now; return step[1] end
    local held = now - s.keys[key] - HOLD_MS
    if held < 0 then return 0 end
    return step[2] * math.min(1, 0.35 + held / 900) * dt
end

local function ground(x, y, z, element)
    local hit, _, _, hz = processLineOfSight(x, y, z + 1.6, x, y, z - 60, true, true, false, true, false, false, false, false, element)
    if not hit then
        hz = getGroundPosition(x, y, z + 1.6)
        if not hz or hz == 0 then hz = z end
    end
    if getElementType(element) == "vehicle" and getVehicleType(element) == "Boat" then
        local water = getWaterLevel(x, y, z + 1.6)
        if water and water > hz then hz = water end
    end
    return hz
end

local function heading()
    local cx, cy, _, tx, ty = getCameraMatrix()
    local dx, dy = tx - cx, ty - cy
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.001 then return 0, 1 end
    return dx / length, dy / length
end

-- start = where the thing is now ({x,y,z} on the ground) or nil for a new one, which appears in front of the player
local function begin(element, start)
    local px, py, pz = getElementPosition(localPlayer)
    s = {keys = {}, lift = 0, ready = false, last = getTickCount()}
    for key in pairs(KEYS) do if getKeyState(key) then s.keys[key] = s.last end end
    if start and getDistanceBetweenPoints3D(px, py, pz, start.x, start.y, start.z) <= NEAR then
        s.x, s.y = start.x, start.y
        s.z = ground(s.x, s.y, start.z, element)
        local lift = start.z - s.z
        -- (it stays exactly where it was, on a roof or in the air too)
        s.lift = math.abs(lift) > 0.02 and lift or 0
        return
    end
    local fx, fy = heading()
    local reach = getElementType(element) == "vehicle" and 7 or 3
    local hit, hx, hy = processLineOfSight(px, py, pz, px + fx * (reach + 1), py + fy * (reach + 1), pz, true, true, false, true, false, false, false, false, element)
    if hit then reach = math.max(1, math.sqrt((hx - px) ^ 2 + (hy - py) ^ 2) - 1) end
    s.x, s.y = px + fx * reach, py + fy * reach
    s.z = ground(s.x, s.y, pz, element)
end

-- once a frame: x, y, z of the point the thing stands on, and its new rotation
function K.update(element, start, rotation)
    if not s then begin(element, start) end
    local now = getTickCount()
    local dt = math.min(0.1, (now - s.last) / 1000)
    s.last = now
    -- the Space that chose the menu item must be let go first
    if not getKeyState("space") and not getKeyState("enter") and not getKeyState("num_enter") then s.ready = true end
    if isMTAWindowActive() then s.keys = {}; return s.x, s.y, s.z + s.lift, rotation end
    local fx, fy = heading()
    local ahead = push("arrow_u", MOVE, now, dt) - push("arrow_d", MOVE, now, dt)
    local side = push("arrow_r", MOVE, now, dt) - push("arrow_l", MOVE, now, dt)
    if ahead ~= 0 or side ~= 0 then
        s.x = math.max(-7990, math.min(7990, s.x + fx * ahead + fy * side))
        s.y = math.max(-7990, math.min(7990, s.y + fy * ahead - fx * side))
        s.z = ground(s.x, s.y, s.z, element)
    end
    s.lift = math.max(-20, math.min(500, s.lift + push("pgup", LIFT, now, dt) - push("pgdn", LIFT, now, dt)))
    if math.abs(s.lift) < 0.005 then s.lift = 0 end
    rotation = (rotation + push("e", TURN, now, dt) - push("q", TURN, now, dt)) % 360
    return s.x, s.y, s.z + s.lift, rotation
end

-- what a pressed key means: "confirm", "cancel", "used" (a key of this mode), or nil
function K.key(key)
    if key == "space" or key == "enter" or key == "num_enter" then return s and s.ready and "confirm" or "used" end
    if key == "f" then return "cancel" end
    return KEYS[key] and "used" or nil
end

-- turns = it has a direction; confirm = what Space does; more = a further line
function K.hint(turns, confirm, more)
    return "Arrows: move" .. (turns and "   |   Q / E: rotate" or "") .. "   |   Page Up / Down: height   |   Shift: fast   |   Alt: exact\n"
        .. "SPACE: " .. confirm .. (more and "   |   " .. more or "") .. "   |   F: back"
end
