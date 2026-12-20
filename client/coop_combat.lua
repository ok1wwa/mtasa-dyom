-- Client-side Co-op Enemy Damage Sync
-- Ensures shots, melee hits, explosions, and vehicle impacts from ANY co-op player
-- (host or guest) register reliably on mission actors without double-damage.

-- mission actors, police and traffic pedestrians (police have "dyom:police" instead of a group; without them here a
-- teammate's shots on a cop synced by another player were dropped and cops seemed unkillable). The host's game runs
-- them all, so a partner's hits always go through the server (dyom:coopPedHit).
local function isMissionPed(ped)
    return isElement(ped) and getElementType(ped) == "ped"
        and getElementDimension(ped) ~= 0
        and (getElementData(ped, "dyom:group") ~= false or getElementData(ped, "dyom:police") ~= false
            or type(getElementData(ped, "dyom:traffic")) == "table")
end

local function attackingPlayerOf(attacker)
    if not isElement(attacker) then return nil end
    local kind = getElementType(attacker)
    if kind == "player" then return attacker end
    if kind == "vehicle" then
        local driver = getVehicleController(attacker)
        if isElement(driver) and getElementType(driver) == "player" then
            return driver
        end
    end
    return nil
end

addEventHandler("onClientPedDamage", resourceRoot, function(attacker, weapon, bodypart, loss)
    if wasEventCancelled and wasEventCancelled() then return end
    if not isMissionPed(source) or isPedDead(source) then return end
    local shooter = attackingPlayerOf(attacker)
    if not shooter then return end -- NPC vs NPC or environment damage: leave to native syncer

    -- actor_flags.lua handles instant and immune hits, including zero-loss hits.
    if bodypart == 9 and weapon and weapon >= 22 and weapon <= 34 then
        local mode = getElementData(source,"dyom:headshot")
        if mode == "immune" or mode == "instant" then return end
    end
    if shooter == localPlayer then
        -- If we are NOT this ped's syncer, relay our hit directly to the server
        -- so the host/syncer cannot overwrite or drop our damage.
        if not isElementSyncer(source) and (tonumber(loss) or 0) > 0 then
            triggerServerEvent("dyom:coopPedHit", resourceRoot, source, weapon or 0, bodypart or 3, loss)
        end
    else
        -- A remote co-op teammate hit a ped that we happen to sync:
        -- cancel duplicate local damage so their authoritative relay applies damage once,
        -- but let the AI know who attacked it (it turns on the shooter).
        if isElementSyncer(source) then
            if dyomProvokePed then dyomProvokePed(source, shooter) end
            cancelEvent()
        end
    end
end)

-- The syncer may never see a distant teammate's local damage event.
addEvent("dyom:pedProvoked",true)
addEventHandler("dyom:pedProvoked",resourceRoot,function(ped,shooter)
    if isMissionPed(ped) and isElementSyncer(ped) then dyomProvokePed(ped,shooter) end
end)

-------------------------------------------------------------------------------
-- Riders of bikes, BMXs and quads: GTA often lets bullets pass through a ped sitting on a two-wheeler (or reports
-- no damage), so enemies on motorbikes could not be shot. The shooter's game checks each of its bullets against
-- the riders of mission actors' bikes; when GTA itself did not damage the rider, the hit goes to the server like
-- a teammate's hit (dyom:coopPedHit), so headshot settings, threat and the kill credit work the same.
-------------------------------------------------------------------------------
local OPEN_SEATS = {Bike = true, BMX = true, Quad = true}
local SHOTGUNS = {[25] = 4, [26] = 4, [27] = 3}
local nativeHitAt = setmetatable({}, {__mode = "k"})

addEventHandler("onClientPedDamage", resourceRoot, function(attacker, weapon, bodypart, loss)
    if wasEventCancelled and wasEventCancelled() then return end
    if attackingPlayerOf(attacker) ~= localPlayer then return end
    local headRule = bodypart == 9 and weapon and weapon >= 22 and weapon <= 34 and getElementData(source, "dyom:headshot")
    if (tonumber(loss) or 0) > 0 or headRule == "instant" or headRule == "immune" then
        nativeHitAt[source] = getTickCount()
    end
end)

local function riderOf(ped)
    local vehicle = getPedOccupiedVehicle(ped)
    return isElement(vehicle) and OPEN_SEATS[getVehicleType(vehicle)] and vehicle or nil
end

-- distance from a point to the segment a-b
local function segmentDistance(px, py, pz, ax, ay, az, bx, by, bz)
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local len = dx * dx + dy * dy + dz * dz
    local t = len > 0 and ((px - ax) * dx + (py - ay) * dy + (pz - az) * dz) / len or 0
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local cx, cy, cz = ax + dx * t - px, ay + dy * t - py, az + dz * t - pz
    return math.sqrt(cx * cx + cy * cy + cz * cz)
end

-- which rider (if any) the bullet from a to b went through, and where: 9 = head, 3 = body
function dyomRiderHit(ax, ay, az, bx, by, bz, peds)
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.01 then return nil end
    bx, by, bz = bx + dx / len * 0.4, by + dy / len * 0.4, bz + dz / len * 0.4 -- a bullet stopped by the bike itself
    local best, part, bestAlong
    for _, ped in ipairs(peds) do
        if isMissionPed(ped) and not isPedDead(ped) and riderOf(ped) then
            local hx, hy, hz = getPedBonePosition(ped, 8)
            local sx, sy, sz = getPedBonePosition(ped, 3)
            local px, py, pz = getPedBonePosition(ped, 1)
            local hit
            if hx and segmentDistance(hx, hy, hz, ax, ay, az, bx, by, bz) < 0.28 then hit = 9
            elseif sx and (segmentDistance(sx, sy, sz, ax, ay, az, bx, by, bz) < 0.42
                or (px and segmentDistance(px, py, pz, ax, ay, az, bx, by, bz) < 0.36)) then hit = 3 end
            if hit then
                local along = ((sx or hx) - ax) * dx + ((sy or hy) - ay) * dy + ((sz or hz) - az) * dz
                if not bestAlong or along < bestAlong then best, part, bestAlong = ped, hit, along end
            end
        end
    end
    return best, part
end

-- Both fixed-camera corrections and missed bike riders go through one
-- damage path. Native damage callbacks win if GTA already hit this actor.
local function relay(ped,weapon,bodypart)
    if not isMissionPed(ped) or isPedDead(ped) then return end
    if isElementSyncer(ped) and dyomProvokePed then dyomProvokePed(ped,localPlayer) end
    if bodypart==9 and getElementData(ped,"dyom:headshot")=="instant" and weapon<=34 then
        triggerServerEvent("dyom:headshotKill",resourceRoot,ped,weapon)
        return
    end
    local damage=tonumber(getWeaponProperty(weapon,"pro","damage")) or 20
    damage=damage*(SHOTGUNS[weapon] or 1)*(bodypart==9 and 1.5 or 1)
    triggerServerEvent("dyom:coopPedHit",resourceRoot,ped,weapon,bodypart,damage)
end

addEventHandler("onClientPlayerWeaponFire",localPlayer,function(weapon,_,_,hitX,hitY,hitZ,_,startX,startY,startZ)
    if weapon<22 or (weapon>34 and weapon~=38) or not hitX then return end
    local hit=DyomView and DyomView.correctedShot
    if hit then
        hitX,hitY,hitZ=hit.x,hit.y,hit.z
        startX,startY,startZ=hit.mx,hit.my,hit.mz
        if isMissionPed(hit.element) then
            local part=hit.part
            if not part or part<3 or part>9 then part=3 end
            return relay(hit.element,weapon,part)
        end
    end
    if not startX then startX,startY,startZ=getPedWeaponMuzzlePosition(localPlayer) end
    if not startX then return end
    local ped,bodypart=dyomRiderHit(startX,startY,startZ,hitX,hitY,hitZ,getElementsByType("ped",resourceRoot,true))
    if not ped then
        if hit and isElement(hit.element) and getElementType(hit.element)=="vehicle" then
            triggerServerEvent("dyom:fppVehicleHit",resourceRoot,hit.element,weapon)
        end
        return
    end
    local firedAt=getTickCount()
    setTimer(function()
        if (nativeHitAt[ped] or 0)>=firedAt-20 then return end
        relay(ped,weapon,bodypart)
    end,80,1)
end)
