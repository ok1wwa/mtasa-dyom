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
local CROUCH_MOVE = "guncrouchfwd"   -- ped/GunCrouchFwd: the crouched walk, played in place on a copy
local IDLE = "idle_stance"            -- blended into when a copy stops, then let go (GTA's own standing pose)
-- Gait animations on a copy: blended in and out (no snapping to the first frame or to standing), not interruptible
-- (bumping into something used to cancel the walk, and the next update started it again from its first frame),
-- and a stop has to last STOP_MS before the copy stops walking (a short pause in the owner's controls is not a stop).
local BLEND_MS, STOP_MS = 200, 300
-- about how fast each animation walks (m/s): the cycle is sped up or slowed to the copy's real speed, so feet do not slide
local GAIT_SPEED = {walk_civi = 1.4, run_civi = 4.0, sprint_civi = 6.6, guncrouchfwd = 1.2}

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

-- The copy is drawn a little behind the owner's game, so there is nearly always a next point to glide to. How far
-- behind adapts to the connection: each time the copy runs out of points while it moves, it waits a bit longer;
-- on a steady connection it creeps back towards the minimum.
local BEHIND_MIN, BEHIND_START, BEHIND_MAX = 150, 220, 500
local EXTRAPOLATE_MS = 150          -- out of points: carry on in the same direction this long, then wait
local TRACK_POINTS = 10
local clockOf = {}  -- [owner] = local tick - owner's tick (the smallest seen: the least delayed message)
local behindOf = {} -- [owner] = ms the copies of that owner's actors are shown behind
local debugOn = false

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
    local previous = track[#track]
    track[#track + 1] = {tick, e[11], e[12], e[13], tonumber(e[14]) or 0}
    if #track > TRACK_POINTS then table.remove(track, 1) end
    st.moving = (e[1] or 0) > 0 or (e[2] or 0) > 0
        or (previous and ((previous[2] - e[11])^2 + (previous[3] - e[12])^2) > 0.0009) or false
end

local function between(a, b, k)
    local turn = (b[5] - a[5] + 180) % 360 - 180
    return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k, (a[5] + turn * k) % 360
end

-- Where the copy is at the owner's tick "t": between the two points around it. Past the last point it goes on a
-- little in the direction it was moving (EXTRAPOLATE_MS), then waits there. The 5th value is true when "t" is past
-- the last point (the copy ran out of points).
function DyomPedTrack(track, t)
    local first = track[1]
    if not first then return end
    if t <= first[1] then return first[2], first[3], first[4], first[5], false end
    for i = 2, #track do
        local a, b = track[i - 1], track[i]
        if t <= b[1] then
            local span = b[1] - a[1]
            local k = span > 0 and (t - a[1]) / span or 1
            -- a jump of many metres between two points is a real teleport, not a walk
            if (b[2]-a[2])^2 + (b[3]-a[3])^2 > 100 then k = 1 end
            local x, y, z, r = between(a, b, k)
            return x, y, z, r, false
        end
    end
    local last, before = track[#track], track[#track - 1]
    if before then
        local span = last[1] - before[1]
        local moved = (last[2]-before[2])^2 + (last[3]-before[3])^2
        if span > 0 and span <= 400 and moved > 0.0004 and moved < 100 then
            local k = 1 + math.min(t - last[1], EXTRAPOLATE_MS) / span
            local x, y, z = between(before, last, k)
            return x, y, z, last[5], true
        end
    end
    return last[2], last[3], last[4], last[5], true
end

-- A cutscene or another resource may already have replaced our local gait.
local function ours(ped,st)
    local block,name = getPedAnimation(ped)
    return block and block:lower()=="ped" and name and name:lower()==st.anim
        and not getElementData(ped,"dyom:anim") and not getElementData(ped,"dyom:scriptedAnim")
end

-- at once (a mission animation, a car, a death): no blending
local function clearGait(ped,st)
    if not st or not st.anim then return end
    if ours(ped,st) then setPedAnimation(ped) end
    st.anim, st.stopAt, st.idleAt, st.rate = nil, nil, nil, nil
end

-- a walking copy stops: it blends into standing, and lets go of that a moment later
local function stopGait(ped,st,now)
    if not st.anim or st.anim == IDLE then return end
    if ours(ped,st) and setPedAnimation(ped,"ped",IDLE,-1,true,false,false,false,BLEND_MS) then
        st.anim, st.idleAt = IDLE, now
    else
        clearGait(ped,st)
    end
    st.stopAt = nil
end

local function startGait(ped,st,anim,now)
    st.stopAt = nil
    local block,name = getPedAnimation(ped)
    if anim == st.anim and name and name:lower()==anim and block and block:lower()=="ped" then return end
    if setPedAnimation(ped,"ped",anim,-1,true,false,false,false,BLEND_MS) then
        st.anim, st.idleAt, st.rate = anim, nil, nil
    end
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
    -- a crouched walk is shown with the crouched-walk animation (in place); the duck toggle waits until it stops
    local crouchWalk = ducked and not combat and not scripted and (gait > 0 or strafe > 0)
    if not crouchWalk and isPedDucked(ped) ~= ducked and now - (st.crouchAt or 0) > 700 then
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
    if crouchWalk then anim = CROUCH_MOVE end
    if anim then
        startGait(ped,st,anim,now)
    elseif combat or scripted then
        clearGait(ped,st)              -- aiming, firing or a mission animation take over at once
    elseif st.anim and st.anim ~= IDLE and not st.stopAt then
        st.stopAt = now                -- stopped: confirmed in place() after STOP_MS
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

-- Every frame: the copy goes where the owner's game had it a moment ago. It is done before the frame (after MTA's
-- own late position update) and again once GTA has moved its peds, so neither MTA's update nor GTA's walking on
-- the copy can show for a frame.
local lastFrame = 0
local function place(final)
    local now = getTickCount()
    for ped, st in pairs(copies) do
        local track = st.track
        local clock = clockOf[st.owner]
        if track and clock and now - st.at <= EXPIRE_MS and isElement(ped) and isElementStreamedIn(ped)
            and not isElementSyncer(ped) and not isPedDead(ped) and not isPedInVehicle(ped)
            and not isElementAttached(ped) then
            local behind = behindOf[st.owner] or BEHIND_START
            if not final then
                if debugOn then
                    local mx, my = getElementPosition(ped)
                    st.drift = st.x and math.sqrt((mx - st.x)^2 + (my - st.y)^2) or 0
                end
                local x, y, z, rot, starved = DyomPedTrack(track, now - clock - behind)
                -- ran out of points while the actor moves: show this owner's actors a little further behind
                if starved and st.moving and now - (st.starvedAt or 0) > 250 then
                    st.starvedAt, st.starved = now, (st.starved or 0) + 1
                    behindOf[st.owner] = math.min(BEHIND_MAX, behind + 40)
                end
                -- a correction (new points after running out) is blended in over ~150 ms, not jumped to
                local ex, ey, ez = 0, 0, 0
                local raw = st.raw
                if raw and st.frameAt then
                    local jx, jy, jz = x - raw[1], y - raw[2], z - raw[3]
                    local jump = jx*jx + jy*jy + jz*jz
                    -- more than a sprinting actor covers in this frame (and less than a teleport)
                    local step = 0.3 + 0.012 * math.min(now - st.frameAt, 200)
                    if jump > step*step and jump < 16 then
                        ex, ey, ez = st.x - x, st.y - y, st.z - z         -- keep showing where it was
                    elseif jump <= step*step and st.ex then
                        local keep = math.max(0, 1 - (now - st.frameAt) / 150)
                        ex, ey, ez = st.ex * keep, st.ey * keep, st.ez * keep
                    end
                end
                st.ex, st.ey, st.ez, st.frameAt = ex, ey, ez, now
                st.raw = {x, y, z}
                st.x, st.y, st.z, st.rot = x + ex, y + ey, z + ez, rot
            end
            if st.x then
                setElementPosition(ped, st.x, st.y, st.z, false)
                setElementRotation(ped, 0, 0, st.rot, "default", true)
            end
            if not final then
                if st.stopAt and now - st.stopAt >= STOP_MS then stopGait(ped, st, now) end
                if st.anim == IDLE and st.idleAt and now - st.idleAt >= BLEND_MS + 150 then clearGait(ped, st) end
                -- the walk cycle at the copy's real speed (measured over the last points), within reason
                local nominal = st.anim and GAIT_SPEED[st.anim]
                local a, b = track[#track - 1], track[#track]
                if nominal and a and b and b[1] > a[1] and setPedAnimationSpeed then
                    local speed = math.sqrt((b[2]-a[2])^2 + (b[3]-a[3])^2) / ((b[1] - a[1]) / 1000)
                    local rate = math.max(0.7, math.min(1.3, speed / nominal))
                    if not st.rate or math.abs(rate - st.rate) > 0.05 then
                        st.rate = rate
                        setPedAnimationSpeed(ped, st.anim, rate)
                    end
                end
            end
        end
    end
    if not final and now - lastFrame >= 1000 then
        lastFrame = now
        for owner, behind in pairs(behindOf) do behindOf[owner] = math.max(BEHIND_MIN, behind - 5) end
    end
end
addEventHandler("onClientPreRender", root, function() place(false) end)
addEventHandler("onClientPedsProcessed", root, function() place(true) end)

-- /dyomsyncdebug: what each copy of a partner's actor is doing (a host sees "runs here" over its own actors)
addCommandHandler("dyomsyncdebug", function()
    debugOn = not debugOn
    outputChatBox("[DYOM] Actor sync debug " .. (debugOn and "on" or "off"))
end)
addEventHandler("onClientRender", root, function()
    if not debugOn then return end
    local now = getTickCount()
    for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do
        if missionPed(ped) and not isPedDead(ped) then
            local x, y, z = getPedBonePosition(ped, 8)
            local sx, sy = x and getScreenFromWorldPosition(x, y, z + 0.45)
            if sx then
                local st = copies[ped]
                local text
                if isElementSyncer(ped) then text = "runs here"
                elseif not st then text = "MTA sync only"
                else
                    local track = st.track
                    text = ("copy  %dms behind  %d pts  last %dms ago  starved %d  MTA off by %.1fm"):format(
                        behindOf[st.owner] or BEHIND_START, track and #track or 0, now - st.at, st.starved or 0, st.drift or 0)
                end
                dxDrawText(text, sx - 200 + 1, sy + 1, sx + 200 + 1, sy + 1, tocolor(0, 0, 0, 220), 1, "default", "center")
                dxDrawText(text, sx - 200, sy, sx + 200, sy, tocolor(255, 255, 255, 255), 1, "default", "center")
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
