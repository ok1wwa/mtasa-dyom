-- Plane and helicopter routes that nobody's game has loaded. Robotic routes and chases (drawn waypoints, Legacy DYOM
-- routes, client/legacy_robot.lua) are flown by the host's game, which keeps the vehicle as its syncer wherever the
-- host is (server_ped_sync.lua). A game can only move what it has streamed in, so an aircraft that flew out of the
-- host's draw distance (or a host who went far away or indoors) stopped in mid-air until the host came back.
-- Each player's game reports when such an aircraft streams out or in (dyom:airRouteStream); while the host's game
-- does not have it, the server flies it along its route at the route's speed, and
-- when it streams in again the host's game carries on from where it is now. Recorded (carrec) routes are already
-- moved on by server_carrec.lua.
-- The same goes for a car on a drawn route when its objective waits for the end of the route (route.unseen): with the
-- player far away it never moved, and the mission hung. Other cars still wait for a player, as they always did.
DyomAirRoutes = {}
local A = DyomAirRoutes

A.STEP_MS = 250          -- nobody near: 4 times a second
A.NEAR_STEP_MS = 100     -- a partner can see it (their game shows the server's positions): 10 times a second
A.NEAR = 350
A.CHASE_HEIGHT = 25      -- metres above the target, like the host's game flies a chase
A.FOLLOW_GAP = 20
A.away = setmetatable({}, {__mode = "k"})   -- [vehicle] = true while the host's game has it streamed out

local function sessionFor(player, vehicle)
    local s = DyomCore.running and DyomCore.running[player]
    if s and s.vehicleRoutes and s.vehicleRoutes[vehicle] then return s end
    return nil
end

addEvent("dyom:airRouteStream", true)
DyomGame.on("dyom:airRouteStream", resourceRoot, function(vehicle, streamedIn)
    if source ~= resourceRoot or not client or not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    -- only the game that flies it counts: the host's (its kept syncer)
    if getElementSyncer(vehicle) ~= client and not sessionFor(client, vehicle) then return end
    local s = sessionFor(client, vehicle)
    local route = s and s.vehicleRoutes[vehicle]
    if streamedIn then
        A.away[vehicle] = nil
        if route then route.serverAt, route.serverS = nil, nil end
    else
        A.away[vehicle] = true
    end
end)

-- the route as a polyline with arc lengths, from where the vehicle started (a loop closes back to its first point)
local function polyline(route)
    if route.airPoly then return route.airPoly, route.airCum end
    local poly = {}
    if route.from and not route.loop then poly[1] = {route.from[1], route.from[2], route.from[3]} end
    for _, p in ipairs(route.points or {}) do poly[#poly + 1] = {p[1], p[2], p[3]} end
    if route.loop and #poly > 1 then poly[#poly + 1] = {poly[1][1], poly[1][2], poly[1][3]} end
    local cum = {0}
    for i = 2, #poly do
        local a, b = poly[i - 1], poly[i]
        cum[i] = cum[i - 1] + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
    end
    route.airPoly, route.airCum = poly, cum
    return poly, cum
end
A.polyline = polyline

local function someoneNear(s, vehicle)
    local x, y, z = getElementPosition(vehicle)
    local players = {s.player}
    for _, p in ipairs(s.members or {}) do players[#players + 1] = p end
    for _, p in ipairs(players) do
        if isElement(p) and getElementDimension(p) == getElementDimension(vehicle) then
            local px, py, pz = getElementPosition(p)
            if getDistanceBetweenPoints3D(px, py, pz, x, y, z) <= A.NEAR then return true end
        end
    end
    return false
end

-- arc length of the point of the route nearest to (x,y,z)
local function project(poly, cum, x, y, z)
    local best, bestS = math.huge, 0
    for i = 2, #poly do
        local a, b = poly[i - 1], poly[i]
        local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
        local len2 = dx * dx + dy * dy + dz * dz
        local u = len2 > 1e-6 and math.max(0, math.min(1, ((x - a[1]) * dx + (y - a[2]) * dy + (z - a[3]) * dz) / len2)) or 0
        local px, py, pz = a[1] + dx * u, a[2] + dy * u, a[3] + dz * u
        local d = (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2
        if d < best then best, bestS = d, cum[i - 1] + (cum[i] - cum[i - 1]) * u end
    end
    return bestS
end
A.project = project

local function at(poly, cum, s)
    local i = 2
    while i < #poly and cum[i] < s do i = i + 1 end
    local a, b = poly[i - 1], poly[i]
    local len = cum[i] - cum[i - 1]
    local u = len > 1e-3 and math.max(0, math.min(1, (s - cum[i - 1]) / len)) or 1
    return a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u, b[1] - a[1], b[2] - a[2]
end

local function place(vehicle, x, y, z, dx, dy)
    setElementPosition(vehicle, x, y, z)
    if math.abs(dx) + math.abs(dy) > 1e-3 then
        setElementRotation(vehicle, 0, 0, (-math.deg(math.atan2(dx, dy))) % 360)
    end
    setElementVelocity(vehicle, 0, 0, 0)
end

local function flyRoute(vehicle, route, dt)
    local poly, cum = polyline(route)
    if #poly < 2 then return end
    local total = cum[#cum]
    if total <= 0 then return end
    if not route.serverS then
        local x, y, z = getElementPosition(vehicle)
        route.serverS = project(poly, cum, x, y, z)
    end
    local s = route.serverS + (route.limit or 20) * dt
    if s >= total then
        if route.loop then
            s = s % total
            -- one full lap counts for "wait for route completion", as when the host's game flies it
            if route.reportLap then route.completed = true end
        else
            s = total
            route.finished = true
        end
    end
    route.serverS = s
    local x, y, z, dx, dy = at(poly, cum, s)
    -- a car's route is drawn on the ground; a game that loads the car puts it on its wheels
    place(vehicle, x, y, route.air and z or z + 0.5, dx, dy)
end

local function flyChase(vehicle, route, dt)
    local target = route.target
    if not isElement(target) then return end
    local tx, ty, tz = getElementPosition(getPedOccupiedVehicle(target) or target)
    local x, y, z = getElementPosition(vehicle)
    local dx, dy = tx - x, ty - y
    local distance = math.sqrt(dx * dx + dy * dy)
    local step = (route.limit or 20) * dt
    if route.chase == "follow" then step = math.min(step, math.max(0, distance - A.FOLLOW_GAP)) end
    step = math.min(step, distance)
    local nx, ny = x, y
    if distance > 0.01 then nx, ny = x + dx / distance * step, y + dy / distance * step end
    local nz = z + math.max(-8 * dt, math.min(8 * dt, tz + A.CHASE_HEIGHT - z))
    place(vehicle, nx, ny, nz, dx, dy)
end

-- Called by server.lua for every robotic route (10 times a second). Returns true when the server flew it.
function A.advance(s, vehicle, route)
    if not (route.air or route.unseen) or not route.robot or not isElement(vehicle) or isVehicleBlown(vehicle) then return false end
    local away = A.away[vehicle] or not isElement(getElementSyncer(vehicle))
    if not away or isElementFrozen(vehicle) or getElementData(vehicle, "dyom:boarding") then
        route.serverAt, route.serverS = nil, nil
        return false
    end
    local driver = getVehicleOccupant(vehicle, 0)
    if not driver or getElementType(driver) ~= "ped" or isPedDead(driver) then return false end
    local now = getTickCount()
    local step = someoneNear(s, vehicle) and A.NEAR_STEP_MS or A.STEP_MS
    if route.serverAt and now - route.serverAt < step then return true end
    local dt = route.serverAt and math.min(1, (now - route.serverAt) / 1000) or 0
    route.serverAt = now
    if route.chase then flyChase(vehicle, route, dt) else flyRoute(vehicle, route, dt) end
    return true
end

addEventHandler("onElementDestroy", resourceRoot, function() A.away[source] = nil end)
