-- Client-side Map Object mission runtime:
-- * Breakable object 3D healthbars (matching actor & vehicle healthbars)
-- * Shoot / Damage / Explosion hit detection for ALL GTA object models
-- * Photograph object camera raycast + bounding-box check
-- * Touch object contact detection
-- * Shatter / debris / explosion visual FX when breakable objects are destroyed

local O = DyomObjects
local sw, sh = guiGetScreenSize()

local missionActive = false
local activeObjective = nil -- { kind, el, stage, opts }
local lastFireHit = 0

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
end
addEventHandler("dyom:ended", resourceRoot, clearState)
addEventHandler("dyom:banner", resourceRoot, clearState)

addEvent("dyom:objObjective", true)
addEventHandler("dyom:objObjective", resourceRoot, function(kind, el, stage, opts)
    activeObjective = { kind = kind, el = el, stage = stage, opts = opts or {} }
end)

-- Atomic bounce back to server.lua's dyom:skipCutscene when an object objective completes
addEvent("dyom:objAdvance", true)
addEventHandler("dyom:objAdvance", resourceRoot, function(stageIdx)
    triggerServerEvent("dyom:skipCutscene", resourceRoot, stageIdx)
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

addEventHandler("onClientPreRender", root, function()
    if not missionActive or not activeObjective or activeObjective.kind ~= "touchObject" then return end
    local el = activeObjective.el
    if not isElement(el) or not isElementStreamedIn(el) then return end
    if getPedContactElement(localPlayer) == el then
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
