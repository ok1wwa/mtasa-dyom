-- Client-side Police AI (building-avoidant ramming pursuit, foot officers, helicopter),
-- Smart open-ground spawn finder, Crime Reporter, Wanted HUD & Editor "Police" category.

local W = DyomWanted
local D = DyomOptions
local L = DyomLayout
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
        if not isPedDead(p) and getElementAlpha(p) > 0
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

local function clearCopControls(ped)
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

-- Escort driving for "follow player": proportional steering, speed matched to the target, no handbrake turns.
local function driveFollowVehicle(ped, veh, target, dist)
    local vx, vy, vz = getElementPosition(veh)
    local targetRef = getPedOccupiedVehicle(target) or target
    local tx, ty = getElementPosition(targetRef)
    local tsx, tsy, tsz = getElementVelocity(targetRef)
    local theirs = math.sqrt(tsx * tsx + tsy * tsy + tsz * tsz) * 180
    local _, _, heading = getElementRotation(veh)
    local svx, svy, svz = getElementVelocity(veh)
    local speed = math.sqrt(svx * svx + svy * svy + svz * svz) * 180
    local now = getTickCount()

    local diff = ((findRotation(vx, vy, tx, ty) - heading + 180) % 360) - 180

    -- reverse-and-turn when the target is behind us, or when wedged against something
    local rev = reverseUntil[veh]
    if rev and now < rev.untilTick then
        setPedAnalogControlState(ped, "accelerate", 0)
        setPedAnalogControlState(ped, "brake_reverse", 0.8)
        setPedControlState(ped, "handbrake", false)
        setPedAnalogControlState(ped, "vehicle_left",  rev.steerDir < 0 and 1.0 or 0)
        setPedAnalogControlState(ped, "vehicle_right", rev.steerDir >= 0 and 1.0 or 0)
        return
    elseif rev then
        reverseUntil[veh] = nil
    end
    local cClear  = castObstacleWhisker(veh, vx, vy, vz, heading,   0, 12)
    local l1Clear = castObstacleWhisker(veh, vx, vy, vz, heading,  30, 9)
    local r1Clear = castObstacleWhisker(veh, vx, vy, vz, heading, -30, 9)
    local wedged = (speed < 3 and dist > 12) or (cClear < 0.2 and l1Clear < 0.4 and r1Clear < 0.4)
    if wedged or (math.abs(diff) > 125 and dist > 9 and speed < 14) then
        stuckTimers[veh] = stuckTimers[veh] or now
        if not wedged or now - stuckTimers[veh] > 1200 then
            -- reverse while steering so the nose swings toward the target
            reverseUntil[veh] = { untilTick = now + 1300, steerDir = (diff >= 0) and -1 or 1 }
            stuckTimers[veh] = nil
            return
        end
    else
        stuckTimers[veh] = nil
    end

    -- steering: proportional, softened near the target, nudged away from walls
    local steer = diff
    if cClear < 0.8 or l1Clear < 0.6 or r1Clear < 0.6 then
        steer = clamp(diff * 0.5 + (l1Clear - r1Clear) * 60, -90, 90)
    end
    local lock = clamp(math.abs(steer) / 28, 0, 1)
    if speed > 45 then lock = lock * 0.6 end            -- gentler at speed, avoids spinning out
    setPedAnalogControlState(ped, "vehicle_left",  steer > 1.5 and lock or 0)
    setPedAnalogControlState(ped, "vehicle_right", steer < -1.5 and lock or 0)

    -- speed: match the target, close the gap when far, never stop dead in a turn
    local targetSpeed
    if dist > 14 then
        targetSpeed = clamp(theirs + (dist - 14) * 2.2, 18, 75)
    else
        targetSpeed = theirs * 0.95
    end
    if math.abs(diff) > 50 then targetSpeed = math.min(targetSpeed, 20) end
    if cClear < 0.6 then targetSpeed = math.min(targetSpeed, 14 + 20 * cClear) end
    local holding = dist < 7 and theirs < 3                 -- target stopped and we are next to it: wait
    if holding then targetSpeed = 0 end
    setPedAnalogControlState(ped, "accelerate", (not holding and speed < targetSpeed) and clamp((targetSpeed - speed) / 15 + 0.35, 0.35, 0.9) or 0)
    setPedAnalogControlState(ped, "brake_reverse", speed > targetSpeed + 8 and 0.4 or 0)
    setPedControlState(ped, "handbrake", holding and speed < 8)
end

-- Used by the actors' driver AI (client/actors.lua): mode "ram" hunts the target like police, "follow" escorts it.
function dyomPursuitDrive(ped, veh, target, dist, mode)
    if mode == "follow" then
        driveFollowVehicle(ped, veh, target, dist)
    else
        drivePoliceVehicle(ped, veh, target, dist, false)
    end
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
                        elseif getVehicleOccupant(veh, 0) == ped then
                            drivePoliceVehicle(ped, veh, target, dist)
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

-------------------------------------------------------------------------------
-- Integrate "Police" category into Mission Editor's Objectives tab
-------------------------------------------------------------------------------
local liveMission = nil
local policeIntegrated = false
local objCatCombo, objTypeCombo, objTextEdit, objLimitEdit, objListGrid
local origAddObjBtn, customPoliceAddBtn
local POLICE_CAT_INDEX = nil
local POLICE_TYPES_LIST = {
    { "setWantedLevel",     "Set wanted level" },
    { "clearWantedLevel",   "Clear wanted level" },
    { "disableWantedLevel", "Turn off wanted level (mission)" },
}

local function describeWantedObjective(o)
    local t = o.type
    local d = D.names[t] or t
    if t == "setWantedLevel" then
        d = ("Set wanted: %d★%s"):format(tonumber(o.stars) or 2, o.lockWanted and " (Locked)" or "")
    elseif t == "clearWantedLevel" then
        d = "Clear wanted level"
    elseif t == "disableWantedLevel" then
        d = "Turn off wanted level"
    end
    if (o.timeLimit or 0) > 0 then d = d .. " [limit " .. o.timeLimit .. "s]" end
    return d
end

local function patchPoliceGridRows()
    if not isElement(objListGrid) or not liveMission or type(liveMission.objectives) ~= "table" then return end
    local count = guiGridListGetRowCount(objListGrid)
    for i = 1, math.min(count, #liveMission.objectives) do
        local o = liveMission.objectives[i]
        if o and W.OBJECTIVE_TYPES[o.type] then
            guiGridListSetItemText(objListGrid, i - 1, 2, "Police", false, false)
            guiGridListSetItemText(objListGrid, i - 1, 3, describeWantedObjective(o), false, false)
        end
    end
end

local origToJSON = toJSON
toJSON = function(val, compact, pretty)
    if type(val) == "table" and type(val.peds) == "table"
        and type(val.vehicles) == "table" and type(val.objectives) == "table" then
        liveMission = val
        setTimer(patchPoliceGridRows, 0, 1)
    end
    return origToJSON(val, compact, pretty)
end

addEventHandler("dyom:missionData", resourceRoot, function(m)
    if type(m) == "table" then
        liveMission = m
        setTimer(patchPoliceGridRows, 60, 1)
    end
end, true, "low")

local function syncPoliceAddBtn()
    if not (isElement(objCatCombo) and isElement(origAddObjBtn) and isElement(customPoliceAddBtn)) then return end
    local bx, by = guiGetPosition(origAddObjBtn, false)
    local bw, bh = guiGetSize(origAddObjBtn, false)
    guiSetPosition(customPoliceAddBtn, bx, by, false)
    guiSetSize(customPoliceAddBtn, bw, bh, false)

    local isPol = (guiComboBoxGetSelected(objCatCombo) == POLICE_CAT_INDEX)
    local isNative = (L and type(L.isNative) == "function" and L.isNative()) or false
    guiSetAlpha(customPoliceAddBtn, isNative and 1 or 0)

    if isPol then
        guiSetVisible(customPoliceAddBtn, true)
        guiBringToFront(customPoliceAddBtn)
        guiSetVisible(origAddObjBtn, not isNative)
    else
        guiSetVisible(customPoliceAddBtn, false)
        guiSetVisible(origAddObjBtn, true)
    end
end

local function integratePoliceCategory()
    if policeIntegrated or not L or not isElement(L.objectives) then return end
    local sc = L.scale or 1

    local combos, edits = {}, {}
    for _, child in ipairs(getElementChildren(L.objectives)) do
        local kind = getElementType(child)
        if kind == "gui-combobox" then combos[#combos + 1] = child
        elseif kind == "gui-edit" then edits[#edits + 1] = child
        elseif kind == "gui-gridlist" then objListGrid = child
        elseif kind == "gui-button" and guiGetText(child) == "Add objective" and not origAddObjBtn then
            origAddObjBtn = child
        end
    end

    table.sort(combos, function(a, b) return (guiGetPosition(a, false)) < (guiGetPosition(b, false)) end)
    table.sort(edits,  function(a, b) return select(2, guiGetPosition(a, false)) < select(2, guiGetPosition(b, false)) end)
    objCatCombo, objTypeCombo = combos[1], combos[2]
    objTextEdit, objLimitEdit = edits[1], edits[2]
    if not (isElement(objCatCombo) and isElement(objTypeCombo) and isElement(origAddObjBtn)) then return end

    policeIntegrated = true
    local cw = guiGetSize(objCatCombo, false)
    guiSetSize(objCatCombo, cw, 260 * sc, false)
    POLICE_CAT_INDEX = guiComboBoxAddItem(objCatCombo, "Original: Wanted")

    -- Create click-interceptor overlay WITHOUT registering a duplicate button in L.styleButton
    local bx, by = guiGetPosition(origAddObjBtn, false)
    local bw, bh = guiGetSize(origAddObjBtn, false)
    customPoliceAddBtn = guiCreateButton(bx, by, bw, bh, "Add objective", false, L.objectives)
    guiSetAlpha(customPoliceAddBtn, 0)
    guiSetVisible(customPoliceAddBtn, false)

    -- Keep overlay aligned if theme switches (Paper Dossier / Neon / Default MTA GUI)
    for _, fnName in ipairs({ "useNative", "setTheme", "applyTheme" }) do
        if type(L[fnName]) == "function" then
            local origFn = L[fnName]
            L[fnName] = function(...)
                local res = origFn(...)
                setTimer(syncPoliceAddBtn, 0, 1)
                return res
            end
        end
    end

    addEventHandler("onClientGUIComboBoxAccepted", objCatCombo, function()
        local isPol = (guiComboBoxGetSelected(objCatCombo) == POLICE_CAT_INDEX)
        if isPol then
            guiComboBoxClear(objTypeCombo)
            for _, item in ipairs(POLICE_TYPES_LIST) do
                guiComboBoxAddItem(objTypeCombo, item[2])
            end
            guiComboBoxSetSelected(objTypeCombo, 0)
        end
        syncPoliceAddBtn()
    end, false, "low")

    addEventHandler("onClientGUIClick", customPoliceAddBtn, function(btn, state)
        if btn ~= "left" or (state and state ~= "up") then return end
        if not liveMission then
            return outputChatBox("[Editor] Place a player start first.", 120, 220, 255)
        end
        if #liveMission.objectives >= 100 then
            return outputChatBox("[Editor] Objective limit reached (100).", 120, 220, 255)
        end
        local picked = POLICE_TYPES_LIST[guiComboBoxGetSelected(objTypeCombo) + 1]
        if not picked then return end
        local kind = picked[1]

        local text = isElement(objTextEdit) and (guiGetText(objTextEdit):gsub("[\r\n]", "")) or ""
        local limit = isElement(objLimitEdit) and (tonumber(guiGetText(objLimitEdit)) or 0) or 0
        local newObj = { type = kind, text = text, timeLimit = math.max(0, math.floor(limit)) }
        if kind == "setWantedLevel" then
            newObj.stars = 2
            newObj.lockWanted = false
        end

        local sel = isElement(objListGrid) and (guiGridListGetSelectedItem(objListGrid) + 1) or 0
        local insertIdx = (sel > 0 and sel <= #liveMission.objectives) and (sel + 1) or (#liveMission.objectives + 1)
        table.insert(liveMission.objectives, insertIdx, newObj)

        if isElement(objListGrid) then
            guiGridListClear(objListGrid)
            for i, o in ipairs(liveMission.objectives) do
                local r = guiGridListAddRow(objListGrid)
                guiGridListSetItemText(objListGrid, r, 1, tostring(i), false, false)
                local catName = W.OBJECTIVE_TYPES[o.type] and "Police" or "Mission"
                local desc = W.OBJECTIVE_TYPES[o.type] and describeWantedObjective(o) or (D.names[o.type] or o.type)
                guiGridListSetItemText(objListGrid, r, 2, catName, false, false)
                guiGridListSetItemText(objListGrid, r, 3, desc, false, false)
                guiGridListSetItemText(objListGrid, r, 4, o.text or "", false, false)
            end
            guiGridListSetSelectedItem(objListGrid, insertIdx - 1, 1)
        end

        if kind == "setWantedLevel" then
            dyomOpenInspector("Set wanted level", D.inspector(kind), newObj, function(result)
                for k, v in pairs(result) do newObj[k] = v end
                patchPoliceGridRows()
                if isElement(objListGrid) then
                    guiGridListSetItemText(objListGrid, insertIdx - 1, 4, newObj.text or "", false, false)
                end
            end)
        end
    end, false)
end

if L and type(L.styleButton) == "function" then
    local origStyle = L.styleButton
    L.styleButton = function(element, parent, label, x, y, w, h)
        local res = origStyle(element, parent, label, x, y, w, h)
        if not policeIntegrated and parent == L.objectives and label == "Add objective" then
            setTimer(integratePoliceCategory, 20, 1)
        end
        return res
    end
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    setTimer(integratePoliceCategory, 350, 1)
end, true, "low")
