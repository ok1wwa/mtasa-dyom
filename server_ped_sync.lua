-- Actor synchronisation for solo and co-op missions.
--
-- MTA lets one player's game (the ped's "syncer") run each actor; the others only get its position, health and
-- weapon. This module decides, in one place, whose game runs each mission actor and what it fights:
--
--   1. Animation state: every animation the server puts on a ped or player is also stored on it ("dyom:anim"), so
--      a game that streams it in later (a partner arriving, a player rejoining) plays it too, from the right point.
--   2. Owner: the nearest mission player runs the actor; a player the actor is fighting close by is preferred, so
--      its shots are decided in that player's game. Owners change with a margin and a minimum time, and the new
--      owner gets the actor's AI state (route progress, alert, home spot) to continue where the old one stopped.
--      An actor no mission player is near is frozen (no one could simulate it properly) and woken on approach.
--   3. Targets: the server keeps a threat list per enemy (who shot it, who it saw, who is close) and publishes the
--      target ("dyom:target"); every player in the mission can draw an enemy's attention and damage it.

DyomPedSync = {}
local S = DyomPedSync

local OWNER_RANGE = 150        -- metres: farther players cannot run the actor (not streamed in their game)
local DORMANT_AT = 140         -- nobody this close: the actor is frozen
local WAKE_AT = 125
local SWITCH_MARGIN = 25       -- a new owner must be this much closer
local SWITCH_HOLD_MS = 3000    -- at least this long between owner changes
local TARGET_OWNER_RANGE = 50  -- the player being fought takes over the actor within this range

-------------------------------------------------------------------------------
-- 1. Animation state
-------------------------------------------------------------------------------
local rawSetPedAnimation = setPedAnimation
local animSerial = 0

function setPedAnimation(ped, ...)
    local ok = rawSetPedAnimation(ped, ...)
    if ok and isElement(ped) then
        local block, anim, time, loop, updatePosition, interruptable, freezeLast = ...
        if block and anim then
            animSerial = animSerial + 1
            setElementData(ped, "dyom:anim", {
                b = block, a = anim, t = tonumber(time) or -1,
                l = loop ~= false, u = updatePosition ~= false, i = interruptable ~= false, f = freezeLast ~= false,
                s = getTickCount(), n = animSerial,
            }, true, "deny")
        elseif getElementData(ped, "dyom:anim") then
            removeElementData(ped, "dyom:anim")
        end
    end
    return ok
end

-- a spawn or a death ends whatever animation was stored
local function clearAnim()
    if getElementData(source, "dyom:anim") then removeElementData(source, "dyom:anim") end
end
addEventHandler("onPlayerSpawn", root, clearAnim)
addEventHandler("onPlayerWasted", root, clearAnim)
addEventHandler("onPedWasted", root, clearAnim)

-- the games learn the server's clock once, to know how far into an animation they come in
addEvent("dyom:clockAsk", true)
addEventHandler("dyom:clockAsk", resourceRoot, function()
    if client then triggerClientEvent(client, "dyom:clock", resourceRoot, getTickCount()) end
end)

-------------------------------------------------------------------------------
-- helpers
-------------------------------------------------------------------------------
local function isLivingPlayer(p)
    return isElement(p) and getElementType(p) == "player" and not isPedDead(p) and getElementAlpha(p) > 0
        and not getElementData(p, "dyom:incapacitated")
end

local function isMissionPed(ped)
    return isElement(ped) and getElementType(ped) == "ped" and getElementDimension(ped) ~= 0
        and (getElementData(ped, "dyom:group") ~= false or getElementData(ped, "dyom:police") ~= false)
end

-- players of the mission whose dimension the ped is in, same interior (hidden ones too: cutscenes hide players)
local function participants(s, ped)
    local list = {}
    local int = getElementInterior(ped)
    local function add(p)
        if isElement(p) and not isPedDead(p) and getElementDimension(p) == s.dim and getElementInterior(p) == int then
            list[#list + 1] = p
        end
    end
    add(s.player)
    for _, p in ipairs(s.members or {}) do
        if not DyomCore.active or DyomCore.active(s, p) then add(p) end
    end
    return list
end

local function distance(a, b)
    local ax, ay, az = getElementPosition(a)
    local bx, by, bz = getElementPosition(b)
    return getDistanceBetweenPoints3D(ax, ay, az, bx, by, bz)
end

local function sessionOf(ped)
    local dim = getElementDimension(ped)
    for _, s in pairs(DyomCore.running or {}) do
        if s.dim == dim and not s.failed and not s.done then return s end
    end
end

-------------------------------------------------------------------------------
-- 3. Threat and targets
-------------------------------------------------------------------------------
local threat = setmetatable({}, {__mode = "k"})   -- [ped] = {[player] = value}

local function addThreat(ped, player, amount)
    if not isMissionPed(ped) or not isElement(player) or getElementType(player) ~= "player" then return end
    threat[ped] = threat[ped] or {}
    threat[ped][player] = math.min(400, (threat[ped][player] or 0) + amount)
end
S.addThreat = addThreat

-- the owner's game reports which players its actors can see: {ped, player, ped, player, ...}
addEvent("dyom:pedSaw", true)
addEventHandler("dyom:pedSaw", resourceRoot, function(list)
    if source ~= resourceRoot or not client or type(list) ~= "table" or #list > 120 then return end
    for i = 1, #list - 1, 2 do
        local ped, player = list[i], list[i + 1]
        if isMissionPed(ped) and getElementSyncer(ped) == client and isLivingPlayer(player) then addThreat(ped, player, 6) end
    end
end)

-- damage seen by the syncer (the relayed co-op hits add theirs in server_coop_combat.lua)
addEventHandler("onPedDamage", root, function(attacker, _, _, loss)
    if not isMissionPed(source) then return end
    local player = attacker
    if isElement(player) and getElementType(player) == "vehicle" then player = getVehicleController(player) end
    if isElement(player) and getElementType(player) == "player" then addThreat(source, player, 20 + (tonumber(loss) or 0) * 2) end
end)

-- Fair share: an enemy fights the players it has a reason to (seen, close by, shot at it: the threat list), and
-- among those it takes the one fewest of the mission's enemies are on, so with two players each draws about half.
-- It keeps a target at least FAIR_HOLD_MS (no flipping back and forth), then chooses again.
local targetSince = setmetatable({}, {__mode = "k"})
local FAIR_HOLD_MS = 6000

local function updateTarget(s, ped, players, load, eligible)
    threat[ped] = threat[ped] or {}
    local list = threat[ped]
    local current = getElementData(ped, "dyom:target")
    local ai = getElementData(ped, "dyom:ai")
    local radius = type(ai) == "table" and tonumber(ai.attackRadius) or 40
    local enemy = DyomOptions.enemy(getElementData(ped, "dyom:group")) or getElementData(ped, "dyom:police")
    local candidates = {}
    local currentOk = false
    for _, p in ipairs(players) do
        local d = distance(ped, p)
        local value = list[p] or 0
        -- close players cannot be ignored (they still have to be seen to be shot at)
        if enemy and d <= math.min(radius, 22) then value = value + 3 end
        list[p] = value > 0 and value or nil
        if value >= 4 and d <= math.max(radius * 1.5, 80) then
            candidates[#candidates + 1] = {p = p, threat = value, load = (load and load[p] or 0) - (p == current and 1 or 0)}
            if p == current then currentOk = true end
        end
    end
    local now = getTickCount()
    local best = nil
    if currentOk and now - (targetSince[ped] or 0) < FAIR_HOLD_MS then
        best = current
    else
        local pick
        for _, c in ipairs(candidates) do
            if not pick or c.load < pick.load or (c.load == pick.load and c.threat > pick.threat) then pick = c end
        end
        best = pick and pick.p or nil
    end
    if not enemy then best = nil end
    if best ~= current then targetSince[ped] = now end
    if best ~= current then
        if best then setElementData(ped, "dyom:target", best, true, "deny") else removeElementData(ped, "dyom:target") end
    end
    return best
end

-------------------------------------------------------------------------------
-- 2. Owners, AI state, dormancy
-------------------------------------------------------------------------------
local switchedAt = setmetatable({}, {__mode = "k"})
local dormant = setmetatable({}, {__mode = "k"})
local aiState = setmetatable({}, {__mode = "k"})    -- [ped] = last state reported by its owner

-- the owner's game reports its actors' AI state now and then: {ped, state, ped, state, ...}
addEvent("dyom:pedState", true)
addEventHandler("dyom:pedState", resourceRoot, function(list)
    if source ~= resourceRoot or not client or type(list) ~= "table" or #list > 120 then return end
    for i = 1, #list - 1, 2 do
        local ped, state = list[i], list[i + 1]
        if isMissionPed(ped) and getElementSyncer(ped) == client and type(state) == "table" then aiState[ped] = state end
    end
end)

local function giveTo(ped, player)
    if getElementSyncer(ped) == player then return end
    setElementSyncer(ped, player, true)
    switchedAt[ped] = getTickCount()
    if aiState[ped] then triggerClientEvent(player, "dyom:pedResume", resourceRoot, ped, aiState[ped]) end
end

-- the first owner: the mission player closest to where the actor appears (the host when nobody is close)
function S.initial(ped, s)
    local best, range = s.player, math.huge
    for _, p in ipairs(participants(s, ped)) do
        local d = distance(ped, p)
        if d < range then best, range = p, d end
    end
    if isElement(best) then
        setElementSyncer(ped, best, true)
        switchedAt[ped] = getTickCount()
    end
end

-- old clients still ask to hand an actor to the player it fights: only a hint now
addEvent("dyom:pedHandover", true)
addEventHandler("dyom:pedHandover", resourceRoot, function(ped, target)
    if source ~= resourceRoot or not client then return end
    if isMissionPed(ped) and getElementSyncer(ped) == client and isLivingPlayer(target) then addThreat(ped, target, 10) end
end)

local function sleep(ped)
    if dormant[ped] or getElementData(ped, "dyom:hold") or isElementFrozen(ped) then return end
    dormant[ped] = true
    setElementFrozen(ped, true)
end

local function wake(ped)
    if not dormant[ped] then return end
    dormant[ped] = nil
    if not getElementData(ped, "dyom:hold") then setElementFrozen(ped, false) end
end

local function updateOwner(s, ped, players, target, awake)
    local now = getTickCount()
    local current = getElementSyncer(ped)
    local currentRange = math.huge
    local valid = false
    for _, p in ipairs(players) do
        if p == current then valid = true; currentRange = distance(ped, p) end
    end
    local nearest, nearestRange = nil, math.huge
    for _, p in ipairs(players) do
        local d = distance(ped, p)
        if d < nearestRange then nearest, nearestRange = p, d end
    end
    -- nobody close enough to run it
    if awake then wake(ped) end
    if not nearest or nearestRange > DORMANT_AT then
        if not awake then sleep(ped) end
        if not nearest then return end
    end
    if nearestRange <= WAKE_AT then wake(ped) end
    if not valid or currentRange > OWNER_RANGE then
        return giveTo(ped, nearest)
    end
    if now - (switchedAt[ped] or 0) < SWITCH_HOLD_MS then return end
    -- the player it fights, when close: its shots at that player are decided in that player's own game
    if target and target ~= current and distance(ped, target) <= TARGET_OWNER_RANGE then
        return giveTo(ped, target)
    end
    if target == current and currentRange <= TARGET_OWNER_RANGE then return end
    if nearest ~= current and nearestRange + SWITCH_MARGIN < currentRange then giveTo(ped, nearest) end
end

setTimer(function()
    for _, s in pairs(DyomCore.running or {}) do
        if not s.failed and not s.done and s.dim then
            local peds = {}
            for _, ped in ipairs(getElementsByType("ped", resourceRoot)) do
                if getElementDimension(ped) == s.dim and isMissionPed(ped) and not isPedDead(ped) then peds[#peds + 1] = ped end
            end
            -- how many enemies go for each player right now (fair share, see updateTarget)
            local load, eligible = {}, 0
            local everyone = {s.player}
            for _, p in ipairs(s.members or {}) do everyone[#everyone + 1] = p end
            for _, p in ipairs(everyone) do
                if isLivingPlayer(p) and getElementDimension(p) == s.dim then eligible = eligible + 1; load[p] = 0 end
            end
            for _, ped in ipairs(peds) do
                local t = getElementData(ped, "dyom:target")
                if t and load[t] then load[t] = load[t] + 1 end
            end
            for _, ped in ipairs(peds) do
                do
                    local players = participants(s, ped)
                    local fighters = {}
                    for _, p in ipairs(players) do if isLivingPlayer(p) then fighters[#fighters + 1] = p end end
                    local previous = getElementData(ped, "dyom:target")
                    local target = updateTarget(s, ped, fighters, load, eligible)
                    if target ~= previous then
                        if previous and load[previous] then load[previous] = load[previous] - 1 end
                        if target and load[target] then load[target] = load[target] + 1 end
                    end
                    -- peds in vehicles go with their vehicle's syncer (server.lua); nothing sleeps during a cutscene
                    local o = s.m and s.m.objectives and s.m.objectives[s.idx]
                    local cutscene = o and (o.type == "cutscene" or o.type == "dialogue" or o.type == "phoneCall")
                    if not isPedInVehicle(ped) and not isElementAttached(ped) then
                        -- (players waiting hidden at the camera count: their game has the filmed place loaded)
                        updateOwner(s, ped, players, target, cutscene)
                    end
                end
            end
        end
    end
end, 500, 0)

addEventHandler("onPedWasted", root, function()
    if dormant[source] then dormant[source] = nil end
    if getElementData(source, "dyom:target") then removeElementData(source, "dyom:target") end
end)

-------------------------------------------------------------------------------
-- What actors do (client/ped_acts.lua): the owner's game sends it, the server passes it on to the other players
-- of the mission. Only for actors that game really runs.
-------------------------------------------------------------------------------
local actsAt = setmetatable({}, {__mode = "k"})
addEvent("dyom:pedActs", true)
addEventHandler("dyom:pedActs", resourceRoot, function(tick, list)
    local p = client
    if source ~= resourceRoot or not p or type(tick) ~= "number" or type(list) ~= "table" or #list > 96 then return end
    local now = getTickCount()
    if actsAt[p] and now - actsAt[p] < 60 then return end
    actsAt[p] = now
    local s
    for _, session in pairs(DyomCore.running or {}) do
        if session.player == p then s = session; break end
        for _, m in ipairs(session.members or {}) do if m == p then s = session; break end end
        if s then break end
    end
    if not s or s.failed or s.done then return end
    local verified = {}
    for i = 1, #list - 1, 2 do
        local ped, e = list[i], list[i + 1]
        if isMissionPed(ped) and type(e) == "table" and #e == 8 and getElementDimension(ped) == s.dim
            and getElementSyncer(ped) == p and not isPedDead(ped) then
            verified[#verified + 1] = ped
            verified[#verified + 1] = e
        end
    end
    if #verified == 0 then return end
    local recipients = {}
    local everyone = {s.player}
    for _, m in ipairs(s.members or {}) do everyone[#everyone + 1] = m end
    for _, other in ipairs(everyone) do
        if isElement(other) and other ~= p and getElementDimension(other) == s.dim then recipients[#recipients + 1] = other end
    end
    if #recipients > 0 then triggerClientEvent(recipients, "dyom:pedActs", resourceRoot, p, tick, verified) end
end)

-------------------------------------------------------------------------------
-- Faster ped sync (fewer slides and snaps for the players who do not run an actor). Needs the right to change the
-- server setting; otherwise set ped_sync_interval in mtaserver.conf.
-------------------------------------------------------------------------------
addEventHandler("onResourceStart", resourceRoot, function()
    local current = tonumber(getServerConfigSetting("ped_sync_interval"))
    if current and current <= 150 then return end
    if hasObjectPermissionTo(getThisResource(), "function.setServerConfigSetting", false)
        and setServerConfigSetting("ped_sync_interval", "150", false) then
        outputServerLog("[DYOM] ped_sync_interval set to 150 ms for smoother actors")
    else
        outputServerLog(("[DYOM] ped_sync_interval is %s ms; set it to 150 in mtaserver.conf (or allow function.setServerConfigSetting) for smoother actors in co-op"):format(tostring(current)))
    end
end)
