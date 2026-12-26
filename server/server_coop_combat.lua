-- Server-side co-op enemy combat: shots of players who do not run an actor (its syncer) are relayed here and
-- applied by the server, so every player can damage every actor. (Owners: server_ped_sync.lua.)

local lastHitAt = {} -- [player] = tick (lightweight anti-flood guard)
local sawAt = setmetatable({}, {__mode="k"})
local FIREARM_HEADSHOT_MIN = 22
local FIREARM_HEADSHOT_MAX = 34

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- mission actors, police and traffic pedestrians (police have "dyom:police" instead of a group; without them here a
-- teammate's shots on a cop synced by another player were dropped and cops seemed unkillable). The host's game runs
-- them all, so a partner's hits always go through the server (dyom:coopPedHit).
local function isMissionPed(ped)
    return isElement(ped) and getElementType(ped) == "ped"
        and getElementDimension(ped) ~= 0
        and (getElementData(ped, "dyom:group") ~= false or getElementData(ped, "dyom:police") ~= false
            or type(getElementData(ped, "dyom:traffic")) == "table")
end

local function isLivingPlayer(p)
    return isElement(p) and getElementType(p) == "player"
        and not isPedDead(p) and getElementAlpha(p) > 0 and not getElementData(p,"dyom:incapacitated")
end

-- A rider shot dead falls off a bike, BMX or quad instead of dying in the saddle.
local OPEN_SEATS = {Bike = true, BMX = true, Quad = true}
local function killActor(ped, killer, weapon, bodypart)
    local vehicle = getPedOccupiedVehicle(ped)
    if isElement(vehicle) and OPEN_SEATS[getVehicleType(vehicle)] and removePedFromVehicle(ped) then
        -- beside the bike where it is now (not wherever the server last had the rider)
        local m = getElementMatrix(vehicle)
        if m then
            setElementPosition(ped, m[4][1] - m[1][1] * 0.9, m[4][2] - m[1][2] * 0.9, m[4][3] + 0.2)
        end
    end
    killPed(ped, killer, weapon, bodypart)
end

-- (owners and the hand-over to the player an actor fights: server_ped_sync.lua)

-- Authoritative damage relay for co-op players shooting peds synced by a teammate
addEvent("dyom:coopPedHit", true)
DyomGame.on("dyom:coopPedHit", resourceRoot, function(ped, weapon, bodypart, loss)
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
    if weapon==9 then
        local ai=getElementData(ped,"dyom:ai")
        if type(ai)=="table" and ai.combatMode~="Classic" then
            local hits=sawAt[ped] or setmetatable({},{__mode="k"})
            if hits[client] and now-hits[client]<250 then return end
            hits[client],sawAt[ped]=now,hits
        end
    end
    if lastHitAt[client] and (now - lastHitAt[client]) < 20 then
        -- Allow multi-pellet shotgun hits in the same frame, cap only extreme floods
        if loss > 120 then loss = 120 end
    end
    lastHitAt[client] = now
    if DyomPedSync and DyomPedSync.addThreat then DyomPedSync.addThreat(ped, client, 20 + loss * 2) end

    local hp = getElementHealth(ped)
    if hp <= 0 then
        killActor(ped, client, weapon, bodypart)
        return
    end

    -- Actor headshot property: immune actors ignore head hits, "instant" actors die from any firearm headshot
    local headshotMode = getElementData(ped, "dyom:headshot")
    local firearmHead = bodypart == 9 and weapon >= FIREARM_HEADSHOT_MIN and weapon <= FIREARM_HEADSHOT_MAX
    if firearmHead and headshotMode == "immune" then return end

    -- Normal actors use the damage reported by GTA, regardless of who syncs them.
    local newHp = firearmHead and headshotMode == "instant" and 0 or (hp - loss)
    if newHp <= 0.1 then
        killActor(ped, client, weapon, bodypart)
    else
        setElementHealth(ped, newHp)
        local owner = getElementSyncer(ped)
        if isElement(owner) and owner ~= client then
            triggerClientEvent(owner,"dyom:pedProvoked",resourceRoot,ped,client)
        end
    end
end)

-- Actor "instant kill" headshot property: the shooter's client reports a head hit by a firearm
addEvent("dyom:headshotKill", true)
DyomGame.on("dyom:headshotKill", resourceRoot, function(ped, weapon)
    if source ~= resourceRoot or not client then return end
    if not isLivingPlayer(client) or not isMissionPed(ped) or isPedDead(ped) then return end
    if getElementData(ped, "dyom:headshot") ~= "instant" then return end
    weapon = tonumber(weapon) or 0
    if weapon < FIREARM_HEADSHOT_MIN or weapon > FIREARM_HEADSHOT_MAX then return end
    if getElementDimension(client) ~= getElementDimension(ped) or getElementInterior(client) ~= getElementInterior(ped) then return end
    local px, py, pz = getElementPosition(client)
    local tx, ty, tz = getElementPosition(ped)
    if (px - tx) ^ 2 + (py - ty) ^ 2 + (pz - tz) ^ 2 > 180 * 180 then return end
    killActor(ped, client, weapon, 9)
end)

addEventHandler("onPlayerQuit", root, function()
    lastHitAt[source] = nil
end)

-- Dead-ped watchdog (1 Hz): peds at 0 HP or trapped in blown vehicles get onPedWasted. Who runs each actor is
-- decided in server_ped_sync.lua.
setTimer(function()
    for _, ped in ipairs(getElementsByType("ped", resourceRoot)) do
        if isMissionPed(ped) and not isPedDead(ped) then
            local veh = getPedOccupiedVehicle(ped)
            if getElementHealth(ped) <= 0 or (isElement(veh) and isVehicleBlown(veh)) then
                killPed(ped)
            end
        end
    end
end, 1000, 0)
