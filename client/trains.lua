-- Trains and trams (server/server_trains.lua spawns them).
--
-- Editor: a train can only go on a railway. While one is being placed (or moved), the preview follows the cursor
-- along the nearest track: GTA puts a train that is moved to a spot onto its track at the nearest point. Which of
-- the game's tracks (main line, other lines, the San Fierro tram line) is nearest is found with a hidden probe
-- train, one track per frame, so the preview always sits on the nearest one. Placing it keeps the track number and
-- the distance along the track; a spot far from any track is refused.
--
-- Mission: a train set to drive keeps its speed while this game syncs it (a train without a driver slows down in
-- GTA), unless a player has taken the controls.
DyomTrains = {}
local D = DyomOptions
local TRACKS = {0, 1, 2, 3}
local MAX_DISTANCE = 25     -- a train placed further than this from any track is refused

local probe
local follow = setmetatable({}, {__mode = "k"})   -- [preview] = {dist = {[track] = metres}, k, pending, track}

function DyomTrains.isTrain(model) return D.isTrain(model) end

local function distance(x1, y1, z1, x2, y2, z2)
    return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2 + (z1 - z2) ^ 2)
end

local function ensureProbe(model, preview)
    if isElement(probe) and getElementModel(probe) ~= model then destroyElement(probe) end
    if not isElement(probe) then
        probe = createVehicle(model, 0, 0, -50)
        if not isElement(probe) then return nil end
        setElementAlpha(probe, 0)
        setElementCollisionsEnabled(probe, false)
        if setTrainDerailed then setTrainDerailed(probe, false) end
    end
    setElementDimension(probe, getElementDimension(preview))
    setElementInterior(probe, getElementInterior(preview))
    return probe
end

-- the preview of a train being placed: onto the nearest track at the cursor (x,y,z). Call every frame.
function DyomTrains.follow(preview, x, y, z)
    if not isElement(preview) then return end
    local model = getElementModel(preview)
    local st = follow[preview]
    if not st then
        st = {dist = {}, k = 0}
        follow[preview] = st
        setElementFrozen(preview, false)
        if setTrainDerailed then setTrainDerailed(preview, false) end
    end
    -- the probe moved last frame: how close to the cursor its track came
    local p = ensureProbe(model, preview)
    if st.pending and p then
        local px, py, pz = getElementPosition(p)
        local c = st.pending
        st.dist[c.track] = distance(px, py, pz, c.x, c.y, c.z)
        st.pending = nil
    end
    if p then
        st.k = st.k % #TRACKS + 1
        local track = TRACKS[st.k]
        if setTrainTrack then setTrainTrack(p, track) end
        setElementPosition(p, x, y, z)
        st.pending = {track = track, x = x, y = y, z = z}
    end
    local best, bestDistance
    for track, d in pairs(st.dist) do
        if not bestDistance or d < bestDistance then best, bestDistance = track, d end
    end
    best = best or (D.TRAINS[model] == "tram" and 3 or 0)
    if setTrainTrack and getTrainTrack and getTrainTrack(preview) ~= best then setTrainTrack(preview, best) end
    setElementPosition(preview, x, y, z)
    st.track, st.distance = best, bestDistance
end

-- where a placed preview is on the railway: {x,y,z,rot,trainTrack,trainPosition} or nil, reason
function DyomTrains.placement(preview)
    local st = follow[preview]
    if not isElement(preview) or not st then return nil, "Place trains on a railway track." end
    if not st.distance or st.distance > MAX_DISTANCE then
        return nil, "Trains only go on railway tracks: move the cursor onto a track."
    end
    local x, y, z = getElementPosition(preview)
    local _, _, rot = getElementRotation(preview)
    local position = getTrainPosition and getTrainPosition(preview)
    return {x = x, y = y, z = z, rot = rot, trainTrack = st.track,
        trainPosition = type(position) == "number" and position or -1}
end

function DyomTrains.clear()
    if isElement(probe) then destroyElement(probe) end
    probe = nil
end

-- mission: keep driving trains at their speed while this game syncs them
setTimer(function()
    for _, vehicle in ipairs(getElementsByType("vehicle", root, true)) do
        local drive = getElementData(vehicle, "dyom:trainDrive")
        if type(drive) == "table" and isElementSyncer(vehicle) and getVehicleType(vehicle) == "Train" then
            local driver = getVehicleController(vehicle)
            if not (driver and getElementType(driver) == "player") then
                local wanted = (tonumber(drive.speed) or 60) / 180
                local speed = getTrainSpeed and getTrainSpeed(vehicle) or 0
                if math.abs(math.abs(speed) - wanted) > 0.01 then
                    if setTrainDirection then setTrainDirection(vehicle, drive.forward ~= false) end
                    setTrainSpeed(vehicle, wanted)
                end
            end
        end
    end
end, 250, 0)
