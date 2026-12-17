-- Actors' cars that drive into deep water (a chase that leaves the road, a route robot, traffic) stop there and the
-- actors in them drown, as in GTA. The game that runs the car notices it and tells the server
-- (server/server_vehicle_water.lua), which stops the car and kills the actors in it.
DyomVehicleWater = {}
local W = DyomVehicleWater

-- boats and vehicles that float: the Vortex hovercraft, the Skimmer seaplane, the Sea Sparrow and the Leviathan
W.FLOATS = {[539]=true,[460]=true,[447]=true,[417]=true}
W.DEPTH = 0.3          -- the car's centre this far below the water surface counts as under water

local function actorDriven(vehicle)
    local driver = getVehicleController(vehicle)
    if not isElement(driver) or getElementType(driver) ~= "ped" then return false end
    return getElementData(driver,"dyom:group") or getElementData(driver,"dyom:police")
        or type(getElementData(driver,"dyom:traffic")) == "table"
end

-- under water: deep water above the car's centre (shallow water, a puddle or a beach is fine)
function W.submerged(vehicle)
    if getVehicleType(vehicle) == "Boat" or W.FLOATS[getElementModel(vehicle)] then return false end
    local x, y, z = getElementPosition(vehicle)
    local level = getWaterLevel(x, y, z)
    return level ~= false and level ~= nil and level - z >= W.DEPTH
end

local reported = setmetatable({}, {__mode = "k"})
setTimer(function()
    if getElementDimension(localPlayer) == 0 then return end
    for _, vehicle in ipairs(getElementsByType("vehicle", resourceRoot, true)) do
        if not reported[vehicle] and isElementSyncer(vehicle) and not isVehicleBlown(vehicle)
            and actorDriven(vehicle) and W.submerged(vehicle) then
            reported[vehicle] = true
            triggerServerEvent("dyom:vehicleDrowned", resourceRoot, vehicle)
        end
    end
end, 300, 0)

addEventHandler("onClientElementDestroy", resourceRoot, function() reported[source] = nil end)
