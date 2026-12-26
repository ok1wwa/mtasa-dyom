-- Client-side Police AI (building-avoidant ramming pursuit, foot officers, helicopter),
-- Smart open-ground spawn finder, Crime Reporter, and Wanted HUD.

local C = DyomCombat

local missionActive = false
local wantedState = { stars = 0, locked = false, disabled = false, evade = 0 }
local lastShootReport = 0
local lastSpotReport = 0
local copDrivers = setmetatable({}, { __mode = "k" })  -- [ped] = {veh=, target=, dist=, expire=}: driven every frame
local cops = setmetatable({}, { __mode = "k" })        -- [ped] = true: police officers streamed in on this game
local stoppedSince = setmetatable({}, { __mode = "k" }) -- [vehicle] = tick its speed fell under 8 km/h
local dragAt = setmetatable({}, { __mode = "k" })      -- [ped] = tick of this officer's last drag attempt
local copState = setmetatable({}, { __mode = "k" })   -- [ped] = tactical state (cover, burst phase)
local lastExit = setmetatable({}, { __mode = "k" }) -- [ped] = tick of the last exit-vehicle press

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function findRotation(x1, y1, x2, y2)
    local t = -math.deg(math.atan2(x2 - x1, y2 - y1))
    return t < 0 and t + 360 or t
end

-------------------------------------------------------------------------------
-- Lifecycle & Sync Events
-------------------------------------------------------------------------------
for _, ev in ipairs({ "dyom:wantedSync", "dyom:wantedFindSpawn" }) do
    addEvent(ev, true)
end

addEventHandler("dyom:started", resourceRoot, function()
    missionActive = true
    wantedState = { stars = 0, locked = false, disabled = false, evade = 0 }
end)

local function resetWantedClient()
    missionActive = false
    wantedState = { stars = 0, locked = false, disabled = false, evade = 0 }
    copDrivers = setmetatable({}, { __mode = "k" })
    if DyomHeliGuns then DyomHeliGuns.clear() end
end
addEventHandler("dyom:ended", resourceRoot, resetWantedClient)
addEventHandler("dyom:banner", resourceRoot, resetWantedClient)

addEventHandler("dyom:wantedSync", resourceRoot, function(stars, locked, disabled, evade)
    wantedState.stars = tonumber(stars) or 0
    wantedState.locked = locked == true
    wantedState.disabled = disabled == true
    wantedState.evade = tonumber(evade) or 0
end)

-------------------------------------------------------------------------------
-- Smart Client Spawn Finder (prevents spawning inside buildings or on roofs)
-------------------------------------------------------------------------------
local function isClearSpawn(x, y, z, radius)
    -- Must be above water
    if testLineAgainstWater(x, y, z + 3, x, y, z - 2) then return false end
    -- Must have open sky overhead (rejects interiors, roofs inside boxes, tunnels)
    if not isLineOfSightClear(x, y, z + 1.2, x, y, z + 16.0, true, false, false, true, false) then
        return false
    end
    -- Must have horizontal clearance from buildings & objects on all 4 cardinal sides
    for i = 0, 3 do
        local a = i * (math.pi / 2)
        if not isLineOfSightClear(x, y, z + 1.0, x + math.cos(a) * radius, y + math.sin(a) * radius, z + 1.0,
            true, false, false, true, false) then
            return false
        end
    end
    return true
end

addEventHandler("dyom:wantedFindSpawn", resourceRoot, function(reqId, kind)
    if not missionActive or getElementInterior(localPlayer) ~= 0 then return end
    local px, py, pz = getElementPosition(localPlayer)
    local camX, camY, _, lookX, lookY = getCameraMatrix()
    local camDx, camDy = (lookX - camX), (lookY - camY)
    local camLen = math.sqrt(camDx * camDx + camDy * camDy)
    local camFx, camFy = camLen > 0.01 and (camDx / camLen) or 0, camLen > 0.01 and (camDy / camLen) or 1

    local isVeh = (kind == "vehicle")
    local minD = isVeh and 78 or 48
    local maxD = isVeh and 122 or 78
    local clearance = isVeh and 6.0 or 2.2

    local bestX, bestY, bestZ, bestScore = nil, nil, nil, -1e9
    -- Start searching behind the camera first so units never pop in front of the player
    local backAngle = math.atan2(-camFy, -camFx)

    for i = 1, 22 do
        local angle = backAngle + (i * 0.28) + (math.random() - 0.5) * 0.2
        local dist = minD + math.random() * (maxD - minD)
        local cx = clamp(px + math.cos(angle) * dist, -2900, 2900)
        local cy = clamp(py + math.sin(angle) * dist, -2900, 2900)

        -- Never spawn in front of the player's camera cone
        local toX, toY = cx - px, cy - py
        local toLen = math.sqrt(toX * toX + toY * toY)
        local dot = toLen > 0.01 and ((toX * camFx + toY * camFy) / toLen) or 0
        if dot <= 0.30 then
            local gz = getGroundPosition(cx, cy, pz + 25)
            if gz and gz > 0.5 and math.abs(gz - pz) <= 14 then
                local onScreen = getScreenFromWorldPosition(cx, cy, gz + 1.0)
                if (not onScreen or dist >= 98) and isClearSpawn(cx, cy, gz, clearance) then
                    local score = (-dot * 40) - math.abs(gz - pz) * 2
                    if not onScreen then score = score + 35 end
                    if isLineOfSightClear(cx, cy, gz + 1.2, px, py, pz + 1.2, true, false, false, true, false) then
                        score = score + 25
                    end
                    if score > bestScore then
                        bestScore = score
                        bestX, bestY, bestZ = cx, cy, gz
                        if score >= 80 then break end
                    end
                end
            end
        end
    end

    if bestX then
        local rot = findRotation(bestX, bestY, px, py)
        triggerServerEvent("dyom:wantedSpawnPoint", resourceRoot, reqId, bestX, bestY, bestZ, rot)
    end
end)

-------------------------------------------------------------------------------
-- Crime Reporter (shooting / hitting cops / explosions during mission)
-------------------------------------------------------------------------------
addEventHandler("onClientPlayerWeaponFire", localPlayer, function(weapon, _, _, _, _, _, hitEl)
    if not missionActive or wantedState.disabled then return end
    if weapon == 43 or weapon == 41 or weapon == 42 then return end
    local now = getTickCount()
    if isElement(hitEl) and getElementType(hitEl) == "ped" and getElementData(hitEl, "dyom:police") then
        if (now - lastShootReport) > 350 then
            lastShootReport = now
            triggerServerEvent("dyom:wantedCrime", resourceRoot, "hitCop")
        end
        return
    end
    if weapon >= 22 and (now - lastShootReport) > 3500 then
        lastShootReport = now
        triggerServerEvent("dyom:wantedCrime", resourceRoot, "shoot")
    end
end)

addEventHandler("onClientExplosion", root, function()
    if DyomCarrec and DyomCarrec.playingShot then return end
    if not missionActive or wantedState.disabled or source ~= localPlayer then return end
    local now = getTickCount()
    if (now - lastShootReport) > 900 then
        lastShootReport = now
        triggerServerEvent("dyom:wantedCrime", resourceRoot, "explosion")
    end
end)

-------------------------------------------------------------------------------
-- Police Damage Scaling (prevents cops from melting the player's health)
-------------------------------------------------------------------------------
addEventHandler("onClientPlayerDamage", localPlayer, function(attacker, weapon, bodypart, loss)
    if DyomTools and DyomTools.invulnerable() then return end
    if dyomMissionDamageBlocked and dyomMissionDamageBlocked() then return end
    if not missionActive or not isElement(attacker) then return end
    local mult
    if getElementType(attacker) == "weapon" and getElementData(attacker, "dyom:heliGun") then
        mult = 0.45   -- the police helicopter's gun (DyomHeliGuns)
    else
        if getElementType(attacker) ~= "ped" then return end
        local info = getElementData(attacker, "dyom:police")
        if type(info) ~= "table" then return end
        local tier = tonumber(info.tier) or 1
        mult = tier <= 2 and 0.42 or (tier <= 4 and 0.52 or 0.62)
    end
    if not loss or loss <= 0 then return end
    local reduced = loss * mult
    local armour = getPedArmor(localPlayer)
    local hp = getElementHealth(localPlayer)
    local rem = reduced
    if armour > 0 then
        local absorb = math.min(armour, rem)
        armour = armour - absorb
        rem = rem - absorb
    end
    local newHp = hp - rem
    if newHp > 0.5 then
        cancelEvent()
        setPedArmor(localPlayer, armour)
        setElementHealth(localPlayer, newHp)
    end
end)

-------------------------------------------------------------------------------
-- Police AI (Building-Avoidant Pursuit + Player Ramming + On-Foot Combat)
-------------------------------------------------------------------------------
local function nearestLivingPlayer(x, y, z, dim, intId)
    local best, bestDist = nil, math.huge
    for _, p in ipairs(getElementsByType("player")) do
        if not isPedDead(p) and not getElementData(p,"dyom:incapacitated") and getElementAlpha(p) > 0
            and getElementDimension(p) == dim and getElementInterior(p) == intId then
            local px, py, pz = getElementPosition(p)
            local d = getDistanceBetweenPoints3D(x, y, z, px, py, pz)
            if d < bestDist then
                best, bestDist = p, d
            end
        end
    end
    return best, bestDist
end

-- 3+ stars: a cop in a car (the passenger, or the rider of a bike) leans out and fires bursts at the player
-- and their car now and then, as in single player.
local drivebys = setmetatable({}, {__mode = "k"})   -- [ped] = {fireUntil=, nextAt=}
local function copDriveby(ped, veh, target, x, y, z, tx, ty, tz, dist, accuracy)
    local st = drivebys[ped]
    local seat = getPedOccupiedVehicleSeat(ped)
    local shooter = seat ~= 0 or (getVehicleMaxPassengers(veh) or 0) == 0
    if wantedState.stars < 3 or not shooter or dist > 45 or getPedWeapon(ped) ~= 29 then
        if st then
            drivebys[ped] = nil
            setPedControlState(ped, "vehicle_fire", false)
            setPedDoingGangDriveby(ped, false)
        end
        return
    end
    local now = getTickCount()
    if not st then
        st = { fireUntil = 0, nextAt = now + math.random(800, 2500) }
        drivebys[ped] = st
    end
    if now >= st.nextAt then
        st.fireUntil = now + math.random(1200, 2000)
        st.nextAt = st.fireUntil + math.random(2500, 4500) - wantedState.stars * 250
    end
    local clear = C.lineOfFire(veh, target, x, y, z + 0.7, tx, ty, tz + 0.5)
    local firing = now < st.fireUntil and clear
    setPedDoingGangDriveby(ped, now < st.fireUntil + 600)
    local spread = (100 - (accuracy or 25)) / 100 * 3.0
    setPedAimTarget(ped, tx + (math.random() - 0.5) * spread, ty + (math.random() - 0.5) * spread, tz + 0.2)
    local m = getElementMatrix(veh)
    local side = m and ((tx - x) * m[1][1] + (ty - y) * m[1][2]) or 0
    setPedControlState(ped, "vehicle_look_left", side < 0)
    setPedControlState(ped, "vehicle_look_right", side >= 0)
    setPedControlState(ped, "vehicle_fire", firing)
end

local function clearCopControls(ped)
    if drivebys[ped] then
        drivebys[ped] = nil
        if isPedInVehicle(ped) then setPedDoingGangDriveby(ped, false) end
    end
    setPedControlState(ped, "aim_weapon", false)
    setPedControlState(ped, "fire", false)
    setPedControlState(ped, "forwards", false)
    setPedControlState(ped, "sprint", false)
    setPedControlState(ped, "walk", false)
    setPedControlState(ped, "vehicle_fire", false)
end

-- Mission driver AI ("attack player" / "follow player"): the vehicle is moved by script, like a moving object.
-- It always moves forward at a smoothly changing speed while its heading turns toward its aim, so it rotates
-- while moving instead of stopping to turn. Called every frame from client/actors.lua (also for police cars).
--  * Speed: by distance (far behind: flat out, close: ram speed), slower for a sharp turn; at speed it turns no
--    faster than the tyres would grip (CHASE_GRIP), so it sweeps round instead of pivoting.
--  * In line: several cars after the same player keep a line behind them instead of fighting for the spot right
--    behind: each one follows the car just ahead of it (the first one follows / rams the player).
--  * Out of sight (a building between): it drives the road route to the player (A* over GTA's road map) instead
--    of steering straight at them through the block.
--  * Obstacles: three feelers (middle and both front corners) look ahead for walls, posts, cars, drops and water,
--    and it takes the nearest clear direction, keeping to the side it chose (it used to swap sides every frame and
--    slide left and right).
--  * Hit something solid (a post that does not break, a wall): the speed the script wants drops to what the car
--    really does at once (it used to keep pushing, so the car climbed the post on end and flipped), then it backs
--    off for a moment and drives round.
--  * Off the ground, on its side, upside down or standing on end: left to physics, no driving.
local CHASE_TURN_RATE = 150     -- degrees per second at low speed
local CHASE_GRIP = 9.0          -- m/s^2 sideways: the turn rate at speed v is at most grip / v
local CHASE_RAM_SPEED = 85      -- km/h when close (ramming)
local CHASE_FAR_SPEED = 125     -- km/h when far behind
local CHASE_ACCEL = 30          -- km/h per second
local CHASE_BRAKE = 90          -- km/h per second
local CHASE_DROP = 3.5          -- a fall this deep (m) ahead is a ledge, not a slope
local RAM_GAP = 8              -- metres between attacking vehicles
local FOLLOW_HEADWAY = 0.8      -- extra seconds of space while moving
local CHASE_REVERSE = 14        -- km/h backing off an obstacle
local chaseState = {}           -- [vehicle] = what this script wants of it (speed, side, route, recovery...)
local lineup = {}               -- ramming drivers only
local escorts = {}              -- ordered vehicles per target, independent of the frame iteration order
addEventHandler("onClientElementDestroy",root,function()
    chaseState[source], lineup[source], escorts[source] = nil, nil, nil
end)
addEventHandler("dyom:ended",resourceRoot,function()
    chaseState, lineup, escorts = {}, {}, {}
end)

local function finite(v) return v == v and v ~= math.huge and v ~= -math.huge end

local function lineClear(veh, targetRef, x1, y1, z1, x2, y2, z2)
    local hit, _, _, _, element = processLineOfSight(x1, y1, z1, x2, y2, z2, true, true, false, true, true,
        false, false, false, veh)
    return not hit or element == targetRef
end

-- is the way ahead along this heading drivable: no wall, post or car (middle and both front corners), no ledge,
-- no deep water
local function clearAhead(veh, targetRef, x, y, z, heading, reach)
    local rad = math.rad(heading)
    local fx, fy = -math.sin(rad), math.cos(rad)
    local rxx, ryy = fy, -fx                      -- to the right
    for _, side in ipairs({0, 1.0, -1.0}) do
        local sx, sy = x + rxx * side, y + ryy * side
        if not lineClear(veh, targetRef, sx, sy, z + 0.5, sx + fx * reach, sy + fy * reach, z + 0.5) then return false end
    end
    local ax, ay = x + fx * reach, y + fy * reach
    local ground = getGroundPosition(ax, ay, z + 3)
    if not ground or ground == 0 or z - ground > CHASE_DROP then return false end
    local water = getWaterLevel and getWaterLevel(ax, ay, z)
    if water and water > ground + 0.8 then return false end
    return true
end

-- the nearest clear heading to the wanted one (nil: nowhere to go). Once it has swerved to one side it keeps to
-- that side for a while, so two equal choices do not make it weave.
local OFFSETS = {18, 36, 60, 90}
local function chaseHeading(st, veh, targetRef, x, y, z, wanted, reach, now)
    if clearAhead(veh, targetRef, x, y, z, wanted, reach) then
        if now > (st.sideUntil or 0) then st.side = nil end
        return wanted
    end
    local first = st.side or 1
    for _, offset in ipairs(OFFSETS) do
        for _, sign in ipairs({first, -first}) do
            local h = (wanted + offset * sign) % 360
            if clearAhead(veh, targetRef, x, y, z, h, reach) then
                st.side, st.sideUntil = sign, now + 900
                return h
            end
        end
    end
end

-- Insert only on joining. A bend or a momentary tie must not swap the order
-- of two moving drivers. Remove departed drivers before looking up the next link.
local function escortAhead(veh, targetRef, dist, now, id)
    local line = escorts[targetRef]
    if not line then line = {}; escorts[targetRef] = line end
    local me = chaseState[veh]
    local slot
    local i = 1
    while i <= #line do
        local other = line[i]
        local info = chaseState[other]
        if not info or info.escortTarget ~= targetRef or now-info.seen > 400 or not isElement(other) then
            table.remove(line,i)
        else
            if other == veh then slot = i end
            i = i+1
        end
    end
    if not slot then
        slot = #line + 1
        for i,other in ipairs(line) do
            local info = chaseState[other]
            local delta = dist - info.distance
            if delta < -1 or (math.abs(delta) <= 1 and id and info.id and id < info.id) then
                slot = i
                break
            end
        end
        table.insert(line,slot,veh)
    end
    me.escortTarget, me.seen, me.distance, me.id = targetRef, now, dist, id
    return line[slot-1]
end

-- the car just ahead in the line after this target (nil: this one leads)
local function carAhead(veh, targetRef, dist, now)
    local cars = lineup[targetRef]
    if not cars then cars = {}; lineup[targetRef] = cars end
    local me = cars[veh] or {}
    cars[veh] = me
    me.d, me.t = dist, now
    local best, bestD
    for other, info in pairs(cars) do
        if other ~= veh then
            if not isElement(other) or now - info.t > 400 then
                cars[other] = nil
            elseif (info.d < dist - 1 or (other == me.ahead and info.d < dist + 3 and info.ahead ~= veh))
                and (not bestD or info.d > bestD) then
                best, bestD = other, info.d
            end
        end
    end
    me.ahead = best
    return best
end

-- the road route to (tx,ty) when it cannot be seen: the next route point to drive at (nil: drive straight)
local function routeAim(st, veh, targetRef, x, y, z, tx, ty, tz, now)
    if not DyomPaths or not DyomPaths.isReady or not DyomPaths.carRoute then return nil end
    local flat = math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
    if flat < 30 or lineClear(veh, targetRef, x, y, z + 1.2, tx, ty, tz + 1.0) then
        st.route = nil
        return nil
    end
    local route = st.route
    local stale = not route or now - st.routeAt > 2500
        or (route.tx - tx) ^ 2 + (route.ty - ty) ^ 2 > 30 * 30
    if stale and now - (st.routeTried or 0) > 1500 then
        st.routeTried = now
        local points = DyomPaths.carRoute(x, y, tx, ty, 3000)
        if points and #points > 1 then
            route = {points = points, i = 1, tx = tx, ty = ty}
            st.route, st.routeAt = route, now
        else
            st.route, route = nil, nil
        end
    end
    if not route then return nil end
    local pts = route.points
    -- passed points (or close ones) drop off; it aims at the first one at least 10 m away
    while route.i < #pts do
        local p, q = pts[route.i], pts[route.i + 1]
        local dp = (p[1] - x) ^ 2 + (p[2] - y) ^ 2
        local dq = (q[1] - x) ^ 2 + (q[2] - y) ^ 2
        if dp < 10 * 10 or dq < dp then route.i = route.i + 1 else break end
    end
    local aim = pts[route.i]
    return aim[1], aim[2]
end

-- Project the vehicle's local bounds towards the other vehicle. Front and rear
-- overhangs can differ, especially on trucks, and either car can be turning.
local function vehicleExtent(veh, matrix, dx, dy)
    local left, rear, _, right, front = getElementBoundingBox(veh)
    if not front or not matrix then return 2.4 end
    local side = dx * matrix[1][1] + dy * matrix[1][2]
    local forward = dx * matrix[2][1] + dy * matrix[2][2]
    return side * (side > 0 and right or left) + forward * (forward > 0 and front or rear)
end

-------------------------------------------------------------------------------
-- Recovery: a pursuit car on its side or roof (or an escort left far behind) is put right where nobody sees it.
-- Police cars are only turned back onto their wheels. Mission drivers (escorts and attackers) that are far from
-- the player are put back on the road behind the player instead, so the escort or the chase goes on.
-------------------------------------------------------------------------------
local RECOVER = {flippedMs = 3000, lostMs = 8000, lostAt = 150, teleportAt = 60, seenRadius = 30}
DyomPursuitRecover = RECOVER

-- could a player see this spot: a player close by, or on this game's screen with nothing in the way
local function seen(x, y, z)
    for _, p in ipairs(getElementsByType("player", root, true)) do
        local px, py, pz = getElementPosition(p)
        if (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2 < RECOVER.seenRadius ^ 2 then return true end
    end
    if getScreenFromWorldPosition(x, y, z + 0.5, 0.05) then
        local cx, cy, cz = getCameraMatrix()
        if cx and isLineOfSightClear(cx, cy, cz, x, y, z + 1, true, false, false, true, false) then return true end
    end
    return false
end
RECOVER.seen = seen

local function placeUpright(veh, x, y, z, heading)
    setElementPosition(veh, x, y, z)
    setElementRotation(veh, 0, 0, heading)
    setElementVelocity(veh, 0, 0, 0)
    setElementAngularVelocity(veh, 0, 0, 0)
end

-- a road spot 50-80 m behind the target that nobody sees and no car stands on (nil: none)
local function spotBehind(veh, targetRef)
    local tx, ty, tz = getElementPosition(targetRef)
    local _, _, th = getElementRotation(targetRef)
    local r = math.rad(th)
    local fx, fy = -math.sin(r), math.cos(r)
    for _, back in ipairs({50, 65, 80}) do
        local sx, sy, sz = tx - fx * back, ty - fy * back, tz
        local node = DyomPaths and DyomPaths.isReady and DyomPaths.nearestCarNode(sx, sy, 25)
        if node then sx, sy, sz = DyomPaths.nodePos(node) end
        local ground = getGroundPosition(sx, sy, sz + 3)
        if ground and ground ~= 0 and math.abs(ground - sz) < 6 then sz = ground end
        if not seen(sx, sy, sz) and not processLineOfSight(sx, sy, sz + 3, sx, sy, sz - 1, false, true, true, false, false,
            false, false, false, veh) then
            return sx, sy, sz, findRotation(sx, sy, tx, ty)
        end
    end
end

-- true when it took care of the car this frame
local function recoverPursuit(ped, veh, st, targetRef, flipped, now)
    local police = getElementData(ped, "dyom:police")
    local vx, vy, vz = getElementPosition(veh)
    local tx, ty, tz = getElementPosition(targetRef)
    local far = (vx - tx) ^ 2 + (vy - ty) ^ 2 > RECOVER.lostAt ^ 2
    if flipped then st.flippedSince = st.flippedSince or now else st.flippedSince = nil end
    if far and not police then st.lostSince = st.lostSince or now else st.lostSince = nil end
    local due = (st.flippedSince and now - st.flippedSince > RECOVER.flippedMs)
        or (st.lostSince and now - st.lostSince > RECOVER.lostMs)
    if not due or (st.recoverTry and now - st.recoverTry < 1000) then return flipped end
    st.recoverTry = now
    if seen(vx, vy, vz) then return flipped end
    local _, _, heading = getElementRotation(veh)
    local close = (vx - tx) ^ 2 + (vy - ty) ^ 2 <= RECOVER.teleportAt ^ 2
    if not police and not close then
        local sx, sy, sz, rot = spotBehind(veh, targetRef)
        if sx then
            placeUpright(veh, sx, sy, sz + (getElementDistanceFromCentreOfMassToBaseOfModel(veh) or 0.6) + 0.3, rot)
            st.flippedSince, st.lostSince, st.speed, st.route = nil, nil, 0, nil
            return true
        end
    end
    if flipped then
        -- turned back over where it lies
        placeUpright(veh, vx, vy, vz + 1.2, heading)
        st.flippedSince, st.speed = nil, 0
        return true
    end
    return false
end
RECOVER.run = recoverPursuit

function dyomPursuitDrive(ped, veh, target, dist, mode, dt, followDistance, actorId)
    dt = clamp(dt or 16, 1, 100)
    local now = getTickCount()
    local st = chaseState[veh]
    if not st then st = {}; chaseState[veh] = st end
    local vx, vy, vz = getElementPosition(veh)
    local targetRef = getPedOccupiedVehicle(target) or target
    local rx, ry, heading = getElementRotation(veh)
    local cvx, cvy, cvz = getElementVelocity(veh)
    local actual = math.sqrt(cvx * cvx + cvy * cvy) * 180

    -- on its side, upside down or standing on end: no driving (it used to carry on chasing while flipped); after a
    -- while it is put right out of sight (recoverPursuit)
    local m = getElementMatrix and getElementMatrix(veh)
    local flipped = m and (m[3][3] < 0.55 or math.abs(m[2][3]) > 0.6)
    if recoverPursuit(ped, veh, st, getPedOccupiedVehicle(target) or target, flipped, now) then
        st.speed, st.recoverUntil = 0, nil
        return
    end
    -- in the air (off a ramp, a kerb at speed, a ledge): physics until it lands
    if isVehicleOnGround and not isVehicleOnGround(veh) then
        st.speed = actual
        return
    end
    local ahead
    if mode == "follow" then
        if lineup[targetRef] then lineup[targetRef][veh]=nil end
        ahead = escortAhead(veh,targetRef,dist,now,actorId)
        targetRef = ahead or targetRef
        if targetRef ~= target then
            local trailer = getVehicleTowedByVehicle(targetRef)
            if isElement(trailer) and trailer ~= veh then targetRef = trailer end
        end
        if st.following ~= targetRef then
            st.following, st.holding, st.route = targetRef, nil, nil
            st.merging = ahead ~= nil
        end
    else
        st.escortTarget, st.following = nil, nil
    end
    local tx, ty, tz = getElementPosition(targetRef)
    local tsx, tsy, tsz = getElementVelocity(targetRef)
    local theirs = math.sqrt(tsx * tsx + tsy * tsy + tsz * tsz) * 180
    local speed = st.speed or actual

    -- hit something that did not give way: take the real speed, back off for a moment, then go round
    if speed > 20 and actual < speed * 0.35 then
        st.stuckSince = st.stuckSince or now
        if now - st.stuckSince > 200 then
            speed, st.stuckSince = actual, nil
            st.recoverUntil = now + 900
            st.side, st.sideUntil = (st.side or (math.random(0, 1) * 2 - 1)) * -1, now + 2500
        end
    else
        st.stuckSince = nil
    end
    local wanted = findRotation(vx, vy, tx, ty)
    if st.recoverUntil and now < st.recoverUntil then
        local diff = ((wanted - heading + 180) % 360) - 180
        local turn = clamp(-diff, -60 * dt / 1000, 60 * dt / 1000)   -- backing up swings the nose toward the aim
        local newHeading = (heading + turn) % 360
        local rad = math.rad(newHeading)
        st.speed = 0
        if finite(newHeading) and finite(cvz) then
            setElementRotation(veh, rx, ry, newHeading)
            setElementVelocity(veh, math.sin(rad) * CHASE_REVERSE / 180, -math.cos(rad) * CHASE_REVERSE / 180, cvz)
            local ax, ay = getElementAngularVelocity(veh)
            setElementAngularVelocity(veh, ax, ay, 0)
        end
        return
    end
    st.recoverUntil = nil

    local desired
    local aimX, aimY, aimZ, aimRef = tx, ty, tz, targetRef
    local remaining
    if mode == "follow" then
        -- Use the vehicle centre, not the player's seat. Only motion away from
        -- the escort opens up space (reversing or crossing its path does not).
        local dx, dy = tx - vx, ty - vy
        local distance = math.sqrt(dx * dx + dy * dy)
        dx, dy = dx / math.max(distance, 0.001), dy / math.max(distance, 0.001)
        remaining = distance - vehicleExtent(veh, m, dx, dy) - (followDistance or DyomOptions.followDistance.default)
        if targetRef ~= target then
            local front = getElementMatrix(targetRef)
            remaining = remaining - vehicleExtent(targetRef, front, -dx, -dy)
            -- Side-by-side starts: wait until the predecessor's rear clears
            -- our nose before turning into its lane.
            if st.merging and front then
                local fx, fy = front[2][1], front[2][2]
                local room = (tx-vx)*fx + (ty-vy)*fy - vehicleExtent(veh,m,fx,fy)
                    - vehicleExtent(targetRef,front,-fx,-fy)
                -- Cars approaching from a different direction can join
                -- from further away even if the front car has stopped.
                if room < 0.5 and dist <= chaseState[ahead].distance + 4 then
                    remaining = 0
                else
                    st.merging = nil
                end
            end
        end
        local away = math.max(0, (tsx * dx + tsy * dy) * 180)
        local followSpeed = away + (remaining - away / 3.6 * FOLLOW_HEADWAY) * 3
        desired = clamp(followSpeed, 0, CHASE_FAR_SPEED)
        st.holding = remaining <= (st.holding and 0.5 or 0.1)
        if st.holding then desired = 0 end
    else
        st.holding = nil
        local attacker = carAhead(veh, targetRef, dist, now)
        if attacker then
            local ax, ay, az = getElementPosition(attacker)
            local asx, asy = getElementVelocity(attacker)
            local aheadSpeed = math.sqrt(asx * asx + asy * asy) * 180
            local _, _, ah = getElementRotation(attacker)
            local ar = math.rad(ah)
            aimX, aimY, aimZ, aimRef = ax + math.sin(ar) * RAM_GAP, ay - math.cos(ar) * RAM_GAP, az, attacker
            local dAhead = math.sqrt((ax - vx) ^ 2 + (ay - vy) ^ 2)
            desired = clamp(aheadSpeed + (dAhead - RAM_GAP) * 2.5, 0, CHASE_FAR_SPEED)
        else
            desired = dist > 60 and CHASE_FAR_SPEED or (dist > 25 and (CHASE_RAM_SPEED + CHASE_FAR_SPEED) / 2 or CHASE_RAM_SPEED)
            desired = math.max(desired, math.min(CHASE_FAR_SPEED, theirs + 15))
            if getElementType(targetRef) == "vehicle" then
                local lead = clamp(dist * 0.04, 0, 1.2)
                aimX, aimY = tx + tsx * 50 * lead, ty + tsy * 50 * lead
            end
        end
    end

    -- out of sight behind buildings: the road route there
    local rx2, ry2 = routeAim(st, veh, aimRef, vx, vy, vz, aimX, aimY, aimZ, now)
    if rx2 then aimX, aimY = rx2, ry2 end
    wanted = findRotation(vx, vy, aimX, aimY)

    -- the way ahead: about a second of driving, at least 7 m
    local reach = clamp(speed / 3.6, 7, 22)
    local free = desired > 0 and chaseHeading(st, veh, targetRef, vx, vy, vz, wanted, reach, now)
    if free then wanted = free elseif desired > 0 then desired = math.min(desired, 10) end
    local diff = ((wanted - heading + 180) % 360) - 180
    -- a sharp turn ahead: slow down for it
    if math.abs(diff) > 45 then desired = math.min(desired, 45) end

    local change = desired - speed
    local step = (change >= 0 and CHASE_ACCEL or CHASE_BRAKE) * dt / 1000
    speed = math.max(0, speed + clamp(change, -step, step))
    if remaining then
        -- A sudden stop can leave less than a full braking distance. Never
        -- command more travel this frame than the space still available.
        speed = math.min(speed, math.max(0, remaining) * 3600 / dt)
        if st.holding then speed, diff = 0, 0 end
    end
    st.speed = speed

    -- turn toward the aim while moving, never faster than the tyres allow at this speed
    local ms = speed / 3.6
    local rate = ms > 1 and math.min(CHASE_TURN_RATE, math.deg(CHASE_GRIP / ms)) or CHASE_TURN_RATE
    local maxTurn = rate * dt / 1000
    local newHeading = (heading + clamp(diff, -maxTurn, maxTurn)) % 360
    local rad = math.rad(newHeading)
    local nvx, nvy = -math.sin(rad) * speed / 180, math.cos(rad) * speed / 180
    if not (finite(newHeading) and finite(nvx) and finite(nvy) and finite(cvz) and finite(rx) and finite(ry)) then
        chaseState[veh] = nil   -- never feed NaN / infinity into the physics
        return
    end
    setElementRotation(veh, rx, ry, newHeading)
    setPedControlState(ped, "handbrake", false)
    setPedAnalogControlState(ped, "brake_reverse", 0)
    setElementVelocity(veh, nvx, nvy, cvz)
    local ax, ay = getElementAngularVelocity(veh)
    setElementAngularVelocity(veh, ax, ay, 0)   -- keep its own pitch and roll (bumps, landings)
    if not getVehicleEngineState(veh) then setVehicleEngineState(veh, true) end
end

local function flyPoliceHeli(veh, target)
    local hx, hy, hz = getElementPosition(veh)
    local tx, ty, tz = getElementPosition(target)
    local desiredZ = tz + 30
    local dx, dy = tx - hx, ty - hy
    local horiz = math.sqrt(dx * dx + dy * dy)
    local heading = findRotation(hx, hy, tx, ty)
    setElementRotation(veh, 0, 0, heading)

    -- circle about 25 m off the player so the gunner has a clear line (it used to hover right overhead)
    local speed = horiz > 30 and 0.32 or (horiz < 18 and -0.05 or 0.06)
    local vx = horiz > 4 and (dx / horiz) * speed or 0
    local vy = horiz > 4 and (dy / horiz) * speed or 0
    local vz = clamp((desiredZ - hz) * 0.03, -0.15, 0.15)
    setElementVelocity(veh, vx, vy, vz)
end

-------------------------------------------------------------------------------
-- The police officers this game has streamed in (kept up to date instead of scanning every ped five times a second)
-------------------------------------------------------------------------------
local function trackCop(ped)
    if isElement(ped) and getElementType(ped) == "ped" and type(getElementData(ped, "dyom:police")) == "table" then
        cops[ped] = true
    else
        cops[ped] = nil
    end
end
addEventHandler("onClientElementStreamIn", root, function() if getElementType(source) == "ped" then trackCop(source) end end)
addEventHandler("onClientElementStreamOut", root, function() cops[source], copDrivers[source] = nil, nil end)
addEventHandler("onClientElementDestroy", root, function() cops[source], copDrivers[source] = nil, nil end)
addEventHandler("onClientElementDataChange", root, function(key)
    if key == "dyom:police" and getElementType(source) == "ped" and isElementStreamedIn(source) then trackCop(source) end
end)
addEventHandler("onClientResourceStart", resourceRoot, function()
    for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do trackCop(ped) end
end)
DyomPoliceAI = {cops = cops, trackCop = trackCop}

-- How long the target's car has stood (nearly) still; nil while it moves
local function standingFor(vehicle, now)
    local vx, vy, vz = getElementVelocity(vehicle)
    if (vx * vx + vy * vy + vz * vz) * 180 * 180 > 8 * 8 then
        stoppedSince[vehicle] = nil
        return nil
    end
    stoppedSince[vehicle] = stoppedSince[vehicle] or now
    return now - stoppedSince[vehicle]
end

-- Up to 4 stars, officers on foot pull the driver out of a car that stands still (as in single player); the
-- server checks the distances and does it (server_wanted.lua). They walk to the driver's door first.
local DRAG = {maxStars = (DyomWanted and DyomWanted.COP_DRAG or {}).maxStars or 4, standMs = 1200, reach = 1.6,
    coolMs = 4000, approach = 30}
DyomPoliceAI.DRAG = DRAG
local function tryDrag(ped, st, target, x, y, z, now)
    if wantedState.stars > DRAG.maxStars then return false end
    local car = getPedOccupiedVehicle(target)
    if not car or getPedOccupiedVehicleSeat(target) ~= 0 or getVehicleType(car) ~= "Automobile" then return false end
    local still = standingFor(car, now)
    if not still or still < DRAG.standMs then return false end
    local matrix = getElementMatrix(car)
    if not matrix then return false end
    local minX, rear, _, maxX, front = getElementBoundingBox(car)
    local width = minX and (maxX - minX) / 2 or 1
    local doorX, doorY = DyomDoors.toWorld(matrix, DyomDoors.offset(0, "Automobile", width))
    local d = math.sqrt((doorX - x) ^ 2 + (doorY - y) ^ 2)
    if d > DRAG.approach then return false end
    if d > DRAG.reach then
        -- round the bumper first when on the far side (DyomDoors.approach)
        local wx, wy = DyomDoors.approach(matrix, 0, x, y, rear or -2.5, front or 2.5, width)
        C.moveTo(ped, st, x, y, wx, wy, d < 4, d > 6, false)
        return true
    end
    local tx, ty = getElementPosition(target)
    setElementRotation(ped, 0, 0, findRotation(x, y, tx, ty), "default", true)
    setPedControlState(ped, "forwards", false)
    if now - (dragAt[ped] or 0) > DRAG.coolMs then
        dragAt[ped] = now
        triggerServerEvent("dyom:copDrag", resourceRoot, ped, target)
    end
    return true
end

setTimer(function()
    if not missionActive or wantedState.stars <= 0 or dyomCutsceneActive then return end
    local dim = getElementDimension(localPlayer)
    local intId = getElementInterior(localPlayer)
    if dim == 0 then return end

    local now = getTickCount()
    local spotted = false
    for ped in pairs(cops) do
        local info = isElement(ped) and getElementData(ped, "dyom:police")
        if type(info) == "table" and not isPedDead(ped) and isElementSyncer(ped)
            and getElementDimension(ped) == dim and getElementInterior(ped) == intId then

            local x, y, z = getElementPosition(ped)
            local target, dist = nearestLivingPlayer(x, y, z, dim, intId)
            -- co-op: the server prioritises the host within pursuit range (server_ped_sync.lua)
            local assigned = getElementData(ped, "dyom:target")
            if isElement(assigned) and not getElementData(assigned,"dyom:incapacitated") and not isPedDead(assigned) and getElementAlpha(assigned) > 0
                and getElementDimension(assigned) == dim and getElementInterior(assigned) == intId then
                local ax, ay, az = getElementPosition(assigned)
                local ad = getDistanceBetweenPoints3D(x, y, z, ax, ay, az)
                if ad <= 120 then target, dist = assigned, ad end
            end
            if target then
                local tx, ty, tz = getElementPosition(target)
                local clear = dist <= 55 and isLineOfSightClear(x, y, z + 0.7, tx, ty, tz + 0.7,
                    true, true, false, true, false, false, false, ped)
                if clear or dist <= 22 then spotted = true end

                local veh = getPedOccupiedVehicle(ped)
                if veh then
                    if info.isHeli then
                        -- the gunfire is each player's own game (DyomHeliGuns below)
                        if getVehicleOccupant(veh, 0) == ped then flyPoliceHeli(veh, target) end
                    else
                        local targetCar = getPedOccupiedVehicle(target)
                        local still = targetCar and standingFor(targetCar, now)
                        local shouldExit = (not targetCar and dist <= 18)
                            or (still and still > 800 and dist <= 16)   -- the player's car has stopped: get out
                            or isVehicleBlown(veh)
                            or getElementHealth(veh) < 320
                        if shouldExit then
                            copDrivers[ped] = nil
                            -- stop the car first, then press exit once (repeated presses can re-enter)
                            if getVehicleOccupant(veh, 0) == ped then
                                setPedAnalogControlState(ped, "accelerate", 0)
                                setPedAnalogControlState(ped, "vehicle_left", 0)
                                setPedAnalogControlState(ped, "vehicle_right", 0)
                                setPedControlState(ped, "handbrake", true)
                                local vx, vy = getElementVelocity(veh)
                                setElementVelocity(veh, vx * 0.6, vy * 0.6, select(3, getElementVelocity(veh)))
                            end
                            if now - (lastExit[ped] or 0) > 1500 then
                                lastExit[ped] = now
                                setPedControlState(ped, "enter_exit", true)
                                setTimer(function()
                                    if isElement(ped) and isElementSyncer(ped) then
                                        setPedControlState(ped, "enter_exit", false)
                                    end
                                end, 120, 1)
                            end
                        else
                            -- the driver is driven every frame (below) by the mission drivers' pursuit: road routes
                            -- out of sight, feelers for walls, grip-limited turns, a line of cars behind the player
                            if getVehicleOccupant(veh, 0) == ped then
                                copDrivers[ped] = {veh = veh, target = target, dist = dist, expire = now + 450}
                            end
                            copDriveby(ped, veh, target, x, y, z, tx, ty, tz, dist, info.accuracy)
                        end
                    end
                else
                    copDrivers[ped] = nil
                    -- On-foot police combat: gunmen use cover and fire in bursts, others close in and strike;
                    -- a driver standing still is pulled out of the car
                    clearCopControls(ped)
                    local st = copState[ped]
                    if not st then
                        st = { phase = math.random(0, 1249) }
                        copState[ped] = st
                    end
                    local acc = info.accuracy or 25
                    if tryDrag(ped, st, target, x, y, z, now) then
                        -- walking to the door / pulling the driver out
                    elseif C.isGun(getPedWeapon(ped), getPedTotalAmmo(ped)) then
                        C.gunfight(ped, st, target, {
                            approach = (dist > 26 or not clear), sprintFrom = 14,
                            hold = false, noCover = true, rush = false,
                            -- wide spread at low accuracy (2 stars is about 2.7 m scatter, tighter at 4-6 stars)
                            spread = ((100 - acc) / 100) * 3.6, range = 40,
                            accuracy = acc, pauseScale = 1.3,
                        })
                    else
                        -- nightstick: sprint up, then swing only now and then (works standing still as well)
                        C.melee(ped, st, x, y, z, tx, ty, tz, { interval = 1700 })
                    end
                end
            end
        end
    end

    if spotted and (now - lastSpotReport) >= 1200 then
        lastSpotReport = now
        triggerServerEvent("dyom:wantedSpotted", resourceRoot)
    end
end, 200, 0)

-- police drivers: every frame, like the mission's chasing drivers
addEventHandler("onClientPreRender", root, function(timeSlice)
    if not missionActive then return end
    local now = getTickCount()
    for ped, job in pairs(copDrivers) do
        if not isElement(ped) or not isElement(job.veh) or not isElement(job.target) or now > job.expire
            or isPedDead(ped) or getPedOccupiedVehicle(ped) ~= job.veh or not isElementSyncer(job.veh)
            or dyomCutsceneActive then
            copDrivers[ped] = nil
        else
            local x, y, z = getElementPosition(job.veh)
            local tx, ty, tz = getElementPosition(job.target)
            dyomPursuitDrive(ped, job.veh, job.target, getDistanceBetweenPoints3D(x, y, z, tx, ty, tz), "ram", timeSlice)
        end
    end
end)

-------------------------------------------------------------------------------
-- Police helicopter gunfire (above 3 stars). Each player's own game fires at that player from the helicopters
-- near them, so everyone in co-op is shot at and the hits count where they land: an M4 attached under the
-- helicopter, in bursts, while the gunner can see the player.
-------------------------------------------------------------------------------
local HELI = {minStars = 4, range = 90, burstMs = {1200, 2000}, pauseMs = {2200, 3600}, damage = 6}
local heliGuns = setmetatable({}, { __mode = "k" })   -- [heli] = {weapon=, fireUntil=, nextAt=}
DyomHeliGuns = {HELI = HELI, guns = heliGuns}

local function dropGun(heli)
    local g = heliGuns[heli]
    heliGuns[heli] = nil
    if g and isElement(g.weapon) then destroyElement(g.weapon) end
end
function DyomHeliGuns.clear()
    for heli in pairs(heliGuns) do dropGun(heli) end
end

local function heliGun(heli)
    local g = heliGuns[heli]
    if g and isElement(g.weapon) then return g end
    local x, y, z = getElementPosition(heli)
    local weapon = createWeapon and createWeapon("m4", x, y, z - 1.2)
    if not weapon then return nil end
    setElementDimension(weapon, getElementDimension(heli))
    setElementInterior(weapon, getElementInterior(heli))
    setElementAlpha(weapon, 0)
    attachElements(weapon, heli, 0, 1.3, -1.2)
    setElementData(weapon, "dyom:heliGun", true, false)
    pcall(setWeaponProperty, weapon, "damage", HELI.damage)
    pcall(setWeaponFlags, weapon, "shoot_if_target_out_of_range", false)
    local now = getTickCount()
    g = {weapon = weapon, fireUntil = 0, nextAt = now + math.random(900, 2000)}
    heliGuns[heli] = g
    return g
end

setTimer(function()
    local live = {}
    if missionActive and wantedState.stars >= HELI.minStars and not dyomCutsceneActive
        and not isPedDead(localPlayer) and not getElementData(localPlayer, "dyom:incapacitated") then
        local px, py, pz = getElementPosition(localPlayer)
        local now = getTickCount()
        for ped in pairs(cops) do
            local info = isElement(ped) and getElementData(ped, "dyom:police")
            local heli = type(info) == "table" and info.isHeli and getPedOccupiedVehicle(ped)
            if heli and getVehicleOccupant(heli, 0) == ped and not isPedDead(ped) and not isVehicleBlown(heli) then
                local hx, hy, hz = getElementPosition(heli)
                local d = getDistanceBetweenPoints3D(hx, hy, hz, px, py, pz)
                local g = d <= HELI.range and heliGun(heli)
                if g then
                    live[heli] = true
                    if now >= g.nextAt then
                        g.fireUntil = now + math.random(HELI.burstMs[1], HELI.burstMs[2])
                        g.nextAt = g.fireUntil + math.random(HELI.pauseMs[1], HELI.pauseMs[2])
                    end
                    local sight = isLineOfSightClear(hx, hy, hz - 1.6, px, py, pz + 0.5, true, false, false, true,
                        false, false, false, heli)
                    setWeaponTarget(g.weapon, localPlayer, 3)
                    setWeaponState(g.weapon, (now < g.fireUntil and sight) and "firing" or "ready")
                end
            end
        end
    end
    for heli in pairs(heliGuns) do
        if not live[heli] then dropGun(heli) end
    end
end, 200, 0)

-------------------------------------------------------------------------------
-- Wanted Level Status HUD (evading progress / locked badge)
-------------------------------------------------------------------------------
dyomHudProviders = dyomHudProviders or {}
dyomHudProviders[#dyomHudProviders + 1] = function()
    if not missionActive or wantedState.stars <= 0 then return nil end
    if wantedState.locked then
        return { { text = "WANTED LOCKED (" .. wantedState.stars .. "*)", color = tocolor(255, 95, 95, 240) } }
    elseif wantedState.evade > 0.12 then
        return { { text = "EVADING POLICE...", color = tocolor(130, 215, 255, 240), scale = 0.95,
            bar = { clamp(wantedState.evade, 0, 1), 95, 195, 255 } } }
    end
end
