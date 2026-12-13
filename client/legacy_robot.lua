-- Editor and Legacy DYOM missions: vehicles on a route are not driven, they are moved along the path by their
-- syncer client ("robotic" movement): position and heading are set every frame, wheels and driver
-- AI play no part. Only used for routes published with robot=true (see server_legacy.lua).

local robots = {} -- [vehicle] = {route=, s=, speed=, poly=, cum=, last=}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function build(vehicle, route)
    local x, y, z = getElementPosition(vehicle)
    local poly = {{x, y, z}}
    for _, p in ipairs(route.points) do poly[#poly + 1] = {p[1], p[2], p[3]} end
    if route.loop and #route.points > 1 then
        local first = route.points[1]
        poly[#poly + 1] = {first[1], first[2], first[3]}
    end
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
    local x, y = getElementPosition(vehicle)
    local best, bestDist, bestU = 1, math.huge, 0
    local count = #points
    for i = 1, count do
        local a = points[i]
        local b = points[i + 1] or (route.loop and points[1])
        local d
        if b then
            local dx, dy = b[1] - a[1], b[2] - a[2]
            local len = dx * dx + dy * dy
            local u = len > 0.0001 and clamp(((x - a[1]) * dx + (y - a[2]) * dy) / len, 0, 1) or 0
            local px, py = a[1] + dx * u, a[2] + dy * u
            d = (x - px) ^ 2 + (y - py) ^ 2
            if d < bestDist then best, bestDist, bestU = i, d, u end
        else
            d = (x - a[1]) ^ 2 + (y - a[2]) ^ 2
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

local function track(vehicle)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    local route = getElementData(vehicle, "dyom:vehiclePath")
    if type(route) == "table" and route.robot and route.chase then
        robots[vehicle] = {route = route, chase = route.chase, speed = 0, heading = select(3, getElementRotation(vehicle)),
            base = route.air and 0 or (getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) or 0.6)}
    elseif type(route) == "table" and route.robot and type(route.points) == "table" and #route.points > 0 then
        robots[vehicle] = build(vehicle, route)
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
    end
    local err = (bearing - r.heading + 180) % 360 - 180
    r.heading = (r.heading + clamp(err * 5, -100, 100) * dt) % 360
    if math.abs(err) > 40 then want = math.min(want, 4) end
    r.speed = r.speed + clamp(want - r.speed, -10 * dt, 6 * dt)
    local rad = math.rad(r.heading)
    local nx, ny = x - math.sin(rad) * r.speed * dt, y + math.cos(rad) * r.speed * dt
    local pitch, roll = getElementRotation(vehicle)
    if route.air then
        local nz = z + clamp((tz + 25 - z) * 0.8, -8, 8) * dt
        setElementPosition(vehicle, nx, ny, nz, false)
        if getVehicleType(vehicle) == "Helicopter" then setVehicleRotorSpeed(vehicle, 0.2) end
    else
        local ground = getGroundPosition(nx, ny, z + 3)
        local gz = (ground and ground ~= 0 and math.abs(ground - z) < 4) and ground or (z - r.base)
        setElementPosition(vehicle, nx, ny, gz + r.base + 0.05, false)
    end
    setElementRotation(vehicle, pitch, roll, r.heading)
    setElementVelocity(vehicle, -math.sin(rad) * r.speed / 50, math.cos(rad) * r.speed / 50, 0)
    setElementAngularVelocity(vehicle, 0, 0, 0)
end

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
    r.speed = r.speed + clamp(want - r.speed, -9 * dt, 6 * dt)
    r.s = r.s + r.speed * dt
    if r.s >= r.total then
        if route.loop then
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
    x, y, z = sample(r, r.s)
    local pitch, roll = getElementRotation(vehicle)
    if route.air then
        setElementPosition(vehicle, x, y, z, false)
        if getVehicleType(vehicle) == "Helicopter" then setVehicleRotorSpeed(vehicle, 0.2) end
    else
        -- the route's Z is ground level; use the real ground when it is known and close
        local ground = getGroundPosition(x, y, z + 3)
        local gz = (ground and ground ~= 0 and math.abs(ground - z) < 6) and ground or z
        setElementPosition(vehicle, x, y, gz + r.base + 0.05, false)
    end
    setElementRotation(vehicle, pitch, roll, r.heading)
    local rad = math.rad(r.heading)
    setElementVelocity(vehicle, -math.sin(rad) * r.speed / 50, math.cos(rad) * r.speed / 50, 0)
    setElementAngularVelocity(vehicle, 0, 0, 0)
end

addEventHandler("onClientPreRender", root, function(ms)
    local dt = clamp((ms or 16) / 1000, 0, 0.06)
    for vehicle, r in pairs(robots) do
        if not isElement(vehicle) then
            robots[vehicle] = nil
        elseif r.owned and not isElementSyncer(vehicle) then
            r.owned = nil
        elseif isElementStreamedIn(vehicle) and isElementSyncer(vehicle) and not isVehicleBlown(vehicle)
            and not isElementFrozen(vehicle) then
            if not r.owned then
                -- taken over from another player mid-route
                if not r.chase and r.route.points and getTickCount() - (r.built or 0) > 1500 then r = resume(vehicle, r) end
                r.owned = true
            end
            local driver = getVehicleOccupant(vehicle, 0)
            if not driver or getElementType(driver) ~= "player" then
                if r.chase then driveChase(vehicle, r, dt) else driveRoute(vehicle, r, dt) end
            end
        end
    end
end)
