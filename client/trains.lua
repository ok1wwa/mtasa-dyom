-- Trains and trams (server/server_trains.lua spawns them).
--
-- Editor: a train can only go on a railway. GTA puts a train that is created at a spot on the nearest track there,
-- and a train that is moved slides along its own track. So while a train is placed (or moved), its preview is
-- made again at the cursor whenever the cursor has moved on: it always sits on the track nearest the cursor, on
-- whichever of two tracks side by side the cursor is over. The mission creates the train at the saved spot the
-- same way, so it gets the same track. A spot far from any track is refused.
--
-- Recording a ride: the author drives the train where it was placed; its speed and place along the track are
-- kept every 200 ms (modules/train_ride.lua).
--
-- Mission: a train set to drive keeps its speed (or the recorded ride's speed) while this game syncs it (a train
-- without a driver slows down in GTA), unless a player has taken the controls.
DyomTrains = {}
local D = DyomOptions
local R = DyomTrainRide
local MAX_DISTANCE = 25     -- a train placed further than this from any track is refused
local REMAKE_DISTANCE = 3   -- the cursor moved this far: make the preview again at the cursor
local follow = setmetatable({}, {__mode = "k"})   -- [preview] = {x, y, z (the cursor), at}

function DyomTrains.isTrain(model) return D.isTrain(model) end

local function distance(x1, y1, z1, x2, y2, z2)
    return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2 + (z1 - z2) ^ 2)
end

-- the preview of a train being placed: on the nearest track at the cursor (x,y,z). Call every frame; returns the
-- preview to use from now on (a new one when it was made again).
function DyomTrains.follow(preview, x, y, z)
    if not isElement(preview) then return preview end
    local st = follow[preview]
    local now = getTickCount()
    if st and (distance(x, y, z, st.x, st.y, st.z) < REMAKE_DISTANCE or now - st.at < 120) then return preview end
    local made = createVehicle(getElementModel(preview), x, y, z)
    if not isElement(made) then return preview end
    setElementDimension(made, getElementDimension(preview))
    setElementInterior(made, getElementInterior(preview))
    setElementAlpha(made, getElementAlpha(preview))
    setElementCollisionsEnabled(made, false)
    setVehicleColor(made, getVehicleColor(preview, true))
    setTrainSpeed(made, 0)
    destroyElement(preview)
    follow[made] = {x = x, y = y, z = z, at = now}
    return made
end

-- where a placed preview is on the railway: {x,y,z,rot} or nil, reason
function DyomTrains.placement(preview)
    local st = follow[preview]
    if not isElement(preview) or not st then return nil, "Place trains on a railway track." end
    local x, y, z = getElementPosition(preview)
    if distance(x, y, z, st.x, st.y, st.z) > MAX_DISTANCE then
        return nil, "Trains only go on railway tracks: move the cursor onto a track."
    end
    local _, _, rot = getElementRotation(preview)
    return {x = x, y = y, z = z, rot = rot,
        railPosition = getTrainPosition(preview) or -1, railTrack = getTrainTrack and getTrainTrack(preview) or -1}
end

function DyomTrains.clear() end

-------------------------------------------------------------------------------
-- Recording a ride
-------------------------------------------------------------------------------
local rec
for _, name in ipairs({"dyom:trainRecReady", "dyom:trainRecAborted"}) do addEvent(name, true) end

local function finish(save)
    local r = rec
    if not r then return end
    rec = nil
    if isTimer(r.timer) then killTimer(r.timer) end
    triggerServerEvent("dyom:trainRecEnd", resourceRoot)
    local encoded = save and #r.frames >= 2 and R.encode(r.forward, r.frames) or nil
    if save and not encoded then outputChatBox("[Train ride] Drive a little longer before saving.", 255, 170, 90) end
    if r.onDone then r.onDone(encoded) end
end

-- spec: the vehicle row (model, x, y, z, interior, trainDirection); onDone(encoded or nil)
function DyomTrains.record(spec, onDone)
    if rec or not D.isTrain(spec.model) then return false end
    rec = {frames = {}, onDone = onDone}
    triggerServerEvent("dyom:trainRecStart", resourceRoot, {model = spec.model, x = spec.x, y = spec.y, z = spec.z,
        interior = spec.interior, trainDirection = spec.trainDirection,
        railPosition = spec.railPosition, railTrack = spec.railTrack})
    return true
end

function DyomTrains.recording() return rec ~= nil end

addEventHandler("dyom:trainRecAborted", resourceRoot, function(reason)
    outputChatBox("[Train ride] " .. tostring(reason), 255, 120, 90)
    if rec and isTimer(rec.timer) then killTimer(rec.timer) end
    local r = rec
    rec = nil
    if r and r.onDone then r.onDone(nil) end
end)

addEventHandler("dyom:trainRecReady", resourceRoot, function(train)
    if not rec then return triggerServerEvent("dyom:trainRecEnd", resourceRoot) end
    rec.train, rec.started = train, getTickCount()
    rec.forward = getTrainDirection(train)
    outputChatBox("[Train ride] Drive the train. [Enter] saves the ride, [Backspace] cancels.", 120, 220, 255)
    rec.timer = setTimer(function()
        if not rec or not isElement(rec.train) then return finish(false) end
        local x, y, z = getElementPosition(rec.train)
        rec.frames[#rec.frames + 1] = {getTickCount() - rec.started, getTrainSpeed(rec.train) or 0,
            getTrainPosition(rec.train) or 0, x, y, z}
        if #rec.frames >= R.MAX_FRAMES then finish(true) end
    end, R.SAMPLE_MS, 0)
end)

addEventHandler("onClientKey", root, function(key, press)
    if not press or not rec or not rec.train or isMTAWindowActive() then return end
    if key == "enter" or key == "num_enter" then finish(true); cancelEvent()
    elseif key == "backspace" then finish(false); cancelEvent() end
end)

addEventHandler("onClientRender", root, function()
    if not rec or not rec.train then return end
    local sw, sh = guiGetScreenSize()
    local seconds = (getTickCount() - rec.started) / 1000
    dxDrawText(("Recording train ride  %d:%02d   [Enter] save   [Backspace] cancel"):format(math.floor(seconds / 60), seconds % 60),
        0, sh * 0.12, sw, sh * 0.16, tocolor(255, 90, 90, 255), 1.2, "default-bold", "center", "center")
end)

-------------------------------------------------------------------------------
-- Mission: keep driving trains at their speed while this game syncs them
-------------------------------------------------------------------------------
function DyomTrains.wanted(drive)
    if type(drive) ~= "table" then return nil end
    if drive.raw then return tonumber(drive.raw) or 0 end
    return (tonumber(drive.speed) or 60) / 180
end

-- a recorded ride: its speed, a little faster or slower to catch up with the ride's place along the track.
-- Which way the place counts for a positive speed is learnt from the train itself.
local learnt = setmetatable({}, {__mode = "k"})
function DyomTrains.rideSpeed(vehicle, drive, speed, position)
    local wanted = tonumber(drive.raw) or 0
    local st = learnt[vehicle] or {sign = 1}
    learnt[vehicle] = st
    if type(position) ~= "number" then return wanted end
    if st.position and math.abs(speed) > 0.03 then
        local moved = position - st.position
        if math.abs(moved) > 0.05 and math.abs(moved) < 50 then st.sign = (moved > 0) == (speed > 0) and 1 or -1 end
    end
    st.position = position
    local behind = tonumber(drive.pos) and drive.pos - position
    if behind and math.abs(behind) < 500 then
        wanted = wanted + math.max(-0.15, math.min(0.15, behind * 0.004)) * st.sign
    end
    return wanted
end

setTimer(function()
    for _, vehicle in ipairs(getElementsByType("vehicle", root, true)) do
        local drive = getElementData(vehicle, "dyom:trainDrive")
        if type(drive) == "table" and isElementSyncer(vehicle) and getVehicleType(vehicle) == "Train" then
            local driver = getVehicleController(vehicle)
            if not (driver and getElementType(driver) == "player") then
                local wanted = DyomTrains.wanted(drive)
                local speed = getTrainSpeed(vehicle) or 0
                if drive.raw then
                    wanted = DyomTrains.rideSpeed(vehicle, drive, speed, getTrainPosition(vehicle))
                    if math.abs(speed - wanted) > 0.003 then setTrainSpeed(vehicle, wanted) end
                elseif math.abs(math.abs(speed) - wanted) > 0.01 then
                    setTrainDirection(vehicle, drive.forward ~= false)
                    setTrainSpeed(vehicle, wanted)
                end
            end
        end
    end
end, 250, 0)
