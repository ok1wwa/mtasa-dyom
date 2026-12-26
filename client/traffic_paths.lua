-- DyomPaths: reads the real GTA:SA path map (client/paths/san_andreas, the npchlc_traffic
-- binary format) and offers lane-accurate road geometry for cars and a sidewalk graph for peds.
-- Pure data module: no entities are touched here.

DyomPaths = {}
local P = DyomPaths

local floor, sqrt, abs, min, max = math.floor, math.sqrt, math.abs, math.min, math.max
local sin, cos, pi = math.sin, math.cos, math.pi
local byte = string.byte

local MAP_FILE = "client/paths/san_andreas"

-- nodes
local nx, ny, nz, nrx, nry = {}, {}, {}, {}, {}
local nll, nrl = {}, {}            -- per node lane counts (left/right)
-- connections
local c1, c2, cb, ctype, clit1, clit2, cspeed, cll, crl, cden = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local forb = {}                    -- forb[connA][connB] = true (forbidden turn)
local carOut, pedAdj = {}, {}      -- carOut[n][m] = conn (directed), pedAdj[n] = { {m, conn}, ... }
local nodeCount, connCount = 0, 0

-- spatial indexes
local NODE_CELL, CONN_CELL = 100, 32
local nodeGrid = { cars = {}, peds = {} }
local carGrid = {}                 -- cell -> { connIds }
local crossCache = {}

local CROSS_PENALTY = 0.1

P.isReady = false
P.isLoading = false
local readyCallbacks = {}

local function cellKey(cx, cy)
    return (cx + 512) * 1024 + (cy + 512)
end

local function nodeCell(x, y)
    return floor(x / NODE_CELL), floor(y / NODE_CELL)
end

local function i32(s, p)
    local a, b, c, d = byte(s, p, p + 3)
    local v = a + b * 256 + c * 65536 + d * 16777216
    if v >= 2147483648 then v = v - 4294967296 end
    return v
end

local function i16(s, p)
    local a, b = byte(s, p, p + 1)
    local v = a + b * 256
    if v >= 32768 then v = v - 65536 end
    return v
end

local function u16(s, p)
    local a, b = byte(s, p, p + 1)
    return a + b * 256
end

-------------------------------------------------------------------------------
-- Geometry helpers (ported from npchlc_traffic node_lanes.lua)
-------------------------------------------------------------------------------
local function dirMatch(n, na, nb)
    local cx, cy = nx[nb] - nx[na], ny[nb] - ny[na]
    return cx * (-nry[n]) + cy * nrx[n] > 0
end

local function nodeLanePos(n, side, lane)
    if lane == 0 then return nx[n], ny[n], nz[n] end
    local rl, ll = nrl[n], nll[n]
    lane = min(lane, side == "left" and ll or rl) * 2 - 1
    local lp = -(rl - ll) + (side == "left" and -lane or lane)
    return nx[n] + nrx[n] * lp, ny[n] + nry[n] * lp, nz[n]
end

-- position of lane `lane` of connection c at node n. dest=true when n is where we arrive.
local function connLanePos(n, c, lane, dest)
    if lane == 0 then return nx[n], ny[n], nz[n] end
    local a, b, nbn = c1[c], c2[c], cb[c]
    local match
    if dest then
        if n ~= a then
            match = dirMatch(n, a, nbn or b)
        else
            match = dirMatch(n, b, nbn or a)
        end
    else
        if n == a then
            match = dirMatch(n, n, b)
            if nbn then match = dirMatch(n, nbn, b) end
        else
            match = dirMatch(n, n, a)
            if nbn then match = dirMatch(n, nbn, a) end
        end
    end
    if match then return nodeLanePos(n, "right", lane) end
    return nodeLanePos(n, "left", lane)
end

-------------------------------------------------------------------------------
-- Loading (chunked, so it never trips the "infinite loop" watchdog)
-------------------------------------------------------------------------------
local function computeNodeLanes()
    for n = 1, nodeCount do nll[n] = nil; nrl[n] = nil end
    for c = 1, connCount do
        local n1, n2, nbn = c1[c], c2[c], cb[c]
        local ll, rl = cll[c], crl[c]
        local ll1, rl1, ll2, rl2 = nll[n1], nrl[n1], nll[n2], nrl[n2]
        if dirMatch(n1, nbn or n1, n2) then
            if ll ~= 0 then ll1 = ll1 and min(ll, ll1) or ll end
            if rl ~= 0 then rl1 = rl1 and min(rl, rl1) or rl end
        else
            if rl ~= 0 then ll1 = ll1 and min(rl, ll1) or rl end
            if ll ~= 0 then rl1 = rl1 and min(ll, rl1) or ll end
        end
        if dirMatch(n2, n1, nbn or n2) then
            if ll ~= 0 then ll2 = ll2 and min(ll, ll2) or ll end
            if rl ~= 0 then rl2 = rl2 and min(rl, rl2) or rl end
        else
            if rl ~= 0 then ll2 = ll2 and min(rl, ll2) or rl end
            if ll ~= 0 then rl2 = rl2 and min(ll, rl2) or ll end
        end
        nll[n1], nrl[n1], nll[n2], nrl[n2] = ll1, rl1, ll2, rl2
    end
    for n = 1, nodeCount do
        if not nll[n] then nll[n] = 0 end
        if not nrl[n] then nrl[n] = 0 end
    end
end

local function addToGrid(grid, x, y, id)
    local k = cellKey(floor(x / CONN_CELL), floor(y / CONN_CELL))
    local cell = grid[k]
    if not cell then cell = {}; grid[k] = cell end
    if cell[#cell] ~= id then cell[#cell + 1] = id end
end

local function rasterizeCarConn(c)
    local a, b, bn = c1[c], c2[c], cb[c]
    local x1, y1, x2, y2 = nx[a], ny[a], nx[b], ny[b]
    if bn then
        local bx, by = nx[bn], ny[bn]
        local m1x, m1y, m2x, m2y = x1 - bx, y1 - by, x2 - bx, y2 - by
        for k = 0, 8 do
            local t = pi * 0.5 * k / 8
            addToGrid(carGrid, bx + m1x * cos(t) + m2x * sin(t), by + m1y * cos(t) + m2y * sin(t), c)
        end
    else
        local len = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local steps = max(1, floor(len / 8))
        for k = 0, steps do
            local s = k / steps
            addToGrid(carGrid, x1 + (x2 - x1) * s, y1 + (y2 - y1) * s, c)
        end
    end
end

local function addNodeToKindGrid(kind, n)
    local cx, cy = nodeCell(nx[n], ny[n])
    local k = cellKey(cx, cy)
    local g = nodeGrid[kind]
    local cell = g[k]
    if not cell then cell = {}; g[k] = cell end
    cell[#cell + 1] = n
end

function P.load(cb_ready)
    if P.isReady then
        if cb_ready then cb_ready(true) end
        return
    end
    if cb_ready then readyCallbacks[#readyCallbacks + 1] = cb_ready end
    if P.isLoading then return end
    P.isLoading = true

    local function finish(ok)
        P.isLoading = false
        P.isReady = ok
        local list = readyCallbacks
        readyCallbacks = {}
        for _, f in ipairs(list) do pcall(f, ok) end
    end

    if not fileExists(MAP_FILE) then
        outputDebugString("[DYOM traffic] path map missing: " .. MAP_FILE, 2)
        finish(false)
        return
    end
    local f = fileOpen(MAP_FILE, true)
    if not f then finish(false) return end
    local data = fileRead(f, fileGetSize(f))
    fileClose(f)
    if not data or #data < 12 then finish(false) return end

    local nN, nC, nF = i32(data, 1), i32(data, 5), i32(data, 9)
    if #data < 12 + nN * 16 + nC * 20 + nF * 8 then
        outputDebugString("[DYOM traffic] path map truncated", 2)
        finish(false)
        return
    end

    local STEP = 2500
    local phase, pos = 1, 1
    local timer
    local function work()
        if phase == 1 then
            local last = min(nN, pos + STEP - 1)
            for i = pos, last do
                local o = 13 + (i - 1) * 16
                nx[i], ny[i], nz[i] = i32(data, o) / 1000, i32(data, o + 4) / 1000, i32(data, o + 8) / 1000
                nrx[i], nry[i] = i16(data, o + 12) / 1000, i16(data, o + 14) / 1000
            end
            pos = last + 1
            if pos > nN then
                nodeCount = nN
                phase, pos = 2, 1
            end
        elseif phase == 2 then
            local base = 13 + nN * 16
            local last = min(nC, pos + STEP - 1)
            for i = pos, last do
                local o = base + (i - 1) * 20
                local a, b, bnode = i32(data, o), i32(data, o + 4), i32(data, o + 8)
                local tr, lit = byte(data, o + 12), byte(data, o + 13)
                local sp = u16(data, o + 14)
                local ll, rl = byte(data, o + 16), byte(data, o + 17)
                local dn = u16(data, o + 18)
                c1[i], c2[i] = a, b
                cb[i] = bnode ~= -1 and bnode or nil
                ctype[i] = tr == 1 and "peds" or (tr == 2 and "cars" or "other")
                local l1, l2 = lit % 4, floor(lit / 4)
                clit1[i] = l1 == 1 and "NS" or (l1 == 2 and "WE" or (l1 == 3 and "ped" or nil))
                clit2[i] = l2 == 1 and "NS" or (l2 == 2 and "WE" or (l2 == 3 and "ped" or nil))
                cspeed[i] = sp / 10
                cll[i], crl[i] = ll, rl
                cden[i] = dn / 1000
            end
            pos = last + 1
            if pos > nC then
                connCount = nC
                phase, pos = 3, 1
            end
        elseif phase == 3 then
            local base = 13 + nN * 16 + nC * 20
            for i = 1, nF do
                local o = base + (i - 1) * 8
                local a, b = i32(data, o), i32(data, o + 4)
                local t = forb[a]
                if not t then t = {}; forb[a] = t end
                t[b] = true
            end
            computeNodeLanes()
            phase, pos = 4, 1
        elseif phase == 4 then
            local last = min(nC, pos + STEP - 1)
            for c = pos, last do
                local a, b = c1[c], c2[c]
                if a >= 1 and a <= nN and b >= 1 and b <= nN then
                    if ctype[c] == "cars" then
                        local ll, rl = cll[c], crl[c]
                        if rl ~= 0 or ll == 0 then
                            local t = carOut[a]; if not t then t = {}; carOut[a] = t end
                            t[b] = c
                        end
                        if ll ~= 0 or rl == 0 then
                            local t = carOut[b]; if not t then t = {}; carOut[b] = t end
                            t[a] = c
                        end
                        rasterizeCarConn(c)
                    elseif ctype[c] == "peds" then
                        local t = pedAdj[a]; if not t then t = {}; pedAdj[a] = t end
                        t[#t + 1] = { b, c }
                        t = pedAdj[b]; if not t then t = {}; pedAdj[b] = t end
                        t[#t + 1] = { a, c }
                    end
                end
            end
            pos = last + 1
            if pos > nC then phase, pos = 5, 1 end
        else
            for n = 1, nN do
                if carOut[n] then addNodeToKindGrid("cars", n) end
                if pedAdj[n] then addNodeToKindGrid("peds", n) end
            end
            if timer and isTimer(timer) then killTimer(timer) end
            outputDebugString(("[DYOM traffic] path map ready: %d nodes, %d connections"):format(nN, nC), 3)
            finish(true)
        end
    end
    timer = setTimer(work, 30, 0)
end

-------------------------------------------------------------------------------
-- Queries
-------------------------------------------------------------------------------
function P.nodePos(n) return nx[n], ny[n], nz[n] end

-- random-friendly list of nodes of `kind` ("cars"/"peds") with min <= dist(x,y) <= max
function P.nodesInRing(kind, x, y, dmin, dmax)
    local out = {}
    local g = nodeGrid[kind]
    if not g then return out end
    local cx0, cx1 = floor((x - dmax) / NODE_CELL), floor((x + dmax) / NODE_CELL)
    local cy0, cy1 = floor((y - dmax) / NODE_CELL), floor((y + dmax) / NODE_CELL)
    local d2min, d2max = dmin * dmin, dmax * dmax
    for cx = cx0, cx1 do
        for cy = cy0, cy1 do
            local cell = g[cellKey(cx, cy)]
            if cell then
                for i = 1, #cell do
                    local n = cell[i]
                    local dx, dy = nx[n] - x, ny[n] - y
                    local d2 = dx * dx + dy * dy
                    if d2 >= d2min and d2 <= d2max then out[#out + 1] = n end
                end
            end
        end
    end
    return out
end

function P.carExits(n)
    return carOut[n]
end

-- the car node nearest to (x,y) within `radius` m (nil if none)
function P.nearestCarNode(x, y, radius)
    local best, bd = nil, math.huge
    for _, n in ipairs(P.nodesInRing("cars", x, y, 0, radius or 60)) do
        local d = (nx[n] - x) ^ 2 + (ny[n] - y) ^ 2
        if d < bd then best, bd = n, d end
    end
    return best
end

-- A road route for a car from (x,y) to (tx,ty): A* over the car path graph. Returns a list of {x,y,z} from the
-- node nearest the start to the node nearest the goal, or nil (no road near either end, or no way within
-- `budget` node expansions). Used by mission drivers chasing a player they cannot see.
function P.carRoute(x, y, tx, ty, budget)
    if not P.isReady then return nil end
    local from, to = P.nearestCarNode(x, y, 60), P.nearestCarNode(tx, ty, 60)
    if not from or not to then return nil end
    local gx, gy = nx[to], ny[to]
    local function h(n) return sqrt((nx[n] - gx) ^ 2 + (ny[n] - gy) ^ 2) end
    -- binary heap of {f, node}
    local heap, size = {}, 0
    local function push(f, n)
        size = size + 1
        local i = size
        heap[i] = {f, n}
        while i > 1 do
            local parent = floor(i / 2)
            if heap[parent][1] <= heap[i][1] then break end
            heap[parent], heap[i] = heap[i], heap[parent]
            i = parent
        end
    end
    local function pop()
        local top = heap[1]
        heap[1] = heap[size]
        heap[size] = nil
        size = size - 1
        local i = 1
        while true do
            local l, r, m = i * 2, i * 2 + 1, i
            if l <= size and heap[l][1] < heap[m][1] then m = l end
            if r <= size and heap[r][1] < heap[m][1] then m = r end
            if m == i then break end
            heap[m], heap[i] = heap[i], heap[m]
            i = m
        end
        return top[2]
    end
    local g, came, closed = {[from] = 0}, {}, {}
    push(h(from), from)
    local expanded = 0
    budget = budget or 4000
    while size > 0 do
        local n = pop()
        if n == to then
            local out = {}
            while n do
                table.insert(out, 1, {nx[n], ny[n], nz[n]})
                n = came[n]
            end
            return out
        end
        if not closed[n] then
            closed[n] = true
            expanded = expanded + 1
            if expanded > budget then return nil end
            local out = carOut[n]
            if out then
                local gn = g[n]
                for m in pairs(out) do
                    if not closed[m] then
                        local cost = gn + sqrt((nx[m] - nx[n]) ^ 2 + (ny[m] - ny[n]) ^ 2)
                        if not g[m] or cost < g[m] then
                            g[m], came[m] = cost, n
                            push(cost + h(m), m)
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- GTA's traffic density of the road a -> b (0..1). Dirt tracks, forest and mountain roads and abandoned towns
-- (Las Brujas, Mount Chiliad) have about 0.003 there: GTA itself never spawns cars on them.
function P.carDensity(a, b)
    local c = carOut[a] and carOut[a][b]
    return c and cden[c] or 0
end
P.MIN_SPAWN_DENSITY = 0.05

-- number of lanes usable when travelling a -> b on connection c
local function travelLanes(a, c)
    if a == c1[c] then return crl[c] end
    return cll[c]
end

-- chooses the next car node after travelling prev -> cur. Returns next node or nil.
function P.nextCarNode(prev, cur)
    local out = carOut[cur]
    if not out then return nil end
    local cPrev = prev and carOut[prev] and carOut[prev][cur] or nil
    local list, total = {}, 0
    for m, c in pairs(out) do
        if m ~= prev then
            local allowed = true
            if cPrev and forb[cPrev] and forb[cPrev][c] then allowed = false end
            if allowed and prev and (cll[c] ~= 0 or crl[c] ~= 0) then
                if dirMatch(cur, prev, cur) ~= dirMatch(cur, cur, m) then allowed = false end
            end
            if allowed then
                local w = cden[c]
                if w <= 0 then w = 0.05 end
                list[#list + 1] = { m, w }
                total = total + w
            end
        end
    end
    if #list == 0 then
        for m in pairs(out) do
            if m ~= prev then return m end
        end
        return nil
    end
    local r = math.random() * total
    for i = 1, #list do
        r = r - list[i][2]
        if r <= 0 then return list[i][1] end
    end
    return list[#list][1]
end

-- weighted sidewalk walk: keeps going straight, dislikes crossing roads, only turns back at dead ends
function P.nextPedNode(prev, cur)
    local adj = pedAdj[cur]
    if not adj then return nil end
    local list, total = {}, 0
    local prevCrossing = false
    if prev then
        local pc = P.pedConn(prev, cur)
        prevCrossing = pc ~= nil and P.isCrossing(pc)
    end
    local px, py = prev and nx[prev] or nx[cur], prev and ny[prev] or ny[cur]
    local dx, dy = nx[cur] - px, ny[cur] - py
    local dl = sqrt(dx * dx + dy * dy)
    if dl > 0.01 then dx, dy = dx / dl, dy / dl end
    for i = 1, #adj do
        local m, c = adj[i][1], adj[i][2]
        if m ~= prev then
            local ex, ey = nx[m] - nx[cur], ny[m] - ny[cur]
            local el = sqrt(ex * ex + ey * ey)
            local w = 1
            if el > 0.01 and dl > 0.01 then
                local cs = (dx * ex + dy * ey) / el
                w = 0.35 + max(0, cs) * 2.5
            end
            -- stepping off the kerb is rare; once on a crossing (or a median) keep going across
            if P.isCrossing(c) and not prevCrossing then w = w * CROSS_PENALTY end
            list[#list + 1] = { m, c, w }
            total = total + w
        end
    end
    if #list == 0 then
        if prev then return prev, pedAdj[cur] and P.pedConn(cur, prev) end
        return nil
    end
    local r = math.random() * total
    for i = 1, #list do
        r = r - list[i][3]
        if r <= 0 then return list[i][1], list[i][2] end
    end
    return list[#list][1], list[#list][2]
end

function P.pedConn(a, b)
    local adj = pedAdj[a]
    if not adj then return nil end
    for i = 1, #adj do
        if adj[i][1] == b then return adj[i][2] end
    end
    return nil
end

-- distance from point to segment, plus projection
local function pointSegDist(px, py, ax, ay, bx, by)
    local vx, vy = bx - ax, by - ay
    local l2 = vx * vx + vy * vy
    local t = 0
    if l2 > 1e-6 then t = max(0, min(1, ((px - ax) * vx + (py - ay) * vy) / l2)) end
    local qx, qy = ax + vx * t, ay + vy * t
    return sqrt((px - qx) ^ 2 + (py - qy) ^ 2)
end

-- car connections whose road may be near (x,y)
function P.carConnsNear(x, y)
    local out, seen = {}, {}
    local cx, cy = floor(x / CONN_CELL), floor(y / CONN_CELL)
    for ox = -1, 1 do
        for oy = -1, 1 do
            local cell = carGrid[cellKey(cx + ox, cy + oy)]
            if cell then
                for i = 1, #cell do
                    local c = cell[i]
                    if not seen[c] then seen[c] = true; out[#out + 1] = c end
                end
            end
        end
    end
    return out
end

-- is point (x,y) inside the asphalt strip of any car connection (approx, straight chord)
function P.pointOnRoad(x, y)
    local list = P.carConnsNear(x, y)
    for i = 1, #list do
        local c = list[i]
        local a, b = c1[c], c2[c]
        local hw = cll[c] + crl[c]
        if hw > 0 then
            local d
            if cb[c] then
                -- bend: distance to the arc approximated by 4 chords
                local bn = cb[c]
                local m1x, m1y, m2x, m2y = nx[a] - nx[bn], ny[a] - ny[bn], nx[b] - nx[bn], ny[b] - ny[bn]
                d = 1e9
                local lx, ly = nx[a], ny[a]
                for k = 1, 4 do
                    local t = pi * 0.5 * k / 4
                    local qx, qy = nx[bn] + m1x * cos(t) + m2x * sin(t), ny[bn] + m1y * cos(t) + m2y * sin(t)
                    d = min(d, pointSegDist(x, y, lx, ly, qx, qy))
                    lx, ly = qx, qy
                end
            else
                d = pointSegDist(x, y, nx[a], ny[a], nx[b], ny[b])
            end
            if d < hw - 0.4 then return true end
        end
    end
    return false
end

-- does this sidewalk connection cross a road? (cached)
function P.isCrossing(c)
    local v = crossCache[c]
    if v ~= nil then return v end
    v = false
    if clit1[c] == "ped" or clit2[c] == "ped" then
        v = true
    elseif ctype[c] == "peds" then
        local a, b = c1[c], c2[c]
        local x1, y1, x2, y2 = nx[a], ny[a], nx[b], ny[b]
        local len = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local steps = max(2, floor(len / 1.5))
        local hits = 0
        for k = 1, steps - 1 do
            local s = k / steps
            if P.pointOnRoad(x1 + (x2 - x1) * s, y1 + (y2 - y1) * s) then hits = hits + 1 end
        end
        -- a real crossing spends a good part of its length on the asphalt
        v = hits >= 2 and hits >= (steps - 1) * 0.25
    end
    crossCache[c] = v
    return v
end

function P.connLight(c, dest)
    if dest == c2[c] then return clit2[c] end
    return clit1[c]
end

function P.canGo(light)
    if not light then return true end
    local s = getTrafficLightState()
    if s == 6 or s == 9 then return true end
    if light == "NS" then return s == 0 or s == 5 or s == 8 end
    if light == "WE" then return s == 3 or s == 5 or s == 7 end
    if light == "ped" then return s == 2 end
    return true
end

-------------------------------------------------------------------------------
-- Polylines (the road centre of a lane / a sidewalk link)
-------------------------------------------------------------------------------
-- Returns { pts = { {x,y,z}, ... }, cum = {0, d1, d2 ...}, len, conn, a, b, lane,
--           speed (m/s cruise), vcap (m/s, bend limit), light, hx0, hy0, hx1, hy1 }
local function buildSegment(a, b, c, lane, isCar)
    local x1, y1, z1, x2, y2, z2
    if isCar then
        x1, y1, z1 = connLanePos(a, c, lane, false)
        x2, y2, z2 = connLanePos(b, c, lane, true)
    else
        x1, y1, z1 = nx[a], ny[a], nz[a]
        x2, y2, z2 = nx[b], ny[b], nz[b]
    end
    local pts = {}
    local vcap = nil
    local bn = cb[c]
    if bn then
        local bx, by = nx[bn], ny[bn]
        local m1x, m1y, m2x, m2y = x1 - bx, y1 - by, x2 - bx, y2 - by
        local r = (sqrt(m1x * m1x + m1y * m1y) + sqrt(m2x * m2x + m2y * m2y)) * 0.5
        local arcLen = r * pi * 0.5
        local N = max(4, min(14, floor(arcLen / 3)))
        for k = 0, N do
            local s = k / N
            local t = pi * 0.5 * s
            pts[#pts + 1] = { bx + m1x * cos(t) + m2x * sin(t), by + m1y * cos(t) + m2y * sin(t), z1 + (z2 - z1) * s }
        end
        vcap = max(3.5, sqrt(3.4 * max(r, 1)))
    else
        pts[1] = { x1, y1, z1 }
        pts[2] = { x2, y2, z2 }
    end
    local cum, total = { 0 }, 0
    for i = 2, #pts do
        local dx, dy = pts[i][1] - pts[i - 1][1], pts[i][2] - pts[i - 1][2]
        total = total + sqrt(dx * dx + dy * dy)
        cum[i] = total
    end
    local n = #pts
    local seg = {
        pts = pts, cum = cum, len = total, conn = c, a = a, b = b, lane = lane,
        speed = (cspeed[c] or 40) / 3.6, vcap = vcap,
    }
    local function dir(i, j)
        local dx, dy = pts[j][1] - pts[i][1], pts[j][2] - pts[i][2]
        local l = sqrt(dx * dx + dy * dy)
        if l < 1e-4 then return 0, 1 end
        return dx / l, dy / l
    end
    seg.hx0, seg.hy0 = dir(1, min(2, n))
    seg.hx1, seg.hy1 = dir(max(1, n - 1), n)
    seg.light = (isCar or ctype[c] == "peds") and P.connLight(c, b) or nil
    seg.pedLight = (not isCar) and (clit1[c] == "ped" or clit2[c] == "ped") or false
    return seg
end

function P.carSegment(a, b, lane)
    local c = carOut[a] and carOut[a][b]
    if not c then return nil end
    return buildSegment(a, b, c, lane, true)
end

function P.pedSegment(a, b)
    local c = P.pedConn(a, b)
    if not c then return nil end
    local s = buildSegment(a, b, c, 0, false)
    s.crossing = P.isCrossing(c)
    return s
end

-- lane counts available for a -> b
function P.laneCount(a, b)
    local c = carOut[a] and carOut[a][b]
    if not c then return 0 end
    return travelLanes(a, c)
end

-- start/end lane positions (for lane choosing at junctions)
function P.laneStart(a, b, lane)
    local c = carOut[a] and carOut[a][b]
    if not c then return nx[a], ny[a] end
    local x, y = connLanePos(a, c, lane, false)
    return x, y
end

-- pick the lane of a -> b whose start is closest to (px,py)
function P.pickLane(a, b, px, py)
    local n = P.laneCount(a, b)
    if n <= 0 then return 0 end
    local best, bd = 1, 1e9
    for l = 1, n do
        local x, y = P.laneStart(a, b, l)
        local d = (x - px) ^ 2 + (y - py) ^ 2
        if d < bd then bd, best = d, l end
    end
    return best
end

-------------------------------------------------------------------------------
-- Polyline math
-------------------------------------------------------------------------------
-- point on segment at arc distance d (clamped). Returns x, y, z, dirx, diry
function P.segPoint(seg, d)
    local pts, cum = seg.pts, seg.cum
    local n = #pts
    if d <= 0 then
        local dx, dy = pts[2][1] - pts[1][1], pts[2][2] - pts[1][2]
        local l = sqrt(dx * dx + dy * dy); if l < 1e-4 then l = 1 end
        return pts[1][1], pts[1][2], pts[1][3], dx / l, dy / l
    end
    if d >= seg.len then
        local dx, dy = pts[n][1] - pts[n - 1][1], pts[n][2] - pts[n - 1][2]
        local l = sqrt(dx * dx + dy * dy); if l < 1e-4 then l = 1 end
        return pts[n][1], pts[n][2], pts[n][3], dx / l, dy / l
    end
    local i = 2
    while i < n and cum[i] < d do i = i + 1 end
    local d0, d1 = cum[i - 1], cum[i]
    local s = (d1 - d0) > 1e-6 and (d - d0) / (d1 - d0) or 0
    local p, q = pts[i - 1], pts[i]
    local dx, dy = q[1] - p[1], q[2] - p[2]
    local l = sqrt(dx * dx + dy * dy); if l < 1e-4 then l = 1 end
    return p[1] + dx * s, p[2] + dy * s, p[3] + (q[3] - p[3]) * s, dx / l, dy / l
end

-- projects (x,y) onto the segment, searching only the arc range [dFrom, dTo].
-- Returns arcDistance, lateralOffset (+ = right of travel direction), distance
function P.segProject(seg, x, y, dFrom, dTo)
    local pts, cum = seg.pts, seg.cum
    local bestD, bestArc, bestLat = 1e9, 0, 0
    for i = 2, #pts do
        if cum[i] >= (dFrom or 0) - 0.01 and cum[i - 1] <= (dTo or seg.len) + 0.01 then
            local ax, ay, bx, by = pts[i - 1][1], pts[i - 1][2], pts[i][1], pts[i][2]
            local vx, vy = bx - ax, by - ay
            local l2 = vx * vx + vy * vy
            local t = 0
            if l2 > 1e-6 then t = max(0, min(1, ((x - ax) * vx + (y - ay) * vy) / l2)) end
            local qx, qy = ax + vx * t, ay + vy * t
            local d = sqrt((x - qx) ^ 2 + (y - qy) ^ 2)
            if d < bestD then
                bestD = d
                bestArc = cum[i - 1] + (cum[i] - cum[i - 1]) * t
                local l = sqrt(l2); if l < 1e-4 then l = 1 end
                -- right-hand side of direction (vx,vy) is (vy,-vx)
                bestLat = ((x - qx) * vy - (y - qy) * vx) / l
            end
        end
    end
    return bestArc, bestLat, bestD
end

-- best lane for an arbitrary world position + heading (degrees, MTA convention). a, b, lane or nil
function P.nearestCarLane(x, y, headingDeg, z)
    local hx, hy = -sin(math.rad(headingDeg)), cos(math.rad(headingDeg))
    local bestA, bestB, bestL, bestScore = nil, nil, nil, 1e9
    local list = P.carConnsNear(x, y)
    for i = 1, #list do
        local c = list[i]
        for dir = 1, 2 do
            local a, b = c1[c], c2[c]
            if dir == 2 then a, b = b, a end
            if carOut[a] and carOut[a][b] == c then
                local lanes = travelLanes(a, c)
                if lanes == 0 then lanes = 1 end
                for l = 1, lanes do
                    local seg = buildSegment(a, b, c, (travelLanes(a, c) == 0) and 0 or l, true)
                    local arc, _, dist = P.segProject(seg, x, y)
                    local _, _, sz, dx, dy = P.segPoint(seg, arc)
                    local dot = dx * hx + dy * hy
                    if dot > 0.5 and (not z or abs(sz-z)<3.5) then
                        local score = dist + (1 - dot) * 6 + (z and abs(sz-z) or 0)
                        if score < bestScore then bestScore, bestA, bestB, bestL = score, a, b, seg.lane end
                    end
                end
            end
        end
    end
    if bestScore > 9 then return nil end
    return bestA, bestB, bestL
end
