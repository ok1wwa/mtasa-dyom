-- The server asks the client syncing a vehicle where an actor leaving it should stand: beside the door of
-- its seat, on the ground, and on the other side if a wall or another vehicle blocks that door.
local Doors = DyomDoors
local doorNames = {[0]="door_lf_dummy","door_rf_dummy","door_lr_dummy","door_rr_dummy"}

local function measure(vehicle,seat,kind)
    local halfWidth = Doors.halfWidth(kind)
    local minX,_,_,maxX = getElementBoundingBox(vehicle)
    if minX and maxX and maxX > minX then halfWidth = math.max(0.3,math.min(2.5,(maxX-minX)/2)) end
    local along
    local door = doorNames[seat]
    if door and getVehicleComponentPosition then
        local _,y = getVehicleComponentPosition(vehicle,door,"root")
        -- the dummy marks the hinge at the front edge of the door; stand by its middle
        if y then along = y - 0.45 end
    end
    return halfWidth,along
end

-- Is the straight line from inside the vehicle to the spot clear of buildings, vehicles and objects?
local function reachable(vehicle,fromX,fromY,fromZ,x,y,z)
    return not processLineOfSight(fromX,fromY,fromZ,x,y,z,true,true,false,true,false,false,false,false,vehicle)
end

-- Feet on the ground: the ped's origin sits about 1 m above the floor below the spot.
local function grounded(x,y,z)
    local ground = getGroundPosition(x,y,z+1.5)
    if ground and ground ~= 0 and ground > z-4 and ground < z+1.5 then return ground+1 end
    return z
end

function DyomDoors.spot(vehicle,seat)
    local kind = getVehicleType(vehicle)
    local halfWidth,along = measure(vehicle,seat,kind)
    local matrix = getElementMatrix(vehicle)
    if not matrix then return end
    local side = Doors.side(seat,kind)
    local rightX = side*(halfWidth+Doors.gap)
    along = along or Doors.along(seat,kind)
    local fromX,fromY,fromZ = Doors.toWorld(matrix,0,along,0.4)
    local first
    for _,x in ipairs({rightX,-rightX}) do
        local wx,wy,wz = Doors.toWorld(matrix,x,along,0.4)
        first = first or {wx,wy,wz}
        if reachable(vehicle,fromX,fromY,fromZ,wx,wy,wz) then
            return wx,wy,grounded(wx,wy,wz),Doors.heading(matrix)
        end
    end
    -- both doors blocked: still use the seat's own door, as GTA does when it squeezes an actor out
    return first[1],first[2],grounded(first[1],first[2],first[3]),Doors.heading(matrix)
end

addEvent("dyom:doorSpot",true)
addEventHandler("dyom:doorSpot",resourceRoot,function(ped,vehicle,seat)
    -- an unstreamed vehicle has no collision around it: let the server use its own estimate
    if not isElement(ped) or not isElement(vehicle) or not isElementStreamedIn(vehicle) then return end
    local x,y,z,rotation = DyomDoors.spot(vehicle,tonumber(seat) or 0)
    if x then triggerServerEvent("dyom:doorSpot",resourceRoot,ped,x,y,z,rotation) end
end)
