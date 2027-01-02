-- Server-side carrec orchestration (self-integrating with server.lua):
-- 1. Editor recording vehicle lifecycle (spawn, reset, cleanup, player restore)
-- 2. Explicit per-vehicle playback, checkpoint resume and streamed-out progression.

local C = DyomCarrec
local D = DyomOptions

local activeSessions = {}   -- [player] = { vehicle, restore, startSpec }
local activePlaybacks = {}  -- [vehicle] = { decoded, raw, loop, scale, startedAt, cursor, sentTo }
local inMission = {}        -- [player] = true while player is running/testing a mission

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

local function num(v, default, limit)
    v = tonumber(v)
    if not v or v ~= v or math.abs(v) > (limit or 8000) then return default end
    return v
end

local function hasJetpack(p)
    return isPedWearingJetpack and isPedWearingJetpack(p) or false
end

local function setJetpack(p, state)
    if setPedWearingJetpack and isElement(p) then
        setPedWearingJetpack(p, state == true)
    end
end

-------------------------------------------------------------------------------
-- 1. Editor vehicle route recording session (server-managed vehicle)
-------------------------------------------------------------------------------
local function endRecordingSession(player, notifyClient, reason)
    local rec = activeSessions[player]
    if not rec then return end
    activeSessions[player] = nil

    if isElement(player) then
        if isPedInVehicle(player) and getPedOccupiedVehicle(player) == rec.vehicle then
            removePedFromVehicle(player)
        end
    end
    if isElement(rec.vehicle) then
        destroyElement(rec.vehicle)
    end
    if isElement(player) and not isPedDead(player) then
        local r = rec.restore
        setElementDimension(player, r.dim)
        setElementInterior(player, r.int)
        setElementPosition(player, r.x, r.y, r.z)
        setElementRotation(player, 0, 0, r.rot)
        setJetpack(player, r.jetpack)
    end
    if notifyClient and isElement(player) then
        triggerClientEvent(player, "dyom:recAborted", resourceRoot, reason or "Recording ended.")
    end
end

-- Keep session state synced with server.lua's existing events without modifying server.lua
for _, ev in ipairs({ "dyom:editor", "dyom:test", "dyom:playSaved", "dyom:stop" }) do
    addEvent(ev, true)
end

DyomGame.on("dyom:editor", resourceRoot, function(active)
    if source ~= resourceRoot or not client then return end
    if active == false then
        endRecordingSession(client, false)
    end
end)

DyomGame.on("dyom:test", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    inMission[client] = true
    endRecordingSession(client, false)
end)

DyomGame.on("dyom:playSaved", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    inMission[client] = true
    endRecordingSession(client, false)
end)

DyomGame.on("dyom:stop", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    inMission[client] = nil
end)

addEvent("dyom:recStart", true)
DyomGame.on("dyom:recStart", resourceRoot, function(spec)
    if source ~= resourceRoot or not client or not DyomGame.editing(client) then return end
    if isPedDead(client) then
        triggerClientEvent(client, "dyom:recAborted", resourceRoot, "Cannot record while dead.")
        return
    end
    if type(spec) ~= "table" then
        triggerClientEvent(client, "dyom:recAborted", resourceRoot, "Invalid vehicle data.")
        return
    end

    local model = math.floor(num(spec.model, 411, 700))
    if not getVehicleNameFromModel(model) or not C.canRecordModel(model) then
        triggerClientEvent(client, "dyom:recAborted", resourceRoot, "This vehicle model cannot record routes.")
        return
    end

    if activeSessions[client] then
        endRecordingSession(client, false)
    end

    local px, py, pz = getElementPosition(client)
    local _, _, prot = getElementRotation(client)
    local pInt = getElementInterior(client)
    local pDim = getElementDimension(client)
    local pJet = hasJetpack(client)

    local vx = num(spec.x, px)
    local vy = num(spec.y, py)
    local vz = num(spec.z, pz)
    local vrot = num(spec.rot, prot, 360) % 360
    local vInt = clamp(math.floor(num(spec.interior, pInt, 255)), 0, 255)

    if pJet then setJetpack(client, false) end
    if isPedInVehicle(client) then removePedFromVehicle(client) end

    local vehicle = createVehicle(model, vx, vy, vz, 0, 0, vrot)
    if not vehicle then
        setJetpack(client, pJet)
        triggerClientEvent(client, "dyom:recAborted", resourceRoot, "Could not create recording vehicle.")
        return
    end

    setElementInterior(vehicle, vInt)
    setElementDimension(vehicle, pDim)
    setVehicleDamageProof(vehicle, true)
    setVehicleEngineState(vehicle, true)
    local _,slots = D.vehicleUpgradeCatalog(vehicle)
    local paintjob = tonumber(spec.paintjob) or -1
    local rims = tonumber(spec.rims)
    local plate = spec.plateText
    if type(plate) ~= "string" or #plate > 8 or plate:find("[^A-Za-z0-9 %-]") then plate = "" end
    D.applyVehiclePaint(vehicle,spec)
    D.applyVehicleParts(vehicle,{
        paintjob=paintjob >= 0 and paintjob <= 3 and math.floor(paintjob) or -1,
        rims=type(rims) == "number" and rims >= 1000 and rims <= 1193 and math.floor(rims) or 0,
        upgrades=D.readVehicleUpgrades(spec.upgrades,slots) or {},plateText=plate,
    })

    setElementInterior(client, vInt)
    setElementDimension(client, pDim)
    if not warpPedIntoVehicle(client, vehicle, 0) then
        destroyElement(vehicle)
        setElementInterior(client, pInt)
        setElementPosition(client, px, py, pz)
        setJetpack(client, pJet)
        triggerClientEvent(client, "dyom:recAborted", resourceRoot, "Could not enter recording vehicle.")
        return
    end

    activeSessions[client] = {
        vehicle = vehicle,
        restore = { x = px, y = py, z = pz, rot = prot, int = pInt, dim = pDim, jetpack = pJet },
        startSpec = { x = vx, y = vy, z = vz, rot = vrot, int = vInt },
    }
    triggerClientEvent(client, "dyom:recReady", resourceRoot, vehicle)
end)

addEvent("dyom:recReset", true)
DyomGame.on("dyom:recReset", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    local rec = activeSessions[client]
    if not rec or not isElement(rec.vehicle) then return end
    local st = rec.startSpec
    fixVehicle(rec.vehicle)
    setElementVelocity(rec.vehicle, 0, 0, 0)
    setElementAngularVelocity(rec.vehicle, 0, 0, 0)
    setElementPosition(rec.vehicle, st.x, st.y, st.z)
    setElementRotation(rec.vehicle, 0, 0, st.rot)
    setVehicleEngineState(rec.vehicle, true)
end)

addEvent("dyom:recEnd", true)
DyomGame.on("dyom:recEnd", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    endRecordingSession(client, false)
end)

addEventHandler("onPlayerQuit", root, function()
    inMission[source] = nil
    if activeSessions[source] then
        local rec = activeSessions[source]
        activeSessions[source] = nil
        if isElement(rec.vehicle) then destroyElement(rec.vehicle) end
    end
end)

addEventHandler("onPlayerWasted", root, function()
    if activeSessions[source] then
        endRecordingSession(source, true, "Recording cancelled (player died).")
    end
end)

addEventHandler("onPlayerVehicleExit", root, function(vehicle)
    local rec = activeSessions[source]
    if rec and rec.vehicle == vehicle then
        endRecordingSession(source, true, "Recording cancelled (exited vehicle).")
    end
end)

addEventHandler("onResourceStop", resourceRoot, function()
    for player in pairs(activeSessions) do
        endRecordingSession(player, false)
    end
end)

-------------------------------------------------------------------------------
-- 2. Mission carrec playback orchestration (dimension-scoped for co-op)
-------------------------------------------------------------------------------
local function dimensionPlayers(dim)
    local list = {}
    for _, p in ipairs(getElementsByType("player")) do
        if getElementDimension(p) == dim then
            list[#list + 1] = p
        end
    end
    return list
end

-- The playback clock accounts for speed changes and pauses while passengers board.
function C.completedLap(vehicle)
    local pb = activePlaybacks[vehicle]
    return pb and pb.loop and ((pb.boardingAt or getTickCount()) - pb.startedAt) * pb.scale >= pb.decoded.duration
end

function C.stopPlayback(vehicle, brake, clearData)
    local pb = activePlaybacks[vehicle]
    if not pb then return false end
    activePlaybacks[vehicle] = nil

    if isElement(vehicle) then
        local aud = dimensionPlayers(getElementDimension(vehicle))
        if #aud > 0 then
            triggerClientEvent(aud, "dyom:carrecStop", resourceRoot, vehicle, brake == true)
        end
        if brake and not isVehicleBlown(vehicle) then
            local _, _, vz = getElementVelocity(vehicle)
            setElementVelocity(vehicle, 0, 0, vz)
        end
        if clearData and getElementData(vehicle, "dyom:vehiclePath") ~= nil then
            DyomData.remove(vehicle, "dyom:vehiclePath")
        end
    end
    return true
end

-- Keep the unwrapped clock and the next impact across retries. The
-- recording itself is immutable and shared with the mission definition.
function C.capturePlayback(vehicle)
    local pb=activePlaybacks[vehicle]
    if not pb then return end
    return {routeRec=pb.raw,routeLoop=pb.loop,routeScale=pb.scale/(pb.rate or 1)*100,groundRoute=pb.groundRoute,
        elapsed=math.max(0,((pb.boardingAt or getTickCount())-pb.startedAt)*pb.scale),
        shotIndex=pb.shotIndex,shotOffset=pb.shotOffset,lastShot=pb.lastShot}
end

-- Slow motion in a cutscene: recorded cars follow the server's clock, not the game's, so their playback is slowed
-- down (and sped up again) here. rate = the speed of the game in that mission's dimension.
local rates = {}
local function changeRate(vehicle, pb, rate)
    if (pb.rate or 1) == rate then return end
    local at = pb.boardingAt or getTickCount()
    local elapsed = (at - pb.startedAt) * pb.scale
    pb.scale = pb.scale / (pb.rate or 1) * rate
    pb.rate, pb.startedAt = rate, at - elapsed / pb.scale
    local aud = dimensionPlayers(getElementDimension(vehicle))
    if #aud > 0 then triggerClientEvent(aud, "dyom:carrecRate", resourceRoot, vehicle, pb.scale) end
end
function C.timeRate(dim, rate)
    if not dim or (rates[dim] or 1) == rate then return end
    rates[dim] = rate ~= 1 and rate or nil
    for vehicle, pb in pairs(activePlaybacks) do
        if isElement(vehicle) and getElementDimension(vehicle) == dim then changeRate(vehicle, pb, rate) end
    end
end

-- a loop that has to end: this lap is driven to its end, and then the route is finished like any other
function C.endLoop(vehicle)
    local pb = activePlaybacks[vehicle]
    if not pb or not pb.loop then return false end
    local entry = C.capturePlayback(vehicle)
    local laps = math.floor(entry.elapsed / pb.decoded.duration) * pb.decoded.duration
    entry.routeLoop, entry.elapsed = false, entry.elapsed - laps
    if entry.shotOffset then
        entry.shotOffset = entry.shotOffset - laps
        -- the next shot belongs to the lap that is not driven any more
        if entry.shotOffset > 0 then entry.shotIndex, entry.shotOffset = nil, nil end
    end
    if entry.lastShot then entry.lastShot = entry.lastShot - laps end
    local base, damage = pb.baseScale, pb.damage
    if not C.startPlayback(vehicle, entry) then return false end
    local fresh = activePlaybacks[vehicle]
    fresh.baseScale, fresh.damage = base, damage
    return true
end

function C.startPlayback(vehicle, entry)
    if not isElement(vehicle) or isVehicleBlown(vehicle) then return false end
    local driver = getVehicleOccupant(vehicle, 0)
    if not driver or getElementType(driver) ~= "ped" or isPedDead(driver) then return false end
    local ok, decoded = C.validate(entry.routeRec, getElementModel(vehicle))
    if not ok then return false end

    C.stopPlayback(vehicle, false, false)

    local scale = clamp(tonumber(entry.routeScale) or 100, 25, 200) / 100
    local loop = entry.routeLoop == true
    local now = getTickCount()
    local elapsed=entry.elapsed or 0
    local pb = {
        driver = driver, decoded = decoded,
        groundRoute = entry.groundRoute,
        raw = entry.routeRec,
        loop = loop,
        scale = scale,
        startedAt = now-elapsed/scale,
        cursor = 1,
        sentTo = {},
    }
    if entry.elapsed then
        pb.shotIndex,pb.shotOffset,pb.lastShot=entry.shotIndex,entry.shotOffset,entry.lastShot
    elseif decoded.shots and #decoded.shots > 0 then
        pb.shotIndex, pb.shotOffset = 1, 0
    end
    C.pauseForBoarding(pb,getElementData(vehicle,"dyom:boarding"))
    activePlaybacks[vehicle] = pb
    local rate = rates[getElementDimension(vehicle)]
    if rate then
        scale = scale * rate
        pb.scale, pb.rate, pb.startedAt = scale, rate, now - elapsed / scale
    end

    setVehicleEngineState(vehicle, true)
    local aud = dimensionPlayers(getElementDimension(vehicle))
    if #aud > 0 then
        -- Keep the host assigned by setVehicleRoute. Every viewer plays the same timeline.
        for _, p in ipairs(aud) do pb.sentTo[p] = true end
        triggerClientEvent(aud, "dyom:carrecStart", resourceRoot, vehicle, entry.routeRec, {
            loop = loop,
            scale = scale,
            groundRoute = pb.groundRoute,
            elapsed = elapsed,
        })
    end
    return true
end

-- Pin each take to the actor who actually started it. A replacement must
-- never inherit the old driver's timeline or queued shots.
addEventHandler("onPedWasted", root, function()
    for vehicle, pb in pairs(activePlaybacks) do
        if pb.driver == source then
            local current = isElement(vehicle) and getVehicleOccupant(vehicle, 0)
            C.stopPlayback(vehicle, not current or current == source, true)
        end
    end
end)

-- A cancelled vehicle path must also cancel playback.
addEventHandler("onElementDataChange", resourceRoot, function(key, _, newValue)
    if key == "dyom:boarding" then return C.pauseForBoarding(activePlaybacks[source],newValue) end
    if key ~= "dyom:vehiclePath" or getElementType(source) ~= "vehicle" then return end
    if newValue == nil then
        C.stopPlayback(source, true, false)
        return
    end
end)

addEventHandler("onElementDestroy", resourceRoot, function()
    if activePlaybacks[source] then
        activePlaybacks[source] = nil
    end
end)

-- Shots are discrete events on the unwrapped playback clock. Neither
-- rendering a frame twice nor adding a co-op viewer can replay an impact.
local function playShots(vehicle, pb, elapsed)
    local shots, duration = pb.decoded.shots, pb.decoded.duration
    if pb.loop and elapsed > pb.shotOffset + 2 * duration then
        -- After a long stall discard complete missed laps.
        pb.shotOffset = math.floor(elapsed / duration) * duration
        pb.shotIndex = 1
    end
    while pb.shotIndex and activePlaybacks[vehicle] == pb do
        local shot = shots[pb.shotIndex]
        local due = pb.shotOffset + shot.time
        if due > elapsed then return end
        pb.shotIndex = pb.shotIndex + 1
        if pb.shotIndex > #shots then
            pb.shotIndex = pb.loop and 1 or nil
            pb.shotOffset = pb.shotOffset + duration
        end
        -- A loop can have a shot at both ends of the same seam.
        if pb.decoded.aircraft or not pb.lastShot or due - pb.lastShot >= C.MIN_SHOT_MS then
            pb.lastShot = due
            local aud = dimensionPlayers(getElementDimension(vehicle))
            if #aud > 0 then
                triggerClientEvent(aud, "dyom:carrecShot", resourceRoot, vehicle, shot.x, shot.y, shot.z, shot.kind)
            end
            if DyomObjects and DyomObjects.tankImpact then
                DyomObjects.tankImpact(vehicle, shot.x, shot.y, shot.z, shot.kind)
            end
        end
    end
end

setTimer(function()
    local now = getTickCount()
    for vehicle, pb in pairs(activePlaybacks) do
        local elapsed = (now - pb.startedAt) * pb.scale
        if not pb.boardingAt and pb.shotIndex and elapsed >= pb.shotOffset + pb.decoded.shots[pb.shotIndex].time
            and isElement(vehicle) and not isVehicleBlown(vehicle)
            and getElementModel(vehicle) == (pb.decoded.aircraft or C.RHINO) then
            local driver = getVehicleOccupant(vehicle, 0)
            if driver == pb.driver and not isPedDead(driver) then
                playShots(vehicle, pb, elapsed)
            end
        end
    end
end, 50, 0)

-- Server watchdog: late-joiner co-op sync + streamed-out progression + completion (4 Hz)
setTimer(function()
    local now = getTickCount()
    for vehicle, pb in pairs(activePlaybacks) do
        if not isElement(vehicle) or isVehicleBlown(vehicle) then
            C.stopPlayback(vehicle, false, false)
        else
            local driver = getVehicleOccupant(vehicle, 0)
            if driver ~= pb.driver or isPedDead(driver) then
                C.stopPlayback(vehicle, not driver or driver == pb.driver, true)
            elseif not pb.boardingAt then
                local elapsed = (now - pb.startedAt) * pb.scale
                local dur = pb.decoded.duration
                if not pb.loop and elapsed >= dur and pb.shotIndex and getElementModel(vehicle) == (pb.decoded.aircraft or C.RHINO) then
                    playShots(vehicle, pb, dur)
                end
                if activePlaybacks[vehicle] ~= pb then
                    -- An impact completed an objective and replaced or removed this route.
                elseif not pb.loop and elapsed >= dur then
                    local f = pb.decoded.frames[#pb.decoded.frames]
                    setElementPosition(vehicle, f[2], f[3], f[4])
                    setElementRotation(vehicle, f[5], f[6], f[7])
                    C.stopPlayback(vehicle, true, true)
                    for _,s in pairs(DyomCore.running) do
                        if s.vehicleRoutes and s.vehicleRoutes[vehicle] then
                            DyomCore.finishVehicleRoute(s,vehicle)
                            break
                        end
                    end
                    -- nobody keeps an aircraft flying once its route ends: hold it until a player gets in
                    local kind = getVehicleType(vehicle)
                    if (kind == "Helicopter" or kind == "Plane") and not isVehicleOnGround(vehicle) then
                        setElementVelocity(vehicle, 0, 0, 0)
                        setElementFrozen(vehicle, true)
                        setElementData(vehicle, "dyom:airHold", true, false)
                    end
                elseif C.damageFactor(vehicle) ~= (pb.damage or 1) then
                    -- a burst tyre slows the replay (the clock goes on from the same point); wrecked: it stops
                    local factor = C.damageFactor(vehicle)
                    if factor <= 0 then
                        C.stopPlayback(vehicle, true, true)
                    else
                        local entry = C.capturePlayback(vehicle)
                        local base = pb.baseScale or pb.scale
                        entry.routeScale = base * factor * 100
                        if C.startPlayback(vehicle, entry) then
                            local fresh = activePlaybacks[vehicle]
                            fresh.baseScale, fresh.damage = base, factor
                        end
                    end
                else
                    local sampleT = pb.loop and (elapsed % dur) or elapsed

                    -- A player who leaves clears local playback and needs a fresh
                    -- timeline when returning, even with the same player element.
                    local audience = {}
                    for _, p in ipairs(dimensionPlayers(getElementDimension(vehicle))) do
                        audience[p] = true
                        if not pb.sentTo[p] then
                            triggerClientEvent(p, "dyom:carrecStart", resourceRoot, vehicle, pb.raw, {
                                loop = pb.loop,
                                scale = pb.scale,
                                groundRoute = pb.groundRoute,
                                elapsed = elapsed,
                            })
                        end
                    end

                    pb.sentTo = audience

                    -- Advance authoritative position when streamed out from all players
                    local syncer = getElementSyncer(vehicle)
                    local loaded = isElement(syncer) and getElementDimension(syncer) == getElementDimension(vehicle)
                        and getElementInterior(syncer) == getElementInterior(vehicle)
                    if loaded then
                        local x,y,z = getElementPosition(syncer)
                        loaded = getDistanceBetweenPoints3D(x,y,z,getElementPosition(vehicle)) <= 150
                    end
                    if not loaded then
                        local x, y, z, rx, ry, rz, vx, vy, vz, _, _, nextCursor =
                            C.sample(pb.decoded, sampleT, pb.cursor)
                        pb.cursor = nextCursor
                        setElementPosition(vehicle, x, y, z)
                        setElementRotation(vehicle, rx, ry, rz)
                        setElementVelocity(vehicle, vx * pb.scale, vy * pb.scale, vz * pb.scale)
                    end
                end
            end
        end
    end
end, 250, 0)
