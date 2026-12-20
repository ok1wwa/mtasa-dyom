-- Actors that leave a vehicle when its route ends step out beside the door of the seat they sat in.
-- The client syncing the vehicle measures it (width, walls, ground) and sends back the spot. If no answer
-- arrives in time, the server places the actor from an estimate for the vehicle type.
local Doors = DyomDoors
local pending = {}          -- ped -> {s=, vehicle=, seat=, asked=player}
local REPLY_MS = 700

local function inMission(s,player)
    if player == s.player then return true end
    for _,guest in ipairs(s.members or {}) do if guest == player then return true end end
    return false
end

local function place(ped,x,y,z,rotation)
    local entry = pending[ped]
    pending[ped] = nil
    if not entry or not isElement(ped) or isPedDead(ped) or entry.s.failed or entry.s.done then return false end
    local vehicle = entry.vehicle
    if getPedOccupiedVehicle(ped) ~= vehicle then return false end
    if entry.lead and isElement(entry.lead) and getPedOccupiedVehicle(entry.lead) == vehicle
        and not isVehicleBlown(vehicle) then return false end
    if removePedFromVehicle(ped) == false then return false end
    setElementPosition(ped,x,y,z)
    setElementRotation(ped,0,0,rotation or 0,"default",true)
    if entry.lead then
        entry.s.followPassengers[ped] = nil
        DyomPedSync.followerExit(ped,vehicle,entry.seat)
    end
    return true
end

-- Estimated spot: beside the door at the vehicle's height; the ground fix settles the actor on the floor.
local function estimate(ped)
    local entry = pending[ped]
    if not entry then return end
    local vehicle = entry.vehicle
    if not isElement(vehicle) then pending[ped] = nil; return end
    local matrix = getElementMatrix(vehicle)
    local kind = getVehicleType(vehicle)
    local ox,oy = Doors.offset(entry.seat,kind)
    local x,y,z = Doors.toWorld(matrix,ox,oy,0)
    return place(ped,x,y,z+0.2,Doors.heading(matrix))
end

local function syncerOf(s,vehicle,ped)
    for _,element in ipairs({vehicle,ped}) do
        local player = getElementSyncer(element)
        if player and isElement(player) and getElementType(player) == "player" and inMission(s,player) then return player end
    end
    return isElement(s.player) and s.player or nil
end

function DyomCore.exitActor(s,ped,vehicle,lead)
    if not isElement(ped) or isPedDead(ped) or getPedOccupiedVehicle(ped) ~= vehicle or pending[ped] then return false end
    local seat = getPedOccupiedVehicleSeat(ped) or 0
    local asked = syncerOf(s,vehicle,ped)
    pending[ped] = {s=s,vehicle=vehicle,seat=seat,asked=asked,lead=lead}
    if asked then
        triggerClientEvent(asked,"dyom:doorSpot",resourceRoot,ped,vehicle,seat)
        local request = pending[ped]
        setTimer(function()
            if pending[ped] == request then estimate(ped) end
        end,REPLY_MS,1)
    else
        estimate(ped)
    end
    return true
end

addEvent("dyom:doorSpot",true)
addEventHandler("dyom:doorSpot",resourceRoot,function(ped,x,y,z,rotation)
    local entry = pending[ped]
    if not entry or client ~= entry.asked then return end
    x,y,z,rotation = tonumber(x),tonumber(y),tonumber(z),tonumber(rotation)
    local vehicle = entry.vehicle
    if not x or not y or not z or x ~= x or y ~= y or z ~= z or not isElement(vehicle) then return estimate(ped) end
    local vx,vy,vz = getElementPosition(vehicle)
    if (x-vx)^2 + (y-vy)^2 + (z-vz)^2 > Doors.maxReach^2 then return estimate(ped) end
    place(ped,x,y,z,rotation)
end)

-- A mission that ends or restarts drops exits still waiting for an answer.
function DyomCore.clearActorExits(s)
    for ped,entry in pairs(pending) do
        if entry.s == s or not isElement(ped) then pending[ped] = nil end
    end
end
