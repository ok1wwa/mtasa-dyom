-- Editor and Legacy DYOM missions: vehicles on a route, moved by their syncer client.
--  * route.drive (Legacy cars, bikes and boats): driven like the traffic (client/traffic_ai.lua) without its
--    traffic rules: the car's own velocity along its heading and its turn rate are set, gravity and suspension keep
--    the wheels on the road so they roll, pure pursuit on a point ahead gives round turns, bends and the route's
--    end are taken at a speed the car can brake to, and a car that is rammed or shot is left to physics for a moment.
--  * otherwise ("robotic" movement, aircraft and chases): position and heading are set every frame.
-- Only used for routes published with robot=true (see server_legacy.lua).

local robots = {} -- [vehicle] = {route=, s=, speed=, poly=, cum=, last=}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- a boat's height on a route: on the water (route points can lie on the sea bed); nil = not a boat or no water
local function boatZ(vehicle, x, y, z)
    if getVehicleType(vehicle) ~= "Boat" then return nil end
    local water = getWaterLevel(x, y, z, true)
    return water and water + 0.5 or nil
end

-------------------------------------------------------------------------------
-- Standing on the ground: robotic cars are placed every frame, so their tilt has to be set too. It used to be
-- kept from the car (zero angular speed): a car that was tipped over when its route started drove the whole route
-- on its side or roof, and one climbing a hill stayed level with its nose in the slope. The ground is probed under
-- the front, back, left and right of the car and the car is laid on it (smoothed, so kerbs do not jolt it).
-------------------------------------------------------------------------------
local function groundAt(vehicle, px, py, gz)
    local hit, _, _, hz = processLineOfSight(px, py, gz + 1.5, px, py, gz - 3, true, false, false, true, false,
        false, false, false, vehicle)
    if hit then return hz end
end

local function norm(x, y, z)
    local l = math.sqrt(x * x + y * y + z * z)
    if l < 1e-6 then return 0, 0, 1 end
    return x / l, y / l, z / l
end

local function cross(ax, ay, az, bx, by, bz)
    return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
end

local MAX_SLOPE = 0.7   -- tan(35 degrees): steeper readings are a wall or a kerb edge, not the road

-- put the car's centre at (x, y, z) facing heading, laid on the ground under it
local function layOnGround(vehicle, r, x, y, z, heading, dt)
    if not r.half then
        local minX, minY, _, maxX, maxY = getElementBoundingBox(vehicle)
        r.half = minX and {math.max(0.6, (maxY - minY) * 0.4), math.max(0.4, (maxX - minX) * 0.4)} or {1.8, 0.8}
    end
    local L, W = r.half[1], r.half[2]
    local h = math.rad(heading)
    local fx, fy, rx, ry = -math.sin(h), math.cos(h), math.cos(h), math.sin(h)
    local gz = z - (r.base or 0.6)
    local zf = groundAt(vehicle, x + fx * L, y + fy * L, gz) or gz
    local zb = groundAt(vehicle, x - fx * L, y - fy * L, gz) or gz
    local zr = groundAt(vehicle, x + rx * W, y + ry * W, gz) or gz
    local zl = groundAt(vehicle, x - rx * W, y - ry * W, gz) or gz
    local pitch = clamp((zf - zb) / (2 * L), -MAX_SLOPE, MAX_SLOPE)
    local roll = clamp((zr - zl) / (2 * W), -MAX_SLOPE, MAX_SLOPE)
    local k = math.min(1, (dt or 0.016) * 10)
    r.tilt = r.tilt or {pitch, roll}
    r.tilt[1] = r.tilt[1] + (pitch - r.tilt[1]) * k
    r.tilt[2] = r.tilt[2] + (roll - r.tilt[2]) * k
    local Fx, Fy, Fz = norm(fx, fy, r.tilt[1])
    local Rx, Ry, Rz = norm(rx, ry, r.tilt[2])
    local Ux, Uy, Uz = norm(cross(Rx, Ry, Rz, Fx, Fy, Fz))
    Rx, Ry, Rz = cross(Fx, Fy, Fz, Ux, Uy, Uz)
    if setElementMatrix then
        setElementMatrix(vehicle, {{Rx, Ry, Rz, 0}, {Fx, Fy, Fz, 0}, {Ux, Uy, Uz, 0}, {x, y, z, 1}})
    else
        setElementPosition(vehicle, x, y, z, false)
        setElementRotation(vehicle, math.deg(math.asin(Fz)), 0, heading)
    end
end
DyomLegacyRobot = {layOnGround = layOnGround}

-- DYOM route points are joined by straight lines with a hard corner at each point; GTA's drivers (and cars)
-- take such a corner as a curve. Each corner becomes a curve of about ROUND_RADIUS (less when the legs are
-- short), so a car keeps its speed through gentle bends and only slows properly for tight ones.
local ROUND_RADIUS = 12

local function rounded(poly, keepSecond)
    if #poly < 3 then return poly end
    local out = {poly[1]}
    for i = 2, #poly - 1 do
        local a, b, c = poly[i - 1], poly[i], poly[i + 1]
        local d1x, d1y = b[1] - a[1], b[2] - a[2]
        local d2x, d2y = c[1] - b[1], c[2] - b[2]
        local l1, l2 = math.sqrt(d1x * d1x + d1y * d1y), math.sqrt(d2x * d2x + d2y * d2y)
        local turn = (l1 > 0.5 and l2 > 0.5) and math.acos(clamp((d1x * d2x + d1y * d2y) / (l1 * l2), -1, 1)) or 0
        if (keepSecond and i == 2) or turn < 0.08 or turn > 3.0 then
            out[#out + 1] = b
        else
            local cut = math.min(ROUND_RADIUS * math.tan(turn / 2), l1 * 0.45, l2 * 0.45)
            local p0 = {b[1] - d1x / l1 * cut, b[2] - d1y / l1 * cut, b[3] - (b[3] - a[3]) * cut / l1}
            local p2 = {b[1] + d2x / l2 * cut, b[2] + d2y / l2 * cut, b[3] + (c[3] - b[3]) * cut / l2}
            local n = clamp(math.floor(cut / 2), 3, 10)
            for k = 0, n do
                local t = k / n
                local u = 1 - t
                out[#out + 1] = {u * u * p0[1] + 2 * u * t * b[1] + t * t * p2[1],
                    u * u * p0[2] + 2 * u * t * b[2] + t * t * p2[2], u * u * p0[3] + 2 * u * t * b[3] + t * t * p2[3]}
            end
        end
    end
    out[#out + 1] = poly[#poly]
    return out
end

local function build(vehicle, route)
    local x, y, z = getElementPosition(vehicle)
    local poly = {{x, y, z}}
    for _, p in ipairs(route.points) do poly[#poly + 1] = {p[1], p[2], p[3]} end
    if route.loop and #route.points > 1 then
        local first = route.points[1]
        poly[#poly + 1] = {first[1], first[2], first[3]}
    end
    -- a loop wraps back to its first point (poly[2]), which stays exact
    if not route.air then poly = rounded(poly, route.loop) end
    local cum = {0}
    for i = 2, #poly do
        local a, b = poly[i - 1], poly[i]
        local dx, dy, dz = b[1] - a[1], b[2] - a[2], route.air and (b[3] - a[3]) or 0
        cum[i] = cum[i - 1] + math.sqrt(dx * dx + dy * dy + dz * dz)
    end
    return {route = route, poly = poly, cum = cum, s = 0, speed = 0, heading = select(3, getElementRotation(vehicle)),
        total = cum[#cum], base = route.air and 0 or (getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) or 0.6),
        built = getTickCount()}
end

-- Co-op: another player's game took over this vehicle (the server hands it to the closest
-- player). Continue from the route segment nearest to the car instead of the route start.
local function resume(vehicle, r)
    local route = r.route
    local points = route.points
    local x, y, z = getElementPosition(vehicle)
    local up = route.air and 1 or 0   -- aircraft: the height tells a take-off or landing from the flight above it
    local best, bestDist, bestU = 1, math.huge, 0
    local count = #points
    for i = 1, count do
        local a = points[i]
        local b = points[i + 1] or (route.loop and points[1])
        local d
        if b then
            local dx, dy, dz = b[1] - a[1], b[2] - a[2], (b[3] - a[3]) * up
            local len = dx * dx + dy * dy + dz * dz
            local u = len > 0.0001 and clamp(((x - a[1]) * dx + (y - a[2]) * dy + (z - a[3]) * dz) / len, 0, 1) or 0
            local px, py = a[1] + dx * u, a[2] + dy * u
            d = (x - px) ^ 2 + (y - py) ^ 2 + up * (z - a[3] - dz * u) ^ 2
            if d < bestDist then best, bestDist, bestU = i, d, u end
        else
            d = (x - a[1]) ^ 2 + (y - a[2]) ^ 2 + up * (z - a[3]) ^ 2
            if d < bestDist then best, bestDist, bestU = i, d, 0 end
        end
    end
    -- before the start of the nearest segment: drive to its first point, otherwise to its end
    local first = bestU < 0.05 and best - 1 or best
    local ordered = {}
    for k = 1, count do
        local i = first + k
        if i > count then
            if not route.loop then break end
            i = i - count
        end
        ordered[#ordered + 1] = points[i]
    end
    if #ordered == 0 then ordered[1] = points[count] end
    local copy = {}
    for key, value in pairs(route) do copy[key] = value end
    copy.points = ordered
    local fresh = build(vehicle, copy)
    local vx, vy, vz = getElementVelocity(vehicle)
    fresh.speed = math.sqrt(vx * vx + vy * vy + (route.air and vz * vz or 0)) * 50
    fresh.route = route
    fresh.built = 0
    robots[vehicle] = fresh
    return fresh
end

-- Planes and helicopters on a robotic route or chase: the server flies them while the host's game does not have
-- them streamed in (server/server_air_routes.lua). Every game reports; the server listens to the host's.
-- So do cars the mission waits for (route.unseen).
local function reportAir(vehicle, streamedIn)
    local route = getElementData(vehicle, "dyom:vehiclePath")
    if type(route) == "table" and route.robot and (route.air or route.unseen) then
        triggerServerEvent("dyom:airRouteStream", resourceRoot, vehicle, streamedIn)
    end
end
DyomLegacyRobot.reportAir = reportAir

local function track(vehicle)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    local route = getElementData(vehicle, "dyom:vehiclePath")
    if type(route) == "table" and route.robot and (route.air or route.unseen) and not isElementStreamedIn(vehicle) then
        reportAir(vehicle, false)   -- a route given to an aircraft this game has not loaded
    end
    if type(route) == "table" and route.robot and route.chase then
        robots[vehicle] = {route = route, chase = route.chase, speed = 0, heading = select(3, getElementRotation(vehicle)),
            base = route.air and 0 or (getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) or 0.6)}
    elseif type(route) == "table" and route.robot and type(route.points) == "table" and #route.points > 0 then
        robots[vehicle] = build(vehicle, route)
        if route.drive then
            local r = robots[vehicle]
            r.drive, r.v, r.w = true, 0, 0
        end
    else
        robots[vehicle] = nil
    end
end

addEventHandler("onClientElementDataChange", resourceRoot, function(key)
    if key == "dyom:vehiclePath" and getElementType(source) == "vehicle" then track(source) end
end)
addEventHandler("onClientElementStreamIn", resourceRoot, function()
    -- keep the progress of a route already known; a new route arrives as an element data change
    if getElementType(source) == "vehicle" and not robots[source] then track(source) end
    if getElementType(source) == "vehicle" then
        -- the server moved it meanwhile: carry on from where it is now
        local r = robots[source]
        if r and r.route and (r.route.air or r.route.unseen) then r.owned = nil; r.built = 0 end
        reportAir(source, true)
    end
end)
addEventHandler("onClientElementStreamOut", resourceRoot, function()
    if getElementType(source) ~= "vehicle" then return end
    local r = robots[source]
    if r and r.route and (r.route.air or r.route.unseen) then r.owned = nil end
    reportAir(source, false)
end)
addEventHandler("onClientElementDestroy", resourceRoot, function() robots[source] = nil end)
addEventHandler("onClientResourceStart", resourceRoot, function()
    for _, v in ipairs(getElementsByType("vehicle", resourceRoot, true)) do track(v) end
end)

-- position on the polyline at arc length s
local function sample(r, s)
    local poly, cum = r.poly, r.cum
    local i = 2
    while i < #poly and cum[i] < s do i = i + 1 end
    local a, b = poly[i - 1], poly[i]
    local len = cum[i] - cum[i - 1]
    local u = len > 0.001 and clamp((s - cum[i - 1]) / len, 0, 1) or 1
    return a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u, b[1] - a[1], b[2] - a[2], b[3] - a[3]
end

-- First clear heading among a few candidates around the wanted bearing (simple whisker steering).
local function freeHeading(vehicle, x, y, z, wanted)
    local offsets = {0, 25, -25, 50, -50, 80, -80}
    for _, offset in ipairs(offsets) do
        local h = wanted + offset
        local rad = math.rad(h)
        local ex, ey = x - math.sin(rad) * 7, y + math.cos(rad) * 7
        local hit = processLineOfSight(x, y, z, ex, ey, z, true, false, false, true, false, false, false, false, vehicle)
        if not hit then return h end
    end
end

-- aircraft on a robotic route or chase: the tilt eases back to level (it was kept as it was)
local function levelAir(vehicle, heading)
    local pitch, roll = getElementRotation(vehicle)
    pitch, roll = (pitch + 180) % 360 - 180, (roll + 180) % 360 - 180
    setElementRotation(vehicle, pitch * 0.9, roll * 0.9, heading)
end

local function driveChase(vehicle, r, dt)
    local route = r.route
    local target = route.target
    if not isElement(target) then return end
    local tx, ty, tz = getElementPosition(getPedOccupiedVehicle(target) or target)
    local x, y, z = getElementPosition(vehicle)
    local dx, dy = tx - x, ty - y
    local distance = math.sqrt(dx * dx + dy * dy)
    local want = route.limit or 20
    if r.chase == "follow" then
        want = distance < 14 and 0 or math.min(want, (distance - 14) * 1.2 + 3)
    else
        want = distance < 5 and math.min(want, 4) or want
    end
    local bearing = -math.deg(math.atan2(dx, dy)) % 360
    if route.air then
        want = (r.chase == "follow" and distance < 20) and 0 or want
    else
        local free = want > 0 and freeHeading(vehicle, x, y, z + 0.8, bearing)
        if free then bearing = free % 360 else want = 0 end
        -- never drive off a ledge after the player (a bridge, an embankment)
        if want > 0 and not boatZ(vehicle, x, y, z) then
            local br = math.rad(bearing)
            local ax, ay = x - math.sin(br) * 8, y + math.cos(br) * 8
            local ahead = getGroundPosition(ax, ay, z + 3)
            if not ahead or ahead == 0 or (z - (r.base or 0.6)) - ahead > 3.5 then want = 0 end
        end
    end
    local err = (bearing - r.heading + 180) % 360 - 180
    r.heading = (r.heading + clamp(err * 5, -100, 100) * dt) % 360
    if math.abs(err) > 40 then want = math.min(want, 4) end
    r.speed = r.speed + clamp(want - r.speed, -10 * dt, 6 * dt)
    local rad = math.rad(r.heading)
    local nx, ny = x - math.sin(rad) * r.speed * dt, y + math.cos(rad) * r.speed * dt
    if route.air then
        local nz = z + clamp((tz + 25 - z) * 0.8, -8, 8) * dt
        setElementPosition(vehicle, nx, ny, nz, false)
        levelAir(vehicle, r.heading)
        if getVehicleType(vehicle) == "Helicopter" then setVehicleRotorSpeed(vehicle, 0.2) end
    else
        -- on the ground it follows the ground; over a drop it falls under gravity instead of hovering in the air
        local ground = getGroundPosition(nx, ny, z + 3)
        local floor = z - (r.base or 0.6)
        local nz
        if ground and ground ~= 0 and math.abs(ground - floor) < 1.5 then
            r.fall = 0
            nz = ground + (r.base or 0.6) + 0.05
        else
            r.fall = math.min((r.fall or 0) + 9.8 * dt, 40)
            nz = z - r.fall * dt
            if ground and ground ~= 0 and nz - (r.base or 0.6) < ground then nz, r.fall = ground + (r.base or 0.6) + 0.05, 0 end
        end
        local water = boatZ(vehicle, nx, ny, z)
        if water or r.fall > 0 then
            -- on the water, or falling off a ledge: upright, no ground to lie on
            setElementPosition(vehicle, nx, ny, water or nz, false)
            setElementRotation(vehicle, 0, 0, r.heading)
        else
            layOnGround(vehicle, r, nx, ny, nz, r.heading, dt)
        end
    end
    setElementVelocity(vehicle, -math.sin(rad) * r.speed / 50, math.cos(rad) * r.speed / 50, 0)
    setElementAngularVelocity(vehicle, 0, 0, 0)
end

local function reportLap(vehicle,r)
    if r.route.reportLap and not r.reportedLap then
        r.reportedLap = true
        triggerServerEvent("dyom:robotFinished",resourceRoot,vehicle,r.route.startedAt)
    end
end

-- Robotic route cars give way: a car, a player or an actor on the route just ahead stops them (they used to drive
-- straight through, pushing everything aside). Held up for a while, they try to pass beside it (up to 3 m off the
-- route, to a free side); still held up after 15 s, they carry on regardless so the mission never stalls.
local YIELD = {checkMs = 150, sidestepMs = 3000, giveUpMs = 15000, offset = 3, offsetSpeed = 1.5, brake = 12}
DyomLegacyRobot.YIELD = YIELD

local function blockedAhead(vehicle, r, x, y, z, heading, reach)
    local h = math.rad(heading)
    local fx, fy = -math.sin(h), math.cos(h)
    local nose = (r.half and r.half[1] or 1.8) / 0.8 + 0.4   -- just past the front bumper (r.half is 80% of it)
    local sx, sy = x + fx * nose, y + fy * nose
    local hit, _, _, _, element = processLineOfSight(sx, sy, z + 0.2, sx + fx * reach, sy + fy * reach, z + 0.2,
        false, true, true, false, false, false, false, false, vehicle)
    if hit and isElement(element) and element ~= vehicle then
        local kind = getElementType(element)
        if kind == "vehicle" or kind == "ped" or kind == "player" then return element end
    end
end

local function giveWay(vehicle, r, x, y, z, now)
    local reach = 3 + r.speed * 0.4 + r.speed * r.speed / (2 * YIELD.brake)
    if r.pushUntil and now < r.pushUntil then return false end
    if not r.yieldAt or now >= r.yieldAt then
        r.yieldAt = now + YIELD.checkMs
        r.blocker = blockedAhead(vehicle, r, x, y, z, r.heading, reach)
    end
    if not r.blocker then
        r.blockedSince = nil
        if r.sideUntil and now > r.sideUntil then r.sideTarget, r.sideUntil = 0, nil end
        return false
    end
    r.blockedSince = r.blockedSince or now
    local held = now - r.blockedSince
    if held > YIELD.giveUpMs then
        r.blockedSince, r.pushUntil = nil, now + 3000
        return false
    end
    if held > YIELD.sidestepMs and (r.sideTarget or 0) == 0 then
        local h = math.rad(r.heading)
        local rx, ry = math.cos(h), math.sin(h)
        for _, side in ipairs({1, -1}) do
            local ox, oy = x + rx * YIELD.offset * side, y + ry * YIELD.offset * side
            if not blockedAhead(vehicle, r, ox, oy, z, r.heading, reach + 4)
                and not processLineOfSight(x, y, z + 0.2, ox, oy, z + 0.2, true, true, true, true, false, false, false, false, vehicle) then
                r.sideTarget, r.sideUntil = YIELD.offset * side, now + 6000
                break
            end
        end
    end
    return (r.sideTarget or 0) == 0
end
DyomLegacyRobot.giveWay = giveWay

local function driveRoute(vehicle, r, dt)
    local route = r.route
    local limit = route.limit or 20
    -- accelerate, slow down for sharp turns and for the end of an open route
    local x, y, z, dx, dy, dz = sample(r, r.s)
    local want = limit
    local bearing = -math.deg(math.atan2(dx, dy))
    if math.abs(dx) + math.abs(dy) > 0.001 then
        local err = (bearing - r.heading + 180) % 360 - 180
        if math.abs(err) > 25 then want = want * 0.45 end
        r.heading = (r.heading + clamp(err * 6, -140, 140) * dt) % 360
    end
    if not route.loop then
        local remaining = r.total - r.s
        want = math.min(want, math.sqrt(2 * 7 * math.max(0, remaining)) + 0.5)
    end
    local now = getTickCount()
    if not route.air then
        local cx, cy, cz = getElementPosition(vehicle)
        if giveWay(vehicle, r, cx, cy, cz, now) then want, r.yielding = 0, true else r.yielding = nil end
        if (r.sideTarget or 0) ~= 0 then want = math.min(want, 8) end   -- passing beside: slowly
    end
    if DyomCarrec and DyomCarrec.damageFactor and (not r.damageAt or now >= r.damageAt) then
        r.damageAt, r.damage = now + 250, DyomCarrec.damageFactor(vehicle)
    end
    want = want * (r.damage or 1)
    r.speed = r.speed + clamp(want - r.speed, -(r.yielding and YIELD.brake or 9) * dt, 6 * dt)
    r.s = r.s + r.speed * dt
    if r.s >= r.total then
        if route.loop then
            reportLap(vehicle,r)
            r.s = r.cum[2] + (r.s - r.total) -- jump back to the first route point
        else
            r.s = r.total
            r.speed = 0
            if not r.finished then
                r.finished=true
                triggerServerEvent("dyom:robotFinished",resourceRoot,vehicle,route.startedAt)
            end
        end
    end
    local sdx, sdy
    x, y, z, sdx, sdy = sample(r, r.s)
    -- beside the route while passing something (eases out and back)
    local target = r.sideTarget or 0
    r.side = (r.side or 0) + clamp(target - (r.side or 0), -YIELD.offsetSpeed * dt, YIELD.offsetSpeed * dt)
    if r.side ~= 0 then
        local l = math.sqrt(sdx * sdx + sdy * sdy)
        if l > 0.001 then x, y = x + sdy / l * r.side, y - sdx / l * r.side end
    end
    if route.air then
        setElementPosition(vehicle, x, y, z, false)
        levelAir(vehicle, r.heading)
        if getVehicleType(vehicle) == "Helicopter" then setVehicleRotorSpeed(vehicle, 0.2) end
    else
        -- the route's Z is ground level; use the real ground when it is known and close
        local ground = getGroundPosition(x, y, z + 3)
        local gz = (ground and ground ~= 0 and math.abs(ground - z) < 6) and ground or z
        local water = boatZ(vehicle, x, y, z)
        if water then
            setElementPosition(vehicle, x, y, water, false)
            setElementRotation(vehicle, 0, 0, r.heading)
        else
            -- upright and laid on the ground (a car tipped over before its route starts drives the right way up)
            layOnGround(vehicle, r, x, y, gz + r.base + 0.05, r.heading, dt)
        end
    end
    local rad = math.rad(r.heading)
    setElementVelocity(vehicle, -math.sin(rad) * r.speed / 50, math.cos(rad) * r.speed / 50, 0)
    setElementAngularVelocity(vehicle, 0, 0, 0)
end

-------------------------------------------------------------------------------
-- Driven routes (route.drive)
-------------------------------------------------------------------------------
-- DYOM's three driving styles (scr.txt CAR_DRIVER: cruise speed 20 / 30 / 40) come in as the route's limit
-- (72 / 108 / 144 km/h, server_legacy.lua DRIVER_STYLES); the faster styles also pull away harder.
local DRIVE = {
    accel = 3.5,       -- m/s^2 pulling away (the safe style; normal and fast: accelFor below)
    brake = 5.5,       -- m/s^2 planned braking (bends, the route's end)
    lateral = 7.5,     -- m/s^2 sideways in a bend: the speed a bend allows is sqrt(lateral / curvature)
    turnRate = 1.7,    -- rad/s at most
    turnAccel = 3.5,   -- rad/s^2: the steering eases into and out of a bend
    crashMs = 1600,    -- left to physics after a ram, a shot or an explosion
    stuckMs = 5000,    -- not moving while it should: put back on the route a little further on
    flipMs = 3000,     -- on its roof or side this long (no enemy aboard, nobody looking): turned back over
}
DyomLegacyRobot.DRIVE = DRIVE

-- is anyone of an enemy group in the car
local function enemyAboard(vehicle)
    for _, occupant in pairs(getVehicleOccupants(vehicle) or {}) do
        if isElement(occupant) and DyomOptions and DyomOptions.enemy(getElementData(occupant, "dyom:group")) then
            return true
        end
    end
    return false
end
DyomLegacyRobot.enemyAboard = enemyAboard

local function accelFor(limit)
    if limit >= 35 then return 6.0 elseif limit >= 25 then return 4.8 end
    return DRIVE.accel
end

local function headingOf(dx, dy) return -math.deg(math.atan2(dx, dy)) % 360 end
local function angleDiff(a, b) return (a - b + 180) % 360 - 180 end

-- the arc length of the point of the route nearest to (x, y), searched from s0 to s1
local function project(r, x, y, s0, s1)
    local poly, cum = r.poly, r.cum
    local best, bestS = math.huge, r.s
    for i = 2, #poly do
        if cum[i] >= s0 and cum[i - 1] <= s1 then
            local a, b = poly[i - 1], poly[i]
            local dx, dy = b[1] - a[1], b[2] - a[2]
            local len2 = dx * dx + dy * dy
            local u = len2 > 0.0001 and clamp(((x - a[1]) * dx + (y - a[2]) * dy) / len2, 0, 1) or 0
            local px, py = a[1] + dx * u, a[2] + dy * u
            local d = (x - px) ^ 2 + (y - py) ^ 2
            if d < best then best, bestS = d, cum[i - 1] + (cum[i] - cum[i - 1]) * u end
        end
    end
    return bestS, math.sqrt(best)
end

-- a point s metres along the route (wrapping on a loop)
local function along(r, s)
    if r.route.loop and r.total > 0 then
        local lap = r.total - r.cum[2]
        while s > r.total and lap > 0.5 do s = s - lap end
    end
    local x, y, z = sample(r, clamp(s, 0, r.total))
    return x, y, z
end

-- the speed the route allows now: each bend ahead at a speed the car can brake down to in time
local function plannedSpeed(r, limit)
    local v = limit
    local reach = 8 + (r.v * r.v) / (2 * DRIVE.brake)
    local d = 4
    while d <= reach do
        local ax, ay = along(r, r.s + d - 3)
        local bx, by = along(r, r.s + d)
        local cx, cy = along(r, r.s + d + 3)
        local turn = math.abs(math.rad(angleDiff(headingOf(cx - bx, cy - by), headingOf(bx - ax, by - ay))))
        if turn > 0.02 then
            local curvature = turn / 6
            local bend = math.max(3, math.sqrt(DRIVE.lateral / curvature))
            v = math.min(v, math.sqrt(bend * bend + 2 * DRIVE.brake * math.max(0, d - 3)))
        end
        d = d + 3
    end
    if not r.route.loop then
        v = math.min(v, math.sqrt(2 * DRIVE.brake * math.max(0, r.total - r.s - 0.5)))
    end
    return v
end

local function controls(driver, steer, gas, brake)
    if not driver or getElementType(driver) ~= "ped" then return end
    setPedAnalogControlState(driver, "vehicle_left", clamp(steer, 0, 1))
    setPedAnalogControlState(driver, "vehicle_right", clamp(-steer, 0, 1))
    setPedAnalogControlState(driver, "accelerate", gas)
    setPedAnalogControlState(driver, "brake_reverse", brake)
end

local function driveCar(vehicle, r, dt)
    local route = r.route
    local now = getTickCount()
    local driver = getVehicleOccupant(vehicle, 0)
    local x, y, z = getElementPosition(vehicle)
    local rx, ry, h = getElementRotation(vehicle)
    -- how fast it really moved since the last frame (its velocity is whatever was set last)
    local moving = r.lastX and dt > 0 and math.sqrt((x - r.lastX) ^ 2 + (y - r.lastY) ^ 2) / dt or 0
    r.lastX, r.lastY = x, y

    -- rammed, shot or blown at: physics takes over for a moment, then it drives on from where it is
    local health = getElementHealth(vehicle)
    if health < (r.health or health) - 15 then r.crashUntil = math.max(r.crashUntil or 0, now + DRIVE.crashMs) end
    r.health = health
    if r.crashUntil then
        if now < r.crashUntil then controls(driver, 0, 0, 0) return end
        r.crashUntil = nil
        local vx, vy = getElementVelocity(vehicle)
        r.v, r.w, r.far = math.sqrt(vx * vx + vy * vy) * 50, 0, true
    end
    local upright = not (math.abs(rx) > 60 and math.abs(rx) < 300 or math.abs(ry) > 60 and math.abs(ry) < 300)
    if not upright then
        controls(driver, 0, 0, 0)
        -- On its roof or side. With an enemy inside it stays that way (a car the player wrecked); with friends or
        -- bystanders it is turned back over once nobody sees it, and drives on.
        r.flippedSince = r.flippedSince or now
        if now - r.flippedSince > DRIVE.flipMs and not enemyAboard(vehicle)
            and not (DyomPursuitRecover and DyomPursuitRecover.seen(x, y, z)) then
            setElementPosition(vehicle, x, y, z + 1.2)
            setElementRotation(vehicle, 0, 0, h)
            setElementVelocity(vehicle, 0, 0, 0)
            setElementAngularVelocity(vehicle, 0, 0, 0)
            r.flippedSince, r.v, r.w, r.far = nil, 0, 0, true
        end
        return
    end
    r.flippedSince = nil

    -- where it is on the route (anywhere after a crash or when taken over from another player)
    local lateral
    if r.far then
        r.s, lateral = project(r, x, y, 0, r.total)
        r.far = nil
    else
        r.s, lateral = project(r, x, y, r.s - 4, r.s + 16)
        if lateral > 10 then r.s, lateral = project(r, x, y, 0, r.total) end
    end
    if route.loop and r.s >= r.total - 1 then
        reportLap(vehicle,r)
        r.s = r.cum[2] + (r.s - r.total)
    end

    local limit = route.limit or 20
    local vt = plannedSpeed(r, limit)
    -- well off the route (pushed aside, cutting a corner): back onto it at a sensible speed
    if lateral > 6 then vt = math.min(vt, 12) end
    local finished = not route.loop and r.total - r.s < 2.5
    if finished then vt = 0 end
    local rate = vt > r.v and accelFor(limit) or DRIVE.brake * 1.6
    r.v = clamp(r.v + clamp(vt - r.v, -rate * dt, rate * dt), 0, 60)
    if finished and r.v < 0.4 then
        r.v = 0
        if not r.finished then
            r.finished = true
            triggerServerEvent("dyom:robotFinished", resourceRoot, vehicle, route.startedAt)
        end
    end

    -- steering: pure pursuit on a point ahead; the turn rate changes gradually
    local look = clamp(4 + r.v * 0.6, 5, 16)
    local tx, ty = along(r, r.s + look)
    local alpha = math.rad(angleDiff(headingOf(tx - x, ty - y), h))
    local wanted = clamp(math.max(r.v, 1.5) * 2 * math.sin(alpha) / look, -DRIVE.turnRate, DRIVE.turnRate)
    if r.v < 0.2 then wanted = 0 end
    r.w = r.w + clamp(wanted - r.w, -DRIVE.turnAccel * dt, DRIVE.turnAccel * dt)
    if math.abs(alpha) > 1.2 then r.v = math.min(r.v, 5) end   -- facing away: turn round slowly

    -- move: velocity along its own heading, the vertical speed is gravity's
    local hr = math.rad(h)
    local _, _, vz = getElementVelocity(vehicle)
    setElementVelocity(vehicle, -math.sin(hr) * r.v / 50, math.cos(hr) * r.v / 50, vz)
    local wx, wy = getElementAngularVelocity(vehicle)
    setElementAngularVelocity(vehicle, wx, wy, r.w / 50)
    controls(driver, alpha * 2, (r.v > 0.3 and vt >= r.v - 0.5) and clamp(0.3 + (vt - r.v) * 0.2, 0.3, 0.9) or 0,
        (vt < r.v - 0.5) and 0.4 or 0)

    -- held up (a wall, a car across the road): after a while it is put back on the route a little further on
    if r.v > 2 and moving < 0.8 then
        r.stuckSince = r.stuckSince or now
        if now - r.stuckSince > DRIVE.stuckMs then
            r.stuckSince = nil
            local nx, ny, nz = along(r, r.s + 4)
            local fx, fy = along(r, r.s + 8)
            local ground = getGroundPosition(nx, ny, nz + 3)
            local base = r.base or 0.6
            local water = boatZ(vehicle, nx, ny, nz)
            if water then
                setElementPosition(vehicle, nx, ny, water)   -- a boat goes back onto the water, not the sea bed
            else
                setElementPosition(vehicle, nx, ny, ((ground and ground ~= 0 and math.abs(ground - nz) < 6) and ground or nz) + base + 0.3)
            end
            setElementRotation(vehicle, 0, 0, headingOf(fx - nx, fy - ny))
            r.v, r.w = 0, 0
        end
    else
        r.stuckSince = nil
    end
end
DyomLegacyRobot.driveCar = driveCar

-- a driven car that is rammed hard is left to physics for a moment too
addEventHandler("onClientVehicleCollision", root, function(hit, impulse)
    local r = robots[source]
    if not r or not r.drive or not isElement(hit) then return end
    local kind = getElementType(hit)
    if (kind == "vehicle" or kind == "player" or kind == "object") and (tonumber(impulse) or 0) > 150 then
        r.crashUntil = math.max(r.crashUntil or 0, getTickCount() + DRIVE.crashMs)
    end
end)

addEventHandler("onClientPreRender", root, function(ms)
    local dt = clamp((ms or 16) / 1000, 0, 0.06) * (dyomGameRate or 1)   -- slower in a slow motion cutscene
    for vehicle, r in pairs(robots) do
        if not isElement(vehicle) then
            robots[vehicle] = nil
        elseif r.owned and not isElementSyncer(vehicle) then
            r.owned = nil
        elseif isElementStreamedIn(vehicle) and isElementSyncer(vehicle) and not isVehicleBlown(vehicle)
            and not isElementFrozen(vehicle) and not getElementData(vehicle,"dyom:boarding") then
            if not r.owned then
                -- taken over from another player mid-route
                if r.drive then r.far = true
                elseif not r.chase and r.route.points and getTickCount() - (r.built or 0) > 1500 then r = resume(vehicle, r) end
                r.owned = true
            end
            local driver = getVehicleOccupant(vehicle, 0)
            if not driver or getElementType(driver) ~= "player" then
                if r.chase then driveChase(vehicle, r, dt)
                elseif r.drive then driveCar(vehicle, r, dt)
                else driveRoute(vehicle, r, dt) end
            end
        end
    end
end)
