-- Trains and trams in missions.
--
-- A train is put back where the editor placed it on the railway: its track number and the distance along that track
-- (setTrainTrack / setTrainPosition), so it sits on the rails, not at loose coordinates. Each placed train either
-- stands still (a player can get in and drive it) or drives along the track at a set speed; the speed is kept by
-- the game that syncs the train (client/trains.lua), since GTA's trains slow down without a driver otherwise.
-- Carriages (and locomotives, for a double header) set to "attach behind vehicle ID" are hooked on behind that
-- vehicle once both exist. The author places the carriage on the track right behind it in the editor.
DyomTrains = {}
local D = DyomOptions

function DyomTrains.start(s, vehicle, data)
    if not isElement(vehicle) then return end
    local track, position = tonumber(data.trainTrack) or -1, tonumber(data.trainPosition) or -1
    if track >= 0 and setTrainTrack then setTrainTrack(vehicle, track) end
    if position >= 0 and setTrainPosition then setTrainPosition(vehicle, position) end
    if setTrainDirection then setTrainDirection(vehicle, data.trainDirection ~= "backward") end
    if data.trainMode == "drive" then
        -- at speed, a train on a bend would come off the rails
        if setTrainDerailable then setTrainDerailable(vehicle, false) end
        local speed = math.max(5, math.min(200, tonumber(data.trainSpeed) or 60))
        DyomData.set(vehicle, "dyom:trainDrive", {speed = speed, forward = data.trainDirection ~= "backward"})
        if setTrainSpeed then setTrainSpeed(vehicle, speed / 180) end
    elseif setTrainSpeed then
        setTrainSpeed(vehicle, 0)
    end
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
