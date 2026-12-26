-- The course of a race objective: its own recording, driven by the author in a car (carrec) or a train
-- (modules/train_ride.lua). The race checkpoints are laid along the recording, one every "Checkpoint every (m)",
-- with the finish at the end of the recording; a race of several laps goes round the same checkpoints again.
DyomRaceCourse = {}
local K = DyomRaceCourse

local function distance(a,b)
    return math.sqrt((b[1]-a[1])^2 + (b[2]-a[2])^2 + (b[3]-a[3])^2)
end

-- the recorded positions {x,y,z}, or nil
function K.points(o)
    local data = o and o.routeRec
    if type(data) ~= "string" or data == "" then return nil end
    local train = DyomTrainRide and DyomTrainRide.isRide(data) or false
    local codec = train and DyomTrainRide or DyomCarrec
    local decoded = codec and codec.decode(data)
    if not decoded or not decoded.frames or #decoded.frames < 2 then return nil end
    local points, offset = {}, train and 4 or 2
    -- Bound interpolation even for recordings that jump across the map on every frame.
    local remaining = math.max(10,tonumber(o.raceSpacing) or 60)*4096
    for i, f in ipairs(decoded.frames) do
        points[i] = {f[offset], f[offset+1], f[offset+2]}
        if i > 1 then
            remaining = remaining - distance(points[i-1],points[i])
            if remaining < 0 then
                return nil,false,"Course too long for this spacing. Increase the checkpoint spacing or shorten the recording."
            end
        end
    end
    return points, train
end

-- Interpolate every gate along the recorded line. Carry the remaining
-- distance around bends instead of rounding every gate up to the next frame.
function K.lap(points, spacing)
    local lap = {}
    spacing = math.max(10, tonumber(spacing) or 60)
    local nextGate = spacing
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        local length = distance(a,b)
        while nextGate <= length do
            local t = nextGate / length
            lap[#lap+1] = {a[1]+(b[1]-a[1])*t, a[2]+(b[2]-a[2])*t, a[3]+(b[3]-a[3])*t}
            nextGate = nextGate + spacing
        end
        nextGate = nextGate - length
    end
    local last = points[#points]
    local previous = lap[#lap]
    -- the finish is the end of the recording (a checkpoint just before it makes way)
    if previous and distance(previous,last) < spacing * 0.4 then lap[#lap] = nil end
    lap[#lap + 1] = {last[1], last[2], last[3]}
    return lap
end

-- every checkpoint of the race (all laps), and how many make one lap
function K.checkpoints(o)
    local points, train = K.points(o)
    if not points then return nil end
    local lap = K.lap(points, o.raceSpacing)
    local course = {}
    for _ = 1, math.max(1, tonumber(o.laps) or 1) do
        for _, point in ipairs(lap) do course[#course + 1] = point end
    end
    return course, #lap, train
end

-- true when vehicle `id` is driven by a rival of a race in mission m: it waits for the race to start
function K.isRival(m, id)
    for _, o in ipairs(m.objectives or {}) do
        if o.type == "race" then
            for part in tostring(o.rivals or ""):gmatch("%d+") do
                local ped = m.peds and m.peds[tonumber(part)]
                if ped and ped.vehicle == id and (ped.seat or 0) == 0 then return true end
            end
        end
    end
    return false
end
