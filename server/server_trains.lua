-- Trains and trams in missions.
--
-- A train is created at the spot where the editor placed it, and GTA puts it on the nearest track there (the
-- editor's preview is made the same way, so it shows the track it will use). Each placed train:
--   still  stands still; a player can get in and drive it
--   drive  drives along the track at a set speed, forward or backward
--   ride   replays a ride the author recorded in the editor (its speed along the track over time)
-- The speed is kept by the game that syncs the train (client/trains.lua), since GTA's trains slow down without a
-- driver. A train driven by a race rival waits for its race (server/server_race.lua calls DyomTrains.go).
-- Carriages (and locomotives, for a double header) set to "attach behind vehicle ID" are hooked on behind that
-- vehicle once both exist. The author places the carriage on the track right behind it in the editor.
DyomTrains = {}
local D = DyomOptions
local R = DyomTrainRide

-- the host's game runs the train (it keeps the speed, client/trains.lua)
local function own(s, vehicle)
    if isElement(s.player) and getElementSyncer(vehicle) ~= s.player then setElementSyncer(vehicle, s.player, true) end
end

-- the recorded ride, as speed and place along the track every 250 ms; the game that runs the train drives it
-- at that speed and speeds up or slows down a little to stay on the ride's place (no jumps along the track)
local function rideTimer(s, vehicle, data, ride)
    local started = getTickCount()
    local timer
    timer = setTimer(function()
        if not isElement(vehicle) or isVehicleBlown(vehicle) then killTimer(timer); return end
        local now = getTickCount()
        local elapsed = now - started
        if elapsed > ride.duration then
            if not data.trainRideLoop then
                DyomData.set(vehicle, "dyom:trainDrive", {raw = 0})
                killTimer(timer)
                return
            end
            -- repeat: back to where the ride began
            started, elapsed = now, 0
            setTrainPosition(vehicle, ride.frames[1][3])
        end
        own(s, vehicle)
        local speed, position = R.sample(ride, elapsed)
        DyomData.set(vehicle, "dyom:trainDrive", {raw = speed, pos = position})
    end, 250, 0)
    s.timers[#s.timers + 1] = timer
end

-- set the train going (drive or recorded ride)
function DyomTrains.go(s, vehicle, data)
    if not isElement(vehicle) or DyomTrains.follows(data) then return end
    own(s, vehicle)
    if data.trainMode == "ride" then
        local ride = R.decode(data.trainRide or "")
        if not ride then
            outputDebugString("DYOM: a train set to a recorded ride has no valid ride; it stands still")
            return
        end
        setTrainDerailable(vehicle, false)
        setTrainDirection(vehicle, ride.forward)
        setTrainPosition(vehicle, ride.frames[1][3])
        rideTimer(s, vehicle, data, ride)
    elseif data.trainMode == "drive" then
        -- at speed, a train on a bend would come off the rails
        setTrainDerailable(vehicle, false)
        local speed = math.max(5, math.min(200, tonumber(data.trainSpeed) or 60))
        DyomData.set(vehicle, "dyom:trainDrive", {speed = speed, forward = data.trainDirection ~= "backward"})
        setTrainSpeed(vehicle, speed / 180)
    end
end

-- a carriage, or anything hooked on behind another train, has no drive of its own: it follows what pulls it
function DyomTrains.follows(data)
    return D.TRAINS[tonumber(data.model)] == "carriage" or (tonumber(data.trainAttach) or 0) > 0
end

function DyomTrains.start(s, vehicle, data, id)
    if not isElement(vehicle) then return end
    setTrainDirection(vehicle, data.trainDirection ~= "backward")
    R.place(vehicle,data)
    setTrainSpeed(vehicle, 0)
    if id and DyomRaceCourse.isRival(s.m, id) then return end
    DyomTrains.go(s, vehicle, data)
end

-- hook carriages on: each one behind the vehicle it names (both must exist and be trains)
function DyomTrains.couple(s)
    s.trainLinks = s.trainLinks or {}
    for id, row in ipairs(s.m.vehicles or {}) do
        local front = tonumber(row.trainAttach) or 0
        local carriage, leader = s.vehs[id], s.vehs[front]
        if front > 0 and front ~= id and D.isTrain(row.model) and isElement(carriage) and isElement(leader)
            and s.trainLinks[carriage] ~= leader and D.isTrain(getElementModel(leader)) then
            if attachTrailerToVehicle(leader, carriage) then s.trainLinks[carriage] = leader end
        end
    end
end

-------------------------------------------------------------------------------
-- Editor: recording a train ride. The author is put at the controls of the train where it was placed and drives
-- it; client/trains.lua samples the ride.
-------------------------------------------------------------------------------
local recordings = {}   -- [player] = {vehicle, restore}

local function endRecording(player)
    local rec = recordings[player]
    if not rec then return end
    recordings[player] = nil
    if isElement(player) and getPedOccupiedVehicle(player) == rec.vehicle then removePedFromVehicle(player) end
    if isElement(rec.vehicle) then destroyElement(rec.vehicle) end
    if isElement(player) and not isPedDead(player) then
        local r = rec.restore
        setElementInterior(player, r.int)
        setElementDimension(player, r.dim)
        setElementPosition(player, r.x, r.y, r.z)
    end
end

addEvent("dyom:trainRecStart", true)
DyomGame.on("dyom:trainRecStart", resourceRoot, function(spec)
    if source ~= resourceRoot or not client or not DyomGame.editing(client) or isPedDead(client) then return end
    if type(spec) ~= "table" or not D.isTrain(spec.model) then
        return triggerClientEvent(client, "dyom:trainRecAborted", resourceRoot, "Choose a train or tram first.")
    end
    local x, y, z = tonumber(spec.x), tonumber(spec.y), tonumber(spec.z)
    if not (x and y and z) or math.max(math.abs(x), math.abs(y), math.abs(z)) > 8000 then return end
    endRecording(client)
    local px, py, pz = getElementPosition(client)
    local restore = {x = px, y = py, z = pz, int = getElementInterior(client), dim = getElementDimension(client)}
    if isPedInVehicle(client) then removePedFromVehicle(client) end
    local train = createVehicle(tonumber(spec.model), x, y, z)
    if not train then return triggerClientEvent(client, "dyom:trainRecAborted", resourceRoot, "Could not create the train.") end
    local interior = math.max(0, math.min(255, math.floor(tonumber(spec.interior) or 0)))
    setElementInterior(train, interior)
    setElementDimension(train, restore.dim)
    setVehicleDamageProof(train, true)
    setTrainDerailable(train, false)
    setTrainDirection(train, spec.trainDirection ~= "backward")
    R.place(train,spec)
    setElementInterior(client, interior)
    if not warpPedIntoVehicle(client, train, 0) then
        destroyElement(train)
        return triggerClientEvent(client, "dyom:trainRecAborted", resourceRoot, "Could not get into the train.")
    end
    recordings[client] = {vehicle = train, restore = restore}
    triggerClientEvent(client, "dyom:trainRecReady", resourceRoot, train)
end)

addEvent("dyom:trainRecEnd", true)
DyomGame.on("dyom:trainRecEnd", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    endRecording(client)
end)

addEventHandler("onPlayerQuit", root, function() endRecording(source) end)
addEventHandler("onPlayerWasted", root, function() endRecording(source) end)
addEventHandler("onResourceStop", resourceRoot, function()
    for player in pairs(recordings) do endRecording(player) end
end)
