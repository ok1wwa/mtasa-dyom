-- Point of view (server/server_pov.lua): the camera stays at a spot the author placed.
--
--   fixed  the camera stays at the spot and turns to follow the player (or the player's vehicle).
--   side   2D side view: the camera films from the side and slides along with the player, who only moves
--          left / right on the screen (along the line across the view, through where the player stood when the
--          view came on). Left / right walk that way; jumping, sprinting, aiming and shooting work as usual.
--
-- The player keeps control all the time. While aiming (or punching / swinging a melee weapon), the aim is helped
-- toward the nearest enemy in range (when the author left aim assist on): the player turns to that enemy and aims
-- at it, and a red marker shows it. The mouse wheel or the next / previous weapon keys switch to the next enemy.
-- In the 2D view the enemies this game moves are kept on the player's line too, so fist fights meet.
-- Cutscenes, the camera weapon and scoped weapons take the camera back while they are used.
DyomPov = {}
local D = DyomOptions
local view, side, restricted, target, nextSearch, locked, aimingNow
local SCOPED = {[34]=true,[35]=true,[36]=true,[43]=true}
local MOVES = {"forwards","backwards","left","right"}

addEvent("dyom:pov", true)

local function held(control)
    local keys = getBoundKeys(control)
    if type(keys) ~= "table" then return false end
    for a, b in pairs(keys) do
        local key = type(a) == "string" and a or b
        if type(key) == "string" and getKeyState(key) then return true end
    end
    return false
end

local function restrict(on)
    if on == restricted then return end
    restricted = on
    for _, control in ipairs(MOVES) do toggleControl(control, not on) end
    if not on then setPedControlState(localPlayer, "forwards", false) end
end

local function heading(vx, vy) return math.deg(math.atan2(-vx, vy)) % 360 end

-- how far a point is in front of (+) or behind (-) the 2D line
function DyomPov.offLine(line, x, y) return (x - line.ox) * line.fx + (y - line.oy) * line.fy end

function DyomPov.stop()
    if view then setCameraTarget(localPlayer) end
    view, side, target, locked = nil, nil, nil, nil
    restrict(false)
end

-- the 2D line: across the view from the camera spot, through where the player stands
function DyomPov.sideLine(cx, cy, cz, px, py, pz)
    local fx, fy = px - cx, py - cy
    local length = math.sqrt(fx * fx + fy * fy)
    if length < 0.5 then fx, fy, length = 0, 1, 1 end
    fx, fy = fx / length, fy / length
    return {fx = fx, fy = fy, rx = fy, ry = -fx, ox = px, oy = py,
        depth = math.max(5, math.min(40, length)), height = math.max(1, math.min(30, cz - pz))}
end

-- the enemy actors the player can see in range, nearest first
function DyomPov.enemies(px, py, pz, range)
    local found = {}
    for _, ped in ipairs(getElementsByType("ped", root, true)) do
        if not isPedDead(ped) and D.enemy(getElementData(ped, "dyom:group")) then
            local x, y, z = getElementPosition(ped)
            local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2)
            if d <= range and isLineOfSightClear(px, py, pz + 0.6, x, y, z + 0.4, true, false, false, true, false, true, false, localPlayer) then
                found[#found + 1] = {ped = ped, d = d}
            end
        end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    for i, entry in ipairs(found) do found[i] = entry.ped end
    return found
end

function DyomPov.nearestEnemy(px, py, pz, range) return DyomPov.enemies(px, py, pz, range)[1] end

-- the target after `current` among the candidates (step 1 = next, -1 = previous)
function DyomPov.cycle(candidates, current, step)
    if #candidates == 0 then return nil end
    for i, ped in ipairs(candidates) do
        if ped == current then return candidates[(i - 1 + step) % #candidates + 1] end
    end
    return candidates[1]
end

local function isMelee(weapon) return weapon <= 15 end

addEventHandler("dyom:pov", resourceRoot, function(data)
    DyomPov.stop()
    if type(data) ~= "table" then return end
    view = data
end)

for _, name in ipairs({"dyom:ended", "dyom:banner", "dyom:playStarted"}) do
    addEvent(name, true)
    addEventHandler(name, resourceRoot, DyomPov.stop)
end

local function paused()
    if dyomCutsceneActive or (dyomCameraBusy and dyomCameraBusy()) or dyomGunnerActive then return true end
    if isPedDead(localPlayer) or getElementData(localPlayer, "dyom:incapacitated") then return true end
    if view.interior >= 0 and getElementInterior(localPlayer) ~= view.interior then return true end
    return SCOPED[getPedWeapon(localPlayer)] and held("aim_weapon")
end

addEventHandler("onClientPreRender", root, function()
    if not view then return end
    if paused() then
        if not view.away then view.away = true; setCameraTarget(localPlayer) end
        restrict(false)
        return
    end
    view.away = nil
    local vehicle = getPedOccupiedVehicle(localPlayer)
    local subject = vehicle or localPlayer
    local px, py, pz = getElementPosition(subject)
    if view.mode == "side" then
        side = side or DyomPov.sideLine(view.x, view.y, view.z, px, py, pz)
        setCameraMatrix(px - side.fx * side.depth, py - side.fy * side.depth, pz + side.height, px, py, pz + 0.6, 0, 70)
    else
        setCameraMatrix(view.x, view.y, view.z, px, py, pz + 0.6, 0, 70)
    end

    -- aim assist: the chosen enemy (switched with the wheel / weapon keys) or else the nearest; turn to it and
    -- aim at it while aiming. Fists and melee weapons turn to an enemy within reach.
    local weapon = getPedWeapon(localPlayer)
    local melee = isMelee(weapon)
    local aiming = not vehicle and (held("aim_weapon") or held("fire"))
    aimingNow = aiming and view.aimAssist
    local now = getTickCount()
    if view.aimAssist and (not nextSearch or now >= nextSearch) then
        nextSearch = now + 150
        view.candidates = DyomPov.enemies(px, py, pz, view.aimRange)
        local keep = false
        for _, ped in ipairs(view.candidates) do if ped == locked then keep = true end end
        if not keep then locked = nil end
        target = locked or view.candidates[1]
    end
    if not view.aimAssist or (target and (not isElement(target) or isPedDead(target))) then target = nil end
    local tx, ty, tz
    if target then tx, ty, tz = getElementPosition(target) end
    local reach = target and (not melee or math.sqrt((tx - px) ^ 2 + (ty - py) ^ 2) <= 4)
    if aiming and target and reach then
        setElementRotation(localPlayer, 0, 0, heading(tx - px, ty - py), "default", true)
        if not melee then setPedAimTarget(localPlayer, tx, ty, tz + 0.4) end
    end
    if aiming and target then
        local sx, sy = getScreenFromWorldPosition(tx, ty, tz + 1.25)
        if sx then
            local color = tocolor(235, 45, 50, 235)
            dxDrawLine(sx - 9, sy - 9, sx + 9, sy - 9, color, 3)
            dxDrawLine(sx - 9, sy - 9, sx, sy + 3, color, 3)
            dxDrawLine(sx + 9, sy - 9, sx, sy + 3, color, 3)
            if view.candidates and #view.candidates > 1 then
                dxDrawText("[Wheel] next target", sx - 60, sy - 34, sx + 60, sy - 14, tocolor(255, 255, 255, 220), 1, "default-bold", "center", "center")
            end
        end
    end

    -- 2D: left / right on the screen, and back onto the line when the player drifts off it
    if view.mode == "side" and not vehicle then
        restrict(true)
        local direction = held("right") and 1 or held("left") and -1 or 0
        if direction ~= 0 then
            side.facing = direction
            if not (aiming and target) then
                setElementRotation(localPlayer, 0, 0, heading(side.rx * direction, side.ry * direction), "default", true)
            end
        end
        setPedControlState(localPlayer, "forwards", direction ~= 0)
        if aiming and not target and not melee then
            local facing = side.facing or 1
            setPedAimTarget(localPlayer, px + side.rx * facing * 20, py + side.ry * facing * 20, pz + 0.4)
        end
        local off = (px - side.ox) * side.fx + (py - side.oy) * side.fy
        if math.abs(off) > 0.35 then setElementPosition(localPlayer, px - side.fx * off, py - side.fy * off, pz, false) end
        -- the enemies on foot that this game moves stay on the same line, so they can be reached (and reach)
        for _, ped in ipairs(view.candidates or {}) do
            if isElement(ped) and isElementSyncer(ped) and not getPedOccupiedVehicle(ped) then
                local ex, ey, ez = getElementPosition(ped)
                local depth = DyomPov.offLine(side, ex, ey)
                if math.abs(depth) > 0.35 then setElementPosition(ped, ex - side.fx * depth, ey - side.fy * depth, ez, false) end
            end
        end
    else
        restrict(false)
    end
end)

-- switch the aim assist target while aiming: mouse wheel, or the next / previous weapon keys
local function bound(control, key)
    local keys = getBoundKeys(control)
    if type(keys) ~= "table" then return false end
    for a, b in pairs(keys) do if a == key or b == key then return true end end
    return false
end
addEventHandler("onClientKey", root, function(key, press)
    if not press or not view or not aimingNow or not view.candidates or #view.candidates < 2 then return end
    local step = (key == "mouse_wheel_up" or bound("next_weapon", key)) and 1
        or (key == "mouse_wheel_down" or bound("previous_weapon", key)) and -1
    if not step then return end
    locked = DyomPov.cycle(view.candidates, target, step)
    target = locked
    cancelEvent()
end)
