-- Ambient traffic & pedestrian AI (client side, driven by the syncer = mission host).
-- Cars follow real GTA lanes (DyomPaths) with robotic movement (velocity and turn rate set every frame) and a
-- speed planner that keeps the flow: red lights, bends, junctions, the car ahead, pedestrians and players;
-- pedestrians walk the real sidewalk graph and only enter the road on marked crossings.

local P = DyomPaths

local floor, sqrt, abs, min, max = math.floor, math.sqrt, math.abs, math.min, math.max
local sin, cos, atan2, rad, deg = math.sin, math.cos, math.atan2, math.rad, math.deg

local missionActive, trafficCache = false, nil
local carState = setmetatable({}, { __mode = "k" })   -- [vehicle]
local pedState = setmetatable({}, { __mode = "k" })   -- [ped]

local CAR_TICK = 60
local ACCEL_BRAKE = 3.4      -- planned comfortable braking, m/s^2
local ROUTE_SEGS = 5

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function headingOf(dx, dy)
    local t = -deg(atan2(dx, dy))
    if t < 0 then t = t + 360 end
    return t
end

local function angleDiff(target, current)
    return ((target - current + 180) % 360) - 180
end

-------------------------------------------------------------------------------
-- Lifecycle
-------------------------------------------------------------------------------
addEvent("dyom:trafficFindSpawn", true)

local function resetTrafficClient()
    missionActive = false
    trafficCache = nil
    carState = setmetatable({}, { __mode = "k" })
    pedState = setmetatable({}, { __mode = "k" })
end

function dyomTrafficPreview(enabled)
    resetTrafficClient()
    if enabled then
        missionActive=true
        P.load()
    end
end
addEventHandler("dyom:started", resourceRoot, function() dyomTrafficPreview(true) end)
addEventHandler("dyom:ended", resourceRoot, resetTrafficClient)
addEventHandler("dyom:banner", resourceRoot, resetTrafficClient)

-------------------------------------------------------------------------------
-- Spawn finder
-------------------------------------------------------------------------------
local function spotIsFree(x, y, z, radius)
    local r2 = radius * radius
    for _, v in ipairs(getElementsByType("vehicle", root, true)) do
        local vx, vy = getElementPosition(v)
        if (vx - x) ^ 2 + (vy - y) ^ 2 < r2 then return false end
    end
    return true
end

-- The car is created level (the server cannot know the slope). On a steep San Fierro street a level car put at
-- the path's height had its nose or tail in the road, and the collision shoved it up on end. The road is measured
-- under the car's middle, nose and tail: the car is dropped onto it from just above its highest point, and a spot
-- steeper than about 25 degrees is not used. Returns the height to send (the server adds 0.65), or nil.
local SPAWN_HALF_LENGTH = 2.6
local function spawnHeight(x, y, z, dx, dy)
    -- Skip all three road probes in excluded zones. The server checks the adjusted height.
    if not DyomTraffic.isSpawnAllowed(x, y, z) then return nil end
    local len = sqrt(dx * dx + dy * dy)
    if len < 1e-3 then return z end
    dx, dy = dx / len, dy / len
    local top, low
    for _, along in ipairs({0, SPAWN_HALF_LENGTH, -SPAWN_HALF_LENGTH}) do
        local gx, gy = x + dx * along, y + dy * along
        -- the road surface only: the ray starts just above the lane (from 3 m up it found trees, lamp posts,
        -- traffic lights and awnings over the road and put the car on them, to fall onto the pavement) and checks
        -- the map, not objects. Nose and tail allow for the steepest slope used (about 25 degrees).
        local slack = math.abs(along) * 0.5
        local hit, _, _, gz = processLineOfSight(gx, gy, z + 1.2 + slack, gx, gy, z - 2.5 - slack, true, false, false,
            false, false, false, false, false)
        if not (hit and gz) then
            if along ~= 0 then return nil end   -- no road under the nose or tail: steeper than that, or a drop
        else
            top = top and max(top, gz) or gz
            low = low and min(low, gz) or gz
        end
    end
    if not top then return z end
    if top - low > 2 * SPAWN_HALF_LENGTH * 0.47 then return nil end
    return top + 0.35
end

-- The ground under a sidewalk node: path heights are rough (on a slope or a kerb the node can be under the
-- pavement), and a ped created there dropped into the ground. The pavement is looked for from 2.5 m above the
-- node down to 3 m below it (the map only), and there must be head room above it (not under a slab or inside a
-- building's edge). Returns the ground height (the server adds 1 m for the ped's middle) or nil.
local function pedGround(x, y, z)
    local hit, _, _, gz = processLineOfSight(x, y, z + 2.5, x, y, z - 3, true, false, false, true, false, false,
        false, false)
    if not (hit and gz) then
        local ground = getGroundPosition(x, y, z + 2.5)
        if not ground or ground == 0 or abs(ground - z) > 3 then return nil end
        gz = ground
    end
    if not isLineOfSightClear(x, y, gz + 0.3, x, y, gz + 1.9, true, false, false, true, false, false, false) then
        return nil
    end
    return gz + 0.05
end
DyomTrafficSpawn = {pedGround = pedGround, spawnHeight = spawnHeight}

addEventHandler("dyom:trafficFindSpawn", resourceRoot, function(reqId, kind)
    if not missionActive or not P.isReady or getElementInterior(localPlayer) ~= 0 then return end
    local px, py, pz = getElementPosition(localPlayer)
    local isVeh = (kind == "vehicle")
    local nodes = P.nodesInRing(isVeh and "cars" or "peds", px, py, isVeh and 55 or 35, isVeh and 125 or 80)
    if #nodes == 0 then return end

    for _ = 1, 14 do
        local a = nodes[math.random(1, #nodes)]
        local ax, ay, az = P.nodePos(a)
        if math.abs(az - pz) <= 16 then
            if isVeh then
                local b = P.nextCarNode(nil, a)
                -- only on roads GTA puts traffic on (not dirt tracks, forest roads, abandoned towns)
                if b and P.carDensity(a, b) < P.MIN_SPAWN_DENSITY then b = nil end
                if b then
                    local lanes = P.laneCount(a, b)
                    local lane = lanes > 0 and math.random(1, lanes) or 0
                    local seg = P.carSegment(a, b, lane)
                    if seg and seg.len > 4 then
                        local sx, sy, sz, dx, dy = P.segPoint(seg, min(seg.len * 0.35, 6))
                        local onScreen = getScreenFromWorldPosition(sx, sy, sz + 1.0)
                        local dist = sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
                        sz = spawnHeight(sx, sy, sz, dx, dy)
                        if sz and (not onScreen or dist >= 85) and spotIsFree(sx, sy, sz, 7) then
                            triggerServerEvent("dyom:trafficSpawnPoint", resourceRoot, reqId, sx, sy, sz,
                                headingOf(dx, dy), a, b, lane)
                            return
                        end
                    end
                end
            else
                local b = P.nextPedNode(nil, a)
                if b then
                    local bx, by = P.nodePos(b)
                    local t = math.random() * 0.6
                    local sx, sy = ax + (bx - ax) * t, ay + (by - ay) * t
                    local onScreen = getScreenFromWorldPosition(sx, sy, az + 1.0)
                    local dist = sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
                    local gz = (not onScreen or dist >= 60) and DyomTraffic.isSpawnAllowed(sx, sy, az)
                        and not P.pointOnRoad(sx, sy) and pedGround(sx, sy, az)
                    if gz then
                        triggerServerEvent("dyom:trafficSpawnPoint", resourceRoot, reqId, sx, sy, gz,
                            headingOf(bx - ax, by - ay), a, b, 0)
                        return
                    end
                end
            end
        end
    end
end)

-------------------------------------------------------------------------------
-- Car AI: robotic movement (like Legacy DYOM route vehicles, client/legacy_robot.lua)
-------------------------------------------------------------------------------
-- The car is not driven with the pedals: every frame its syncer (the mission host) sets its velocity along its
-- own heading and its turn rate (pure pursuit on the lane), so it holds the lane exactly and never skids or
-- spins. Gravity and suspension keep it on the road, so its wheels roll and it follows hills by itself.
-- Its speed comes from a planner: the lane's cruise speed, bends, junction turns and red lights, then
-- the gap to whatever is ahead on its path (cars, also ones crossing it, pedestrians, players).
-- A car that is hit hard, loses its driver or has a player at the wheel drops out of robot mode.
local function endOf(seg)
    local p = seg.pts[#seg.pts]
    return p[1], p[2]
end

local function extendRoute(st)
    local guard = 0
    while #st.segs < ROUTE_SEGS and guard < 8 do
        guard = guard + 1
        local last = st.segs[#st.segs]
        local m = P.nextCarNode(last.a, last.b)
        if not m then return end
        local ex, ey = endOf(last)
        local lane = P.pickLane(last.b, m, ex, ey)
        local seg = P.carSegment(last.b, m, lane)
        if not seg then return end
        st.segs[#st.segs + 1] = seg
    end
end

local function acquire(st, x, y, heading, z)
    local a, b, lane = P.nearestCarLane(x, y, heading, z)
    if not a then return false end
    local seg = P.carSegment(a, b, lane)
    if not seg then return false end
    st.segs = { seg }
    st.d = select(1, P.segProject(seg, x, y))
    extendRoute(st)
    return true
end

local ACCEL = 3.0           -- m/s^2 when pulling away
-- Cruise speeds: the path map gives 40 for town roads and 110 for highways. 90 % of that made town traffic crawl
-- (about 30 km/h); 55 / 100 km/h, with turns and bends taken faster too, sent cars into walls at corners. Now
-- town roads about 40-48 km/h, highways about 75-95, and turns and bends at the speeds that kept cars on the road.
local CITY_KMH, HIGHWAY_KMH = 46, 90
local EMERGENCY = 8.0       -- m/s^2 when something appears in front
local STEP = 2.0            -- look-ahead sample spacing along the route, metres

local function newCarState(veh, info, x, y, h, z)
    local st = {
        segs = {}, d = 0, v = 0, h = h,
        speedMul = 0.85 + math.random() * 0.2,
        riot = info.riot and true or false,      -- a driver in a riot: fast, and no stopping at red lights
        blockedSince = nil, lostSince = nil, hornUntil = 0,
        bornAt = getTickCount(),
    }
    local x0, y0, z0, x1, y1 = getElementBoundingBox(veh)
    st.halfLength = (y1 and y0) and max(1.6, (y1 - y0) * 0.5) or 2.4
    st.halfWidth = (x1 and x0) and max(0.8, (x1 - x0) * 0.5) or 1.0
    st.base = getElementDistanceFromCentreOfMassToBaseOfModel(veh) or 0.6
    st.health = getElementHealth(veh)
    local ok = false
    if info.curNode and info.nextNode then
        local lane = tonumber(info.lane) or 0
        local seg = P.carSegment(info.curNode, info.nextNode, lane)
        if seg then
            local arc, _, dist = P.segProject(seg, x, y)
            local _,_,laneZ=P.segPoint(seg,arc)
            if dist < 6 and abs(z-laneZ)<3.5 then
                st.segs = { seg }
                st.d = arc
                extendRoute(st)
                ok = true
            end
        end
    end
    if not ok then ok = acquire(st, x, y, h, z) end
    st.valid = ok
    return st
end

local function jointSpeed(seg, nxt)
    local dot = seg.hx1 * nxt.hx0 + seg.hy1 * nxt.hy0
    dot = clamp(dot, -1, 1)
    local ang = deg(math.acos(dot))
    if ang < 8 then return 99 end
    return max(2.6, 13 - ang * 0.14)   -- a right-angle turn at walking pace, a gentle one hardly slower
end

-- planned target speed (m/s) from the route: cruise, bends, junction turns, red lights
local function planSpeed(st, speed)
    local segs = st.segs
    local vt = 99
    local dist = -st.d             -- distance from the car to the start of segs[i]
    for i = 1, min(#segs, 4) do
        local seg = segs[i]
        local road = (seg.speed * 3.6 <= 60 and CITY_KMH or HIGHWAY_KMH) / 3.6
        local cruise = min(road * st.speedMul * (st.riot and 1.3 or 1), seg.vcap or 99)
        local startD = max(0, dist)
        local v0 = sqrt(cruise * cruise + 2 * ACCEL_BRAKE * startD)
        if v0 < vt then vt = v0 end
        local endD = dist + seg.len
        if endD > 70 then break end
        local nxt = segs[i + 1]
        if nxt then
            local vj = jointSpeed(seg, nxt)
            local d = max(0, endD)
            local vv = sqrt(vj * vj + 2 * ACCEL_BRAKE * d)
            if vv < vt then vt = vv end
        elseif i == #segs then
            -- the road ends here (no exit): come to a stop instead of driving off the path
            local vv = sqrt(2 * ACCEL_BRAKE * max(0, endD - 2))
            if vv < vt then vt = vv end
        end
        if seg.light and not st.riot and not P.canGo(seg.light) and endD > 0 then
            local stopD = endD - 5.5
            -- do not "stop" if we are already too close to brake comfortably
            if stopD > -1 and stopD + 1 > speed * speed / (2 * 6.5) then
                local vv = sqrt(2 * ACCEL_BRAKE * max(0, stopD))
                if vv < vt then vt = vv end
            end
        end
        dist = endD
    end
    return vt
end

-- point at arc distance d along the route (it may run into the following segments)
local function routePoint(st, d)
    local segs = st.segs
    local i = 1
    while d > segs[i].len and segs[i + 1] do
        d = d - segs[i].len
        i = i + 1
    end
    return P.segPoint(segs[i], d)
end

local function forwardSpeed(element, fx, fy)
    local vx, vy = getElementVelocity(element)
    return (vx * fx + vy * fy) * 50
end

-- what is on the car's path within reach: returns the allowed speed (m/s), the gap (m) and the obstacle
local function pathObstacles(veh, st, x, y, reach, obstacles, ignoreSide)
    -- samples of the route ahead, from the front bumper on
    local samples, n = st.samples or {}, 0
    st.samples = samples
    for a = st.halfLength * 0.6, reach, STEP do
        local sx, sy, sz, dx, dy = routePoint(st, st.d + a)
        n = n + 1
        local sample = samples[n] or {}
        sample[1],sample[2],sample[3],sample[4],sample[5],sample[6] = sx,sy,dx,dy,a,sz
        samples[n] = sample
    end
    local allowed, bestGap, culprit = 1e9, 1e9, nil
    local reach2 = (reach + 6) ^ 2
    local hr = rad(st.h)
    local fx, fy = -sin(hr), cos(hr)

    local function test(o, ox, oy, oz, radius, alongRadius, isCar, isPerson)
        local best, bestSample, bestLat = 1e9, nil, 0
        for i = 1, n do
            local sp = samples[i]
            local dx, dy = ox - sp[1], oy - sp[2]
            local d2 = dx * dx + dy * dy
            if d2 < best then best, bestSample, bestLat = d2, sp, dx * sp[4] - dy * sp[3] end
        end
        if not bestSample or abs(oz - bestSample[6]) > 3.5 then return end
        -- A point behind the first sample projects onto it even when far behind the car.
        if bestSample == samples[1] and (ox-x)*fx + (oy-y)*fy <= 0 then return end
        local lateral = abs(bestLat)
        if isCar then
            local _,_,yaw=getElementRotation(o)
            local angle=rad(yaw)
            local dot=abs(-sin(angle)*bestSample[3]+cos(angle)*bestSample[4])
            local cross=sqrt(max(0,1-dot*dot))
            radius,alongRadius=radius*dot+alongRadius*cross,alongRadius*dot+radius*cross
        end
        if lateral > st.halfWidth + radius then return end
        -- Only ignore the outer safety margin after a long wait, never the body of a crossing car.
        if ignoreSide and isCar and lateral > st.halfWidth + radius - 0.25 then return end
        local gap = bestSample[5] - st.halfLength - alongRadius
        local v0 = 0
        if isCar then v0 = max(0, forwardSpeed(o, bestSample[3], bestSample[4])) end
        local want = isPerson and 3.0 or (2.5 + st.v * 0.9)
        local ok
        if gap <= (isPerson and 2.0 or 1.5) then ok = 0
        else ok = min(v0 + (gap - want) * 0.8, sqrt(v0 * v0 + 2 * 6 * max(0, gap - want * 0.6))) end
        if ok < 0.6 then ok = 0 end      -- no creeping up a metre at a time in a queue
        if ok < allowed then allowed, culprit = ok, o end
        if gap < bestGap then bestGap = gap end
    end

    local function consider(o)
        if o == veh or not isElement(o) or getElementDimension(o) ~= trafficCache.dim
            or getElementInterior(o) ~= 0 then return end
        local ox, oy, oz = getElementPosition(o)
        if (ox-x)^2 + (oy-y)^2 >= reach2 then return end
        local car = getElementType(o) == "vehicle"
        if not car and (getPedOccupiedVehicle(o) or isPedDead(o)) then return end
        local width, length = car and 1.1 or 0.6, car and 2.3 or 0.4
        test(o, ox, oy, oz, width, length, car, not car)
        local vx, vy = getElementVelocity(o)
        if vx*vx + vy*vy > (car and 0.0004 or 0.0001) then
            local horizon = car and 50 or 40
            test(o, ox+vx*horizon, oy+vy*horizon, oz, width, length, car, not car)
        end
    end
    -- Allow for movement between grid updates. Positions above are always live.
    local range = reach + 16
    for i=floor((x-range)/40),floor((x+range)/40) do
        local column = obstacles[i]
        if column then
            for j=floor((y-range)/40),floor((y+range)/40) do
                local cell = column[j]
                if cell then for k=1,#cell do consider(cell[k]) end end
            end
        end
    end
    return allowed, bestGap, culprit
end

local function releaseCar(ped)
    if not isElement(ped) then return end
    setPedAnalogControlState(ped, "accelerate", 0)
    setPedAnalogControlState(ped, "brake_reverse", 0)
    setPedAnalogControlState(ped, "vehicle_left", 0)
    setPedAnalogControlState(ped, "vehicle_right", 0)
    setPedControlState(ped, "handbrake", false)
    setPedControlState(ped, "horn", false)
end

local function reportGone(ped, veh)
    local st, now = carState[veh], getTickCount()
    if st.lastReport and now - st.lastReport < 2000 then return end
    st.lastReport = now
    triggerServerEvent("dyom:trafficGone", resourceRoot, ped, veh)
end

-- out of sight (or far): a car that cannot go on may be removed without popping away in front of the player
local function unseen(veh, x, y, z)
    local px, py, pz = getElementPosition(localPlayer)
    return not isElementOnScreen(veh) or (px - x) ^ 2 + (py - y) ^ 2 > 70 * 70
end

-- Walls: a lane that runs close along a building, or a turn the car cuts, used to push cars into walls (the
-- car only looked at cars and people). A ray from the front bumper along the heading finds a wall (a steep
-- surface of the map: a road going uphill is not one); the car slows down and steers tighter onto its lane.
-- Pushing against something that does not give for 1.5 s: out of sight it is put back on its lane a few metres
-- on, in sight it backs off for a moment and tries again.
local WALL = {checkMs = 120, steep = 0.5, stuckMs = 1500, reverseMs = 1100, reverseSpeed = 2.5}
local function wallAhead(veh, st, x, y, z, h)
    local hr = rad(h)
    local fx, fy = -sin(hr), cos(hr)
    local sx, sy, sz = x + fx * st.halfLength * 0.8, y + fy * st.halfLength * 0.8, z + 0.5
    local reach = 1.5 + st.v * 0.6
    local hit, hx, hy, _, _, _, _, nz = processLineOfSight(sx, sy, sz, sx + fx * reach, sy + fy * reach, sz,
        true, false, false, true, false, false, false, false, veh)
    if hit and hx and abs(nz or 0) < WALL.steep then return sqrt((hx - sx) ^ 2 + (hy - sy) ^ 2) end
    return nil
end

local function backOnLane(veh, st)
    local sx, sy, sz, dx, dy = routePoint(st, st.d + 4)
    local ground = getGroundPosition(sx, sy, sz + 3)
    local gz = (ground and ground ~= 0 and abs(ground - sz) < 4) and ground or sz
    setElementPosition(veh, sx, sy, gz + st.base + 0.15)
    setElementRotation(veh, 0, 0, headingOf(dx, dy))
    setElementVelocity(veh, 0, 0, 0)
    st.d, st.v, st.w = st.d + 4, 0, 0
end
DyomTrafficWalls = {WALL = WALL, wallAhead = wallAhead}

-- one frame of robotic driving; returns false when the car left robot mode
local function driveCar(ped, veh, st, obstacles, now, dt)
    local x, y, z = getElementPosition(veh)
    local rx, ry, h = getElementRotation(veh)
    st.h = h
    local hr0 = rad(h)
    local actual = forwardSpeed(veh, -sin(hr0), cos(hr0))

    -- hit (rammed, shot at, an explosion ...): the game's physics takes over for a moment
    local health = getElementHealth(veh)
    if health < (st.health or health) - 15 then st.crashUntil = max(st.crashUntil or 0, now + 2500) end
    st.health = health
    if st.crashUntil then
        if now < st.crashUntil then releaseCar(ped) return true end
        st.crashUntil = nil
        local upright = not (abs(rx) > 60 and abs(rx) < 300 or abs(ry) > 60 and abs(ry) < 300)
        if not upright or not acquire(st, x, y, h, z) then
            st.valid = false
            return false
        end
        local vx, vy = getElementVelocity(veh)
        st.v, st.w = sqrt(vx * vx + vy * vy) * 50, 0
    end

    if not st.valid or #st.segs == 0 then
        releaseCar(ped)
        if not st.lostSince then st.lostSince = now end
        if now - st.lostSince > 1500 then
            if acquire(st, x, y, h, z) then st.valid, st.lostSince = true, nil
            elseif now - st.lostSince > 9000 and unseen(veh, x, y) then reportGone(ped, veh) end
        end
        return true
    end

    -- where the car is along its route
    local seg = st.segs[1]
    local arc, lat, dist = P.segProject(seg, x, y, max(0, st.d - 4), st.d + 12)
    st.d = arc
    local guard = 0
    while st.segs[2] and st.d >= seg.len - 0.6 and guard < 4 do
        table.remove(st.segs, 1)
        extendRoute(st)
        seg = st.segs[1]
        arc, lat, dist = P.segProject(seg, x, y, 0, 14)
        st.d = arc
        guard = guard + 1
    end
    if not st.segs[2] then extendRoute(st) end
    if dist > 8 then
        -- pushed off the road: find a lane again, else it becomes an ordinary car
        if not st.offSince then st.offSince = now end
        if now - st.offSince > 1200 then
            st.offSince = nil
            if not acquire(st, x, y, h, z) then st.valid = false end
        end
    else
        st.offSince = nil
    end

    -- the speed the road allows, then what is in front on the path
    local vt = planSpeed(st, st.v)
    if abs(lat) > 2.5 then vt = min(vt, 7) end
    local reach = 10 + st.v * 2.4
    local blockedFor = st.blockedSince and now - st.blockedSince or 0
    -- stuck for long behind something that is not in our lane (a crossing car waiting for us): creep on
    local allowed, gap, culprit = pathObstacles(veh, st, x, y, reach, obstacles, blockedFor > 7000)
    if allowed < vt then vt = allowed end
    if now >= (st.wallAt or 0) then
        st.wallAt = now + WALL.checkMs
        st.wall = wallAhead(veh, st, x, y, z, h)
    end
    if st.wall then vt = min(vt, max(1.5, st.wall * 0.9)) end
    -- pushing against a wall (or anything else that does not move) while it means to drive on
    if st.v > 2 and actual < 0.5 and not st.reverseUntil then
        st.pushSince = st.pushSince or now
        if now - st.pushSince > WALL.stuckMs then
            st.pushSince = nil
            if unseen(veh, x, y) then backOnLane(veh, st) return true end
            st.reverseUntil = now + WALL.reverseMs
        end
    elseif actual >= 0.5 then
        st.pushSince = nil
    end
    if st.reverseUntil then
        if now < st.reverseUntil then
            -- back off, turning the other way, then try again
            local tx, ty = routePoint(st, st.d + 6)
            local turn = angleDiff(headingOf(tx - x, ty - y), h)
            local _, _, vz = getElementVelocity(veh)
            setElementVelocity(veh, sin(hr0) * WALL.reverseSpeed / 50, -cos(hr0) * WALL.reverseSpeed / 50, vz)
            local wx, wy = getElementAngularVelocity(veh)
            setElementAngularVelocity(veh, wx, wy, clamp(-turn * 0.02, -0.6, 0.6) / 50)
            setPedAnalogControlState(ped, "accelerate", 0)
            setPedAnalogControlState(ped, "brake_reverse", 0.6)
            st.v, st.w = 0, 0
            return true
        end
        st.reverseUntil = nil
        setPedAnalogControlState(ped, "brake_reverse", 0)
    end
    if not st.segs[2] and seg.len - st.d < 3 then
        -- the road network ends here: stop, and leave once nobody sees it
        vt = 0
        if unseen(veh, x, y) then reportGone(ped, veh) end
    end

    -- speed: smooth pulling away, comfortable braking, hard braking when something is close
    local rate = vt > st.v and ACCEL or ((gap < 8 or st.v - vt > 6) and EMERGENCY or ACCEL_BRAKE)
    st.v = clamp(st.v + clamp(vt - st.v, -rate * dt, rate * dt), 0, 40)
    if st.v < 0.05 and vt < 0.05 then st.v = 0 end

    -- steering: pure pursuit on a point ahead on the lane gives round, even turns; the turn rate
    -- itself changes gradually, so the car eases into and out of a bend
    -- (at most 10 m: a point further ahead cuts the inside of every corner, into the kerb and the wall)
    local look = clamp(3.5 + st.v * 0.7, 4.5, st.wall and 5 or 10)
    local tx, ty = routePoint(st, st.d + look)
    local alpha = rad(angleDiff(headingOf(tx - x, ty - y), h))
    local curvature = 2 * sin(alpha) / look
    local wanted = clamp(st.v * curvature, -1.6, 1.6)            -- rad/s
    if st.v < 0.3 then wanted = 0 end
    st.w = st.w or 0
    st.w = st.w + clamp(wanted - st.w, -3.5 * dt, 3.5 * dt)

    -- move: velocity along the car's own heading (no sliding sideways), gravity and suspension keep the
    -- wheels on the road, so the wheels roll and the car tilts over hills by itself
    local hr = rad(h)
    local fx, fy = -sin(hr), cos(hr)
    local _, _, vz = getElementVelocity(veh)
    setElementVelocity(veh, fx * st.v / 50, fy * st.v / 50, vz)
    local wx, wy = getElementAngularVelocity(veh)
    setElementAngularVelocity(veh, wx, wy, st.w / 50)

    -- the driver's hands and feet, for the wheels' steering angle, the engine sound and the brake lights
    setPedAnalogControlState(ped, "vehicle_left", clamp(alpha * 2, 0, 1))
    setPedAnalogControlState(ped, "vehicle_right", clamp(-alpha * 2, 0, 1))
    setPedControlState(ped, "handbrake", false)
    if st.v > 0.3 and vt >= st.v - 0.5 then
        setPedAnalogControlState(ped, "accelerate", clamp(0.25 + (vt - st.v) * 0.2, 0.25, 0.8))
        setPedAnalogControlState(ped, "brake_reverse", 0)
    else
        setPedAnalogControlState(ped, "accelerate", 0)
        setPedAnalogControlState(ped, "brake_reverse", 0)
    end

    -- waiting: honk at a player in the way, give up on a road that stays blocked
    if vt < 0.3 and st.v < 0.3 then
        if not st.blockedSince then st.blockedSince = now end
        local byPlayer = culprit and getElementType(culprit) == "player"
            or culprit and getElementType(culprit) == "vehicle" and getVehicleOccupant(culprit, 0)
                and getElementType(getVehicleOccupant(culprit, 0)) == "player"
        local waiting = now - st.blockedSince
        setPedControlState(ped, "horn", byPlayer and waiting > 2500 and (waiting % 2200) < 400 or false)
        if waiting > 45000 and unseen(veh, x, y) then reportGone(ped, veh) end
    else
        st.blockedSince = nil
        setPedControlState(ped, "horn", false)
    end
    return true
end

-- a traffic car that is rammed (by a vehicle or a player) is left to physics for a moment
addEventHandler("onClientVehicleCollision", root, function(hit, impulse)
    local st = carState[source]
    if not st or st.off or not isElement(hit) then return end
    local kind = getElementType(hit)
    if (kind == "vehicle" or kind == "player") and (tonumber(impulse) or 0) > 150 then
        st.crashUntil = max(st.crashUntil or 0, getTickCount() + 2000)
    end
end)

-------------------------------------------------------------------------------
-- Pedestrian AI
-------------------------------------------------------------------------------
local function newPedState(ped, info, x, y)
    local st = {
        side = (math.random() < 0.5 and -1 or 1) * (0.2 + math.random() * 0.6),
        seg = nil, d = 0,
        runner = math.random() < 0.1,
        waitSince = nil, waitDone = nil,
        lastX = x, lastY = y, lastCheck = getTickCount(),
        flee = 0,
    }
    if info.curNode and info.nextNode then
        local seg = P.pedSegment(info.curNode, info.nextNode)
        if seg then
            local arc, _, dist = P.segProject(seg, x, y)
            if dist < 6 then st.seg, st.d = seg, arc end
        end
    end
    return st
end

local function pedReacquire(st, x, y)
    local list = P.nodesInRing("peds", x, y, 0, 18)
    local best, bd = nil, 1e9
    for i = 1, #list do
        local nx_, ny_ = P.nodePos(list[i])
        local d = (nx_ - x) ^ 2 + (ny_ - y) ^ 2
        if d < bd then bd, best = d, list[i] end
    end
    if not best then return false end
    local m = P.nextPedNode(nil, best)
    if not m then return false end
    st.seg = P.pedSegment(best, m)
    st.d = 0
    return st.seg ~= nil
end

local function pickFleeNode(cur, prev, tx, ty)
    -- among the neighbours choose the one that gets us farthest from the threat
    local bestN, bestD = nil, -1
    for _ = 1, 4 do
        local m = P.nextPedNode(prev, cur)
        if m then
            local mx, my = P.nodePos(m)
            local d = (mx - tx) ^ 2 + (my - ty) ^ 2
            if d > bestD then bestD, bestN = d, m end
        end
    end
    return bestN
end

local function crossingIsSafe(seg, vehicles, dim)
    -- no fast car close to the crossing's start/end line
    local p1 = seg.pts[1]
    local p2 = seg.pts[#seg.pts]
    for i = 1, #vehicles do
        local v = vehicles[i]
        if getElementDimension(v) == dim then
            local vx, vy = getElementVelocity(v)
            local sp = sqrt(vx * vx + vy * vy) * 50
            if sp > 1.8 then
                local ox, oy = getElementPosition(v)
                local d1 = (ox - p1[1]) ^ 2 + (oy - p1[2]) ^ 2
                local d2 = (ox - p2[1]) ^ 2 + (oy - p2[2]) ^ 2
                local d = min(d1, d2)
                if d < (8 + sp * 1.6) ^ 2 then
                    -- is it heading towards the crossing?
                    local toX, toY = (p1[1] + p2[1]) * 0.5 - ox, (p1[2] + p2[2]) * 0.5 - oy
                    if toX * vx + toY * vy > 0 then return false end
                end
            end
        end
    end
    return true
end

local function stopPed(ped)
    setPedControlState(ped, "forwards", false)
    setPedControlState(ped, "walk", false)
    setPedControlState(ped, "sprint", false)
end

-- Riot mode: a fighter goes for whoever is close (another pedestrian, some also for a player), runs up to them
-- and hits until they are down, or looks for someone else when it cannot get there. Mission actors are left alone.
local RIOT = {see = 22, seePlayer = 14, reach = 1.35, chaseMs = 9000, restMs = 1200, brave = 0.35}
local function riotVictim(ped, x, y, z, dim, st, now)
    local best, bestD
    local function consider(e, range)
        if e == ped or e == st.gaveUp or isPedDead(e) or getPedOccupiedVehicle(e)
            or getElementDimension(e) ~= dim or getElementInterior(e) ~= 0 then return end
        local ex, ey, ez = getElementPosition(e)
        local d = sqrt((ex - x) ^ 2 + (ey - y) ^ 2)
        if d <= range and abs(ez - z) < 2 and (not bestD or d < bestD) then best, bestD = e, d end
    end
    for _, other in ipairs(getElementsByType("ped", root, true)) do
        local info = getElementData(other, "dyom:traffic")
        if type(info) == "table" and info.kind == "ped" then consider(other, RIOT.see) end
    end
    if st.brave == nil then st.brave = math.random() < RIOT.brave end
    if st.brave then
        for _, player in ipairs(getElementsByType("player", root, true)) do
            if (getElementAlpha(player) or 255) > 0 and not getElementData(player, "dyom:incapacitated") then
                consider(player, RIOT.seePlayer)
            end
        end
    end
    return best
end

-- returns true while the ped is fighting (it does not walk its route then)
local function riotFight(ped, st, now, dim)
    if dyomCutsceneActive then st.victim = nil return false end
    local x, y, z = getElementPosition(ped)
    local victim = st.victim
    if victim and (not isElement(victim) or isPedDead(victim) or getPedOccupiedVehicle(victim)
        or getElementDimension(victim) ~= dim) then victim, st.victim = nil, nil end
    if not victim then
        if now < (st.nextVictim or 0) then return false end
        st.nextVictim = now + RIOT.restMs
        victim = riotVictim(ped, x, y, z, dim, st, now)
        if not victim then st.gaveUp = nil return false end
        st.victim, st.chaseSince = victim, now
    end
    local vx, vy, vz = getElementPosition(victim)
    local d = sqrt((vx - x) ^ 2 + (vy - y) ^ 2)
    if d > RIOT.see + 8 or (d > RIOT.reach + 0.6 and now - st.chaseSince > RIOT.chaseMs) then
        st.gaveUp, st.victim, st.nextVictim = victim, nil, now + RIOT.restMs
        stopPed(ped)
        return false
    end
    setElementRotation(ped, 0, 0, headingOf(vx - x, vy - y), "default", true)
    setPedControlState(ped, "walk", false)
    if d > RIOT.reach then
        setPedControlState(ped, "fire", false)
        setPedControlState(ped, "forwards", true)
        setPedControlState(ped, "sprint", d > 5)
    else
        st.chaseSince = now
        setPedControlState(ped, "forwards", false)
        setPedControlState(ped, "sprint", false)
        -- single presses, one blow at a time
        local swing = now >= (st.nextSwing or 0)
        if swing then st.nextSwing = now + 650 + math.random(0, 500) end
        setPedControlState(ped, "fire", swing)
    end
    -- the route starts again from wherever the fight ends
    st.seg = nil
    return true
end
DyomTrafficRiot = {RIOT = RIOT, fight = riotFight}

local function walkPed(ped, info, vehicles, now, dim)
    local st = pedState[ped]
    local x, y, z = getElementPosition(ped)
    if not st then
        st = newPedState(ped, info, x, y)
        pedState[ped] = st
    end
    if info.riot == "fight" then
        if riotFight(ped, st, now, dim) then return end
        setPedControlState(ped, "fire", false)
    elseif st.victim then
        -- the riot is over
        st.victim = nil
        setPedControlState(ped, "fire", false)
    end
    if info.riot then st.runner = true
    elseif st.rioted then st.runner = false end
    st.rioted = info.riot and true or nil
    if not st.seg and not pedReacquire(st, x, y) then stopPed(ped) return end

    local seg = st.seg
    local fleeing = now < st.flee

    -- movement bookkeeping (stuck detection)
    if now - st.lastCheck > 3500 then
        local moved = sqrt((x - st.lastX) ^ 2 + (y - st.lastY) ^ 2)
        st.lastX, st.lastY, st.lastCheck = x, y, now
        if moved < 0.5 and not st.waitSince then
            -- turn around on the same link
            st.seg = P.pedSegment(seg.b, seg.a)
            st.d = 0
            if not st.seg then st.seg = nil end
            return
        end
    end

    local arc, _, dist = P.segProject(seg, x, y, max(0, st.d - 3), st.d + 12)
    if arc > st.d then st.d = arc end

    -- lost (pushed/knocked away)
    if dist > 5.5 then
        if not pedReacquire(st, x, y) then st.seg = nil end
        return
    end

    -- crossing entry: wait for light / traffic
    if seg.crossing and st.d < 1.2 and not fleeing then
        local go
        if seg.pedLight then
            go = P.canGo("ped")
        else
            go = crossingIsSafe(seg, vehicles, dim)
        end
        if not go then
            if not st.waitSince then st.waitSince = now end
            if now - st.waitSince < 14000 then
                stopPed(ped)
                return
            end
        end
        st.waitSince = nil
    else
        st.waitSince = nil
    end

    -- next link
    if st.d >= seg.len - 0.9 then
        local m
        if fleeing and st.threatX then
            m = pickFleeNode(seg.b, seg.a, st.threatX, st.threatY)
        else
            m = P.nextPedNode(seg.a, seg.b)
        end
        if not m then
            m = seg.a
        end
        local nseg = P.pedSegment(seg.b, m)
        if nseg then
            st.seg, st.d = nseg, 0
            seg = nseg
        else
            st.seg = nil
            return
        end
    end

    -- target point (a little ahead, shifted sideways off the centre line unless crossing)
    local tx, ty, _, dx, dy = P.segPoint(seg, min(seg.len, st.d + 1.6))
    if not seg.crossing and st.side ~= 0 then
        local ox, oy = tx + dy * st.side, ty - dx * st.side
        -- walking beside the path's line: not into a wall, a fence or a lamp post (it keeps to the line there)
        if processLineOfSight(x, y, z, ox + (ox - x) * 0.6, oy + (oy - y) * 0.6, z, true, false, false, true,
            false, false, false, false, ped) then
            st.side = st.side * 0.5
            if abs(st.side) < 0.1 then st.side = 0 end
        else
            tx, ty = ox, oy
        end
    end
    local heading = headingOf(tx - x, ty - y)
    setElementRotation(ped, 0, 0, heading, "default", true)
    setPedControlState(ped, "forwards", true)
    if fleeing or st.runner then
        setPedControlState(ped, "walk", false)
        setPedControlState(ped, "sprint", fleeing)
    else
        setPedControlState(ped, "sprint", false)
        setPedControlState(ped, "walk", true)
    end
end

addEventHandler("onClientPedDamage", root, function(attacker)
    if not missionActive then return end
    local st = pedState[source]
    if not st then return end
    if not isElementSyncer(source) then return end
    local tx, ty
    if isElement(attacker) then
        tx, ty = getElementPosition(attacker)
    else
        tx, ty = getElementPosition(localPlayer)
    end
    local info = getElementData(source, "dyom:traffic")
    if type(info) == "table" and info.riot == "fight" and isElement(attacker)
        and (getElementType(attacker) == "ped" or getElementType(attacker) == "player") then
        -- a rioter hits back
        st.victim, st.chaseSince = attacker, getTickCount()
        return
    end
    st.flee = getTickCount() + 7000
    st.threatX, st.threatY = tx, ty
end)

-------------------------------------------------------------------------------
-- Driver loops
-------------------------------------------------------------------------------
local function trafficDimension()
    if not missionActive or not P.isReady then return nil end
    local dim = getElementDimension(localPlayer)
    if dim == 0 or getElementInterior(localPlayer) ~= 0 then return nil end
    return dim
end

-- cars: every frame (robotic movement must be smooth)
addEventHandler("onClientPreRender", root, function(ms)
    local dim = trafficDimension()
    if not dim then return end
    local now = getTickCount()
    local dt = clamp((ms or 16) / 1000, 0, 0.06) * (dyomGameRate or 1)
    if not trafficCache or trafficCache.dim ~= dim or now-trafficCache.tick >= 100 or now < trafficCache.tick then
        local grid, vehicles = {}, {}
        for _,kind in ipairs({"vehicle","ped","player"}) do
            for _,e in ipairs(getElementsByType(kind, root, true)) do
                if getElementDimension(e) == dim and getElementInterior(e) == 0 then
                    if kind == "vehicle" then vehicles[#vehicles+1] = e end
                    local x,y = getElementPosition(e)
                    local i,j = floor(x/40),floor(y/40)
                    grid[i] = grid[i] or {}
                    local cell = grid[i][j] or {}
                    cell[#cell+1] = e
                    grid[i][j] = cell
                end
            end
        end
        trafficCache = {dim=dim,tick=now,vehicles=vehicles,grid=grid}
    end
    local vehicles, obstacles = trafficCache.vehicles, trafficCache.grid
    for i = 1, #vehicles do
        local veh = vehicles[i]
        if isElement(veh) then
            local st = carState[veh]
            local ped = getVehicleOccupant(veh, 0)
            local info = ped and getElementType(ped) == "ped" and getElementData(ped, "dyom:traffic")
            if st and info then st.riot = info.riot and true or false end
            if info and info.kind == "driver" and not isPedDead(ped) and isElementSyncer(veh)
                and getElementDimension(veh) == dim and not isVehicleBlown(veh) and not isElementFrozen(veh) then
                if not st then
                    local x, y, z = getElementPosition(veh)
                    local _, _, h = getElementRotation(veh)
                    st = newCarState(veh, info, x, y, h, z)
                    carState[veh] = st
                    releaseCar(ped)
                end
                if not st.off and not driveCar(ped, veh, st, obstacles, now, dt) then
                    st.off = true      -- crashed or lost for good: an ordinary parked car from now on
                    releaseCar(ped)
                end
            elseif st and not st.off and ped and getElementType(ped) == "player" then
                st.off = true          -- a player took the wheel
            end
        end
    end
end)

-- pedestrians: a few times a second
local pedTick = 0
setTimer(function()
    local dim = trafficDimension()
    if not dim then return end
    pedTick = pedTick + 1
    if pedTick % 2 ~= 0 then return end
    local now = getTickCount()
    local vehicles = getElementsByType("vehicle", root, true)
    local peds = getElementsByType("ped", root, true)
    for i = 1, #peds do
        local ped = peds[i]
        local info = getElementData(ped, "dyom:traffic")
        if info and info.kind == "ped" and not isPedDead(ped) and isElementSyncer(ped)
            and getElementDimension(ped) == dim and not getPedOccupiedVehicle(ped) then
            walkPed(ped, info, vehicles, now, dim)
        end
    end
end, CAR_TICK, 0)
