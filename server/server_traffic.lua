-- Server-side Traffic Controller for DYOM MTA
-- Bridges with CrystalMV's npchlc_traffic (when running) AND manages
-- dimension-isolated server-side traffic in private mission dimensions (100+)
-- using client-validated open-ground/road spawns + built-in traffic AI.

local T = DyomTraffic
local rawTriggerClient = T._rawTriggerClientEvent or triggerClientEvent

local sessions = {}        -- [host] = traffic session state
local savedGlobalDensity = nil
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

-- Traffic is simulated only where the host has the world loaded.
local function trafficPlayers(s)
    if isLivingPlayer(s.host) and getElementInterior(s.host) == 0
        and (not s.dim or getElementDimension(s.host) == s.dim) then
        local players = {s.host}
        for _,p in ipairs(s.members) do
            if p ~= s.host and isLivingPlayer(p) and getElementInterior(p)==0
                and getElementDimension(p)==s.dim then players[#players+1]=p end
        end
        return players
    end
    return {}
end

local function nearAnyone(players, x, y, z, radius)
    for _, player in ipairs(players) do
        local px, py, pz = getElementPosition(player)
        if getDistanceBetweenPoints3D(px, py, pz, x, y, z) <= radius then return true end
    end
    return false
end

local function randomChoice(list)
    return list[math.random(1, #list)]
end

-------------------------------------------------------------------------------
-- Bridge to CrystalMV's npchlc_traffic resource (if running on server)
-------------------------------------------------------------------------------
local function getTrafficResource()
    local res = getResourceFromName("npchlc_traffic")
    if res and getResourceState(res) == "running" then return res end
    return nil
end

local function syncExternalTrafficResource()
    local res = getTrafficResource()
    if not res then return end

    local anyEnabled,anyMission = false,false
    local maxCar, maxPed = 0, 0
    for _, s in pairs(sessions) do
        if not s.preview then anyMission=true end
        if s.enabled and not s.preview then
            anyEnabled = true
            if s.carDensity > maxCar then maxCar = s.carDensity end
            if s.pedDensity > maxPed then maxPed = s.pedDensity end
        end
    end

    if anyEnabled then
        if not savedGlobalDensity then
            local okC, curC = pcall(call, res, "getTrafficDensity", "cars")
            local okP, curP = pcall(call, res, "getTrafficDensity", "peds")
            savedGlobalDensity = {
                cars = okC and tonumber(curC) or 1.0,
                peds = okP and tonumber(curP) or 1.0,
            }
        end
        pcall(call, res, "setTrafficDensity", "cars", maxCar)
        pcall(call, res, "setTrafficDensity", "peds", maxPed)
    elseif anyMission then
        if not savedGlobalDensity then
            local okC, curC = pcall(call, res, "getTrafficDensity", "cars")
            local okP, curP = pcall(call, res, "getTrafficDensity", "peds")
            savedGlobalDensity = {
                cars = okC and tonumber(curC) or 1.0,
                peds = okP and tonumber(curP) or 1.0,
            }
        end
        pcall(call, res, "setTrafficDensity", "cars", 0)
        pcall(call, res, "setTrafficDensity", "peds", 0)
    elseif savedGlobalDensity then
        pcall(call, res, "setTrafficDensity", "cars", savedGlobalDensity.cars)
        pcall(call, res, "setTrafficDensity", "peds", savedGlobalDensity.peds)
        savedGlobalDensity = nil
    end
end

-------------------------------------------------------------------------------
-- Dimension-isolated server-side traffic (works in private DYOM dimensions 100+)
-------------------------------------------------------------------------------
local function destroyTrafficUnit(unit)
    if not unit then return end
    if isElement(unit.ped) then destroyElement(unit.ped) end
    if isElement(unit.vehicle) then destroyElement(unit.vehicle) end
end

local function clearUnits(units)
    for i = #units, 1, -1 do
        destroyTrafficUnit(units[i])
        units[i] = nil
    end
end

-- Send one shared flyover per mission. Clients interpolate it without
-- streaming a distant empty vehicle or assigning a physics syncer.
local aircraft = {511,519,553,577}
local function clearFlight(s)
    if not s.flight then return end
    s.flight,s.nextFlight=nil,nil
    local audience={}
    if isElement(s.host) then audience[1]=s.host end
    for _,p in ipairs(s.members) do
        if isElement(p) then audience[#audience+1]=p end
    end
    if #audience>0 then rawTriggerClient(audience,"dyom:flight",resourceRoot,false) end
end

local function flyover(s,players,now)
    if s.preview or s.carDensity<=0 or (s.nextFlight and now<s.nextFlight) then return end
    local x,y,z=getElementPosition(s.host)
    local heading=math.random(0,359)
    local offset=math.random(-70,70)
    local angle=math.rad(heading)
    s.flight={model=randomChoice(aircraft),dim=s.dim,heading=heading,
        x=x+math.cos(angle)*offset,y=y+math.sin(angle)*offset,z=math.max(190,z+145),
        duration=math.random(19,26)*1000}
    s.departure=now
    s.nextFlight=now+s.flight.duration+math.random(20,45)*1000
    rawTriggerClient(players,"dyom:flight",resourceRoot,s.flight,0)
end

local function clearSessionTraffic(s)
    clearFlight(s)
    clearUnits(s.vehicles)
    clearUnits(s.peds)
end

local function spawnTrafficCarAt(s, target, sx, sy, sz, rot, curNode, nextNode, lane)
    if not isElement(target) or not s.dim or getElementInterior(target) ~= 0 then return nil end

    local veh = createVehicle(randomChoice(T.CAR_MODELS), sx, sy, sz + 0.65, 0, 0, rot)
    if not veh then return nil end
    setElementInterior(veh, 0)
    setElementDimension(veh, s.dim)
    setVehicleEngineState(veh, true)
    setElementSyncer(veh, s.host, true)

    local ped = createPed(randomChoice(T.PED_SKINS), sx, sy, sz + 1.4, rot)
    if not ped then
        destroyElement(veh)
        return nil
    end
    setElementInterior(ped, 0)
    setElementDimension(ped, s.dim)
    setElementSyncer(ped, s.host, true)
    warpPedIntoVehicle(ped, veh, 0)

    local cruiseSpeed = math.random(36, 52)
    DyomData.set(ped, "dyom:traffic", { kind = "driver", speed = cruiseSpeed, heading = rot, curNode = curNode, nextNode = nextNode, lane = lane, riot = s.riot or nil })
    -- roll off at a gentle pace along the lane instead of starting from a dead stop
    local hr = math.rad(rot)
    setElementVelocity(veh, -math.sin(hr) * 0.08, math.cos(hr) * 0.08, 0)
    DyomData.set(veh, "dyom:traffic", true)

    return { vehicle = veh, ped = ped }
end

-- Riot mode: what a pedestrian does in it. Fighters may carry a melee weapon.
local function riotRole(s, ped)
    if not s.riot then return nil end
    if math.random() >= T.RIOT.fighters then return "run" end
    if math.random() < T.RIOT.armed then giveWeapon(ped, randomChoice(T.RIOT.weapons), 1, true) end
    return "fight"
end

local function maxPedsOf(s)
    local count = math.floor(clamp(s.pedDensity, 0, 2.0) * 10 + 0.5)
    if not s.riot then return count end
    return math.max(count, math.min(T.RIOT.maxPeds, count * T.RIOT.pedFactor))
end

-- riot mode began or ended: the people and drivers already there join in or calm down
local function updateRiot(s)
    for _, list in ipairs({ s.vehicles, s.peds }) do
        for _, u in ipairs(list) do
            local info = isElement(u.ped) and getElementData(u.ped, "dyom:traffic")
            if type(info) == "table" and not isPedDead(u.ped) then
                local copy = {}
                for key, value in pairs(info) do copy[key] = value end
                if info.kind == "driver" then copy.riot = s.riot or nil
                else
                    takeAllWeapons(u.ped)
                    copy.riot = riotRole(s, u.ped)
                end
                DyomData.set(u.ped, "dyom:traffic", copy)
            end
        end
    end
end

local function spawnTrafficPedAt(s, target, sx, sy, sz, rot, curNode, nextNode)
    if not isElement(target) or not s.dim or getElementInterior(target) ~= 0 then return nil end

    local ped = createPed(randomChoice(T.PED_SKINS), sx, sy, sz + 1.0, rot)
    if not ped then return nil end
    setElementInterior(ped, 0)
    setElementDimension(ped, s.dim)
    setElementSyncer(ped, s.host, true)
    DyomData.set(ped, "dyom:traffic", { kind = "ped", heading = rot, curNode = curNode, nextNode = nextNode, riot = riotRole(s, ped) })

    return { ped = ped }
end

local function requestClientSpawn(s, kind, player)
    player = player or s.host
    if not isElement(player) or not s.dim or getElementInterior(player) ~= 0 then return end
    spawnReqId = spawnReqId + 1
    pendingSpawns[spawnReqId] = {
        session = s, host = s.host,
        player = player,
        kind = kind,
        expires = getTickCount() + 3000,
    }
    -- the spawn point is found around this player, whose game then drives the new traffic
    rawTriggerClient(player, "dyom:trafficFindSpawn", resourceRoot, spawnReqId, kind)
end

addEvent("dyom:trafficSpawnPoint", true)
DyomGame.on("dyom:trafficSpawnPoint", resourceRoot, function(reqId, sx, sy, sz, rot, curNode, nextNode, lane)
    if source ~= resourceRoot or not client then return end
    local req = pendingSpawns[reqId]
    if not req or (req.player or req.host) ~= client then return end
    pendingSpawns[reqId] = nil

    local s = sessions[req.host]
    if not s or req.session ~= s or s.testDisabled or not s.enabled or not s.dim or getTickCount() > req.expires then return end
    if client ~= s.host or #trafficPlayers(s)==0 then return end
    sx, sy, sz, rot = tonumber(sx), tonumber(sy), tonumber(sz), tonumber(rot) or 0
    if not (sx and sy and sz) or not T.isSpawnAllowed(sx, sy, sz) then return end

    if req.kind == "vehicle" then
        local maxCars = math.floor(clamp(s.carDensity, 0, 2.0) * 8 + 0.5)
        if #s.vehicles < maxCars then
            local u = spawnTrafficCarAt(s, client, sx, sy, sz, rot, tonumber(curNode), tonumber(nextNode), tonumber(lane) or 0)
            if u then s.vehicles[#s.vehicles + 1] = u end
        end
    elseif req.kind == "ped" then
        if #s.peds < maxPedsOf(s) then
            local u = spawnTrafficPedAt(s, client, sx, sy, sz, rot, tonumber(curNode), tonumber(nextNode))
            if u then s.peds[#s.peds + 1] = u end
        end
    end
end)

-- the syncing client gives up on a wedged / flipped / lost traffic car
addEvent("dyom:trafficGone", true)
DyomGame.on("dyom:trafficGone", resourceRoot, function(ped, veh)
    if source ~= resourceRoot or not client then return end
    local s = sessions[client]
    if not s then return end
    for i = #s.vehicles, 1, -1 do
        local u = s.vehicles[i]
        if u.ped == ped and u.vehicle == veh and isElement(veh) then
            local x,y,z = getElementPosition(veh)
            local players = trafficPlayers(s)
            if #players == 0 or nearAnyone(players,x,y,z,70) then return end
            for _,occupant in pairs(getVehicleOccupants(veh) or {}) do
                if getElementType(occupant) == "player" then return end
            end
            destroyTrafficUnit(u)
            table.remove(s.vehicles, i)
            return
        end
    end
end)

setTimer(function()
    local now = getTickCount()
    for id, req in pairs(pendingSpawns) do
        if now > req.expires then pendingSpawns[id] = nil end
    end

    for host, s in pairs(sessions) do
        if not isElement(host) then
            clearSessionTraffic(s)
            sessions[host] = nil
            syncExternalTrafficResource()
        elseif s.enabled and not s.testDisabled and s.dim then
            local players = trafficPlayers(s)
            if #players > 0 then
                flyover(s,players,now)
                -- Prune traffic that is far from every player, or destroyed
                for i = #s.vehicles, 1, -1 do
                    local u = s.vehicles[i]
                    local alive = isElement(u.vehicle) and not isVehicleBlown(u.vehicle)
                    local tooFar = false
                    if alive then
                        local vx, vy, vz = getElementPosition(u.vehicle)
                        tooFar = not nearAnyone(players, vx, vy, vz, 175)
                    end
                    if not alive or tooFar then
                        destroyTrafficUnit(u)
                        table.remove(s.vehicles, i)
                    end
                end

                for i = #s.peds, 1, -1 do
                    local u = s.peds[i]
                    local alive = isElement(u.ped) and not isPedDead(u.ped)
                    if s.riot and isElement(u.ped) and not alive then
                        -- a riot leaves its victims lying for a while
                        u.deadAt = u.deadAt or now
                        alive = now - u.deadAt < T.RIOT.corpseMs
                    end
                    local tooFar = false
                    if alive then
                        local fx, fy, fz = getElementPosition(u.ped)
                        tooFar = not nearAnyone(players, fx, fy, fz, 120)
                    end
                    if not alive or tooFar then
                        destroyTrafficUnit(u)
                        table.remove(s.peds, i)
                    end
                end

                local maxCars = math.floor(clamp(s.carDensity, 0, 2.0) * 8 + 0.5)
                local maxPeds = maxPedsOf(s)

                if #s.vehicles < maxCars and (now - (s.lastCarAt or 0)) >= 900 then
                    s.lastCarAt = now
                    requestClientSpawn(s, "vehicle", s.host)
                end

                if #s.peds < maxPeds and (now - (s.lastPedAt or 0)) >= 800 then
                    s.lastPedAt = now
                    requestClientSpawn(s, "ped", s.host)
                end
            end
        end
    end
end, 900, 0)

-------------------------------------------------------------------------------
local function extractHost(sendTo)
    if isElement(sendTo) and getElementType(sendTo) == "player" then return sendTo end
    if type(sendTo) == "table" and isElement(sendTo[1]) then return sendTo[1] end
    return nil
end

local function cleanupSession(host)
    local s = sessions[host]
    if not s then return end
    sessions[host] = nil
    if isElement(host) then removeElementData(host,"dyom:trafficHost") end
    clearSessionTraffic(s)
    if not s.preview then syncExternalTrafficResource() end
end

-- Keep the optional editor preview local to its dimension. Never adjust the
-- external traffic resource's server-wide density from a developer control.
function T.editorPreview(host,enabled)
    if sessions[host] and sessions[host].preview then cleanupSession(host) end
    if not enabled or sessions[host] then return end
    sessions[host]={host=host,members={},dim=getElementDimension(host),preview=true,
        enabled=true,carDensity=1,pedDensity=0.5,vehicles={},peds={}}
    setElementData(host,"dyom:trafficHost",true,false,"deny")
end

function T.testEnabled(host,enabled)
    local s=sessions[host]
    if not s then return end
    s.testDisabled=not enabled
    if not enabled then clearSessionTraffic(s) end
end

-- The traffic a mission should have at objective `idx`: the last "Set traffic" objective at or before it (Legacy
-- DYOM's "peds / cars behaviour" objectives become these), or normal traffic if there is none. Traffic used to
-- change only when such an objective was reached, so a run restarted from a later checkpoint (or anything that
-- jumped past it) kept the traffic on, and cars appeared in a mission whose author had switched them off.
function T.trafficStateAt(m, idx)
    local enabled, cars, peds = true, 1.0, 0.5
    local list = m and m.objectives
    if type(list) == "table" then
        for i = 1, math.min(tonumber(idx) or 0, #list) do
            local o = list[i]
            if type(o) == "table" and o.type == "setTraffic" then
                enabled = o.trafficEnabled ~= false
                cars = clamp(tonumber(o.carDensity) or 1.0, 0.0, 2.0)
                peds = clamp(tonumber(o.pedDensity) or 0.5, 0.0, 2.0)
            end
        end
    end
    return enabled, cars, peds
end

-- riot mode at objective `idx`: the mission's setting, then the last objective that changed it
function T.riotStateAt(m, idx)
    local riot = type(m) == "table" and m.riotMode == true
    local list = m and m.objectives
    if type(list) == "table" then
        for i = 1, math.min(tonumber(idx) or 0, #list) do
            local o = list[i]
            if type(o) == "table" then
                if o.type == "setRiot" then riot = o.riotEnabled ~= false
                elseif o.type == "setTraffic" and (o.riot == "on" or o.riot == "off") then riot = o.riot == "on" end
            end
        end
    end
    return riot
end

local function applyTrafficState(s, idx)
    local riot = T.riotStateAt(s.m, idx)
    if riot ~= (s.riot == true) then
        s.riot = riot or nil
        updateRiot(s)
    end
    local enabled, cars, peds = T.trafficStateAt(s.m, idx)
    if s.enabled == enabled and s.carDensity == cars and s.pedDensity == peds then return end
    s.enabled, s.carDensity, s.pedDensity = enabled, cars, peds
    if not enabled or cars == 0 then
        clearUnits(s.vehicles)
        clearFlight(s)
    end
    if not enabled or peds == 0 then clearUnits(s.peds) end
    syncExternalTrafficResource()
end
T._applyTrafficState = applyTrafficState

T._onServerBroadcast = function(sendTo, eventName, _, a1, a2, a3)
    if eventName == "dyom:started" then
        local host = isElement(a1) and a1 or extractHost(sendTo)
        if not host then return end
        cleanupSession(host)

        local run = DyomCore.running[host]
        if not run then return end

        setElementData(host,"dyom:trafficHost",true,false,"deny")
        sessions[host] = {
            host = host,
            members = type(a2) == "table" and a2 or {},
            dim = nil,
            run = run,
            m = run.m,
            enabled = true,
            carDensity = 1.0,
            pedDensity = 0.5,
            vehicles = {},
            peds = {},
        }
        syncExternalTrafficResource()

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
        -- every objective (a retry from a checkpoint too): the traffic the mission has set by now
        if idx then applyTrafficState(s, idx) end
        local o = idx and s.m and s.m.objectives and s.m.objectives[idx]
        if not o or not T.OBJECTIVE_TYPES[o.type] then return end

        if s.run.idx==idx then DyomCore.finishStage(s.run,idx,150) end

    elseif eventName == "dyom:partnerJoined" then
        local s=sessions[extractHost(sendTo)]
        if s and s.flight and isElement(a1) then
            local elapsed=getTickCount()-s.departure
            if elapsed>=0 and elapsed<s.flight.duration then
                rawTriggerClient(a1,"dyom:flight",resourceRoot,s.flight,elapsed)
            end
        end
    elseif eventName == "dyom:banner" then
        local s=sessions[extractHost(sendTo)]
        if s then s.testDisabled=true; clearFlight(s) end
    elseif eventName == "dyom:ended" then
        local host = extractHost(sendTo)
        if host then cleanupSession(host) end
    end
end

addEventHandler("onPlayerQuit", root, function()
    cleanupSession(source)
end)

addEventHandler("onResourceStop", resourceRoot, function()
    for host in pairs(sessions) do
        cleanupSession(host)
    end
end)
