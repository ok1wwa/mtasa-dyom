-- Client-side Map Object mission runtime:
-- * Breakable object 3D healthbars (matching actor & vehicle healthbars)
-- * Shoot / Damage / Explosion hit detection for ALL GTA object models
-- * Photograph object camera raycast + bounding-box check
-- * Touch object contact detection
-- * Shatter / debris / explosion visual FX when breakable objects are destroyed

local sw, sh = guiGetScreenSize()

local missionActive = false
local activeObjective = nil -- { kind, el, stage, opts }
local lastFireHit = 0
local crates = {}

-- Weapon damage table for shootable/breakable custom objects
local WEAPON_DAMAGE = {
    [0] = 8,  [1] = 10, [2] = 12, [3] = 12, [4] = 14, [5] = 16, [6] = 15, [7] = 14, [8] = 24, [9] = 14,
    [22] = 16, [23] = 15, [24] = 35,
    [25] = 38, [26] = 45, [27] = 42,
    [28] = 11, [29] = 14, [32] = 11,
    [30] = 24, [31] = 26,
    [33] = 55, [34] = 75,
    [35] = 140, [36] = 140, [37] = 12, [38] = 22,
}

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function isMissionObject(el)
    return isElement(el) and getElementType(el) == "object"
        and getElementDimension(el) ~= 0
        and type(getElementData(el, "dyom:mapObj")) == "table"
end

local function getObjectTopZ(el)
    local x, y, z = getElementPosition(el)
    local _, _, _, _, _, maxZ = getElementBoundingBox(el)
    local sx, sy, sz = getObjectScale(el)
    local offset = (maxZ and maxZ > 0 and (maxZ * (sz or 1)) or 1.0) + 0.45
    return x, y, z + clamp(offset, 0.7, 4.5)
end

-------------------------------------------------------------------------------
-- Lifecycle events
-------------------------------------------------------------------------------
addEventHandler("dyom:started", resourceRoot, function()
    missionActive = true
    activeObjective = nil
end)

addEventHandler("dyom:objective", resourceRoot, function()
    activeObjective = nil
end)

local function clearState()
    missionActive = false
    activeObjective = nil
    crates = {}
end
addEventHandler("dyom:ended", resourceRoot, clearState)
addEventHandler("dyom:banner", resourceRoot, clearState)

addEvent("dyom:objObjective", true)
addEventHandler("dyom:objObjective", resourceRoot, function(kind, el, stage, opts)
    activeObjective = { kind = kind, el = el, stage = stage, opts = opts or {} }
end)

-- Play GTA break animation / explosion / debris FX when a breakable mission object dies
addEvent("dyom:objBroken", true)
addEventHandler("dyom:objBroken", resourceRoot, function(el, x, y, z, model, explosive)
    if isElement(el) and isElementStreamedIn(el) then
        if isObjectBreakable and isObjectBreakable(el) then
            breakObject(el)
        end
        setElementCollisionsEnabled(el, false)
        setElementAlpha(el, 0)
    end
    if explosive then
        createExplosion(x, y, z, 2)
    else
        fxAddWood(x, y, z + 0.3, 0, 0, 1, 14, 1.0)
        fxAddDebris(x, y, z + 0.3, 180, 160, 140, 220, 0.22, 10)
    end
end)

-------------------------------------------------------------------------------
-- Weapon firing: Photograph object + Shoot object + Breakable object damage
-------------------------------------------------------------------------------
local function checkPhotoTarget(el, maxRange)
    if not isElement(el) or not isElementStreamedIn(el) then return false end
    local cx, cy, cz = getCameraMatrix()
    local ox, oy, oz = getElementPosition(el)
    local dist = getDistanceBetweenPoints3D(cx, cy, cz, ox, oy, oz)
    if dist > (maxRange or 35) + 4 then return false end

    -- 1. Direct center crosshair raycast
    local tx, ty, tz = getWorldFromScreenPosition(sw / 2, sh / 2, math.min(120, (maxRange or 35) + 10))
    if tx then
        local hit, _, _, _, hitEl = processLineOfSight(cx, cy, cz, tx, ty, tz,
            true, true, true, true, false, false, false, false, localPlayer)
        if hit and hitEl == el then return true end
    end

    -- 2. Generous viewfinder check for smaller objects (within inner 18% of screen + clear LOS)
    local sx, sy = getScreenFromWorldPosition(ox, oy, oz)
    if sx and sy then
        local dx = math.abs(sx - sw / 2) / sw
        local dy = math.abs(sy - sh / 2) / sh
        if dx <= 0.16 and dy <= 0.16 then
            local hit, _, _, _, hitEl = processLineOfSight(cx, cy, cz, ox, oy, oz,
                true, true, false, true, false, false, false, false, localPlayer)
            if not hit or hitEl == el then return true end
        end
    end
    return false
end

-- mission objects that can take damage, near the player
local function damageable(range)
    local list = {}
    local px, py, pz = getElementPosition(localPlayer)
    local dim, int = getElementDimension(localPlayer), getElementInterior(localPlayer)
    for _, obj in ipairs(getElementsByType("object", resourceRoot, true)) do
        if getElementDimension(obj) == dim and getElementInterior(obj) == int then
            local info = getElementData(obj, "dyom:mapObj")
            local isShootTarget = activeObjective and activeObjective.kind == "shootObject" and activeObjective.el == obj
            if type(info) == "table" and not info.broken and (info.breakable or isShootTarget) then
                local ox, oy, oz = getElementPosition(obj)
                if getDistanceBetweenPoints3D(px, py, pz, ox, oy, oz) <= range then list[#list + 1] = obj end
            end
        end
    end
    return list
end

-- the object's middle (its bounding box can sit above its origin) and a radius for hits
local function objectBody(obj)
    local x, y, z = getElementPosition(obj)
    local x0, y0, z0, x1, y1, z1 = getElementBoundingBox(obj)
    if not x0 then return x, y, z, 0.8 end
    local radius = math.max(x1 - x0, y1 - y0, z1 - z0) * 0.5
    return x, y, z + (z0 + z1) * 0.5, clamp(radius * 0.85, 0.5, 4)
end

-- Does the object stop bullets and blows itself? (a ray into its middle hits it) Those are handled by GTA's own
-- hit events; only objects without collision use the checks below.
local solid = setmetatable({}, {__mode = "k"})
local function hasCollision(obj)
    if solid[obj] ~= nil then return solid[obj] end
    local cx, cy, cz = objectBody(obj)
    local found = false
    for _, d in ipairs({{6, 0, 0}, {-6, 0, 0}, {0, 6, 0}, {0, -6, 0}, {0, 0, 6}}) do
        local hit, _, _, _, element = processLineOfSight(cx + d[1], cy + d[2], cz + d[3], cx, cy, cz,
            false, false, false, true, false, false, false, false)
        if hit and element == obj then found = true; break end
    end
    solid[obj] = found
    return found
end

-- first damageable object the segment a -> b passes through (closest to a)
local function throughObject(ax, ay, az, bx, by, bz)
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local len2 = dx * dx + dy * dy + dz * dz
    if len2 < 0.0001 then return nil end
    local best, bestT
    for _, obj in ipairs(damageable(150)) do
        if not hasCollision(obj) then
            local cx, cy, cz, radius = objectBody(obj)
            local t = clamp(((cx - ax) * dx + (cy - ay) * dy + (cz - az) * dz) / len2, 0, 1)
            local qx, qy, qz = ax + dx * t, ay + dy * t, az + dz * t
            if getDistanceBetweenPoints3D(qx, qy, qz, cx, cy, cz) <= radius and (not bestT or t < bestT) then
                best, bestT = obj, t
            end
        end
    end
    return best
end

-- Flames (flamethrower) and blows (fists, bats, knives...) are no bullets: they hit what is in front of the player.
-- Plants and other objects without collision catch them this way too.
local lastBlow, wasFiring = 0, false
setTimer(function()
    if not missionActive or isPedDead(localPlayer) or isPedInVehicle(localPlayer) then wasFiring = false; return end
    local weapon = getPedWeapon(localPlayer)
    local firing = getPedControlState(localPlayer, "fire")
    local flame = weapon == 37 and firing and getPedTotalAmmo(localPlayer) > 0
    local blow = weapon <= 15 and firing and not wasFiring
    wasFiring = firing
    if not flame and not blow then return end
    local now = getTickCount()
    if blow and now - lastBlow < 350 then return end
    local reach = flame and 7.5 or 2.2
    local px, py, pz = getElementPosition(localPlayer)
    local _, _, rz = getElementRotation(localPlayer)
    local facing = math.rad(rz)
    local fx, fy = -math.sin(facing), math.cos(facing)
    for _, obj in ipairs(damageable(reach + 4)) do
        local cx, cy, cz, radius = objectBody(obj)
        local dx, dy = cx - px, cy - py
        -- flames burn every object; blows on solid objects are counted by onClientObjectDamage
        if blow and hasCollision(obj) then dx, dy = 1e6, 1e6 end
        local flat = math.sqrt(dx * dx + dy * dy)
        local ahead = flat <= 0.01 or (dx * fx + dy * fy) / flat > (flame and 0.75 or 0.4)
        if flat - radius <= reach and ahead and math.abs(cz - pz) <= radius + 2 then
            if blow then lastBlow = now end
            triggerServerEvent("dyom:objHit", resourceRoot, obj, flame and 10 or (WEAPON_DAMAGE[weapon] or 10), weapon)
            if blow then break end
        end
    end
end, 200, 0)

addEventHandler("onClientPlayerWeaponFire", localPlayer, function(weapon, _, _, hitX, hitY, hitZ, hitEl)
    if not missionActive then return end

    -- Photograph object (weapon 43 = Camera)
    if weapon == 43 then
        if activeObjective and activeObjective.kind == "photoObject" and isElement(activeObjective.el) then
            if checkPhotoTarget(activeObjective.el, activeObjective.opts.maxRange) then
                triggerServerEvent("dyom:objPhotoTaken", resourceRoot, activeObjective.el, activeObjective.stage)
            end
        end
        return
    end

    -- Bullets fly through objects without collision (plants such as the weed of DYOM missions): a shot whose path
    -- passes through the object counts as a hit on it
    if not isMissionObject(hitEl) and hitX then
        local mx, my, mz = getPedWeaponMuzzlePosition(localPlayer)
        local passed = mx and throughObject(mx, my, mz, hitX, hitY, hitZ)
        if passed then
            local info = getElementData(passed, "dyom:mapObj")
            local isShootTarget = activeObjective and activeObjective.kind == "shootObject" and activeObjective.el == passed
            if info and not info.broken and (info.breakable or isShootTarget) then
                lastFireHit = getTickCount()
                triggerServerEvent("dyom:objHit", resourceRoot, passed, WEAPON_DAMAGE[weapon] or 15, weapon)
            end
            return
        end
    end

    -- Direct bullet hit on any mission object
    if isMissionObject(hitEl) then
        local info = getElementData(hitEl, "dyom:mapObj")
        local isShootTarget = activeObjective and activeObjective.kind == "shootObject" and activeObjective.el == hitEl
        if info and not info.broken and (info.breakable or isShootTarget) then
            lastFireHit = getTickCount()
            local dmg = WEAPON_DAMAGE[weapon] or 15
            triggerServerEvent("dyom:objHit", resourceRoot, hitEl, dmg, weapon)
        end
    end
end)

-- Catch melee, vehicle rams, and native dynamic object damage; prevent premature 1-hit shatter
addEventHandler("onClientObjectDamage", resourceRoot, function(loss, attacker)
    if not missionActive or not isMissionObject(source) then return end
    local info = getElementData(source, "dyom:mapObj")
    if not info or info.broken then return end

    local isMyHit = (attacker == localPlayer)
    if not isMyHit and isElement(attacker) and getElementType(attacker) == "vehicle" then
        isMyHit = (getVehicleController(attacker) == localPlayer)
    end

    -- Prevent GTA's default 1-hit shatter until server HP reaches 0
    if info.breakable then
        cancelEvent()
    end

    if isMyHit and (getTickCount() - lastFireHit) > 40 then
        local isShootTarget = activeObjective and activeObjective.kind == "shootObject" and activeObjective.el == source
        if info.breakable or isShootTarget then
            local dmg = clamp(tonumber(loss) or 20, 5, 120)
            triggerServerEvent("dyom:objHit", resourceRoot, source, dmg, getPedWeapon(localPlayer) or 0)
        end
    end
end)

-- Explosions (grenades, satchels, RPGs, exploding cars) damage nearby breakable mission objects
addEventHandler("onClientExplosion", root, function(ex, ey, ez)
    if DyomCarrec and DyomCarrec.playingShot then return end
    if not missionActive or source ~= localPlayer then return end
    local dim, intId = getElementDimension(localPlayer), getElementInterior(localPlayer)
    for _, obj in ipairs(getElementsByType("object", resourceRoot, true)) do
        if getElementDimension(obj) == dim and getElementInterior(obj) == intId then
            local info = getElementData(obj, "dyom:mapObj")
            if type(info) == "table" and info.breakable and not info.broken then
                local ox, oy, oz = getElementPosition(obj)
                local d = getDistanceBetweenPoints3D(ex, ey, ez, ox, oy, oz)
                if d <= 10.5 then
                    local dmg = math.max(25, math.floor((1 - d / 11) * 160))
                    triggerServerEvent("dyom:objHit", resourceRoot, obj, dmg, 16)
                end
            end
        end
    end
end)

-- Fast touch detection when colliding directly with the target object (on foot or in vehicle)
addEventHandler("onClientVehicleCollision", root, function(hitEl)
    if not missionActive or not activeObjective or activeObjective.kind ~= "touchObject" then return end
    if hitEl == activeObjective.el and getVehicleController(source) == localPlayer then
        triggerServerEvent("dyom:objTouched", resourceRoot, hitEl, activeObjective.stage)
    end
end)

-------------------------------------------------------------------------------
-- GTA handles swing doors and forklift cargo locally once the object is unfrozen.
-------------------------------------------------------------------------------
local responses = {}
local function collisionResponse(model)
    if responses[model] == nil then
        responses[model] = false
        if engineGetModelPhysicalPropertiesGroup and engineGetObjectGroupPhysicalProperty then
            local ok, group = pcall(engineGetModelPhysicalPropertiesGroup, model)
            if ok and type(group) == "number" and group >= 0 then
                local ok2, response = pcall(engineGetObjectGroupPhysicalProperty, group, "special_col_response")
                if ok2 and response then responses[model] = response end
            end
        end
    end
    return responses[model]
end

function dyomIsSwingDoor(model)
    return collisionResponse(model) == "swingdoor"
end

-- Ordinary cardboard, wooden and cargo boxes from DYOM's object list can also
-- have no special collision response. Never release a whole stack at spawn.
local crateModels = {[1220]=true,[1224]=true,[1230]=true,[1271]=true,[1558]=true,[2968]=true,[2991]=true}
local function preparePhysics(obj)
    if getElementType(obj) ~= "object" then return end
    crates[obj] = nil
    local info = getElementData(obj, "dyom:mapObj")
    if type(info) ~= "table" or not isElementFrozen(obj) then return end
    local model = getElementModel(obj)
    if info.door and dyomIsSwingDoor(model) then
        setElementFrozen(obj, false)
    elseif info.forklift then
        local response = collisionResponse(model)
        if response == "small_box" or response == "big_box" or crateModels[model] then crates[obj] = true end
    end
end
addEventHandler("onClientElementStreamIn", resourceRoot, function() preparePhysics(source) end)
addEventHandler("onClientElementDataChange", resourceRoot, function(key)
    if key == "dyom:mapObj" and isElementStreamedIn(source) then preparePhysics(source) end
end)
local function forgetCrate() crates[source] = nil end
addEventHandler("onClientElementStreamOut", resourceRoot, forgetCrate)
addEventHandler("onClientElementDestroy", resourceRoot, forgetCrate)

-- Lowered forks can pass under cargo without a collision event. Free boxes
-- ahead of a driver's forks before they rise, including for nearby partners.
local function releaseCargo(vehicle)
    local matrix = getElementMatrix(vehicle)
    if not matrix then return end
    local x, y, z = DyomDoors.toWorld(matrix, 0, 2)
    local nearby = getElementsWithinRange(x, y, z, 1.5, "object", getElementInterior(vehicle), getElementDimension(vehicle))
    for _, obj in ipairs(nearby) do
        if crates[obj] and setElementFrozen(obj, false) then crates[obj] = nil end
    end
end

setTimer(function()
    if not missionActive or not next(crates) then return end
    for _, player in ipairs(getElementsByType("player", root, true)) do
        local vehicle = getPedOccupiedVehicle(player)
        if vehicle and getElementModel(vehicle) == 530 and getVehicleController(vehicle) == player then
            releaseCargo(vehicle)
        end
    end
end, 150, 0)

-- How far the point is from the object's box (its bounding box, turned with the object): 0 inside it.
function dyomDistanceToObjectBox(el, x, y, z)
    local minX, minY, minZ, maxX, maxY, maxZ = getElementBoundingBox(el)
    local m = getElementMatrix(el)
    if not minX or not m then return nil end
    local dx, dy, dz = x - m[4][1], y - m[4][2], z - m[4][3]
    -- into the object's own axes (the matrix rows are its right, forward and up directions, scale included)
    local function axis(row)
        local len = math.sqrt(row[1]^2 + row[2]^2 + row[3]^2)
        if len == 0 then return 0, 1 end
        return (dx * row[1] + dy * row[2] + dz * row[3]) / len, len
    end
    local lx, sx = axis(m[1])
    local ly, sy = axis(m[2])
    local lz, sz = axis(m[3])
    local function outside(v, lo, hi) if v < lo then return lo - v elseif v > hi then return v - hi end return 0 end
    local ox = outside(lx, minX * sx, maxX * sx)
    local oy = outside(ly, minY * sy, maxY * sy)
    local oz = outside(lz, minZ * sz, maxZ * sz)
    return math.sqrt(ox * ox + oy * oy + oz * oz)
end

-- Touching: standing on the object, or the player's body (or car) right against its shape (DYOM's "touching an
-- object" is a bump, which a door or a wall-mounted object never gives as a contact element).
local touchSentAt = 0
addEventHandler("onClientPreRender", root, function()
    if not missionActive or not activeObjective or activeObjective.kind ~= "touchObject" then return end
    local el = activeObjective.el
    if not isElement(el) or not isElementStreamedIn(el) then return end
    local now = getTickCount()
    if now - touchSentAt < 300 then return end
    local touched = getPedContactElement(localPlayer) == el
    if not touched and getElementInterior(localPlayer) == getElementInterior(el) then
        local vehicle = getPedOccupiedVehicle(localPlayer)
        local x, y, z = getElementPosition(vehicle or localPlayer)
        local reach = vehicle and 2.2 or 0.75   -- a ped is ~0.35 m round (+ a little); a car's half length
        local gap = dyomDistanceToObjectBox(el, x, y, z)
        touched = gap and gap <= reach
    end
    if touched then
        touchSentAt = now
        triggerServerEvent("dyom:objTouched", resourceRoot, el, activeObjective.stage)
    end
end)

-------------------------------------------------------------------------------
-- 3D Healthbars for breakable objects (matching mission_effects.lua style)
-------------------------------------------------------------------------------
local function drawBar(x, y, w, h, progress, r, g, b)
    dxDrawRectangle(x - 1, y - 1, w + 2, h + 2, tocolor(8, 10, 9, 220))
    dxDrawRectangle(x, y, w * clamp(progress, 0, 1), h, tocolor(r, g, b, 240))
end

addEventHandler("onClientRender", root, function()
    if not missionActive then return end
    local px, py, pz = getElementPosition(localPlayer)
    local interior, dim = getElementInterior(localPlayer), getElementDimension(localPlayer)

    for _, obj in ipairs(getElementsByType("object", resourceRoot, true)) do
        local data = getElementData(obj, "dyom:objHealthbar")
        if type(data) == "table" and getElementInterior(obj) == interior and getElementDimension(obj) == dim then
            local x, y, topZ = getObjectTopZ(obj)
            if getDistanceBetweenPoints3D(x, y, topZ, px, py, pz) <= 45 then
                local sx, sy = getScreenFromWorldPosition(x, y, topZ)
                if sx then
                    local hp, maxHp = tonumber(data[2]) or 0, math.max(1, tonumber(data[3]) or 100)
                    local frac = clamp(hp / maxHp, 0, 1)
                    local r = frac < 0.35 and 235 or 235
                    local g = frac < 0.35 and 68  or 165
                    local b = frac < 0.35 and 58  or 65
                    dxDrawText(tostring(data[1] or "Object"), sx - 70, sy - 19, sx + 70, sy,
                        tocolor(245, 243, 210), DyomTextScale or 1, "default-bold", "center", "bottom", true)
                    drawBar(sx - 35, sy + 1, 70, 6, frac, r, g, b)
                end
            end
        end
    end
end)
