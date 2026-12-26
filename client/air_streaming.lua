-- Mission planes and helicopters on a route or chase stay loaded in every player's game, wherever they are.
-- MTA only keeps a vehicle in a game while it is close to that game's camera. DYOM missions put planes in the sky
-- far from the player, often to be watched from a cutscene camera 250-300 m away (DYOM2's opening: "a Ballas
-- bomber on the horizon"). Such a plane was not loaded there, so it was not drawn, and its recording or waypoint
-- flight could not move it. GTA's own flyovers have the same fix (client/air_traffic.lua): the aircraft and the
-- people in it are not streamed out while the route lasts, then are left to MTA again.
DyomAirStreaming = {}
local A = DyomAirStreaming
local pinned = setmetatable({}, {__mode = "k"})   -- [element] = true: made unstreamable here

local function isAircraft(vehicle)
    local kind = getVehicleType(vehicle)
    return kind == "Plane" or kind == "Helicopter"
end

local function pin(element, on)
    if not isElement(element) or not setElementStreamable then return end
    if on and not pinned[element] then
        if setElementStreamable(element, false) then pinned[element] = true end
    elseif not on and pinned[element] then
        pinned[element] = nil
        setElementStreamable(element, true)
    end
end

-- whether the vehicle should stay loaded: an aircraft with a route or a chase (element data dyom:vehiclePath)
function A.wanted(vehicle)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" or not isAircraft(vehicle) then return false end
    local route = getElementData(vehicle, "dyom:vehiclePath")
    return type(route) == "table" and not isVehicleBlown(vehicle)
end

function A.update(vehicle)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    local on = A.wanted(vehicle)
    pin(vehicle, on)
    for seat = 0, (getVehicleMaxPassengers(vehicle) or 0) do
        local occupant = getVehicleOccupant(vehicle, seat)
        if occupant and getElementType(occupant) == "ped" then pin(occupant, on) end
    end
    -- people who got out of it are MTA's again
    if not on then
        for element in pairs(pinned) do
            if isElement(element) and getElementType(element) == "ped" and getPedOccupiedVehicle(element) ~= vehicle
                and not A.wanted(getPedOccupiedVehicle(element)) then pin(element, false) end
        end
    end
end
A.pinned = pinned

addEventHandler("onClientElementDataChange", resourceRoot, function(key)
    if key == "dyom:vehiclePath" and getElementType(source) == "vehicle" then A.update(source) end
end)
addEventHandler("onClientResourceStart", resourceRoot, function()
    for _, vehicle in ipairs(getElementsByType("vehicle", resourceRoot)) do A.update(vehicle) end
end)
-- the pilot may get in after the route was given (Legacy drivers are seated a moment later)
addEventHandler("onClientVehicleEnter", resourceRoot, function() A.update(source) end)
addEventHandler("onClientVehicleExit", resourceRoot, function(ped)
    if pinned[ped] then pin(ped, false) end
end)
addEventHandler("onClientVehicleExplode", resourceRoot, function() A.update(source) end)
addEventHandler("onClientElementDestroy", resourceRoot, function() pinned[source] = nil end)
-- every second: occupants that changed seat or were warped in without an event
setTimer(function()
    local list = {}
    for element in pairs(pinned) do
        if isElement(element) and getElementType(element) == "vehicle" then list[#list + 1] = element end
    end
    for _, vehicle in ipairs(list) do A.update(vehicle) end
end, 1000, 0)
