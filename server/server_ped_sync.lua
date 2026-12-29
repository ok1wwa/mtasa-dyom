-- Actor synchronisation for solo and co-op missions.
--
-- MTA lets one player's game (the ped's "syncer") run each actor; the others only get its position, health and
-- weapon. This module decides, in one place, whose game runs each mission actor and what it fights:
--
--   1. Animation state: every animation the server puts on a ped or player is also stored on it ("dyom:anim"), so
--      a game that streams it in later (a partner arriving, a player rejoining) plays it too, from the right point.
--   2. The host owns mission AI even when another participant is closer or draws fire.
--   3. Targets: the server keeps a threat list per enemy (who shot it, who it saw, who is close) and publishes the
--      target ("dyom:target"); every player in the mission can draw an enemy's attention and damage it.

DyomPedSync = {}
local S = DyomPedSync

local DORMANT_AT = 140         -- nobody this close: the actor is frozen
local WAKE_AT = 125
-------------------------------------------------------------------------------
-- 1. Animation state
-------------------------------------------------------------------------------
local rawSetPedAnimation = setPedAnimation
local animSerial = 0

local function playAnimation(ped, exitOffset, ...)
    local first = ...
    local ok
    if type(first) == "string" and first:sub(1, 4) == "ifp:" then
        -- the mission's own animation file (client/ifp.lua): only the games know it, they play it from the data
        -- below; whatever GTA animation was on stops first
        ok = isElement(ped) and not isPedDead(ped)
        if ok then rawSetPedAnimation(ped) end
    else
        ok = rawSetPedAnimation(ped, ...)
    end
    if ok and isElement(ped) then
        local block, anim, time, loop, updatePosition, interruptable, freezeLast = ...
        if block and anim then
            animSerial = animSerial + 1
            DyomData.set(ped, "dyom:anim", {
                b = block, a = anim, t = tonumber(time) or -1,
                l = loop ~= false, u = updatePosition ~= false, i = interruptable ~= false, f = freezeLast ~= false,
                s = getTickCount(), n = animSerial, exitOffset = exitOffset,
            })
        elseif getElementData(ped, "dyom:anim") then
            DyomData.remove(ped, "dyom:anim")
        end
    end
    return ok
end

function setPedAnimation(ped, ...)
    return playAnimation(ped,nil,...)
end

-- a spawn or a death ends whatever animation was stored
local function clearAnim()
    if getElementData(source, "dyom:anim") then DyomData.remove(source, "dyom:anim") end
end
addEventHandler("onPlayerSpawn", root, clearAnim)
addEventHandler("onPlayerWasted", root, clearAnim)
addEventHandler("onPedWasted", root, clearAnim)

-- the games learn the server's clock once, to know how far into an animation they come in
addEvent("dyom:clockAsk", true)
DyomGame.on("dyom:clockAsk", resourceRoot, function()
    if client then triggerClientEvent(client, "dyom:clock", resourceRoot, getTickCount()) end
end)

-------------------------------------------------------------------------------
-- helpers
-------------------------------------------------------------------------------
local function isLivingPlayer(p)
    return isElement(p) and getElementType(p) == "player" and not isPedDead(p) and getElementAlpha(p) > 0
        and not getElementData(p, "dyom:incapacitated") and not getElementData(p, "dyom:parked")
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

-- traffic pedestrians and traffic drivers (server_traffic.lua)
local function isTrafficPed(ped)
    local traffic = isElement(ped) and getElementType(ped) == "ped" and getElementData(ped, "dyom:traffic")
    return type(traffic) == "table"
end
S.isTrafficPed = isTrafficPed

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
DyomGame.on("dyom:pedSaw", resourceRoot, function(list)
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
    -- a cone-of-vision enemy that has not noticed anyone yet only learns of a player by seeing them (its game
    -- reports sightings, see client/actors.lua), not by the player being close: through a wall, or behind it, it
    -- was handed the player as its target and turned and fired at once
    local unaware = type(ai) == "table" and ai.sightMode == "cone" and not (s.alerted and s.alerted[ped])
    for _, p in ipairs(players) do
        local d = distance(ped, p)
        local value = list[p] or 0
        -- close players cannot be ignored (they still have to be seen to be shot at)
        if enemy and not unaware and d <= math.min(radius, 22) then value = value + 3 end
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
    if getElementData(ped, "dyom:police") then
        for _, p in ipairs(players) do
            if p == s.player and distance(ped,p) <= 120 then best = p; break end
        end
    end
    if not enemy then best = nil end
    if best ~= current then targetSince[ped] = now end
    if best ~= current then
        if best then DyomData.set(ped, "dyom:target", best) else DyomData.remove(ped, "dyom:target") end
    end
    return best
end

-------------------------------------------------------------------------------
-- 2. Owners, AI state, dormancy
-------------------------------------------------------------------------------
local dormant = setmetatable({}, {__mode = "k"})

function S.initial(ped, s)
    if isElement(s.player) then
        setElementSyncer(ped, s.player, true)
    end
end

-- Polled by the board objective, ally followers and Legacy. The caller still
-- validates the seat and commits the warp. No delayed callback can seat a stale actor.
local boarding = setmetatable({}, {__mode="k"})
-- Each new use of a door supersedes any delayed close for that same door.
local doors = setmetatable({}, {__mode="k"})
local exiting = setmetatable({}, {__mode="k"})

local function openDoor(car,seat,duration)
    local door = seat+2
    if getVehicleDoorState(car,door) == 4 then return end
    doors[car] = doors[car] or {}
    local token = {}
    doors[car][door] = token
    if (getVehicleDoorOpenRatio(car,door) or 0) < 0.8 then
        setVehicleDoorOpenRatio(car,door,0.8,duration or 220)
    end
    return token
end

local function shutDoor(car,seat,token)
    local door = seat+2
    if not token or not isElement(car) or doors[car][door] ~= token then return end
    if getVehicleDoorState(car,door) == 4 then doors[car][door] = nil; return end
    setVehicleDoorOpenRatio(car,door,0,260)
    -- GTA can leave a swung door unlatched. Preserve any panel damage.
    setTimer(function()
        if not isElement(car) or doors[car][door] ~= token then return end
        doors[car][door] = nil
        local state = getVehicleDoorState(car,door)
        if state == 1 or state == 3 then setVehicleDoorState(car,door,state-1) end
    end,300,1)
end

local function ownsClip(ped,serial)
    local anim = isElement(ped) and getElementData(ped,"dyom:anim")
    return anim and anim.n == serial
end

function S.isExiting(ped)
    return exiting[ped] and ownsClip(ped,exiting[ped])
end

local function closeDoor(ped,car,seat,token,inside)
    if not token or not isElement(car) or doors[car][seat+2] ~= token then return end
    local clip = (inside and "CAR_closedoor_" or "CAR_close_") .. (seat%2==0 and "LHS" or "RHS")
    -- Some seated tasks reject animations. Always close the physical door.
    if playAnimation(ped,not inside and {0,0} or nil,"ped",clip,550,false,false,false,false) then
        local serial = animSerial
        if not inside then exiting[ped] = serial end
        setTimer(function()
            if ownsClip(ped,serial) then setPedAnimation(ped) end
            if exiting[ped] == serial then exiting[ped] = nil end
        end,550,1)
    end
    setTimer(function() shutDoor(car,seat,token) end,180,1)
end

function S.boardActor(ped,car,seat)
    local state = boarding[ped]
    boarding[ped] = nil
    if state and ownsClip(ped,state.serial) then setPedAnimation(ped) end
    local ok = warpPedIntoVehicle(ped,car,seat)
    if state then
        if ok and state.car == car and state.seat == seat then
            closeDoor(ped,car,seat,state.token,true)
        else
            shutDoor(state.car,state.seat,state.token)
        end
    end
    return ok
end

function S.cancelBoard(ped)
    local state = boarding[ped]
    boarding[ped] = nil
    if state then shutDoor(state.car,state.seat,state.token) end
    local anim = state and isElement(ped) and getElementData(ped,"dyom:anim")
    if anim and anim.n == state.serial then setPedAnimation(ped) end
end

function S.atDoor(ped,car,seat)
    -- An actor that has begun climbing in (or opening the door) is not stopped any more: once the clip has
    -- played out it is put in the seat, also when the car has moved off meanwhile. (Cancelling it there left
    -- the actor in the sitting pose on the road.)
    local state = boarding[ped]
    if state and state.car == car and state.seat == seat and state.serial and ownsClip(ped,state.serial)
        and isElement(car) and not isVehicleBlown(car) then return true end
    local vx,vy,vz = getElementVelocity(car)
    local near
    if getVehicleType(car) == "Automobile" and seat <= 3 then
        local m = getElementMatrix(car)
        if not m then S.cancelBoard(ped); return false end
        local x,y,z = getElementPosition(ped)
        local ox,oy = DyomDoors.offset(seat,"Automobile")
        local tx,ty,tz = DyomDoors.toWorld(m,ox,oy)
        local side = DyomDoors.side(seat,"Automobile")
        local lateral = ((x-tx)*m[1][1]+(y-ty)*m[1][2])*side
        local along = (x-tx)*m[2][1]+(y-ty)*m[2][2]
        -- Allow wider bodywork, but never start from the adjacent row.
        local state = boarding[ped]
        -- Only a passenger already entering this seat can move inside the sill.
        local entering = state and state.car == car and state.seat == seat and not state.opening
        near = lateral >= (entering and -1.30 or -0.65) and lateral <= 1.25 and math.abs(along) <= 0.55 and math.abs(z-tz) < 1.5
    else
        near = distance(ped,car) <= 3
    end
    if not near or vx*vx+vy*vy+vz*vz > 0.045^2 then
        S.cancelBoard(ped)
        return false
    end
    return true
end

-- Followers wait in the seat while the door swings out. The normal exit
-- takes ownership of that door once the passenger has been placed.
function S.preparePassengerExit(car,seat)
    if getVehicleType(car) ~= "Automobile" or seat > 3 or isVehicleBlown(car)
        or (getVehicleDoorOpenRatio(car,seat+2) or 0) >= 0.8 then return end
    local token = openDoor(car,seat,350)
    if token then return function() shutDoor(car,seat,token) end end
end

function S.animateExit(ped,car,seat)
    if getVehicleType(car) ~= "Automobile" or seat > 3 then return end
    local token = openDoor(car,seat)
    local clip = seat%2==0 and "CAR_getout_LHS" or "CAR_getout_RHS"
    -- The actor already stands at the safe exit spot. Start its visual
    -- pose inside the car, using the actual exit side if a wall blocked it.
    local offset = {0,0}
    local m = getElementMatrix(car)
    if m then
        local x,y = getElementPosition(ped)
        local across = (x-m[4][1])*m[1][1]+(y-m[4][2])*m[1][2]
        local inward = math.min(1.4,math.max(0,math.abs(across)-0.48)) * (across<0 and 1 or -1)
        offset = {inward*m[1][1],inward*m[1][2],car=car,seat=seat,side=across<0 and -1 or 1}
    end
    if not playAnimation(ped,offset,"ped",clip,850,false,false,false,true,60) then
        shutDoor(car,seat,token)
        return
    end
    local serial = animSerial
    exiting[ped] = serial
    setTimer(function()
        if exiting[ped] == serial then exiting[ped] = nil end
        if not ownsClip(ped,serial) then return shutDoor(car,seat,token) end
        setPedAnimation(ped)
        if isPedDead(ped) or getPedOccupiedVehicle(ped) or not isElement(car) or distance(ped,car)>4 then
            shutDoor(car,seat,token)
        else
            closeDoor(ped,car,seat,token,false)
        end
    end,850,1)
end

local OPEN_MS, ENTER_MS = 500, 850

local function startEntry(ped,state,now)
    state.opening = false
    state.start = now
    if not setPedAnimation(ped,"ped","CAR_getin_"..state.side,ENTER_MS,false,false,false,true,100) then
        return true
    end
    state.serial = animSerial
    return false
end

function S.readyToBoard(ped, car, seat)
    if getVehicleType(car) ~= "Automobile" or seat > 3 then return true end
    local now = getTickCount()
    local state = boarding[ped]
    if state and state.car == car and state.seat == seat then
        if not ownsClip(ped,state.serial) then
            S.cancelBoard(ped)
            return false
        end
        -- Poll intervals vary by mission. Count entry from the actual clip
        -- change and hold its last frame until boardActor commits the seat.
        if not state.opening then return now-state.start >= ENTER_MS end
        if now-state.start < OPEN_MS then return false end
        -- the car moved off while the door opened: no climbing in on the road, straight to the seat
        local vx,vy,vz = getElementVelocity(car)
        if vx*vx+vy*vy+vz*vz > 0.045^2 or distance(ped,car) > 4 then return true end
        return startEntry(ped,state,now)
    end
    if state then S.cancelBoard(ped) end
    local _,_,heading = getElementRotation(car)
    setElementRotation(ped,0,0,heading,"default",true)
    local entry = {car=car,seat=seat,start=now,side=seat%2==0 and "LHS" or "RHS"}
    boarding[ped] = entry
    setTimer(function() if boarding[ped] == entry then S.cancelBoard(ped) end end,3000,1)
    local closed = getVehicleDoorState(car,seat+2) ~= 4 and (getVehicleDoorOpenRatio(car,seat+2) or 0) < 0.8
    if closed then
        entry.opening = setPedAnimation(ped,"ped","CAR_open_"..entry.side,OPEN_MS,false,false,false,true,100)
        if entry.opening then entry.serial = animSerial end
    end
    entry.token = openDoor(car,seat,OPEN_MS-50)
    if entry.opening then return false end
    return startEntry(ped,entry,now)
end

-- old clients still ask to hand an actor to the player it fights: only a hint now
addEvent("dyom:pedHandover", true)
DyomGame.on("dyom:pedHandover", resourceRoot, function(ped, target)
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

-- The host's game runs every actor, traffic pedestrian and the cars they drive, wherever the other players are.
-- setElementSyncer's third argument asks MTA to keep that choice; a server too old for it still hands an element
-- to the nearest player (or none) when the host is over 100 m away. Each hand-over moves the element back to the
-- last position the server had, a visible jump, so a hand-over to anyone else is undone at once.
local function hostOwned(element)
    local kind = getElementType(element)
    if kind == "ped" then return isMissionPed(element) or isTrafficPed(element) end
    if kind ~= "vehicle" then return false end
    local driver = getVehicleController(element)
    if isElement(driver) and getElementType(driver) == "player" then return false end
    local seated = getVehicleOccupant(element, 0)
    if isElement(seated) and getElementType(seated) == "player" then return false end
    if getElementData(element, "dyom:traffic") then return true end
    return isElement(driver) and (isMissionPed(driver) or isTrafficPed(driver))
end
S.hostOwned = hostOwned

addEventHandler("onElementStartSync", root, function(syncer)
    local kind = getElementType(source)
    if kind ~= "ped" and kind ~= "vehicle" then return end
    local s = sessionOf(source)
    if not s or not isElement(s.player) or syncer == s.player then return end
    if getElementDimension(s.player) ~= s.dim or not hostOwned(source) then return end
    setElementSyncer(source, s.player, true)
end)

-- A player at the wheel of a mission car: the car is theirs. A kept ("persistent") syncer is never changed by MTA,
-- not even for the car's own driver, so a car an actor had driven (kept for the host) stayed with the host's game
-- when a partner drove it: both games sent where they thought the car was, and the other players saw it fly off
-- somewhere else. The driver gets the car, and MTA's usual choice (the last driver) resumes when they get out.
local function giveToDriver(vehicle, player)
    if not isElement(vehicle) or not isElement(player) or getElementType(player) ~= "player" then return end
    if not sessionOf(vehicle) then return end
    setElementSyncer(vehicle, player, false)
end
addEventHandler("onVehicleEnter", root, function(player, seat)
    if seat == 0 then giveToDriver(source, player) end
end)
S.giveToDriver = giveToDriver

local function updateOwner(s, ped, awake)
    if getElementSyncer(ped) ~= s.player then S.initial(ped, s) end
    local vehicle = getPedOccupiedVehicle(ped)
    if vehicle and isElement(s.player) and getElementSyncer(vehicle) ~= s.player and hostOwned(vehicle) then
        setElementSyncer(vehicle, s.player, true)
    end
    if awake or isPedInVehicle(ped) or isElementAttached(ped) then return wake(ped) end
    local host = s.player
    if not isElement(host) or getElementInterior(host) ~= getElementInterior(ped)
        or getElementDimension(host) ~= s.dim then return sleep(ped) end
    local range = distance(ped, host)
    if range > DORMANT_AT then sleep(ped)
    elseif range <= WAKE_AT then wake(ped) end
end

setTimer(function()
    for _, s in pairs(DyomCore.running or {}) do
        if not s.failed and not s.done and s.dim then
            local peds = {}
            for _, ped in ipairs(getElementsByType("ped", resourceRoot)) do
                if getElementDimension(ped) == s.dim and not isPedDead(ped) then
                    if isMissionPed(ped) then peds[#peds + 1] = ped
                    elseif isTrafficPed(ped) and isElement(s.player) and getElementSyncer(ped) ~= s.player then
                        setElementSyncer(ped, s.player, true)
                    end
                end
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
                    local o = s.m and s.m.objectives and s.m.objectives[s.idx]
                    updateOwner(s, ped, o and (o.type == "cutscene" or o.type == "dialogue" or o.type == "phoneCall"))
                end
            end
        end
    end
end, 500, 0)

addEventHandler("onPedWasted", root, function()
    if dormant[source] then dormant[source] = nil end
    if getElementData(source, "dyom:target") then DyomData.remove(source, "dyom:target") end
end)

-------------------------------------------------------------------------------
-- What actors do (client/ped_acts.lua): the owner's game sends it, the server passes it on to the other players
-- of the mission. Only for actors that game really runs.
-------------------------------------------------------------------------------
local actsAt = setmetatable({}, {__mode = "k"})
addEvent("dyom:pedActs", true)
DyomGame.on("dyom:pedActs", resourceRoot, function(tick, list)
    local p = client
    if source ~= resourceRoot or not p or type(tick) ~= "number" or type(list) ~= "table" or #list > 96 then return end
    -- flood guard: at most 16 batches a second. (A fixed 60 ms gap dropped every second batch whenever two arrived
    -- close together on a busy connection, and the copies ran out of points and stopped, then jumped.)
    local now = getTickCount()
    local bucket = actsAt[p]
    if not bucket or now - bucket.since >= 1000 then bucket = {since = now, count = 0}; actsAt[p] = bucket end
    if bucket.count >= 16 then return end
    bucket.count = bucket.count + 1
    local s
    for _, session in pairs(DyomCore.running or {}) do
        if session.player == p then s = session; break end
    end
    if not s or s.failed or s.done then return end
    local verified = {}
    for i = 1, #list - 1, 2 do
        local ped, e = list[i], list[i + 1]
        local traffic=isElement(ped) and getElementType(ped)=="ped" and getElementData(ped,"dyom:traffic")
        if (isMissionPed(ped) or (type(traffic)=="table" and traffic.kind=="ped"))
            and type(e) == "table" and (#e == 10 or (#e == 14 and type(e[11]) == "number"
                and type(e[12]) == "number" and type(e[13]) == "number")) and getElementDimension(ped) == s.dim
            and getElementSyncer(ped) == p and not isPedDead(ped) then
            if e[11] then
                -- a position far from where the server has the actor is not passed on (MTA's sync moves it then)
                local x, y, z = getElementPosition(ped)
                if (x - e[11])^2 + (y - e[12])^2 + (z - e[13])^2 > 30 * 30 then e[11], e[12], e[13], e[14] = nil, nil, nil, nil end
            end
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
        local name = getResourceName(getThisResource())
        outputServerLog(("[DYOM] ped_sync_interval is %s ms; for smoother actors in co-op set <ped_sync_interval>150</ped_sync_interval> in mtaserver.conf, or run: aclrequest allow %s function.setServerConfigSetting (then restart %s)"):format(tostring(current), name, name))
    end
end)
