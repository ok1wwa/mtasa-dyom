-- Client-side vehicle route playback engine.
-- GTA:SA carrec-style pre-recorded path playback (60+ FPS Hermite spline, 3D pitch/roll/yaw, velocity sync,
-- live ped steering/brake/gas/horn controls). Waypoint routes (robot=true) are driven by client/legacy_robot.lua.

local C = DyomCarrec

local carrecActive = {} -- [vehicle] = playback state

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

local function stopCarrecLocal(vehicle, brake)
    local pb = carrecActive[vehicle]
    if not pb then return end
    carrecActive[vehicle] = nil
    clearDriverControls(vehicle)
    if brake and isElement(vehicle) and not isVehicleBlown(vehicle) then
        local _, _, vz = getElementVelocity(vehicle)
        setElementVelocity(vehicle, 0, 0, vz)
    end
end

addEvent("dyom:carrecStart", true)
addEventHandler("dyom:carrecStart", resourceRoot, function(vehicle, rawRec, opts)
    if not isElement(vehicle) then return end
    local decoded = C.decode(rawRec)
    if not decoded or (decoded.aircraft and decoded.aircraft ~= getElementModel(vehicle)) or (decoded.rhino and getElementModel(vehicle) ~= C.RHINO) then return end
    opts = opts or {}
    local scale = clamp(tonumber(opts.scale) or 1, 0.05, 2.0)   -- (down to 0.25 x 0.2 in slow motion)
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

-- slow motion in a cutscene: the same place on the route, at another speed from now on
addEvent("dyom:carrecRate", true)
addEventHandler("dyom:carrecRate", resourceRoot, function(vehicle, scale)
    local pb = carrecActive[vehicle]
    scale = tonumber(scale)
    if not pb or not scale or scale <= 0 then return end
    local at = pb.boardingAt or getTickCount()
    pb.startedAt = at - (at - pb.startedAt) * pb.scale / scale
    pb.scale = scale
end)

addEvent("dyom:carrecStop", true)
addEventHandler("dyom:carrecStop", resourceRoot, function(vehicle, brake)
    stopCarrecLocal(vehicle, brake)
end)

addEventHandler("dyom:ended", resourceRoot, function()
    for vehicle in pairs(carrecActive) do
        stopCarrecLocal(vehicle, false)
    end
end)

addEventHandler("onClientElementDataChange", resourceRoot, function(key)
    if key == "dyom:boarding" then C.pauseForBoarding(carrecActive[source],getElementData(source,key)) end
end)

addEventHandler("onClientElementDestroy", resourceRoot, function() carrecActive[source] = nil end)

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
            stopCarrecLocal(vehicle, false)
        elseif not pb.boardingAt and not isElementFrozen(vehicle) then
            local driver = getVehicleOccupant(vehicle, 0)
            -- Vehicle and driver can stream in on different frames. Only the server
            -- can tell a temporary missing occupant from a driver who left the car.
            local streamed = isElementStreamedIn(vehicle)
            if not streamed or (driver and getElementType(driver) == "ped" and not isPedDead(driver)) then
                local rawElapsed = (now - pb.startedAt) * pb.scale
                local dur = pb.decoded.duration

                if not pb.loop and rawElapsed >= dur then
                    if streamed then
                        local f = pb.decoded.frames[#pb.decoded.frames]
                        setElementPosition(vehicle, f[2], f[3], routeHeight(vehicle,pb,f[2],f[3],f[4]), false)
                        setElementRotation(vehicle, f[5], f[6], f[7])
                        if pb.decoded.aircraft == C.HYDRA and f[13] then setVehicleAdjustableProperty(vehicle,f[13])
                        elseif pb.decoded.rhino then setVehicleTurretPosition(vehicle, f[13], f[14]) end
                    end
                    -- The server clock finishes the route and runs actor exit actions.
                    stopCarrecLocal(vehicle, true)
                elseif streamed then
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
end)
