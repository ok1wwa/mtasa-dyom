-- Builds a carrec recording from hand-placed route points (free-camera "Draw route"), so a vehicle follows its
-- route as a robotic, exactly repeatable replay: a smooth curve through the points, speed that slows in corners and
-- accelerates / brakes at a realistic rate, and yaw / pitch / roll per point.
--
--   C.buildRoute(start, points, options) -> frames, durationMs, intervalMs, arrivals   |   nil, reason
--   (arrivals[i] = when point i is reached, in ms)
--     start   = {x, y, z, rz}                 the vehicle's placed position and heading
--     points  = { {x, y, z, [rx, ry, rz]}, ... }  route points; a point's rotation (degrees) is optional
--     options = {speed = m/s, loop = bool, tilt = bool (pitch follows slopes, default true)}
--   C.encodeRoute(start, points, options) -> "cr1|..." string, durationMs
--
-- MTA rotation: rz is counter-clockwise (0 faces +Y), positive rx pitches the nose up.

local C = DyomCarrec

local SAMPLE_STEP = 0.5       -- metres between curve samples
local CORNER_GRIP = 5.0       -- lateral acceleration allowed in corners (m/s^2)
local ACCELERATION = 3.5      -- m/s^2
local DECELERATION = 5.0      -- m/s^2
local MIN_CORNER_SPEED = 2.5  -- m/s
local PITCH_LIMIT = 50

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function angleDiff(a, b)
    return ((b - a + 180) % 360) - 180
end

local function mixAngle(a, b, t)
    return (a + angleDiff(a, b) * t) % 360
end

local function heading(dx, dy)
    return (-math.deg(math.atan2(dx, dy))) % 360
end

-- centripetal Catmull-Rom through p1..p2 (p0 and p3 shape the tangents); u in [0,1]
local function curve(p0, p1, p2, p3, u)
    local function knot(a, b)
        local d = math.sqrt((b[1]-a[1])^2 + (b[2]-a[2])^2 + (b[3]-a[3])^2)
        return math.max(d, 0.001) ^ 0.5
    end
    local t0 = 0
    local t1 = t0 + knot(p0, p1)
    local t2 = t1 + knot(p1, p2)
    local t3 = t2 + knot(p2, p3)
    local t = t1 + (t2 - t1) * u
    local out = {}
    for axis = 1, 3 do
        local a1 = (t1-t)/(t1-t0)*p0[axis] + (t-t0)/(t1-t0)*p1[axis]
        local a2 = (t2-t)/(t2-t1)*p1[axis] + (t-t1)/(t2-t1)*p2[axis]
        local a3 = (t3-t)/(t3-t2)*p2[axis] + (t-t2)/(t3-t2)*p3[axis]
        local b1 = (t2-t)/(t2-t0)*a1 + (t-t0)/(t2-t0)*a2
        local b2 = (t3-t)/(t3-t1)*a2 + (t-t1)/(t3-t1)*a3
        out[axis] = (t2-t)/(t2-t1)*b1 + (t-t1)/(t2-t1)*b2
    end
    return out
end

function C.buildRoute(start, points, options)
    options = options or {}
    local loop = options.loop and true or false
    local tilt = options.tilt ~= false
    local vmax = clamp(tonumber(options.speed) or 8, 1, 90)

    -- nodes: the start position (with its heading) and the placed points
    local nodes = {{start.x, start.y, start.z, rx = 0, ry = 0, rz = start.rz or 0, fixed = true}}
    local nodeOf = {}
    for index, p in ipairs(points or {}) do
        local node = {p[1], p[2], p[3]}
        if p[4] then node.rx, node.ry, node.rz, node.fixed = p[4], p[5] or 0, p[6] or 0, true end
        local last = nodes[#nodes]
        if (node[1]-last[1])^2 + (node[2]-last[2])^2 + (node[3]-last[3])^2 > 0.04 then nodes[#nodes+1] = node end
        nodeOf[index] = #nodes
    end
    if #nodes < 2 then return nil, "Place at least one route point away from the vehicle." end
    local count = #nodes
    local segments = loop and count or count - 1
    local function node(i)
        if loop then return nodes[(i-1) % count + 1] end
        return nodes[clamp(i, 1, count)]
    end

    -- 1. smooth curve through the nodes
    local P, seg, segU = {}, {}, {}
    for i = 1, segments do
        local a, b = node(i), node(i+1)
        local length = math.sqrt((b[1]-a[1])^2 + (b[2]-a[2])^2 + (b[3]-a[3])^2)
        local steps = math.max(2, math.ceil(length / SAMPLE_STEP))
        for j = 0, steps - 1 do
            local u = j / steps
            P[#P+1] = curve(node(i-1), a, b, node(i+2), u)
            seg[#seg+1], segU[#segU+1] = i, u
        end
    end
    local last = node(segments + 1)
    P[#P+1] = {last[1], last[2], last[3]}
    seg[#seg+1], segU[#segU+1] = segments, 1
    local n = #P
    if n < 3 then return nil, "The route is too short." end

    -- 2. distances and automatic orientation
    local S = {0}
    for i = 2, n do
        local a, b = P[i-1], P[i]
        S[i] = S[i-1] + math.sqrt((b[1]-a[1])^2 + (b[2]-a[2])^2 + (b[3]-a[3])^2)
    end
    local totalLength = S[n]
    local H, PITCH = {}, {}
    for i = 1, n do
        local a, b
        if loop then a, b = P[(i-2) % (n-1) + 1], P[i % (n-1) + 1] else a, b = P[math.max(i-1, 1)], P[math.min(i+1, n)] end
        local dx, dy, dz = b[1]-a[1], b[2]-a[2], b[3]-a[3]
        local horizontal = math.sqrt(dx*dx + dy*dy)
        H[i] = horizontal > 0.0001 and heading(dx, dy) or (H[i-1] or nodes[1].rz)
        PITCH[i] = tilt and clamp(math.deg(math.atan2(dz, math.max(horizontal, 0.0001))), -PITCH_LIMIT, PITCH_LIMIT) or 0
    end

    -- 3. final orientation: automatic, or blended to the rotation of the points
    local RX, RY, RZ = {}, {}, {}
    for i = 1, n do
        local a, b = node(seg[i]), node(seg[i] + 1)
        local u = segU[i]
        local autoRx, autoRz = PITCH[i], H[i]
        local rx, ry, rz = autoRx, 0, autoRz
        if b.fixed and not (b == nodes[1]) then
            local fromRx, fromRy, fromRz
            if a.fixed then fromRx, fromRy, fromRz = a.rx, a.ry, a.rz
            else fromRx, fromRy, fromRz = autoRx, 0, autoRz end
            rx, ry, rz = mixAngle(fromRx, b.rx, u), mixAngle(fromRy, b.ry, u), mixAngle(fromRz, b.rz, u)
        elseif a == nodes[1] and seg[i] == 1 then
            -- leaving the start: turn from the placed heading into the direction of the route over a few metres
            local w = clamp(S[i] / 6, 0, 1)
            w = w * w * (3 - 2 * w)
            rx, ry, rz = mixAngle(a.rx, autoRx, w), mixAngle(a.ry, 0, w), mixAngle(a.rz, autoRz, w)
        end
        RX[i], RY[i], RZ[i] = rx % 360, ry % 360, rz % 360
    end

    -- 4. speed: slower in corners, limited acceleration and braking
    local ds = {}
    for i = 1, n - 1 do ds[i] = math.max(S[i+1] - S[i], 0.001) end
    local V = {}
    for i = 1, n do
        local a, b = math.max(i-1, 1), math.min(i+1, n)
        if loop then a, b = (i-2) % (n-1) + 1, i % (n-1) + 1 end
        local span = math.max(math.abs(S[b] - S[a]), 0.001)
        if loop and b < a then span = math.max(totalLength - math.abs(S[a] - S[b]), 0.001) end
        local turn = math.abs(angleDiff(H[a], H[b]))
        local kappa = math.rad(turn) / span
        local limit = kappa > 0.0001 and math.sqrt(CORNER_GRIP / kappa) or vmax
        V[i] = clamp(math.min(vmax, math.max(limit, MIN_CORNER_SPEED)), 0.5, vmax)
    end
    if not loop then V[1], V[n] = 0, 0 end
    local rounds = loop and 2 or 1
    for _ = 1, rounds do
        for i = 2, n do
            V[i] = math.min(V[i], math.sqrt(V[i-1]^2 + 2 * ACCELERATION * ds[i-1]))
        end
        if loop then V[1] = math.min(V[1], math.sqrt(V[n]^2 + 2 * ACCELERATION * ds[n-1])) end
    end
    for _ = 1, rounds do
        for i = n - 1, 1, -1 do
            V[i] = math.min(V[i], math.sqrt(V[i+1]^2 + 2 * DECELERATION * ds[i]))
        end
        if loop then V[n] = math.min(V[n], math.sqrt(V[1]^2 + 2 * DECELERATION * ds[1])) end
    end

    -- 5. time of every sample
    local T = {0}
    for i = 2, n do
        T[i] = T[i-1] + 2 * ds[i-1] / (math.max(V[i-1], 0.3) + math.max(V[i], 0.3))
    end
    local duration = T[n] * 1000
    if duration < 200 then return nil, "The route is too short." end
    if duration > C.MAX_DURATION_MS then
        return nil, ("The route takes %.0f s at this speed; the maximum is %d s. Raise the speed or shorten the route."):format(
            duration / 1000, C.MAX_DURATION_MS / 1000)
    end

    -- 6. frames
    local interval = 100
    while duration / interval + 2 > C.MAX_FRAMES do interval = interval + 50 end
    local frames = {}
    local j = 1
    local function frameAt(tt)
        while j < n - 1 and T[j+1] * 1000 < tt do j = j + 1 end
        local t0, t1 = T[j] * 1000, T[j+1] * 1000
        local f = t1 > t0 and clamp((tt - t0) / (t1 - t0), 0, 1) or 0
        local a, b = P[j], P[j+1]
        local x, y, z = a[1] + (b[1]-a[1]) * f, a[2] + (b[2]-a[2]) * f, a[3] + (b[3]-a[3]) * f
        local speed = V[j] + (V[j+1] - V[j]) * f
        local dx, dy, dz = b[1]-a[1], b[2]-a[2], b[3]-a[3]
        local length = math.max(math.sqrt(dx*dx + dy*dy + dz*dz), 0.0001)
        local accel = (V[j+1]^2 - V[j]^2) / (2 * ds[j])
        local rate = angleDiff(H[math.max(j-1, 1)], H[math.min(j+2, n)]) / math.max(S[math.min(j+2, n)] - S[math.max(j-1, 1)], 0.001)
        local flags = 0
        if speed > 0.4 and accel > -2.5 then flags = flags + C.FLAG_ACCEL end
        if accel < -2.5 or speed < 0.4 then flags = flags + C.FLAG_BRAKE end
        return {
            tt, x, y, z,
            mixAngle(RX[j], RX[j+1], f), mixAngle(RY[j], RY[j+1], f), mixAngle(RZ[j], RZ[j+1], f),
            dx / length * speed / 50, dy / length * speed / 50, dz / length * speed / 50,
            clamp(-rate / 12, -1, 1), flags,
        }
    end
    local time = 0
    while time < duration do
        frames[#frames+1] = frameAt(time)
        time = time + interval
    end
    local finish = frameAt(duration)
    frames[#frames+1] = finish
    -- the first frame is exactly the vehicle's placed position and rotation
    frames[1][2], frames[1][3], frames[1][4] = nodes[1][1], nodes[1][2], nodes[1][3]
    frames[1][5], frames[1][6], frames[1][7] = nodes[1].rx % 360, nodes[1].ry % 360, nodes[1].rz % 360
    local reached = {}
    for i = 1, n do if segU[i] == 0 then reached[seg[i]] = T[i] * 1000 end end
    local arrivals = {}
    for index, at in ipairs(nodeOf) do arrivals[index] = reached[at] or duration end
    return frames, duration, interval, arrivals
end

function C.encodeRoute(start, points, options)
    local frames, duration = C.buildRoute(start, points, options)
    if not frames then return nil, duration end
    local encoded, reason = C.encode(frames)
    if not encoded then return nil, reason end
    return encoded, duration
end
