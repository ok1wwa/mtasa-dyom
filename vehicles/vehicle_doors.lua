-- Where an actor stands after stepping out of a vehicle: beside the door of the seat it sat in.
-- Shared: the server places the actor, and the client that can see the vehicle measures it first.
DyomDoors = {}
local Doors = DyomDoors

-- Half widths used when no client measured the vehicle (metres from its centre line).
local halfWidths = {Automobile=1.0,["Monster Truck"]=1.55,Quad=0.75,Bike=0.4,BMX=0.35,Helicopter=1.3,Plane=1.8,Boat=1.2,Train=1.6,Trailer=1.3}
Doors.gap = 0.55        -- clearance between the bodywork and the actor
Doors.maxReach = 7      -- a measured spot further than this from the vehicle is ignored

local twoWheels = {Bike=true,BMX=true,Quad=true}

function Doors.halfWidth(kind)
    return halfWidths[kind] or 1.05
end

-- -1 = left side, 1 = right side. GTA seats alternate left and right; riders get off on the left.
function Doors.side(seat,kind)
    if twoWheels[kind] then return -1 end
    return (tonumber(seat) or 0)%2 == 0 and -1 or 1
end

-- Distance along the vehicle (forward is positive) of the seat's door.
function Doors.along(seat,kind)
    seat = tonumber(seat) or 0
    if twoWheels[kind] then return seat == 0 and 0 or -0.55 end
    local row = math.floor(seat/2)
    return 0.25 - row*0.95
end

-- Local offset (right, forward) of the spot beside the seat's door.
function Doors.offset(seat,kind,halfWidth,along)
    local side = Doors.side(seat,kind)
    return side*((halfWidth or Doors.halfWidth(kind)) + Doors.gap), along or Doors.along(seat,kind)
end

-- World position for a local offset, from an MTA element matrix.
function Doors.toWorld(matrix,x,y,z)
    z = z or 0
    return matrix[4][1] + matrix[1][1]*x + matrix[2][1]*y + matrix[3][1]*z,
        matrix[4][2] + matrix[1][2]*x + matrix[2][2]*y + matrix[3][2]*z,
        matrix[4][3] + matrix[1][3]*x + matrix[2][3]*y + matrix[3][3]*z
end

-- Heading (GTA degrees) of the vehicle's forward axis; the actor keeps facing the way the car points.
function Doors.heading(matrix)
    return (-math.deg((math.atan2 or math.atan)(matrix[2][1],matrix[2][2])))%360
end

-- Approach the passenger door from outside. Cross to the far side beyond
-- the nearest bumper, then turn back along the bodywork.
function Doors.approach(matrix,seat,x,y,rear,front,width)
    local dx,dy = x-matrix[4][1],y-matrix[4][2]
    local across = dx*matrix[1][1]+dy*matrix[1][2]
    local along = dx*matrix[2][1]+dy*matrix[2][2]
    local side = Doors.side(seat,"Automobile")
    local doorX,doorY = Doors.offset(seat,"Automobile",width)
    if across*side < width+0.12 then
        local endY = along > (front+rear)/2 and front+0.8 or rear-0.8
        if along > rear-0.45 and along < front+0.45 and across*side < -width*0.5 then
            doorX = -doorX
        end
        doorY = endY
    end
    return Doors.toWorld(matrix,doorX,doorY)
end
