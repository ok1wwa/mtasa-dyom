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

local function dropRequest(ped)
    local entry = pending[ped]
    pending[ped] = nil
    if entry and entry.close then entry.close() end
end

local function canExit(ped,entry)
    local vehicle,lead = entry.vehicle,entry.lead
    return isElement(vehicle) and isElement(ped) and not isPedDead(ped)
        and not entry.s.failed and not entry.s.done and getPedOccupiedVehicle(ped) == vehicle
        and (getPedOccupiedVehicleSeat(ped) or 0) == entry.seat
        and not (lead and isElement(lead) and getPedOccupiedVehicle(lead) == vehicle and not isVehicleBlown(vehicle))
end

local function place(ped,x,y,z,rotation)
    local entry = pending[ped]
    if not entry or not canExit(ped,entry) or removePedFromVehicle(ped) == false then
        dropRequest(ped)
        return false
    end
    pending[ped] = nil
    local vehicle = entry.vehicle
    setElementPosition(ped,x,y,z)
    setElementRotation(ped,0,0,rotation or 0,"default",true)
    if entry.lead then
        entry.s.followPassengers[ped] = nil
    end
    DyomPedSync.animateExit(ped,vehicle,entry.seat)
    return true
end

-- Estimated spot: beside the door at the vehicle's height; the ground fix settles the actor on the floor.
local function estimate(ped)
    local entry = pending[ped]
    if not entry then return end
    local vehicle = entry.vehicle
    if not isElement(vehicle) then dropRequest(ped); return end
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
    local request = {s=s,vehicle=vehicle,seat=seat,lead=lead}
    pending[ped] = request
    local function measure()
        if pending[ped] ~= request then return end
        if not canExit(ped,request) then return dropRequest(ped) end
        request.asked = syncerOf(s,vehicle,ped)
        if not request.asked then return estimate(ped) end
        triggerClientEvent(request.asked,"dyom:doorSpot",resourceRoot,ped,vehicle,seat)
        setTimer(function()
            if pending[ped] == request then estimate(ped) end
        end,REPLY_MS,1)
    end
    -- Measure after opening, since the car can still be rolling.
    if lead then request.close = DyomPedSync.preparePassengerExit(vehicle,seat) end
    if request.close then setTimer(measure,400,1) else measure() end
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

-- Burning cars: GTA's own peds get out of a car on fire (under 250 health it burns, and blows up a few seconds
-- later). Mission actors are script peds without that reflex: they stayed in until it exploded. Every mission
-- actor in a burning car now gets out by its own door, beside the car where it is now (the same exit as at the
-- end of a route: the host's game finds the spot), and its own AI takes over. A route the driver was on ends.
-- Nobody jumps out of a plane or helicopter in the air.
local BAIL = {health = 250, everyMs = 400}
DyomCore.BAIL = BAIL
local AIRBORNE = {Plane = true, Helicopter = true}
function DyomCore.burning(vehicle)
    if not isElement(vehicle) or isVehicleBlown(vehicle) then return false end
    local health = getElementHealth(vehicle) or 1000
    return health > 0 and health < BAIL.health   -- at 0 it is going up right now: no time to get out
end
function DyomCore.bailOut(s)
    local bailed = 0
    for _,ped in pairs(s.peds or {}) do
        local vehicle = isElement(ped) and not isPedDead(ped) and getPedOccupiedVehicle(ped)
        if vehicle and not pending[ped] and DyomCore.burning(vehicle)
            and not (AIRBORNE[getVehicleType(vehicle)] and not isVehicleOnGround(vehicle)) then
            local driving = getVehicleOccupant(vehicle,0) == ped
            if DyomCore.exitActor(s,ped,vehicle) then
                bailed = bailed + 1
                if driving and s.vehicleRoutes and s.vehicleRoutes[vehicle] and DyomCore.stopVehicleRoute then
                    DyomCore.stopVehicleRoute(s,vehicle)
                end
            end
        end
    end
    return bailed
end
setTimer(function()
    for _,s in pairs(DyomCore.running or {}) do
        if not s.failed and not s.done then DyomCore.bailOut(s) end
    end
end,BAIL.everyMs,0)

-- A mission that ends or restarts drops exits still waiting for an answer.
function DyomCore.clearActorExits(s)
    for ped,entry in pairs(pending) do
        if entry.s == s or not isElement(ped) then dropRequest(ped) end
    end
end
