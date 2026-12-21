-- Client-side vehicle route playback engine.
-- Primary: GTA:SA carrec-style pre-recorded path playback (60+ FPS Hermite spline,
--          3D pitch/roll/yaw, velocity sync, live ped steering/brake/gas/horn controls).
-- Fallback: Fixed legacy waypoint steering for older saved missions using drivePath.

local C = DyomCarrec

local carrecActive = {} -- [vehicle] = playback state
local legacyRoutes = {} -- [vehicle] = legacy dyom:vehiclePath table

local BLEND_IN_MS = 350
local LOOP_BLEND_MS = 400
local BLEND_MAX_DIST = 15

local function clamp(value, min, max)
    return math.max(min, math.min(max, value))
end

local function clearDriverControls(vehicle)
    if not isElement(vehicle) then return end
    local driver = getVehicleOccupant(vehicle, 0)
    if not driver or getElementType(driver) ~= "ped" then return end
    setPedAnalogControlState(driver, "vehicle_left", 0)
    setPedAnalogControlState(driver, "vehicle_right", 0)
    setPedControlState(driver, "accelerate", false)
    setPedControlState(driver, "brake_reverse", false)
    setPedControlState(driver, "handbrake", false)
    setPedControlState(driver, "horn", false)
end

local function applyDriverControls(driver, steer, flags)
    if not isElement(driver) or getElementType(driver) ~= "ped" then return end
    if steer < -0.04 then
        setPedAnalogControlState(driver, "vehicle_left", clamp(-steer, 0, 1))
        setPedAnalogControlState(driver, "vehicle_right", 0)
    elseif steer > 0.04 then
        setPedAnalogControlState(driver, "vehicle_right", clamp(steer, 0, 1))
        setPedAnalogControlState(driver, "vehicle_left", 0)
    else
        setPedAnalogControlState(driver, "vehicle_left", 0)
        setPedAnalogControlState(driver, "vehicle_right", 0)
    end
    setPedControlState(driver, "accelerate", C.hasFlag(flags, C.FLAG_ACCEL))
    setPedControlState(driver, "brake_reverse", C.hasFlag(flags, C.FLAG_BRAKE))
    setPedControlState(driver, "handbrake", C.hasFlag(flags, C.FLAG_HANDBRAKE))
    setPedControlState(driver, "horn", C.hasFlag(flags, C.FLAG_HORN))
end

local function stopCarrecLocal(vehicle, brake, notifyServer)
    local pb = carrecActive[vehicle]
    if not pb then return end
    carrecActive[vehicle] = nil
    clearDriverControls(vehicle)
    if brake and isElement(vehicle) and not isVehicleBlown(vehicle) then
        local _, _, vz = getElementVelocity(vehicle)
        setElementVelocity(vehicle, 0, 0, vz)
    end
    if notifyServer and isElement(vehicle) and isElementSyncer(vehicle) then
        triggerServerEvent("dyom:carrecClientStop", resourceRoot, vehicle, brake == true)
    end
end

addEvent("dyom:carrecStart", true)
addEventHandler("dyom:carrecStart", resourceRoot, function(vehicle, rawRec, opts)
    if not isElement(vehicle) then return end
    local decoded = C.decode(rawRec)
    if not decoded or (decoded.aircraft and decoded.aircraft ~= getElementModel(vehicle)) or (decoded.rhino and getElementModel(vehicle) ~= C.RHINO) then return end
    opts = opts or {}
    local scale = clamp(tonumber(opts.scale) or 1, 0.25, 2.0)
    local startElapsed = tonumber(opts.elapsed) or 0
    local now = getTickCount()

    local blend = nil
    if isElementStreamedIn(vehicle) and startElapsed < 50 then
        local vx, vy, vz = getElementPosition(vehicle)
        local f0 = decoded.frames[1]
        local dx, dy, dz = f0[2] - vx, f0[3] - vy, f0[4] - vz
        local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        if dist > 0.25 and dist <= BLEND_MAX_DIST then
            local rx, ry, rz = getElementRotation(vehicle)
            blend = {
                x = vx, y = vy, z = vz,
                rx = rx, ry = ry, rz = rz,
                dur = BLEND_IN_MS,
            }
        end
    end

    legacyRoutes[vehicle] = nil
    carrecActive[vehicle] = {
        groundRoute = opts.groundRoute,
        decoded = decoded,
        loop = opts.loop == true,
        scale = scale,
        startedAt = now - (startElapsed / scale),
        cursor = 1,
        blend = blend,
    }
    if getElementData(vehicle,"dyom:boarding") then C.pauseForBoarding(carrecActive[vehicle],true) end
end)

-- Only the server advances the shot cursor. Each viewer creates one local
-- blast, even if the Rhino itself is just outside streaming range.
addEvent("dyom:carrecShot", true)
addEventHandler("dyom:carrecShot", resourceRoot, function(vehicle, x, y, z, kind)
    if not isElement(vehicle) or getElementDimension(vehicle) ~= getElementDimension(localPlayer)
        or getElementInterior(vehicle) ~= getElementInterior(localPlayer) then return end
    local model = getElementModel(vehicle)
    if kind == 0 then
        if not C.gunInterval[model] or not isElementStreamedIn(vehicle) then return end
        local mx,my,mz = C.gunOrigin(vehicle)
        local weapon = createWeapon(model == C.HUNTER and "minigun" or "m4", mx,my,mz)
        if weapon then
            setElementDimension(weapon,getElementDimension(vehicle))
            setElementInterior(weapon,getElementInterior(vehicle))
            setElementAlpha(weapon,0)
            setWeaponFlags(weapon,"shoot_if_target_out_of_range",true)
            setWeaponTarget(weapon,x,y,z)
            fireWeapon(weapon)
            destroyElement(weapon)
        end
        return
    elseif kind then
        if (model ~= C.HYDRA and model ~= C.HUNTER) or (kind ~= 2 and kind ~= 3) then return end
    elseif model ~= C.RHINO then return
    elseif isElementStreamedIn(vehicle) then
        local mx, my, mz = getVehicleComponentPosition(vehicle, "misc_c", "world")
        if mx then fxAddTankFire(mx, my, mz, x-mx, y-my, z-mz) end
    end
    -- Some MTA versions report scripted blasts as local player explosions.
    C.playingShot = true
    createExplosion(x, y, z, kind or C.TANK_EXPLOSION)
    C.playingShot = nil
end)

addEvent("dyom:carrecStop", true)
addEventHandler("dyom:carrecStop", resourceRoot, function(vehicle, brake)
    stopCarrecLocal(vehicle, brake, false)
end)

addEventHandler("dyom:ended", resourceRoot, function()
    for vehicle in pairs(carrecActive) do
        stopCarrecLocal(vehicle, false, false)
    end
    legacyRoutes = {}
end)

-------------------------------------------------------------------------------
-- Legacy waypoint fallback (backwards compatibility for older saved missions)
-------------------------------------------------------------------------------
local function isCarrecSentinel(route)
    return type(route) == "table" and type(route.goal) == "table"
        and route.goal[1] == C.SENTINEL_X and route.goal[2] == C.SENTINEL_Y
end

local function refreshLegacyRoute(vehicle)
    local route = getElementData(vehicle, "dyom:vehiclePath")
    if type(route) == "table" and not isCarrecSentinel(route) then
        legacyRoutes[vehicle] = route
    else
        legacyRoutes[vehicle] = nil
    end
end

addEventHandler("onClientElementDataChange", resourceRoot, function(key)
    if key == "dyom:boarding" then
        C.pauseForBoarding(carrecActive[source],getElementData(source,key))
    elseif key == "dyom:vehiclePath" and getElementType(source) == "vehicle" then
        refreshLegacyRoute(source)
    end
end)

addEventHandler("onClientElementStreamIn", resourceRoot, function()
    if getElementType(source) == "vehicle" then
        refreshLegacyRoute(source)
    end
end)

for _, name in ipairs({ "onClientElementStreamOut", "onClientElementDestroy" }) do
    addEventHandler(name, resourceRoot, function()
        legacyRoutes[source] = nil
        if name == "onClientElementDestroy" then
            carrecActive[source] = nil
        end
    end)
end

local function onWheels(vehicle)
    for wheel = 0, 3 do
        if isVehicleWheelOnGround(vehicle, wheel) then return true end
    end
    return false
end

local function driveLegacy(vehicle, route, dt)
    local x, y = getElementPosition(vehicle)
    local vx, vy, vz = getElementVelocity(vehicle)
    local speed = math.sqrt(vx * vx + vy * vy) * 50
    local goal, nextPoint = route.goal, route.nextPoint
    local dx, dy = goal[1] - x, goal[2] - y
    local distance = math.sqrt(dx * dx + dy * dy)
    local sx, sy = goal[1] - route.from[1], goal[2] - route.from[2]
    local length = math.sqrt(sx * sx + sy * sy)
    local look = clamp(2.5 + speed * 0.55, 2.5, 9)
    local targetX, targetY = goal[1], goal[2]
    local desired = route.limit

    if nextPoint and length > 0.1 then
        local nx, ny = nextPoint[1] - goal[1], nextPoint[2] - goal[2]
        local outgoing = math.sqrt(nx * nx + ny * ny)
        if outgoing > 0.1 then
            local projection = ((x - route.from[1]) * sx + (y - route.from[2]) * sy) / length
            local ahead = clamp(projection, 0, length) + look
            local dot = clamp((sx * nx + sy * ny) / (length * outgoing), -1, 1)
            local bend = math.deg(math.acos(dot))
            local cornerSpeed = math.min(desired, clamp(9 - bend * 0.055, 2.3, 9))
            local remaining = math.max(0, length - projection - look * 0.5)
            desired = math.min(desired, math.sqrt(cornerSpeed ^ 2 + 2 * 3.5 * remaining))
            if ahead < length then
                targetX, targetY = route.from[1] + sx * ahead / length, route.from[2] + sy * ahead / length
            elseif dot > -0.75 then
                local fraction = math.min(1, (ahead - length) / outgoing)
                targetX, targetY = goal[1] + nx * fraction, goal[2] + ny * fraction
            end
        end
    elseif not nextPoint then
        desired = math.min(desired, math.sqrt(2 * 3.5 * math.max(0, distance - 1.6)))
    end

    local pitch, roll, heading = getElementRotation(vehicle)
    local errorAngle = 0
    if desired > 0.1 then
        local bearing = -math.deg(math.atan2(targetX - x, targetY - y))
        errorAngle = (bearing - heading + 180) % 360 - 180
        if math.abs(errorAngle) > 42 then desired = math.min(desired, 2.7) end
    end

    if desired > 0.1 then
        local turnRate = math.min(95, 32 + speed * 16)
        local step = clamp(errorAngle * 4, -turnRate, turnRate) * dt
        if math.abs(step) > 0.001 then
            heading = (heading + step) % 360
            setElementRotation(vehicle, pitch, roll, heading)
        end
    end

    local radians = math.rad(heading)
    local fx, fy = -math.sin(radians), math.cos(radians)
    local forward = (vx * fx + vy * fy) * 50
    -- stuck against a wall or a car (the points of a legacy route are joined by straight lines): back off for a
    -- moment while turning towards the route, then drive on
    local now = getTickCount()
    if route.reverseUntil and now < route.reverseUntil then
        desired = -4
    elseif desired > 1.5 and math.abs(forward) < 1 then
        route.slowSince = route.slowSince or now
        if now - route.slowSince > 2500 then
            route.reverseUntil, route.slowSince = now + 1600, nil
            desired = -4
        end
    else
        route.slowSince = nil
    end
    local targetSpeed = forward + clamp(desired - forward, -5 * dt, 3.5 * dt)
    local sidewaysX, sidewaysY = vx - forward * fx / 50, vy - forward * fy / 50
    local grip = math.exp(-7 * dt)
    setElementVelocity(vehicle, fx * targetSpeed / 50 + sidewaysX * grip, fy * targetSpeed / 50 + sidewaysY * grip, vz)
end

-- Boats ride on the water: a route drawn with the free camera often has its points on the sea bed (the surface
-- is not something the camera ray hits), and the boat was driven along the bottom. Its height is the water's
-- (the boat's own floating height on it), and it keeps its own pitch and roll from the waves.
local function boatHeight(vehicle, pb, x, y, z)
    local water = getWaterLevel(x, y, z, true)
    if not water then return nil end
    if not pb.boatFloat then
        local _, _, current = getElementPosition(vehicle)
        local float = current - water
        pb.boatFloat = (float > -0.5 and float < 2) and float or 0.5
    end
    return water + pb.boatFloat
end

local function routeHeight(vehicle, pb, x, y, z)
    if getVehicleType(vehicle) == "Boat" then return boatHeight(vehicle, pb, x, y, z) or z end
    if not pb.groundRoute then return z end
    local kind = getVehicleType(vehicle)
    if kind ~= "Automobile" and kind ~= "Bike" and kind ~= "BMX" and kind ~= "Quad" and kind ~= "Monster Truck" then return z end
    local base = getElementDistanceFromCentreOfMassToBaseOfModel(vehicle)
    if not base or base <= 0 then return z end
    -- Only correct small offsets on nearby roads or solid props. Preserve jumps and stacked roads.
    local hit, _, _, floorZ = processLineOfSight(x,y,z+0.25,x,y,z-base-1.6,true,false,false,true,false)
    if hit and math.abs(floorZ+base-z) <= 1.5 then return floorZ+base end
    return z
end

-- Helicopters and planes follow route points in 3D (the point's Z is the altitude to fly at).
-- Like DYOM, a point counts as reached when the aircraft is close to it horizontally; the server advances the
-- route, so this only has to steer, climb and set the speed.
local function isAircraft(vehicle)
    local kind = getVehicleType(vehicle)
    return kind == "Helicopter" or kind == "Plane"
end

local function driveAir(vehicle, route, dt)
    local x, y, z = getElementPosition(vehicle)
    local vx, vy, vz = getElementVelocity(vehicle)
    local goal, nextPoint = route.goal, route.nextPoint
    if not goal then return end
    local dx, dy, dz = goal[1] - x, goal[2] - y, goal[3] - z
    local distance = math.sqrt(dx * dx + dy * dy)
    local heli = getVehicleType(vehicle) == "Helicopter"
    local desired = route.limit

    if not nextPoint then
        desired = math.min(desired, heli and (0.8 + math.sqrt(8 * math.max(0, distance - 4))) or 22)
    elseif route.from then
        local ix, iy = goal[1] - route.from[1], goal[2] - route.from[2]
        local ox, oy = nextPoint[1] - goal[1], nextPoint[2] - goal[2]
        local il, ol = math.sqrt(ix * ix + iy * iy), math.sqrt(ox * ox + oy * oy)
        if il > 1 and ol > 1 then
            local dot = clamp((ix * ox + iy * oy) / (il * ol), -1, 1)
            local bend = math.deg(math.acos(dot))
            local cornerSpeed = clamp(route.limit * (1 - bend / 200), heli and 6 or 14, route.limit)
            desired = math.min(desired, math.sqrt(cornerSpeed ^ 2 + 2 * 5 * math.max(0, distance - 8)))
        end
    end
    if not heli then desired = math.max(desired, math.min(route.limit, 22)) end

    local pitch, roll, heading = getElementRotation(vehicle)
    pitch, roll = (pitch + 180) % 360 - 180, (roll + 180) % 360 - 180
    local bearing = distance > 1 and -math.deg(math.atan2(dx, dy)) or heading
    local errorAngle = (bearing - heading + 180) % 360 - 180
    local turnRate = heli and 70 or 28
    heading = (heading + clamp(errorAngle * 2.5, -turnRate, turnRate) * dt) % 360
    setElementRotation(vehicle, pitch * 0.92, roll * 0.92, heading)

    local currentX, currentY = vx * 50, vy * 50
    local aimX, aimY
    if heli then
        local scale = distance > 0.01 and desired / distance or 0
        aimX, aimY = dx * scale, dy * scale
    else
        local radians = math.rad(heading)
        aimX, aimY = -math.sin(radians) * desired, math.cos(radians) * desired
    end
    local accel = (heli and 6 or 9) * dt
    local newX = currentX + clamp(aimX - currentX, -accel, accel)
    local newY = currentY + clamp(aimY - currentY, -accel, accel)
    local climbLimit = heli and 8 or 12
    local aimZ = clamp(dz * 0.6, -climbLimit, climbLimit)
    local newZ = vz * 50 + clamp(aimZ - vz * 50, -6 * dt, 6 * dt)
    setElementVelocity(vehicle, newX / 50, newY / 50, newZ / 50)
    if heli then setVehicleRotorSpeed(vehicle, 0.2) end
end

-------------------------------------------------------------------------------
-- Main per-frame update (60+ FPS carrec playback + legacy fallback)
-------------------------------------------------------------------------------
addEventHandler("onClientPreRender", root, function(ms)
    local now = getTickCount()
    local dt = clamp((ms or 16) / 1000, 0, 0.06)

    for vehicle, pb in pairs(carrecActive) do
        if not isElement(vehicle) then
            carrecActive[vehicle] = nil
        elseif isVehicleBlown(vehicle) then
            stopCarrecLocal(vehicle, false, true)
        elseif not pb.boardingAt and not isElementFrozen(vehicle) then
            local driver = getVehicleOccupant(vehicle, 0)
            -- A car far from this player's camera is not streamed in: its occupants are not known here yet.
            -- Keep its timeline running (it jumps to the right spot when it streams in) instead of ending
            -- the recording for everyone, which left far-away cars and bikes standing still.
            local streamed = isElementStreamedIn(vehicle)
            if streamed and (not driver or getElementType(driver) == "player" or isPedDead(driver)) then
                stopCarrecLocal(vehicle, false, true)
            else
                local rawElapsed = (now - pb.startedAt) * pb.scale
                local dur = pb.decoded.duration

                if not pb.loop and rawElapsed >= dur then
                    if isElementStreamedIn(vehicle) then
                        local f = pb.decoded.frames[#pb.decoded.frames]
                        setElementPosition(vehicle, f[2], f[3], routeHeight(vehicle,pb,f[2],f[3],f[4]), false)
                        setElementRotation(vehicle, f[5], f[6], f[7])
                        if pb.decoded.aircraft == C.HYDRA and f[13] then setVehicleAdjustableProperty(vehicle,f[13])
                        elseif pb.decoded.rhino then setVehicleTurretPosition(vehicle, f[13], f[14]) end
                    end
                    -- The server clock finishes the route and runs actor exit actions.
                    stopCarrecLocal(vehicle, true, false)
                elseif isElementStreamedIn(vehicle) then
                    local sampleT = pb.loop and (rawElapsed % dur) or rawElapsed
                    local x, y, z, rx, ry, rz, vx, vy, vz, steer, flags, nextCursor, yaw, pitch =
                        C.sample(pb.decoded, sampleT, pb.cursor)
                    pb.cursor = nextCursor

                    if pb.blend then
                        local u = clamp(rawElapsed / pb.blend.dur, 0, 1)
                        local s = u * u * (3 - 2 * u)
                        x = C.lerp(pb.blend.x, x, s)
                        y = C.lerp(pb.blend.y, y, s)
                        z = C.lerp(pb.blend.z, z, s)
                        rx = C.lerpAngle(pb.blend.rx, rx, s)
                        ry = C.lerpAngle(pb.blend.ry, ry, s)
                        rz = C.lerpAngle(pb.blend.rz, rz, s)
                        if u >= 1 then pb.blend = nil end
                    elseif pb.loop and dur > LOOP_BLEND_MS * 2 and sampleT < LOOP_BLEND_MS and rawElapsed >= dur then
                        local fEnd = pb.decoded.frames[#pb.decoded.frames]
                        local fStart = pb.decoded.frames[1]
                        local seamDistSq = (fEnd[2] - fStart[2]) ^ 2 + (fEnd[3] - fStart[3]) ^ 2 + (fEnd[4] - fStart[4]) ^ 2
                        if seamDistSq > 0.25 and seamDistSq <= BLEND_MAX_DIST * BLEND_MAX_DIST then
                            local u = clamp(sampleT / LOOP_BLEND_MS, 0, 1)
                            local s = u * u * (3 - 2 * u)
                            x = C.lerp(fEnd[2], x, s)
                            y = C.lerp(fEnd[3], y, s)
                            z = C.lerp(fEnd[4], z, s)
                            rx = C.lerpAngle(fEnd[5], rx, s)
                            ry = C.lerpAngle(fEnd[6], ry, s)
                            rz = C.lerpAngle(fEnd[7], rz, s)
                        end
                    end

                    local boat = getVehicleType(vehicle) == "Boat"
                    if boat then
                        local px, py = getElementRotation(vehicle)
                        rx, ry, vz = px, py, 0
                    end
                    setElementPosition(vehicle, x, y, routeHeight(vehicle,pb,x,y,z), false)
                    setElementRotation(vehicle, rx, ry, rz)
                    if pb.decoded.aircraft then
                        if pb.decoded.aircraft == C.HYDRA then setVehicleAdjustableProperty(vehicle,yaw) end
                        C.drawAircraftFire(vehicle,pb.decoded,sampleT)
                    elseif yaw then setVehicleTurretPosition(vehicle, yaw, pitch) end
                    setElementVelocity(vehicle, vx * pb.scale, vy * pb.scale, vz * pb.scale)
                    setElementAngularVelocity(vehicle, 0, 0, 0)
                    applyDriverControls(driver, steer, flags)
                    if getVehicleType(vehicle) == "Plane" then
                        setVehicleLandingGearDown(vehicle, not C.hasFlag(flags, C.FLAG_GEAR_UP))
                    end
                end
            end
        end
    end

    for vehicle, route in pairs(legacyRoutes) do
        if not route.robot and not carrecActive[vehicle] and isElement(vehicle) and isElementStreamedIn(vehicle)
            and isElementSyncer(vehicle) and not isVehicleBlown(vehicle) and not isElementFrozen(vehicle)
            and not getElementData(vehicle,"dyom:boarding") then
            local driver = getVehicleOccupant(vehicle, 0)
            if not driver or getElementType(driver) ~= "player" then
                if route.air or isAircraft(vehicle) then driveAir(vehicle, route, dt)
                -- a boat on the water steers the same way (it has no wheels on the ground)
                elseif onWheels(vehicle) or (getVehicleType(vehicle) == "Boat" and isElementInWater(vehicle)) then
                    driveLegacy(vehicle, route, dt)
                end
            end
        end
    end
end)
