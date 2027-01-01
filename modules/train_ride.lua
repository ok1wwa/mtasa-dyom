-- Recorded train rides: the author drives a train (or tram) in the editor and the ride is kept as the train's
-- speed and place along its track over time. A train set to "Recorded ride" replays it (server/server_trains.lua),
-- and a race can take its course from a ride (server/server_race.lua).
--
-- Format: "tr1|<1 = forward, 0 = backward>|t,speed,pos,x,y,z;..."
--   t: ms from the start; speed: getTrainSpeed x 1000; pos: getTrainPosition x 10; x,y,z: world position x 10
DyomTrainRide = {}
local R = DyomTrainRide
R.HEADER = "tr1|"
R.SAMPLE_MS = 200
R.MAX_FRAMES = 1500          -- 5 minutes
R.MAX_LENGTH = 70000

-- GTA chooses the track at creation. Reapply the distance measured on that
-- track only: the same distance on a parallel line can be kilometres away.
function R.place(vehicle,row)
    local pos=tonumber(row.railPosition)
    if not pos or pos~=pos or pos<0 or pos>100000 then return end
    local track=tonumber(row.railTrack)
    if track and track>=0 and (not getTrainTrack or getTrainTrack(vehicle)~=track) then return end
    local previous=getTrainPosition(vehicle)
    local x,y,z=tonumber(row.x),tonumber(row.y),tonumber(row.z)
    local function nearSpawn()
        local a,b,c=getElementPosition(vehicle)
        return (a-x)^2+(b-y)^2+(c-z)^2<=25*25
    end
    -- A stale distance (different map or a manually moved save) can
    -- displace an otherwise correctly spawned train.
    local snapped=previous and x and y and z and nearSpawn()
    if setTrainPosition(vehicle,pos) and snapped and not nearSpawn() then
        setTrainPosition(vehicle,previous)
    end
end

function R.isRide(data) return type(data) == "string" and data:sub(1, #R.HEADER) == R.HEADER end

function R.encode(forward, frames)
    local parts = {}
    for i, f in ipairs(frames) do
        if i > R.MAX_FRAMES then break end
        parts[i] = ("%d,%d,%d,%d,%d,%d"):format(math.floor(f[1] + 0.5), math.floor(f[2] * 1000 + 0.5),
            math.floor(f[3] * 10 + 0.5), math.floor(f[4] * 10 + 0.5), math.floor(f[5] * 10 + 0.5), math.floor(f[6] * 10 + 0.5))
    end
    return R.HEADER .. (forward == false and "0" or "1") .. "|" .. table.concat(parts, ";")
end

function R.decode(data)
    if not R.isRide(data) or #data > R.MAX_LENGTH then return nil, "Not a recorded train ride." end
    local direction, body = data:match("^tr1|([01])|(.+)$")
    if not direction then return nil, "The recorded ride has no frames." end
    local frames, previous = {}, -1
    for part in (body .. ";"):gmatch("(.-);") do
        local values = {}
        for token in (part..","):gmatch("(.-),") do
            local value=tonumber(token)
            if not value or value%1~=0 or #values==6 then return nil,"Invalid recorded ride." end
            values[#values+1]=value
        end
        if #values ~= 6 or #frames >= R.MAX_FRAMES or values[1] <= previous then return nil, "Invalid recorded ride." end
        for i = 4, 6 do if math.abs(values[i]) > 81000 then return nil, "Invalid recorded ride." end end
        previous = values[1]
        frames[#frames + 1] = {values[1], values[2] / 1000, values[3] / 10, values[4] / 10, values[5] / 10, values[6] / 10}
    end
    if #frames < 2 then return nil, "Record a longer ride." end
    return {forward = direction == "1", frames = frames, duration = frames[#frames][1]}
end

-- speed and place along the track at `ms` into the ride (the last frame holds after the end)
function R.sample(ride, ms)
    local frames = ride.frames
    if ms <= frames[1][1] then return frames[1][2], frames[1][3], 1 end
    for i = 2, #frames do
        local a, b = frames[i - 1], frames[i]
        if ms <= b[1] then
            local k = (ms - a[1]) / (b[1] - a[1])
            return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, i
        end
    end
    local last = frames[#frames]
    return 0, last[3], #frames
end
