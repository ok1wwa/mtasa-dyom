-- Co-op: what an actor does, for every player.
--
-- One game runs each actor (its "owner", see server_ped_sync.lua); MTA only sends the others its position,
-- rotation, health and weapon, so in their games the actor slid around without aiming, ducking or shooting. The
-- owner's game now sends, 8 times a second, what each of its actors does: walking / running / sprinting,
-- strafing, ducked, aiming, firing and the point it aims at. The other games play it on their copy.
--
-- Shots of a copy are real in that game: they can hit that game's own player, and a player's damage is always
-- decided in their own game, so an enemy fighting a partner hurts the partner (once) whoever runs the enemy.
-- Damage to actors stays with the game that runs the hit actor, so nothing counts twice.
--
-- Position: MTA itself only sends an actor's position every ped_sync_interval (400 ms by default), and between two
-- updates the copy walks on by itself: when the next update came in, every actor jumped back to where the owner's
-- game had it a moment ago. The owner now sends the position and heading with the rest (8 times a second while it
-- moves), and the copy is shown a fixed short time behind, gliding between those points.

local SEND_MS = 125
local KEEP_MS = 500        -- unchanged states are repeated this often
local EXPIRE_MS = 800      -- a copy without news for this long stops acting

local MOVE_ANIM = {[1] = "walk_civi", [2] = "run_civi", [3] = "sprint_civi"}

-- the aim point the AI chose for each actor (setPedAimTarget is called by actors.lua, combat_tactics.lua ...)
local aimOf = setmetatable({}, {__mode = "k"})
local rawAim = setPedAimTarget
function setPedAimTarget(ped, x, y, z, ...)
    if ped ~= localPlayer and x then aimOf[ped] = {x, y, z, getTickCount()} end
    return rawAim(ped, x, y, z, ...)
end

local function missionPed(ped)
    local traffic=getElementData(ped,"dyom:traffic")
    return getElementData(ped, "dyom:group") or getElementData(ped, "dyom:police")
        or (type(traffic)=="table" and traffic.kind=="ped")
end

local function partnersHere()
    local dim = getElementDimension(localPlayer)
    if dim == 0 then return false end
    for _, p in ipairs(getElementsByType("player")) do
        if p ~= localPlayer and getElementDimension(p) == dim then return true end
    end
    return false
end

-------------------------------------------------------------------------------
-- sender: the actors this game runs
-------------------------------------------------------------------------------
local lastKey = setmetatable({}, {__mode = "k"})
local lastSent = setmetatable({}, {__mode = "k"})

local positions = setmetatable({}, {__mode = "k"})
local sentAt = setmetatable({}, {__mode = "k"})   -- [ped] = {x,y,z,rot} last position sent
local function control(ped, name) return getPedControlState(ped, name) and 1 or 0 end
local function round(v) return math.floor(v * 100 + 0.5) / 100 end
local function angleGap(a, b) return math.abs((a - b + 180) % 360 - 180) end

setTimer(function()
    if not partnersHere() then return end
    local now = getTickCount()
    local list = {}
    local dim = getElementDimension(localPlayer)
    for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do
        if isElementSyncer(ped) and not isPedDead(ped)
            and getElementDimension(ped) == dim and missionPed(ped) then
            local gait = 0
            local strafe = 0
            if getPedControlState(ped, "forwards") then
                gait = getPedControlState(ped, "sprint") and 3 or (getPedControlState(ped, "walk") and 1 or 2)
            elseif getPedControlState(ped, "backwards") then strafe = 3
            elseif getPedControlState(ped, "left") then strafe = 1
            elseif getPedControlState(ped, "right") then strafe = 2 end
            -- A held control against an obstacle or on a frozen ped is not motion.
            local x,y = getElementPosition(ped)
            local pos = positions[ped]
            if not pos or (x-pos.x)^2+(y-pos.y)^2 > 0.0004 then
                positions[ped] = {x=x,y=y,t=now}
            elseif now-pos.t > 250 then
                gait,strafe = 0,0
            end
            local seated = isPedInVehicle(ped)
            local driveby = seated and isPedDoingGangDriveby(ped)
            if seated then gait,strafe = 0,0 end
            local aim = aimOf[ped]
            local fresh = aim and now - aim[4] < 1500
            local entry = {gait, strafe, isPedDucked(ped) and 1 or 0, control(ped, "aim_weapon"), control(ped, "fire"),
                fresh and math.floor(aim[1] * 10) / 10 or false, fresh and math.floor(aim[2] * 10) / 10 or false,
                fresh and math.floor(aim[3] * 10) / 10 or false,
                driveby and (getPedControlState(ped,"vehicle_look_left") and -1 or 1) or 0,
                seated and control(ped,"vehicle_fire") or 0}
            local key = table.concat({entry[1], entry[2], entry[3], entry[4], entry[5],
                tostring(entry[6]), tostring(entry[7]), tostring(entry[8]),entry[9],entry[10]}, ",")
            -- on foot the copy takes its position from here (in a car the car's own sync moves it)
            local px, py, pz = getElementPosition(ped)
            local _, _, rot = getElementRotation(ped)
            local last = sentAt[ped]
            local moved = not seated and (not last or (px - last[1])^2 + (py - last[2])^2 + (pz - last[3])^2 > 0.0009
                or angleGap(rot, last[4]) > 2)
            if not seated then
                entry[11], entry[12], entry[13], entry[14] = round(px), round(py), round(pz), round(rot)
            end
            if moved or key ~= lastKey[ped] or now - (lastSent[ped] or 0) >= KEEP_MS then
                if #list < 96 then
                    lastKey[ped], lastSent[ped] = key, now
                    if not seated then sentAt[ped] = {px, py, pz, rot} end
                    list[#list + 1] = ped
                    list[#list + 1] = entry
                end
            end
        end
    end
    if #list > 0 then triggerServerEvent("dyom:pedActs", resourceRoot, now, list) end
end, SEND_MS, 0)

-------------------------------------------------------------------------------
-- receiver: copies of actors other games run
-------------------------------------------------------------------------------
local copies = {}   -- [ped] = {owner=, tick=, at=, anim=, crouchAt=, track={{t,x,y,z,rot},...}}

-- The copy is drawn this far behind the owner's game, so there is nearly always a next point to glide to.
local SHOW_BEHIND_MS = 220
local TRACK_POINTS = 8
local clockOf = {}  -- [owner] = local tick - owner's tick (the smallest seen: the least delayed message)

local function remember(st, owner, tick, e, now)
    if type(e[11]) ~= "number" or type(e[12]) ~= "number" or type(e[13]) ~= "number" then
        st.track = nil
        return
    end
    local offset = now - tick
    local clock = clockOf[owner]
    -- a sudden delay is not taken over; the clock drifts up slowly if the delay really grew
    if not clock or offset < clock then clock = offset else clock = clock + (offset - clock) * 0.02 end
    clockOf[owner] = clock
    local track = st.track or {}
    st.track = track
    track[#track + 1] = {tick, e[11], e[12], e[13], tonumber(e[14]) or 0}
    if #track > TRACK_POINTS then table.remove(track, 1) end
end

-- where the copy is at the owner's tick "t": between the two points around it (the last one past the end)
function DyomPedTrack(track, t)
    local first = track[1]
    if not first then return end
    if t <= first[1] then return first[2], first[3], first[4], first[5] end
    for i = 2, #track do
        local a, b = track[i - 1], track[i]
        if t <= b[1] then
            local span = b[1] - a[1]
            local k = span > 0 and (t - a[1]) / span or 1
            -- a jump of many metres between two points is a real teleport, not a walk
            if (b[2]-a[2])^2 + (b[3]-a[3])^2 > 100 then k = 1 end
            local turn = (b[5] - a[5] + 180) % 360 - 180
            return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k, (a[5] + turn * k) % 360
        end
    end
    local last = track[#track]
    return last[2], last[3], last[4], last[5]
end

-- A cutscene or another resource may already have replaced our local gait.
local function clearGait(ped,st)
    if not st or not st.anim then return end
    local block,name = getPedAnimation(ped)
    if block and block:lower()=="ped" and name and name:lower()==st.anim
        and not getElementData(ped,"dyom:anim") and not getElementData(ped,"dyom:scriptedAnim") then
        setPedAnimation(ped)
    end
    st.anim=nil
end

local function clear(ped)
    local st = copies[ped]
    copies[ped] = nil
    if not isElement(ped) then return end
    if st and st.driveby then setPedDoingGangDriveby(ped,false) end
    for _, name in ipairs({"fire", "aim_weapon", "crouch", "vehicle_fire", "vehicle_look_left", "vehicle_look_right"}) do setPedControlState(ped, name, false) end
    clearGait(ped,st)
end

local function apply(ped, st, e)
    if isElementSyncer(ped) or isPedDead(ped) or not isElementStreamedIn(ped) then return clear(ped) end
    if isPedInVehicle(ped) then
        clearGait(ped,st)
        setPedControlState(ped,"fire",false)
        local side = e[9] or 0
        st.driveby = side ~= 0
        setPedDoingGangDriveby(ped,st.driveby)
        if st.driveby and e[6] then rawAim(ped,e[6],e[7],e[8]) end
        setPedControlState(ped,"aim_weapon",st.driveby)
        setPedControlState(ped,"vehicle_look_left",side == -1)
        setPedControlState(ped,"vehicle_look_right",side == 1)
        setPedControlState(ped,"vehicle_fire",st.driveby and e[10] == 1)
        return
    elseif st.driveby then
        st.driveby=false
        setPedDoingGangDriveby(ped,false)
        for _, name in ipairs({"vehicle_fire","vehicle_look_left","vehicle_look_right"}) do
            setPedControlState(ped,name,false)
        end
    end
    local gait, strafe, ducked, aiming, firing = e[1], e[2], e[3] == 1, e[4] == 1, e[5] == 1
    local scripted = getElementData(ped, "dyom:anim") or getElementData(ped, "dyom:scriptedAnim")
    local combat = aiming or firing
    if e[6] then rawAim(ped, e[6], e[7], e[8]) end
    -- ducking is a toggle: press it once when the copy is not as ducked as the original. GTA ignores the press
    -- while the ped aims, so aim and fire are let go around it.
    local now = getTickCount()
    if isPedDucked(ped) ~= ducked and now - (st.crouchAt or 0) > 700 then
        st.crouchAt = now
        setPedControlState(ped, "crouch", true)
        setTimer(function()
            if isElement(ped) and not isElementSyncer(ped) then setPedControlState(ped, "crouch", false) end
        end, 90, 1)
    end
    -- aim stays released until the copy finished ducking / standing (aim during the move aborts it)
    if isPedDucked(ped) == ducked then st.crouchDone = st.crouchDone or now else st.crouchDone = nil end
    if now - (st.crouchAt or 0) < 1500 and (not st.crouchDone or now - st.crouchDone < 350) then
        combat, firing = false, false
    end
    setPedControlState(ped, "aim_weapon", combat)
    setPedControlState(ped, "fire", firing)
    -- walking: the animation in place (its position keeps coming from the owner's game, pressing "forwards" here made
    -- the copy run ahead and snap back); not while it aims, fires, ducks or plays a mission animation
    local anim = (not combat and not ducked and not scripted and gait > 0) and MOVE_ANIM[gait] or nil
    if not anim and strafe > 0 and not combat and not scripted and not ducked then anim = "walk_civi" end
    if not anim then
        clearGait(ped,st)
    else
        local block,name = getPedAnimation(ped)
        if anim ~= st.anim or not name or name:lower()~=anim or not block or block:lower()~="ped" then
            if setPedAnimation(ped,"ped",anim,-1,true,false,true,false) then st.anim=anim end
        end
    end
end

addEvent("dyom:pedActs", true)
addEventHandler("dyom:pedActs", resourceRoot, function(owner, tick, list)
    if type(list) ~= "table" or owner == localPlayer then return end
    local now = getTickCount()
    for i = 1, #list - 1, 2 do
        local ped, e = list[i], list[i + 1]
        if isElement(ped) and type(e) == "table" then
            local st = copies[ped]
            if not st or st.owner ~= owner then
                st = {owner = owner, tick = -1}
                copies[ped] = st
            end
            -- older news than the last one from the same game: ignore (timestamps, not frames)
            if tick > st.tick then
                st.tick, st.at = tick, now
                remember(st, owner, tick, e, now)
                apply(ped, st, e)
            end
        end
    end
end)

setTimer(function()
    local now = getTickCount()
    for ped, st in pairs(copies) do
        if not isElement(ped) or now - st.at > EXPIRE_MS or isElementSyncer(ped) or isPedDead(ped) then clear(ped) end
    end
end, 200, 0)

-- Every frame, after MTA's own (late) position update: the copy goes where the owner's game had it a moment ago.
addEventHandler("onClientPreRender", root, function()
    local now = getTickCount()
    for ped, st in pairs(copies) do
        local track = st.track
        local clock = clockOf[st.owner]
        if track and clock and now - st.at <= EXPIRE_MS and isElement(ped) and isElementStreamedIn(ped)
            and not isElementSyncer(ped) and not isPedDead(ped) and not isPedInVehicle(ped)
            and not isElementAttached(ped) then
            local x, y, z, rot = DyomPedTrack(track, now - clock - SHOW_BEHIND_MS)
            if x then
                setElementPosition(ped, x, y, z, false)
                setElementRotation(ped, 0, 0, rot, "default", true)
            end
        end
    end
end)

addEventHandler("onClientElementDestroy", resourceRoot, function() copies[source] = nil end)
for _, name in ipairs({"dyom:started", "dyom:ended"}) do
    addEvent(name, true)
    addEventHandler(name, resourceRoot, function()
        for ped in pairs(copies) do clear(ped) end
    end)
end
