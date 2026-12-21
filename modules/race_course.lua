-- The course of a race objective: its own recording, driven by the author in a car (carrec) or a train
-- (modules/train_ride.lua). The race checkpoints are laid along the recording, one every "Checkpoint every (m)",
-- with the finish at the end of the recording; a race of several laps goes round the same checkpoints again.
DyomRaceCourse = {}
local K = DyomRaceCourse

-- the recorded positions {x,y,z}, or nil
function K.points(o)
    local data = o and o.routeRec
    if type(data) ~= "string" or data == "" then return nil end
    local points = {}
    if DyomTrainRide and DyomTrainRide.isRide(data) then
        local ride = DyomTrainRide.decode(data)
        if not ride then return nil end
        for i, f in ipairs(ride.frames) do points[i] = {f[4], f[5], f[6]} end
        return points, true
    end
    local decoded = DyomCarrec and DyomCarrec.decode(data)
    if not decoded or not decoded.frames or #decoded.frames < 2 then return nil end
    for i, f in ipairs(decoded.frames) do points[i] = {f[2], f[3], f[4]} end
    return points, false
end

-- the checkpoints of one lap along the recording
function K.lap(points, spacing)
    local lap, run = {}, 0
    spacing = math.max(10, tonumber(spacing) or 60)
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        run = run + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
        if run >= spacing then
            lap[#lap + 1] = {b[1], b[2], b[3]}
            run = 0
        end
    end
    local last = points[#points]
    local previous = lap[#lap]
    -- the finish is the end of the recording (a checkpoint just before it makes way)
    if previous and (previous[1] - last[1]) ^ 2 + (previous[2] - last[2]) ^ 2 < (spacing * 0.4) ^ 2 then lap[#lap] = nil end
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
