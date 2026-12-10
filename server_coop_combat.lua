-- Server-side Co-op Enemy Combat & Syncer Reliability Fix
-- Resolves two core MTA:SA co-op bugs when killing enemy actors:
--   1. Non-syncer (guest) shots on host-synced peds getting dropped or rubber-banded
--      back to 100% HP, causing immortal enemies or soft-locked Kill objectives.
--   2. Peds pinned via setElementSyncer(ped, host, true) freezing / becoming unkillable
--      when the host is far away (>90m), in another interior, or dead/spectating.

local lastHitAt = {} -- [player] = tick (lightweight anti-flood guard)
local FIREARM_HEADSHOT_MIN = 22
local FIREARM_HEADSHOT_MAX = 34

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- mission actors and police (police have "dyom:police" instead of a group; without them here a teammate's shots on
-- a cop synced by another player were dropped and cops seemed unkillable)
local function isMissionPed(ped)
    return isElement(ped) and getElementType(ped) == "ped"
        and getElementDimension(ped) ~= 0
        and (getElementData(ped, "dyom:group") ~= false or getElementData(ped, "dyom:police") ~= false)
end

local function isLivingPlayer(p)
    return isElement(p) and getElementType(p) == "player"
        and not isPedDead(p) and getElementAlpha(p) > 0 and not getElementData(p,"dyom:incapacitated")
end

-- An actor's syncer asks to hand it to the player it is fighting, so its shots happen in that player's game
-- (client/actors.lua). Only the current syncer may ask; target must be a living player close by, at most every 3 s.
local lastHandover = setmetatable({}, {__mode = "k"})
addEvent("dyom:pedHandover", true)
addEventHandler("dyom:pedHandover", resourceRoot, function(ped, target)
    if source ~= resourceRoot or not client then return end
    if not isMissionPed(ped) or isPedDead(ped) or isPedInVehicle(ped) or getElementSyncer(ped) ~= client then return end
    if not isLivingPlayer(target) or target == client then return end
    if getElementDimension(target) ~= getElementDimension(ped) or getElementInterior(target) ~= getElementInterior(ped) then return end
    local now = getTickCount()
    if lastHandover[ped] and now - lastHandover[ped] < 3000 then return end
    local px, py, pz = getElementPosition(ped)
    local tx, ty, tz = getElementPosition(target)
    if getDistanceBetweenPoints3D(px, py, pz, tx, ty, tz) > 150 then return end
    lastHandover[ped] = now
    setElementSyncer(ped, target, true)
end)

-- Authoritative damage relay for co-op players shooting peds synced by a teammate
addEvent("dyom:coopPedHit", true)
addEventHandler("dyom:coopPedHit", resourceRoot, function(ped, weapon, bodypart, loss)
    if source ~= resourceRoot or not client then return end
    if not isLivingPlayer(client) or not isMissionPed(ped) or isPedDead(ped) then return end

    local dim = getElementDimension(ped)
    if getElementDimension(client) ~= dim or getElementInterior(client) ~= getElementInterior(ped) then
        return
    end

    local px, py, pz = getElementPosition(client)
    local tx, ty, tz = getElementPosition(ped)
    local distSq = (px - tx) ^ 2 + (py - ty) ^ 2 + (pz - tz) ^ 2
    if distSq > 180 * 180 then return end

    weapon = tonumber(weapon) or 0
    bodypart = tonumber(bodypart) or 3
    loss = tonumber(loss) or 0
    if loss <= 0 or loss ~= loss then return end
    loss = clamp(loss, 0.5, 200)

    local now = getTickCount()
    if lastHitAt[client] and (now - lastHitAt[client]) < 20 then
        -- Allow multi-pellet shotgun hits in the same frame, cap only extreme floods
        if loss > 120 then loss = 120 end
    end
    lastHitAt[client] = now

    local hp = getElementHealth(ped)
    if hp <= 0 then
        killPed(ped, client, weapon, bodypart)
        return
    end

    -- Actor headshot property: immune actors ignore head hits, "instant" actors die from any firearm headshot
    local headshotMode = getElementData(ped, "dyom:headshot")
    local firearmHead = bodypart == 9 and weapon >= FIREARM_HEADSHOT_MIN and weapon <= FIREARM_HEADSHOT_MAX
    if firearmHead and headshotMode == "immune" then return end

    -- Respect GTA headshot lethality for rifles/snipers/heavy firearms
    local lethalHeadshot = firearmHead and headshotMode == "instant"
        or (bodypart == 9)
        and weapon >= FIREARM_HEADSHOT_MIN and weapon <= FIREARM_HEADSHOT_MAX
        and (weapon == 33 or weapon == 34 or weapon == 24 or weapon == 30 or weapon == 31 or loss >= 20)

    local newHp = lethalHeadshot and 0 or (hp - loss)
    if newHp <= 0.1 then
        setElementHealth(ped, 0)
        killPed(ped, client, weapon, bodypart)
    else
        setElementHealth(ped, newHp)
    end
end)

-- Actor "instant kill" headshot property: the shooter's client reports a head hit by a firearm
addEvent("dyom:headshotKill", true)
addEventHandler("dyom:headshotKill", resourceRoot, function(ped, weapon)
    if source ~= resourceRoot or not client then return end
    if not isLivingPlayer(client) or not isMissionPed(ped) or isPedDead(ped) then return end
    if getElementData(ped, "dyom:headshot") ~= "instant" then return end
    weapon = tonumber(weapon) or 0
    if weapon < FIREARM_HEADSHOT_MIN or weapon > FIREARM_HEADSHOT_MAX then return end
    if getElementDimension(client) ~= getElementDimension(ped) then return end
    local px, py, pz = getElementPosition(client)
    local tx, ty, tz = getElementPosition(ped)
    if (px - tx) ^ 2 + (py - ty) ^ 2 + (pz - tz) ^ 2 > 180 * 180 then return end
    setElementHealth(ped, 0)
    killPed(ped, client, weapon, 9)
end)

addEventHandler("onPlayerQuit", root, function()
    lastHitAt[source] = nil
end)

-- Dynamic co-op syncer manager & dead-ped watchdog (1 Hz)
setTimer(function()
    local byDim = {}
    for _, p in ipairs(getElementsByType("player")) do
        local dim = getElementDimension(p)
        if dim ~= 0 and isLivingPlayer(p) then
            byDim[dim] = byDim[dim] or {}
            byDim[dim][#byDim[dim] + 1] = p
        end
    end

    for _, ped in ipairs(getElementsByType("ped", resourceRoot)) do
        if isMissionPed(ped) and not isPedDead(ped) then
            -- Watchdog: ensure peds at 0 HP or trapped in blown vehicles fire onPedWasted
            local veh = getPedOccupiedVehicle(ped)
            if getElementHealth(ped) <= 0 or (isElement(veh) and isVehicleBlown(veh)) then
                killPed(ped)
            else
                local dim = getElementDimension(ped)
                local players = byDim[dim]
                if players and #players > 0 then
                    local pint = getElementInterior(ped)
                    local px, py, pz = getElementPosition(ped)
                    local syncer = getElementSyncer(ped)
                    local syncerValid = isLivingPlayer(syncer)
                        and getElementDimension(syncer) == dim
                        and getElementInterior(syncer) == pint

                    local syncerDist = math.huge
                    if syncerValid then
                        local sx, sy, sz = getElementPosition(syncer)
                        syncerDist = getDistanceBetweenPoints3D(px, py, pz, sx, sy, sz)
                    end

                    -- Reassign syncer if current syncer is invalid/dead/different interior,
                    -- or far out of range (>60m) while a teammate is much closer (hysteresis 25m).
                    if not syncerValid or syncerDist > 60 then
                        local best, bestDist = nil, math.huge
                        for _, p in ipairs(players) do
                            if getElementInterior(p) == pint then
                                local x, y, z = getElementPosition(p)
                                local d = getDistanceBetweenPoints3D(px, py, pz, x, y, z)
                                if d < bestDist then
                                    best, bestDist = p, d
                                end
                            end
                        end
                        if best and best ~= syncer and (not syncerValid or bestDist + 25 < syncerDist) then
                            setElementSyncer(ped, best, true)
                        end
                    end
                end
            end
        end
    end
end, 1000, 0)
