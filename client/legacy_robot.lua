-- Legacy DYOM missions: vehicles on a route are not driven, they are moved along the path by their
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
        total = cum[#cum], base = route.air and 0 or (getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) or 0.6)}
end

local function track(vehicle)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    local route = getElementData(vehicle, "dyom:vehiclePath")
    if type(route) == "table" and route.robot and type(route.points) == "table" and #route.points > 0 then
        robots[vehicle] = build(vehicle, route)
    else
        robots[vehicle] = nil
    end
end

addEventHandler("onClientElementDataChange", resourceRoot, function(key)
    if key == "dyom:vehiclePath" and getElementType(source) == "vehicle" then track(source) end
end)
addEventHandler("onClientElementStreamIn", resourceRoot, function()
    if getElementType(source) == "vehicle" then track(source) end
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

addEventHandler("onClientPreRender", root, function(ms)
    local dt = clamp((ms or 16) / 1000, 0, 0.06)
    for vehicle, r in pairs(robots) do
        if not isElement(vehicle) then
            robots[vehicle] = nil
        elseif isElementStreamedIn(vehicle) and isElementSyncer(vehicle) and not isVehicleBlown(vehicle)
            and not isElementFrozen(vehicle) then
            local driver = getVehicleOccupant(vehicle, 0)
            if not driver or getElementType(driver) ~= "player" then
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
        end
    end
end)
