-- Ambient traffic & pedestrian AI (client side, driven by the syncer = mission host).
-- Cars follow real GTA lanes (DyomPaths) with pure-pursuit steering and a braking planner,
-- pedestrians walk the real sidewalk graph and only enter the road on marked crossings.

local P = DyomPaths

local floor, sqrt, abs, min, max = math.floor, math.sqrt, math.abs, math.min, math.max
local sin, cos, atan2, rad, deg, atan = math.sin, math.cos, math.atan2, math.rad, math.deg, math.atan

local missionActive = false
local carState = setmetatable({}, { __mode = "k" })   -- [vehicle]
local pedState = setmetatable({}, { __mode = "k" })   -- [ped]

local CAR_TICK = 60
local ACCEL_BRAKE = 3.4      -- planned comfortable braking, m/s^2
local WHEELBASE = 2.8
local MAX_STEER = 0.52       -- rad, the lock we assume the car can reach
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
addEvent("dyom:trafficAdvance", true)
addEvent("dyom:trafficFindSpawn", true)

local function resetTrafficClient()
    missionActive = false
    carState = setmetatable({}, { __mode = "k" })
    pedState = setmetatable({}, { __mode = "k" })
end

addEventHandler("dyom:started", resourceRoot, function()
    missionActive = true
    carState = setmetatable({}, { __mode = "k" })
    pedState = setmetatable({}, { __mode = "k" })
    P.load()                     -- path map is only parsed when a mission starts
end)
addEventHandler("dyom:ended", resourceRoot, resetTrafficClient)
addEventHandler("dyom:banner", resourceRoot, resetTrafficClient)

addEventHandler("dyom:trafficAdvance", resourceRoot, function(stageIdx)
    triggerServerEvent("dyom:skipCutscene", resourceRoot, stageIdx)
end)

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
                if b then
                    local lanes = P.laneCount(a, b)
                    local lane = lanes > 0 and math.random(1, lanes) or 0
                    local seg = P.carSegment(a, b, lane)
                    if seg and seg.len > 4 then
                        local sx, sy, sz, dx, dy = P.segPoint(seg, min(seg.len * 0.35, 6))
                        local onScreen = getScreenFromWorldPosition(sx, sy, sz + 1.0)
                        local dist = sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
                        if (not onScreen or dist >= 85) and spotIsFree(sx, sy, sz, 7) then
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
                    if (not onScreen or dist >= 60) and not P.pointOnRoad(sx, sy) then
                        triggerServerEvent("dyom:trafficSpawnPoint", resourceRoot, reqId, sx, sy, az,
                            headingOf(bx - ax, by - ay), a, b, 0)
                        return
                    end
                end
            end
        end
    end
end)

-------------------------------------------------------------------------------
-- Car AI
-------------------------------------------------------------------------------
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

local function acquire(st, x, y, heading)
    local a, b, lane = P.nearestCarLane(x, y, heading)
    if not a then return false end
    local seg = P.carSegment(a, b, lane)
    if not seg then return false end
    st.segs = { seg }
    st.d = select(1, P.segProject(seg, x, y))
    extendRoute(st)
    return true
end

local function newCarState(veh, info, x, y, h)
    local st = {
        segs = {}, d = 0,
        speedMul = 0.8 + math.random() * 0.2,
        stuckSince = nil, blockedSince = nil, reverseUntil = 0, lostSince = nil,
        bornAt = getTickCount(),
    }
    local ok = false
    if info.curNode and info.nextNode then
        local lane = tonumber(info.lane) or 0
        local seg = P.carSegment(info.curNode, info.nextNode, lane)
        if seg then
            local arc, _, dist = P.segProject(seg, x, y)
            if dist < 6 then
                st.segs = { seg }
                st.d = arc
                extendRoute(st)
                ok = true
            end
        end
    end
    if not ok then ok = acquire(st, x, y, h) end
    st.valid = ok
    return st
end

-- vehicle & ped obstacles in front of us: returns allowed speed (m/s) and the gap to the closest one
local function scanObstacles(veh, vehicles, peds, x, y, h, speed, dim)
    local hr = rad(h)
    local fx, fy = -sin(hr), cos(hr)
    local rx, ry = cos(hr), sin(hr)
    local allowed, minGap = 1e9, 1e9
    local reach = 9 + speed * 1.8

    for i = 1, #vehicles do
        local o = vehicles[i]
        if o ~= veh and getElementDimension(o) == dim then
            local ox, oy = getElementPosition(o)
            local dx, dy = ox - x, oy - y
            local f = dx * fx + dy * fy
            if f > 0.5 and f < reach then
                local l = dx * rx + dy * ry
                if abs(l) < 2.2 + min(f, 12) * 0.05 then
                    local vx, vy = getElementVelocity(o)
                    local vo = (vx * fx + vy * fy) * 50
                    local gap = f - 4.6
                    if gap < minGap then minGap = gap end
                    local ok = max(0, vo + (gap - 2.2) * 0.7)
                    if gap < 2.2 then ok = 0 end
                    if ok < allowed then allowed = ok end
                end
            end
        end
    end

    for i = 1, #peds do
        local o = peds[i]
        if not getPedOccupiedVehicle(o) and getElementDimension(o) == dim and not isPedDead(o) then
            local ox, oy = getElementPosition(o)
            local dx, dy = ox - x, oy - y
            local f = dx * fx + dy * fy
            if f > 0.5 and f < reach then
                local l = dx * rx + dy * ry
                if abs(l) < 1.9 then
                    local gap = f - 2.8
                    if gap < minGap then minGap = gap end
                    local ok = max(0, (gap - 2.0) * 0.8)
                    if ok < allowed then allowed = ok end
                end
            end
        end
    end
    return allowed, minGap
end

local function jointSpeed(seg, nxt)
    local dot = seg.hx1 * nxt.hx0 + seg.hy1 * nxt.hy0
    dot = clamp(dot, -1, 1)
    local ang = deg(math.acos(dot))
    if ang < 8 then return 99 end
    return max(2.6, 13 - ang * 0.14)
end

-- planned target speed (m/s) from the route: cruise, bends, junction turns, red lights
local function planSpeed(st, speed)
    local segs = st.segs
    local vt = 99
    local dist = -st.d             -- distance from the car to the start of segs[i]
    for i = 1, min(#segs, 4) do
        local seg = segs[i]
        local cruise = min(seg.speed * 0.9 * st.speedMul, seg.vcap or 99)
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
        if seg.light and not P.canGo(seg.light) and endD > 0 then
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

local function releaseCar(ped)
    setPedAnalogControlState(ped, "accelerate", 0)
    setPedAnalogControlState(ped, "brake_reverse", 0)
    setPedAnalogControlState(ped, "vehicle_left", 0)
    setPedAnalogControlState(ped, "vehicle_right", 0)
    setPedControlState(ped, "handbrake", false)
end

local function reportGone(ped, veh)
    triggerServerEvent("dyom:trafficGone", resourceRoot, ped, veh)
end

local function driveCar(ped, veh, info, vehicles, peds, now, dim)
    local st = carState[veh]
    local x, y, z = getElementPosition(veh)
    local rxr, ryr, h = getElementRotation(veh)
    if not st then
        st = newCarState(veh, info, x, y, h)
        carState[veh] = st
    end
    local vx, vy = getElementVelocity(veh)
    local speed = sqrt(vx * vx + vy * vy) * 50

    -- upside down / on its side: give up
    if abs(rxr) > 100 and abs(rxr) < 260 or abs(ryr) > 70 and abs(ryr) < 290 then
        releaseCar(ped)
        if not st.flipSince then st.flipSince = now end
        if now - st.flipSince > 5000 then reportGone(ped, veh) end
        return
    end
    st.flipSince = nil

    if not st.valid or #st.segs == 0 then
        releaseCar(ped)
        if not st.lostSince then st.lostSince = now end
        if now - st.lostSince > 1500 then
            if acquire(st, x, y, h) then st.valid = true; st.lostSince = nil
            elseif now - st.lostSince > 9000 then reportGone(ped, veh) end
        end
        return
    end

    -- progress along the current segment
    local seg = st.segs[1]
    local arc, lat, dist = P.segProject(seg, x, y, max(0, st.d - 4), st.d + 22)
    if arc > st.d then st.d = arc end
    local advanced = 0
    while advanced < 3 and st.d >= seg.len - 1.2 and #st.segs > 1 do
        table.remove(st.segs, 1)
        seg = st.segs[1]
        arc, lat, dist = P.segProject(seg, x, y, 0, 25)
        st.d = arc
        advanced = advanced + 1
        extendRoute(st)
    end
    if #st.segs < 2 then
        extendRoute(st)
        -- dead end of the road network: retire the car once it has reached the end
        if #st.segs < 2 and seg.len - st.d < 3.5 and speed < 2.5 then
            reportGone(ped, veh)
            return
        end
    end

    -- lost the lane (pushed off, teleported ...): re-acquire
    if dist > 10 then
        if not st.offSince then st.offSince = now end
        if now - st.offSince > 1200 then
            st.offSince = nil
            if not acquire(st, x, y, h) then st.valid = false end
            return
        end
    else
        st.offSince = nil
    end

    -- reversing out of a jam
    if now < st.reverseUntil then
        setPedAnalogControlState(ped, "accelerate", 0)
        setPedControlState(ped, "handbrake", false)
        setPedAnalogControlState(ped, "brake_reverse", 0.6)
        local dirSign = ((st.stuckCount or 0) % 2 == 0) and 1 or -1
        setPedAnalogControlState(ped, "vehicle_left", dirSign > 0 and 0.8 or 0)
        setPedAnalogControlState(ped, "vehicle_right", dirSign < 0 and 0.8 or 0)
        return
    end

    -- pure pursuit target
    local L = clamp(3.6 + speed * 0.8, 4.2, 15)
    local s, dd, si = seg, st.d + L, 1
    while dd > s.len and st.segs[si + 1] do
        dd = dd - s.len
        si = si + 1
        s = st.segs[si]
    end
    local tx, ty = P.segPoint(s, dd)
    local ddx, ddy = tx - x, ty - y
    local tdist = max(sqrt(ddx * ddx + ddy * ddy), 1.0)
    local alpha = rad(angleDiff(headingOf(ddx, ddy), h))
    local delta = atan(2 * WHEELBASE * sin(alpha) / tdist)
    local steer = clamp(delta / MAX_STEER, -1, 1)
    -- slow down while still far from the line
    local vt = planSpeed(st, speed)
    if abs(lat) > 2.2 then vt = min(vt, 6) end

    -- obstacles
    local allowed, gap = scanObstacles(veh, vehicles, peds, x, y, h, speed, dim)
    if allowed < vt then vt = allowed end

    -- stuck / blocked bookkeeping
    if speed < 0.5 and vt > 1.5 then
        if not st.stuckSince then st.stuckSince = now end
    else
        st.stuckSince = nil
    end
    if st.stuckSince and now - st.stuckSince > 3500 and gap > 2.5 then
        -- physically wedged (not waiting for someone): back up a bit
        st.reverseUntil = now + 1300
        st.stuckSince = now
        st.stuckCount = (st.stuckCount or 0) + 1
        if st.stuckCount >= 4 then reportGone(ped, veh) end
        return
    end
    if vt < 1 and speed < 0.5 then
        if not st.blockedSince then st.blockedSince = now end
        if now - st.blockedSince > 45000 then reportGone(ped, veh) end
    else
        st.blockedSince = nil
    end

    -- steering
    setPedAnalogControlState(ped, "vehicle_left", max(0, steer))
    setPedAnalogControlState(ped, "vehicle_right", max(0, -steer))

    -- throttle / brake
    local err = vt - speed
    if vt < 0.3 and speed < 1.2 then
        setPedAnalogControlState(ped, "accelerate", 0)
        setPedAnalogControlState(ped, "brake_reverse", 0)
        setPedControlState(ped, "handbrake", true)
    elseif err > 0.25 then
        setPedControlState(ped, "handbrake", false)
        setPedAnalogControlState(ped, "brake_reverse", 0)
        setPedAnalogControlState(ped, "accelerate", clamp(0.25 + err * 0.3, 0.25, 1))
    elseif err < -0.8 and speed > 1.0 then
        setPedControlState(ped, "handbrake", false)
        setPedAnalogControlState(ped, "accelerate", 0)
        setPedAnalogControlState(ped, "brake_reverse", clamp(0.2 + (-err) * 0.12, 0.2, 1))
    else
        setPedControlState(ped, "handbrake", false)
        setPedAnalogControlState(ped, "brake_reverse", 0)
        setPedAnalogControlState(ped, "accelerate", clamp(0.08 + err * 0.3, 0, 0.5))
    end
end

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

local function walkPed(ped, info, vehicles, now, dim)
    local st = pedState[ped]
    local x, y, z = getElementPosition(ped)
    if not st then
        st = newPedState(ped, info, x, y)
        pedState[ped] = st
    end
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
        local m, c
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
    if not seg.crossing then
        tx = tx + dy * st.side
        ty = ty - dx * st.side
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
    st.flee = getTickCount() + 7000
    st.threatX, st.threatY = tx, ty
end)

-------------------------------------------------------------------------------
-- Driver loops
-------------------------------------------------------------------------------
local pedTick = 0
setTimer(function()
    if not missionActive or not P.isReady then return end
    local dim = getElementDimension(localPlayer)
    if dim == 0 or getElementInterior(localPlayer) ~= 0 then return end
    local now = getTickCount()

    local vehicles = getElementsByType("vehicle", root, true)
    local peds = getElementsByType("ped", root, true)
    pedTick = pedTick + 1
    local doPeds = (pedTick % 2 == 0)

    for i = 1, #peds do
        local ped = peds[i]
        local info = getElementData(ped, "dyom:traffic")
        if info and not isPedDead(ped) and isElementSyncer(ped) and getElementDimension(ped) == dim then
            local veh = getPedOccupiedVehicle(ped)
            if veh then
                if getVehicleOccupant(veh, 0) == ped and info.kind == "driver" then
                    driveCar(ped, veh, info, vehicles, peds, now, dim)
                end
            elseif doPeds and info.kind == "ped" then
                walkPed(ped, info, vehicles, now, dim)
            end
        end
    end
end, CAR_TICK, 0)
