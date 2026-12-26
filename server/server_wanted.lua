-- Server-side Wanted Level, Police Spawner (Vehicles + Foot Officers + Maverick),
-- Crime Tracker & Police Objectives Runner. Supports solo and co-op mission dimensions.

local W = DyomWanted
local rawTriggerClient = W._rawTriggerClientEvent or triggerClientEvent

local sessions = {}        -- [host] = wanted session state
local copToSession = {}    -- [ped] = session
local crimeTick = {}       -- [player][kind] = last tick a crime report counted
local spawnReqId = 0
local pendingSpawns = {}   -- [reqId] = { host, kind, expires }

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function isLivingPlayer(p)
    return isElement(p) and getElementType(p) == "player"
        and not isPedDead(p) and getElementAlpha(p) > 0
end

local function sessionAudience(s)
    local list = {}
    if isElement(s.host) then list[#list + 1] = s.host end
    for _, g in ipairs(s.members or {}) do
        if isElement(g) then list[#list + 1] = g end
    end
    return list
end

local function playerSession(p)
    if sessions[p] then return sessions[p] end
    for _, s in pairs(sessions) do
        for _, g in ipairs(s.members or {}) do
            if g == p then return s end
        end
    end
    return nil
end

local function randomChoice(list)
    return list[math.random(1, #list)]
end

local function syncWantedToClients(s)
    local aud = sessionAudience(s)
    if #aud == 0 then return end
    local tier = W.TIERS[s.stars]
    local evadeFrac = 0
    if s.stars > (s.minStars or 0) and not s.locked and not s.disabled and tier then
        local sinceSight = (getTickCount() - s.lastSightAt) / 1000
        evadeFrac = clamp(sinceSight / tier.evadeSec, 0, 1)
    end
    -- the 1 s director loop calls this every second: only send what changed (evasion in 5% steps)
    evadeFrac = math.floor(evadeFrac * 20 + 0.5) / 20
    local key = table.concat({ s.stars, tostring(s.locked), tostring(s.disabled), evadeFrac, #aud }, "|")
    if key == s.syncKey then return end
    s.syncKey = key
    for _, p in ipairs(aud) do
        setPlayerWantedLevel(p, s.stars)
    end
    rawTriggerClient(aud, "dyom:wantedSync", resourceRoot, s.stars, s.locked, s.disabled, evadeFrac)
end

local function destroyUnit(s, unit)
    if not unit then return end
    if isElement(unit.blip) then destroyElement(unit.blip) end
    for _, ped in ipairs(unit.peds or {}) do
        copToSession[ped] = nil
        if isElement(ped) then destroyElement(ped) end
    end
    if isElement(unit.vehicle) then destroyElement(unit.vehicle) end
end

local function destroyFootCop(entry)
    if not entry then return end
    if isElement(entry.blip) then destroyElement(entry.blip) end
    if isElement(entry.ped) then
        copToSession[entry.ped] = nil
        destroyElement(entry.ped)
    end
end

local function clearAllPolice(s)
    for i = #s.units, 1, -1 do
        destroyUnit(s, s.units[i])
        s.units[i] = nil
    end
    for i = #s.footCops, 1, -1 do
        destroyFootCop(s.footCops[i])
        s.footCops[i] = nil
    end
    if s.heli then
        destroyUnit(s, s.heli)
        s.heli = nil
    end
end

local function heatCap(s)
    local maxStars = s.maxStars or 6
    if maxStars >= 6 then return 1000 end
    return W.STAR_HEAT[maxStars + 1] - 1
end

local function setWantedStars(s, stars, locked)
    if s.disabled then
        stars = 0
        locked = false
    end
    stars = clamp(math.floor(tonumber(stars) or 0), 0, 6)
    if locked ~= nil then s.locked = (locked == true and stars > 0) end
    if not s.disabled then
        local floor = s.minStars or 0
        if floor > 0 and stars < floor then stars = floor end
        if stars > (s.maxStars or 6) then stars = s.maxStars or 6 end
    end

    local changed = (stars ~= s.stars)
    s.stars = stars
    s.heat = stars > 0 and W.STAR_HEAT[stars] or 0
    if stars > 0 then
        s.lastSightAt = getTickCount()
    else
        s.locked = false
        -- Keep the mission limits when a bribe or evasion ends a pursuit.
        clearAllPolice(s)
    end
    if changed or locked ~= nil then
        syncWantedToClients(s)
    end
end

local function addCrimeHeat(s, amount, minStars)
    if not s or s.disabled then return end
    local now = getTickCount()
    s.lastSightAt = now
    s.heat = math.min(heatCap(s), (s.heat or 0) + amount)
    local newStars = W.starsForHeat(s.heat)
    if minStars and newStars < minStars then
        newStars = minStars
        s.heat = math.max(s.heat, W.STAR_HEAT[minStars])
    end
    newStars = math.max(newStars, s.minStars or 0)
    newStars = math.min(newStars, s.maxStars or 6)
    s.heat = math.min(s.heat, heatCap(s))
    if newStars > s.stars then
        -- at most one star at a time, and not more often than every 15 s (heat keeps building meanwhile)
        if s.stars > 0 and now - (s.lastRaise or 0) < 15000 and newStars > (minStars or 0) then return end
        s.stars = math.max(s.stars + 1, minStars or 0, s.minStars or 0)
        s.stars = math.min(s.stars, newStars)
        s.lastRaise = now
        syncWantedToClients(s)
    end
end

-------------------------------------------------------------------------------
-- Police unit spawning (Vehicles, Foot Officers, Police Maverick)
-- Uses client-validated clear ground/open-sky coordinates so cops NEVER spawn
-- inside buildings or wedged against walls.
-------------------------------------------------------------------------------
-- Spawn searches run in the same streamed world as police AI. Targets remain independent.
local function pickLivingTarget(s)
    if isLivingPlayer(s.host) and getElementDimension(s.host) == s.dim and getElementInterior(s.host) == 0 then
        return s.host
    end
end

local function makePoliceBlip(s, el, size)
    local blip = createBlipAttachedTo(el, 0, size or 1, 70, 145, 255, 220, 0, 220)
    if blip then
        setElementInterior(blip, 0)
        setElementDimension(blip, s.dim)
        setElementVisibleTo(blip, root, false)
        for _, p in ipairs(sessionAudience(s)) do
            setElementVisibleTo(blip, p, true)
        end
    end
    return blip
end

local function createPoliceVehicleAt(s, target, sx, sy, sz, rot)
    local tier = W.TIERS[s.stars]
    if not tier or not s.dim then return nil end

    -- Avoid spawning duplicate vehicle models back-to-back for better variety
    local model = randomChoice(tier.vehicles)
    if #tier.vehicles > 1 and model == s.lastVehModel then
        model = randomChoice(tier.vehicles)
    end
    s.lastVehModel = model

    local veh = createVehicle(model, sx, sy, sz + 0.6, 0, 0, rot)
    if not veh then return nil end

    setElementInterior(veh, 0)
    setElementDimension(veh, s.dim)
    setVehicleEngineState(veh, true)
    setVehicleSirensOn(veh, true)
    setElementSyncer(veh, s.host, true)

    local unit = {
        vehicle = veh,
        peds = {},
        isHeli = false,
        blip = nil,
        spawnedAt = getTickCount(),
    }

    local seatCount = (model == 523 or model == 432 or model == 601) and 1 or 2
    for seat = 0, seatCount - 1 do
        local skin = (model == 523) and 284 or randomChoice(tier.skins)
        local ped = createPed(skin, sx, sy, sz + 1.5, rot)
        if ped then
            setElementInterior(ped, 0)
            setElementDimension(ped, s.dim)
            setElementSyncer(ped, s.host, true)
            local wep = randomChoice(tier.weapons)
            giveWeapon(ped, wep, 500, true)
            -- 3+ stars: car crews carry an MP5 for drive-bys at the player's car (client/wanted_ai.lua)
            if s.stars >= 3 then giveWeapon(ped, 29, 500, true) end
            warpPedIntoVehicle(ped, veh, seat)
            DyomData.set(ped, "dyom:police", {
                tier = s.stars,
                accuracy = tier.accuracy,
                isHeli = false,
                seat = seat,
            })
            copToSession[ped] = s
            unit.peds[#unit.peds + 1] = ped
        end
    end

    if #unit.peds == 0 then
        destroyElement(veh)
        return nil
    end

    unit.blip = makePoliceBlip(s, veh, 1)
    return unit
end

local function createFootCopAt(s, target, sx, sy, sz, rot)
    local tier = W.TIERS[s.stars]
    if not tier or not s.dim then return nil end

    local skin = randomChoice(tier.skins)
    local ped = createPed(skin, sx, sy, sz + 1.0, rot)
    if not ped then return nil end

    setElementInterior(ped, 0)
    setElementDimension(ped, s.dim)
    setElementSyncer(ped, s.host, true)
    local wep = randomChoice(tier.weapons)
    giveWeapon(ped, wep, 500, true)
    DyomData.set(ped, "dyom:police", {
        tier = s.stars,
        accuracy = tier.accuracy,
        isHeli = false,
        foot = true,
    })
    copToSession[ped] = s

    return {
        ped = ped,
        blip = makePoliceBlip(s, ped, 1),
        spawnedAt = getTickCount(),
    }
end

local function spawnPoliceHeli(s, tier)
    local target = pickLivingTarget(s)
    if not target or not s.dim then return nil end

    local px, py, pz = getElementPosition(target)
    local angle = math.rad(math.random(0, 359))
    local dist = math.random(95, 135)
    local sx = clamp(px + math.cos(angle) * dist, -2900, 2900)
    local sy = clamp(py + math.sin(angle) * dist, -2900, 2900)
    local sz = pz + 32
    local rot = (-math.deg(math.atan2(px - sx, py - sy))) % 360

    local veh = createVehicle(497, sx, sy, sz, 0, 0, rot)
    if not veh then return nil end
    setElementInterior(veh, 0)
    setElementDimension(veh, s.dim)
    setVehicleEngineState(veh, true)
    setElementSyncer(veh, s.host, true)

    local unit = { vehicle = veh, peds = {}, isHeli = true, blip = nil, spawnedAt = getTickCount() }
    for seat = 0, 1 do
        local ped = createPed(randomChoice(tier.skins), sx, sy, sz + 1.5, rot)
        if ped then
            setElementInterior(ped, 0)
            setElementDimension(ped, s.dim)
            setElementSyncer(ped, s.host, true)
            giveWeapon(ped, randomChoice(tier.weapons), 500, true)
            warpPedIntoVehicle(ped, veh, seat)
            DyomData.set(ped, "dyom:police", {
                tier = s.stars,
                accuracy = tier.accuracy,
                isHeli = true,
                seat = seat,
            })
            copToSession[ped] = s
            unit.peds[#unit.peds + 1] = ped
        end
    end
    if #unit.peds == 0 then
        destroyElement(veh)
        return nil
    end
    unit.blip = makePoliceBlip(s, veh, 2)
    return unit
end

local function requestClientSpawn(s, target, kind)
    spawnReqId = spawnReqId + 1
    pendingSpawns[spawnReqId] = { host = s.host, target = target, kind = kind, expires = getTickCount() + 3000 }
    rawTriggerClient(target, "dyom:wantedFindSpawn", resourceRoot, spawnReqId, kind)
end

addEvent("dyom:wantedSpawnPoint", true)
DyomGame.on("dyom:wantedSpawnPoint", resourceRoot, function(reqId, x, y, z, rot)
    if source ~= resourceRoot or not client then return end
    local req = pendingSpawns[reqId]
    if not req or req.target ~= client then return end
    pendingSpawns[reqId] = nil

    local s = sessions[req.host]
    if not s or s.stars <= 0 or s.disabled or not s.dim or pickLivingTarget(s) ~= client then return end
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return end
    if math.abs(x) > 3000 or math.abs(y) > 3000 or z < -50 or z > 1000 then return end
    rot = (tonumber(rot) or 0) % 360

    local tier = W.TIERS[s.stars]
    if not tier then return end

    if req.kind == "vehicle" and #s.units < tier.maxVehicles then
        local unit = createPoliceVehicleAt(s, client, x, y, z, rot)
        if unit then s.units[#s.units + 1] = unit end
    elseif req.kind == "foot" and #s.footCops < tier.maxFootCops then
        local entry = createFootCopAt(s, client, x, y, z, rot)
        if entry then s.footCops[#s.footCops + 1] = entry end
    end
end)

-------------------------------------------------------------------------------
-- Crime events (ped kills, vehicle explosions, client weapon/sight reports)
-------------------------------------------------------------------------------
addEventHandler("onPedWasted", root, function(_, killer)
    if not isElement(killer) then return end
    local attacker = getElementType(killer) == "player" and killer
        or (getElementType(killer) == "vehicle" and getVehicleController(killer))
    if not attacker or getElementType(attacker) ~= "player" then return end

    local s = playerSession(attacker)
    if not s or s.disabled or getElementDimension(source) ~= s.dim then return end

    if copToSession[source] == s then
        -- the first cop killed gives 1 star; after that each kill adds heat (about 4 kills for the next star)
        if s.stars == 0 then addCrimeHeat(s, W.STAR_HEAT[1], 1) else addCrimeHeat(s, 22, nil) end
    else
        -- mission actors cost a little heat (W.KILL_HEAT); enemy kills alone stop short of 3 stars
        local k = W.KILL_HEAT
        local group = getElementData(source, "dyom:group")
        if group == "enemy" then
            local cap = W.STAR_HEAT[k.enemyMaxStars + 1] - 1
            if s.stars > k.enemyMaxStars or (s.heat or 0) >= cap then return end
            addCrimeHeat(s, math.min(k.enemy, cap - (s.heat or 0)), nil)
        else
            addCrimeHeat(s, group == "friend" and k.friend or k.neutral, nil)
        end
    end
end)

-- An officer on foot pulls a player out of the driver's seat (client/wanted_ai.lua asks; the checks are here)
addEvent("dyom:copDrag", true)
DyomGame.on("dyom:copDrag", resourceRoot, function(ped, target)
    if source ~= resourceRoot or not client or not isElement(ped) or not isElement(target) then return end
    local s = copToSession[ped]
    local rule = W.COP_DRAG
    if not s or s.disabled or s.stars <= 0 or s.stars > rule.maxStars or playerSession(target) ~= s then return end
    if getElementSyncer(ped) ~= client or isPedDead(ped) or getPedOccupiedVehicle(ped) or not isLivingPlayer(target) then return end
    local car = getPedOccupiedVehicle(target)
    if not car or getPedOccupiedVehicleSeat(target) ~= 0 or getVehicleType(car) ~= "Automobile" then return end
    local vx, vy, vz = getElementVelocity(car)
    if math.sqrt(vx * vx + vy * vy + vz * vz) * 50 > rule.maxSpeed then return end
    local px, py, pz = getElementPosition(ped)
    local cx, cy, cz = getElementPosition(car)
    if getDistanceBetweenPoints3D(px, py, pz, cx, cy, cz) > rule.reach then return end
    local now = getTickCount()
    s.dragAt = s.dragAt or {}
    if now - (s.dragAt[target] or 0) < rule.coolMs then return end
    s.dragAt[target] = now

    local m = getElementMatrix(car)
    setElementVelocity(car, 0, 0, 0)
    removePedFromVehicle(target)
    if m then
        -- beside the driver's door, facing away from the car
        setElementPosition(target, cx - m[1][1] * 1.9, cy - m[1][2] * 1.9, cz + 0.2)
        setElementRotation(target, 0, 0, (math.deg(math.atan2(-m[2][1], m[2][2])) + 90) % 360)
    end
    setPedAnimation(target, "ped", "CAR_jackedLHS", -1, false, false, false, false)
    setPedAnimation(ped, "ped", "CAR_pullout_LHS", -1, false, false, false, false)
    local wasLocked = isVehicleLocked(car)
    setVehicleLocked(car, true)
    setTimer(function()
        if isElement(target) then setPedAnimation(target) end
        if isElement(ped) then setPedAnimation(ped) end
    end, 1600, 1)
    setTimer(function()
        if isElement(car) then setVehicleLocked(car, wasLocked) end
    end, rule.lockMs, 1)
    s.lastSightAt = now
end)

addEventHandler("onVehicleExplode", root, function()
    local dim = getElementDimension(source)
    if dim == 0 then return end
    for _, s in pairs(sessions) do
        if s.dim == dim and not s.disabled then
            local vx, vy, vz = getElementPosition(source)
            for _, p in ipairs(sessionAudience(s)) do
                if isLivingPlayer(p) then
                    local px, py, pz = getElementPosition(p)
                    if getDistanceBetweenPoints3D(px, py, pz, vx, vy, vz) <= 65 then
                        addCrimeHeat(s, 6, nil)   -- low: missions often ask to destroy vehicles
                        break
                    end
                end
            end
        end
    end
end)

addEvent("dyom:wantedCrime", true)
DyomGame.on("dyom:wantedCrime", resourceRoot, function(kind)
    if source ~= resourceRoot or not client then return end
    local s = playerSession(client)
    if not s or s.disabled or not isLivingPlayer(client) then return end
    -- throttled per player so automatic fire does not stack up stars
    local now = getTickCount()
    crimeTick[client] = crimeTick[client] or {}
    local last = crimeTick[client][kind] or 0
    if kind == "shoot" then
        if now - last < 3000 then return end
        addCrimeHeat(s, 1, nil)
    elseif kind == "hitCop" then
        if now - last < 2000 then return end
        addCrimeHeat(s, 4, nil)
    elseif kind == "explosion" then
        if now - last < 2000 then return end
        addCrimeHeat(s, 12, nil)
    else return end
    crimeTick[client][kind] = now
end)

addEvent("dyom:wantedSpotted", true)
DyomGame.on("dyom:wantedSpotted", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    local s = playerSession(client)
    if not s or s.stars <= 0 then return end
    s.lastSightAt = getTickCount()
end)

-------------------------------------------------------------------------------
-- Main Police Director loop (1 Hz): spawns, despawns, and gradual star decay
-------------------------------------------------------------------------------
setTimer(function()
    local now = getTickCount()
    for id, req in pairs(pendingSpawns) do
        if now > req.expires then pendingSpawns[id] = nil end
    end

    for host, s in pairs(sessions) do
        if not isElement(host) then
            clearAllPolice(s)
            sessions[host] = nil
        elseif s.stars == 0 and (s.heat or 0) > 0 and (now - (s.lastSightAt or 0)) > 6000 then
            s.heat = math.max(0, s.heat - 3)
        elseif s.stars > 0 and not s.disabled and s.dim then
            local tier = W.TIERS[s.stars]
            local target = pickLivingTarget(s)

            -- 1. Gradual wanted decay when out of sight and not locked
            if not s.locked and tier and s.stars > (s.minStars or 0) then
                local sinceSight = (now - s.lastSightAt) / 1000
                if sinceSight >= tier.evadeSec then
                    local nextStars = s.stars - 1
                    s.stars = nextStars
                    s.heat = nextStars > 0 and W.STAR_HEAT[nextStars] or 0
                    s.lastSightAt = now
                    syncWantedToClients(s)
                    if nextStars <= 0 then
                        clearAllPolice(s)
                    end
                end
            end

            -- 2. Maintain police vehicles, foot officers, and Maverick
            if s.stars > 0 and target then
                local tx, ty, tz = getElementPosition(target)
                local activeTier = W.TIERS[s.stars]

                -- Prune dead or far-away road units
                for i = #s.units, 1, -1 do
                    local u = s.units[i]
                    local anyAlive = false
                    local ux, uy, uz
                    for _, ped in ipairs(u.peds) do
                        if isElement(ped) and not isPedDead(ped) then
                            anyAlive = true
                            ux, uy, uz = getElementPosition(ped)
                        end
                    end
                    local d = anyAlive and ux and getDistanceBetweenPoints3D(tx, ty, tz, ux, uy, uz)
                    local tooFar = d and d > 215
                    -- a car that never got within 60 m in 45 s is stuck somewhere: make room for a new one
                    u.bornAt = u.bornAt or now
                    if d and d < 60 then u.near = true end
                    local stale = not u.near and now - u.bornAt > 45000
                    local blown = isElement(u.vehicle) and isVehicleBlown(u.vehicle) and not anyAlive
                    if not anyAlive or tooFar or blown or stale then
                        destroyUnit(s, u)
                        table.remove(s.units, i)
                    end
                end

                -- Prune dead or far-away foot officers
                for i = #s.footCops, 1, -1 do
                    local fc = s.footCops[i]
                    local alive = isElement(fc.ped) and not isPedDead(fc.ped)
                    local tooFar = false
                    fc.bornAt = fc.bornAt or now
                    if alive then
                        local fx, fy, fz = getElementPosition(fc.ped)
                        local d = getDistanceBetweenPoints3D(tx, ty, tz, fx, fy, fz)
                        tooFar = d > 145
                        if d < 40 then fc.near = true end
                        if not fc.near and now - fc.bornAt > 45000 then tooFar = true end
                    end
                    if not alive or tooFar then
                        destroyFootCop(fc)
                        table.remove(s.footCops, i)
                    end
                end

                -- Request client-validated spawn for road vehicle
                if #s.units < activeTier.maxVehicles and (now - (s.lastSpawnAt or 0)) >= 4500 then
                    s.lastSpawnAt = now
                    requestClientSpawn(s, target, "vehicle")
                end

                -- Request client-validated spawn for foot officer
                if #s.footCops < activeTier.maxFootCops and (now - (s.lastFootAt or 0)) >= 3500 then
                    s.lastFootAt = now
                    requestClientSpawn(s, target, "foot")
                end

                -- Maintain Police Maverick at 3+ stars
                if activeTier.hasHeli then
                    local heliAlive = s.heli and isElement(s.heli.vehicle) and not isVehicleBlown(s.heli.vehicle)
                        and isElement(s.heli.peds[1]) and not isPedDead(s.heli.peds[1])
                    if not heliAlive then
                        if s.heli then destroyUnit(s, s.heli); s.heli = nil end
                        if (now - (s.lastHeliAt or 0)) >= 12000 then
                            s.heli = spawnPoliceHeli(s, activeTier)
                            s.lastHeliAt = now
                        end
                    end
                elseif s.heli then
                    destroyUnit(s, s.heli)
                    s.heli = nil
                end
            end

            syncWantedToClients(s)
        end
    end
end, 1000, 0)

-------------------------------------------------------------------------------
-- Mission lifecycle hooks (from wanted.lua)
-------------------------------------------------------------------------------
function W.capture(host)
    local s=sessions[host]
    if not s then return end
    local now=getTickCount()
    return {stars=s.stars,minStars=s.minStars,maxStars=s.maxStars,heat=s.heat,
        disabled=s.disabled,locked=s.locked,unseen=now-s.lastSightAt,
        sinceRaise=s.lastRaise and now-s.lastRaise}
end

function W.restore(host,saved)
    local s=sessions[host]
    if not s or not saved then return end
    s.stars,s.minStars,s.maxStars,s.heat=saved.stars,saved.minStars,saved.maxStars,saved.heat
    s.disabled,s.locked=saved.disabled,saved.locked
    local now=getTickCount()
    s.lastSightAt=now-saved.unseen
    s.lastRaise=saved.sinceRaise and now-saved.sinceRaise
    syncWantedToClients(s)
end

local function extractHost(sendTo)
    if isElement(sendTo) and getElementType(sendTo) == "player" then return sendTo end
    if type(sendTo) == "table" and isElement(sendTo[1]) then return sendTo[1] end
    return nil
end

local function cleanupSession(host)
    local s = sessions[host]
    if not s then return end
    sessions[host] = nil
    clearAllPolice(s)
    for _, p in ipairs(sessionAudience(s)) do
        setPlayerWantedLevel(p, 0)
    end
end

function W.applyObjective(host,o)
    local s = sessions[host]
    if not s then return end
    if o.type == "setWantedLevel" then
        s.disabled = false
        local stars, minStars, maxStars = W.starRange(o)
        s.minStars, s.maxStars = minStars, maxStars
        setWantedStars(s, stars, o.lockWanted == true)
    elseif o.type == "clearWantedLevel" then
        s.locked = false
        s.minStars = 0
        s.maxStars = 6
        setWantedStars(s, 0, false)
    elseif o.type == "disableWantedLevel" then
        s.disabled = true
        s.locked = false
        s.minStars = 0
        s.maxStars = 6
        setWantedStars(s, 0, false)
    end
end

W._onServerBroadcast = function(sendTo, eventName, _, a1, a2, a3)
    if eventName == "dyom:started" then
        local host = isElement(a1) and a1 or extractHost(sendTo)
        if not host then return end
        cleanupSession(host)

        local run = DyomCore.running[host]
        if not run then return end

        local s = {
            host = host,
            members = type(a2) == "table" and a2 or {},
            dim = nil,
            run = run,
            m = run.m,
            stars = 0,
            minStars = 0,
            maxStars = 6,
            heat = 0,
            locked = false,
            disabled = false,
            lastSightAt = getTickCount(),
            lastVehModel = nil,
            units = {},
            footCops = {},
            heli = nil,
        }
        sessions[host] = s
        syncWantedToClients(s)

    elseif eventName == "dyom:env" then
        local host = extractHost(sendTo)
        local s = host and sessions[host]
        if not s then return end
        local dim = getElementDimension(host)
        if dim and dim ~= 0 then s.dim = dim end

    elseif eventName == "dyom:objective" then
        local host = extractHost(sendTo)
        local s = host and sessions[host]
        if not s then return end
        local dim = getElementDimension(host)
        if dim and dim ~= 0 then s.dim = dim end

        local idx = tonumber(a3)
        local o = idx and s.m and s.m.objectives and s.m.objectives[idx]
        if not o or not W.OBJECTIVE_TYPES[o.type] then return end

        W.applyObjective(host,o)
        if s.run.idx==idx then DyomCore.finishStage(s.run,idx,150) end

    elseif eventName == "dyom:partnerJoined" then
        local s=sessions[extractHost(sendTo)]
        if s then s.syncKey = nil; syncWantedToClients(s) end
    elseif eventName == "dyom:ended" then
        local host = extractHost(sendTo)
        if host then cleanupSession(host) end
    end
end

-- Legacy DYOM header: minimum / maximum wanted level for the whole mission (maximum 0 = no police at all).
function W.legacyLimits(host, minStars, maxStars)
    local s = sessions[host]
    if not s then return false end
    if maxStars <= 0 then
        s.disabled = true
        setWantedStars(s, 0, false)
        return true
    end
    s.disabled = false
    s.maxStars = math.max(minStars, maxStars)
    s.minStars = minStars
    if minStars > 0 then setWantedStars(s, minStars, nil) end
    return true
end

-- Police bribe pick-up: drops the wanted level by one star unless a mission objective locked it.
function W.bribe(host)
    local s = sessions[host]
    if not s or s.disabled or s.locked or (s.stars or 0) <= 0 then return false end
    setWantedStars(s, s.stars - 1, nil)
    return true
end

-- Pay 'n' Spray (server_garages.lua): the wanted level goes down to the mission's minimum unless an
-- objective locked it. Returns true when the player is in a mission with police.
function W.payNSpray(player)
    local s = playerSession(player)
    if not s then return false end
    if not s.disabled and not s.locked and (s.stars or 0) > (s.minStars or 0) then setWantedStars(s, s.minStars or 0, nil) end
    return true
end

addEventHandler("onPlayerQuit", root, function()
    crimeTick[source] = nil
    cleanupSession(source)
end)

addEventHandler("onResourceStop", resourceRoot, function()
    for host in pairs(sessions) do
        cleanupSession(host)
    end
end)
