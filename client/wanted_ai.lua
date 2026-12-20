-- Client-side Police AI (building-avoidant ramming pursuit, foot officers, helicopter),
-- Smart open-ground spawn finder, Crime Reporter, and Wanted HUD.

local W = DyomWanted
local C = DyomCombat
local sw, sh = guiGetScreenSize()

local missionActive = false
local wantedState = { stars = 0, locked = false, disabled = false, evade = 0 }
local lastShootReport = 0
local lastSpotReport = 0
local stuckTimers = {}   -- [vehicle] = tick when speed was near zero
local reverseUntil = {}  -- [vehicle] = { untilTick, steerDir }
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
for _, ev in ipairs({ "dyom:wantedSync", "dyom:wantedAdvance", "dyom:wantedFindSpawn" }) do
    addEvent(ev, true)
end

addEventHandler("dyom:started", resourceRoot, function()
    missionActive = true
    wantedState = { stars = 0, locked = false, disabled = false, evade = 0 }
    stuckTimers = {}
    reverseUntil = {}
end)

local function resetWantedClient()
    missionActive = false
    wantedState = { stars = 0, locked = false, disabled = false, evade = 0 }
    stuckTimers = {}
    reverseUntil = {}
end
addEventHandler("dyom:ended", resourceRoot, resetWantedClient)
addEventHandler("dyom:banner", resourceRoot, resetWantedClient)

addEventHandler("dyom:wantedSync", resourceRoot, function(stars, locked, disabled, evade)
    wantedState.stars = tonumber(stars) or 0
    wantedState.locked = locked == true
    wantedState.disabled = disabled == true
    wantedState.evade = tonumber(evade) or 0
end)

addEventHandler("dyom:wantedAdvance", resourceRoot, function(stageIdx)
    triggerServerEvent("dyom:skipCutscene", resourceRoot, stageIdx)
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
    if DyomView and DyomView.correctedShot then hitEl=DyomView.correctedShot.element end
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
    if not missionActive or not isElement(attacker) or getElementType(attacker) ~= "ped" then return end
    local info = getElementData(attacker, "dyom:police")
    if type(info) ~= "table" or not loss or loss <= 0 then return end

    local tier = tonumber(info.tier) or 1
    local mult = tier <= 2 and 0.42 or (tier <= 4 and 0.52 or 0.62)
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

-- Cast a whisker ray that detects buildings & static objects ONLY (ignores vehicles & peds so cops ram players)
local function castObstacleWhisker(veh, vx, vy, vz, headingDeg, offsetDeg, length)
    local rad = math.rad(headingDeg + offsetDeg)
    local fx, fy = -math.sin(rad), math.cos(rad)
    local sx, sy, sz = vx + fx * 2.4, vy + fy * 2.4, vz + 0.55
    local ex, ey, ez = sx + fx * length, sy + fy * length, sz
    local hit, hx, hy = processLineOfSight(sx, sy, sz, ex, ey, ez,
        true, false, false, true, false, false, false, false, veh)
    if not hit then return 1.0 end
    local d = getDistanceBetweenPoints2D(sx, sy, hx, hy)
    return clamp(d / length, 0, 1)
end

local function drivePoliceVehicle(ped, veh, target, dist, follow)
    local vx, vy, vz = getElementPosition(veh)
    local targetRef = getPedOccupiedVehicle(target) or target
    local tx, ty, tz = getElementPosition(targetRef)

    -- Lead moving targets slightly to intercept & ram them effectively
    if getElementType(targetRef) == "vehicle" then
        local tvx, tvy = getElementVelocity(targetRef)
        local lead = clamp(dist * 0.04, 0, 1.2)
        tx = tx + tvx * 50 * lead
        ty = ty + tvy * 50 * lead
    end

    local _, _, heading = getElementRotation(veh)
    local desired = findRotation(vx, vy, tx, ty)
    local diff = ((desired - heading + 180) % 360) - 180

    local svx, svy, svz = getElementVelocity(veh)
    local speed = math.sqrt(svx * svx + svy * svy + svz * svz) * 180
    local now = getTickCount()

    -- 5-whisker building/object avoidance (center, ±25°, ±55°)
    local cClear  = castObstacleWhisker(veh, vx, vy, vz, heading,   0, 14)
    local l1Clear = castObstacleWhisker(veh, vx, vy, vz, heading,  25, 11)
    local r1Clear = castObstacleWhisker(veh, vx, vy, vz, heading, -25, 11)
    local l2Clear = castObstacleWhisker(veh, vx, vy, vz, heading,  55,  8)
    local r2Clear = castObstacleWhisker(veh, vx, vy, vz, heading, -55,  8)

    local leftOpen  = (l1Clear + l2Clear) * 0.5
    local rightOpen = (r1Clear + r2Clear) * 0.5

    -- Check if currently executing a reverse-unstuck maneuver
    local rev = reverseUntil[veh]
    if rev and now < rev.untilTick then
        setPedAnalogControlState(ped, "accelerate", 0)
        setPedAnalogControlState(ped, "brake_reverse", 0.85)
        setPedControlState(ped, "handbrake", false)
        setPedAnalogControlState(ped, "vehicle_left",  rev.steerDir < 0 and 1.0 or 0)
        setPedAnalogControlState(ped, "vehicle_right", rev.steerDir >= 0 and 1.0 or 0)
        return
    elseif rev then
        reverseUntil[veh] = nil
    end

    -- Trigger reverse-and-turn immediately if nose is blocked by a building or wedged
    local noseBlocked = (cClear < 0.25 and l1Clear < 0.35 and r1Clear < 0.35)
    if (speed < 4 and dist > 14) or noseBlocked then
        stuckTimers[veh] = stuckTimers[veh] or now
        if noseBlocked or (now - stuckTimers[veh]) > 1300 then
            local steerDir = (leftOpen >= rightOpen) and 1 or -1
            reverseUntil[veh] = { untilTick = now + 1350, steerDir = steerDir }
            stuckTimers[veh] = nil
            return
        end
    else
        stuckTimers[veh] = nil
    end

    -- Combine pursuit heading with building-avoidance steering
    local steerAngle = diff
    local avoiding = false
    local rammingPlayer = (not follow and dist <= 20 and math.abs(diff) <= 30 and cClear > 0.35)

    if not rammingPlayer then
        if cClear < 0.85 or l1Clear < 0.7 or r1Clear < 0.7 then
            avoiding = true
            local avoidBias = (leftOpen - rightOpen) * 95
            if math.abs(avoidBias) < 18 and cClear < 0.65 then
                avoidBias = (diff >= 0 and 55 or -55)
            end
            steerAngle = clamp(diff * 0.35 + avoidBias, -90, 90)
        end
    end

    local steerScale = math.min(1.0, math.abs(steerAngle) / 34)
    setPedAnalogControlState(ped, "vehicle_left",  steerAngle > 2.5 and steerScale or 0)
    setPedAnalogControlState(ped, "vehicle_right", steerAngle < -2.5 and steerScale or 0)

    local targetSpeed
    if rammingPlayer then
        targetSpeed = 95 -- full ram into the player!
    elseif avoiding then
        targetSpeed = 26 * math.max(0.45, cClear)
    else
        targetSpeed = dist > 45 and 82 or (dist > 22 and 58 or 36)
        if math.abs(steerAngle) > 55 then targetSpeed = 24 end
    end

    if follow and not avoiding then
        -- escort: keep roughly 10 m behind the target, matching its speed
        local tsx, tsy, tsz = getElementVelocity(targetRef)
        local theirs = math.sqrt(tsx * tsx + tsy * tsy + tsz * tsz) * 180
        targetSpeed = dist < 7 and 0 or clamp(theirs + (dist - 10) * 2.2, 0, 75)
    end
    setPedAnalogControlState(ped, "accelerate", speed < targetSpeed and 0.9 or 0)
    setPedAnalogControlState(ped, "brake_reverse", speed > targetSpeed + 18 and 0.55 or 0)
    setPedControlState(ped, "handbrake", not avoiding and math.abs(steerAngle) > 78 and speed > 32)
end

-- Mission driver AI ("attack player" / "follow player"): the vehicle is moved by script, like a moving object.
-- It always moves forward at a smoothly changing speed while its heading turns toward the target, so it rotates
-- while moving instead of stopping to turn. Called every frame from client/actors.lua.
-- DYOM's drivers (GTA's own car AI, max speed 60 = about 180 km/h) chase hard; ours used to cap at 65 km/h,
-- turn at the same rate at any speed, and drive straight off embankments and bridges toward the player, flying
-- through the air with the heading still forced. Now:
--  * the speed depends on the distance (far behind: flat out, close: ram speed) and slows for a sharp turn;
--  * at speed it turns no faster than a car can grip (CHASE_GRIP), so it sweeps round instead of pivoting;
--  * it looks ahead for walls, drops and water and takes the nearest clear direction (or brakes);
--  * off the ground it is left to physics (it lands, then carries on).
local CHASE_TURN_RATE = 150     -- degrees per second at low speed
local CHASE_GRIP = 9.0          -- m/s^2 sideways: the turn rate at speed v is at most grip / v
local CHASE_RAM_SPEED = 85      -- km/h when close (ramming)
local CHASE_FAR_SPEED = 125     -- km/h when far behind
local CHASE_ACCEL = 30          -- km/h per second
local CHASE_BRAKE = 90          -- km/h per second
local CHASE_DROP = 3.5          -- a fall this deep (m) ahead is a ledge, not a slope
local chaseSpeed = {}           -- [vehicle] = the speed this script wants (not read back, so GTA's brakes cannot stall it)

local function finite(v) return v == v and v ~= math.huge and v ~= -math.huge end

-- is the way ahead along this heading drivable: no wall, no ledge, no deep water
local function clearAhead(veh, targetRef, x, y, z, heading, reach)
    local rad = math.rad(heading)
    local ax, ay = x - math.sin(rad) * reach, y + math.cos(rad) * reach
    local hit, _, _, _, element = processLineOfSight(x, y, z + 0.6, ax, ay, z + 0.6, true, true, false, true, false,
        false, false, false, veh)
    if hit and element ~= targetRef then return false end
    local ground = getGroundPosition(ax, ay, z + 3)
    if not ground or ground == 0 or z - ground > CHASE_DROP then return false end
    local water = getWaterLevel and getWaterLevel(ax, ay, z)
    if water and water > ground + 0.8 then return false end
    return true
end

-- the nearest clear heading to the wanted one (nil: nowhere to go)
local function chaseHeading(veh, targetRef, x, y, z, wanted, reach)
    for _, offset in ipairs({0, 18, -18, 36, -36, 60, -60, 90, -90}) do
        local h = (wanted + offset) % 360
        if clearAhead(veh, targetRef, x, y, z, h, reach) then return h end
    end
end

function dyomPursuitDrive(ped, veh, target, dist, mode, dt)
    dt = clamp(dt or 16, 1, 100)
    local vx, vy, vz = getElementPosition(veh)
    local targetRef = getPedOccupiedVehicle(target) or target
    local tx, ty = getElementPosition(targetRef)
    local tsx, tsy, tsz = getElementVelocity(targetRef)
    local theirs = math.sqrt(tsx * tsx + tsy * tsy + tsz * tsz) * 180
    local rx, ry, heading = getElementRotation(veh)
    local cvx, cvy, cvz = getElementVelocity(veh)
    local actual = math.sqrt(cvx * cvx + cvy * cvy) * 180

    -- in the air (off a ramp, a kerb at speed, a ledge): physics until it lands
    if isVehicleOnGround and not isVehicleOnGround(veh) then
        chaseSpeed[veh] = actual
        return
    end
    local speed = chaseSpeed[veh] or actual

    if mode ~= "follow" and getElementType(targetRef) == "vehicle" then
        -- ram: aim a little ahead of a moving target
        local lead = clamp(dist * 0.04, 0, 1.2)
        tx, ty = tx + tsx * 50 * lead, ty + tsy * 50 * lead
    end
    local wanted = findRotation(vx, vy, tx, ty)

    local desired, holding
    if mode == "follow" then
        holding = dist < 7 and theirs < 3
        desired = holding and 0 or clamp(theirs + (dist - 12) * 3, 15, CHASE_FAR_SPEED)
    else
        desired = dist > 60 and CHASE_FAR_SPEED or (dist > 25 and (CHASE_RAM_SPEED + CHASE_FAR_SPEED) / 2 or CHASE_RAM_SPEED)
        desired = math.max(desired, math.min(CHASE_FAR_SPEED, theirs + 15))
    end

    -- the way ahead: about a second of driving, at least 7 m
    local reach = clamp(speed / 3.6, 7, 22)
    local free = desired > 0 and chaseHeading(veh, targetRef, vx, vy, vz, wanted, reach)
    if free then wanted = free elseif desired > 0 then desired = math.min(desired, 12) end
    local diff = ((wanted - heading + 180) % 360) - 180
    -- a sharp turn ahead: slow down for it
    if math.abs(diff) > 45 then desired = math.min(desired, 45) end

    local change = desired - speed
    local step = (change >= 0 and CHASE_ACCEL or CHASE_BRAKE) * dt / 1000
    speed = math.max(0, speed + clamp(change, -step, step))
    chaseSpeed[veh] = speed

    -- turn toward the target while moving, never faster than the tyres allow at this speed
    local ms = speed / 3.6
    local rate = ms > 1 and math.min(CHASE_TURN_RATE, math.deg(CHASE_GRIP / ms)) or CHASE_TURN_RATE
    local maxTurn = rate * dt / 1000
    local newHeading = (heading + clamp(diff, -maxTurn, maxTurn)) % 360
    local rad = math.rad(newHeading)
    local nvx, nvy = -math.sin(rad) * speed / 180, math.cos(rad) * speed / 180
    if not (finite(newHeading) and finite(nvx) and finite(nvy) and finite(cvz) and finite(rx) and finite(ry)) then
        chaseSpeed[veh] = nil   -- never feed NaN / infinity into the physics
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

    local speed = horiz > 26 and 0.32 or 0.08
    local vx = horiz > 4 and (dx / horiz) * speed or 0
    local vy = horiz > 4 and (dy / horiz) * speed or 0
    local vz = clamp((desiredZ - hz) * 0.03, -0.15, 0.15)
    setElementVelocity(veh, vx, vy, vz)
end

setTimer(function()
    if not missionActive or wantedState.stars <= 0 or dyomCutsceneActive then return end
    local dim = getElementDimension(localPlayer)
    local intId = getElementInterior(localPlayer)
    if dim == 0 then return end

    local spotted = false
    for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do
        local info = getElementData(ped, "dyom:police")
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
                        if getVehicleOccupant(veh, 0) == ped then
                            flyPoliceHeli(veh, target)
                        elseif clear and dist <= 75 then
                            setPedAimTarget(ped, tx, ty, tz + 0.3)
                            setPedControlState(ped, "vehicle_fire", math.random(100) <= 26)
                        else
                            setPedControlState(ped, "vehicle_fire", false)
                        end
                    else
                        local targetInVeh = isPedInVehicle(target)
                        local shouldExit = (not targetInVeh and dist <= 18)
                            or (dist <= 10 and not targetInVeh)
                            or isVehicleBlown(veh)
                            or getElementHealth(veh) < 320
                        if shouldExit then
                            -- stop the car first, then press exit once (repeated presses can re-enter)
                            if getVehicleOccupant(veh, 0) == ped then
                                setPedAnalogControlState(ped, "accelerate", 0)
                                setPedAnalogControlState(ped, "vehicle_left", 0)
                                setPedAnalogControlState(ped, "vehicle_right", 0)
                                setPedControlState(ped, "handbrake", true)
                            end
                            local tickNow = getTickCount()
                            if tickNow - (lastExit[ped] or 0) > 1500 then
                                lastExit[ped] = tickNow
                                setPedControlState(ped, "enter_exit", true)
                                setTimer(function()
                                    if isElement(ped) and isElementSyncer(ped) then
                                        setPedControlState(ped, "enter_exit", false)
                                    end
                                end, 120, 1)
                            end
                        else
                            if getVehicleOccupant(veh, 0) == ped then drivePoliceVehicle(ped, veh, target, dist) end
                            copDriveby(ped, veh, target, x, y, z, tx, ty, tz, dist, info.accuracy)
                        end
                    end
                else
                    -- On-foot police combat: gunmen use cover and fire in bursts, others close in and strike
                    clearCopControls(ped)
                    local st = copState[ped]
                    if not st then
                        st = { phase = math.random(0, 1249) }
                        copState[ped] = st
                    end
                    local acc = info.accuracy or 25
                    if C.isGun(getPedWeapon(ped), getPedTotalAmmo(ped)) then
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

    if spotted and (getTickCount() - lastSpotReport) >= 1200 then
        lastSpotReport = getTickCount()
        triggerServerEvent("dyom:wantedSpotted", resourceRoot)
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
