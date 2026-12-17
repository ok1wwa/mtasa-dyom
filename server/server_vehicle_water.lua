-- An actor's car under water (reported by the game that runs it, client/vehicle_water.lua): its route stops, the car
-- stops, and the actors in it die. Players in it are left to GTA (they can swim out).
local function sessionOf(vehicle)
    local dim = getElementDimension(vehicle)
    for _, s in pairs(DyomCore.running or {}) do
        if s.dim == dim and not s.failed and not s.done then return s end
    end
end

local function actor(ped)
    return isElement(ped) and getElementType(ped) == "ped" and not isPedDead(ped)
        and (getElementData(ped,"dyom:group") or getElementData(ped,"dyom:police")
            or type(getElementData(ped,"dyom:traffic")) == "table")
end

function DyomCore.drownVehicle(s, vehicle)
    if not isElement(vehicle) or isVehicleBlown(vehicle) then return false end
    if DyomCore.stopVehicleRoute then DyomCore.stopVehicleRoute(s, vehicle, true) end
    setVehicleEngineState(vehicle, false)
    local _, _, vz = getElementVelocity(vehicle)
    setElementVelocity(vehicle, 0, 0, math.min(vz, 0))
    setElementData(vehicle, "dyom:drowned", true, true, "deny")
    local killed = 0
    for _, ped in pairs(getVehicleOccupants(vehicle) or {}) do
        if actor(ped) then
            killPed(ped)
            killed = killed + 1
        end
    end
    return killed > 0
end

addEvent("dyom:vehicleDrowned", true)
addEventHandler("dyom:vehicleDrowned", resourceRoot, function(vehicle)
    if not client or not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    local s = sessionOf(vehicle)
    if not s or getElementSyncer(vehicle) ~= client then return end
    local driver = getVehicleController(vehicle)
    if not actor(driver) then return end
    DyomCore.drownVehicle(s, vehicle)
end)
