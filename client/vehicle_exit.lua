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

-- GTA's door clips run in place. Move the syncing actor relative to the
-- assigned door until the server confirms the seat or cancels the entry.
local entries = {}
local function release(ped,entry,abort)
    entries[ped] = nil
    if abort and entry.outside and isElement(ped) and isElementSyncer(ped) and isElementStreamedIn(ped)
        and not getPedOccupiedVehicle(ped) and not isPedDead(ped) then
        local x,y,z = getElementPosition(ped)
        local pos = entry.outside
        if (x-pos[1])^2+(y-pos[2])^2+(z-pos[3])^2 < 2.5^2 then
            setElementPosition(ped,pos[1],pos[2],pos[3],false)
        end
    end
    if entry.restore and isElement(ped) and isElement(entry.car) then
        setElementCollidableWith(ped,entry.car,true)
    end
end

local function moving(car)
    local vx,vy,vz = getElementVelocity(car)
    return vx*vx+vy*vy+vz*vz > 0.045^2
end

local function trackEntry(ped)
    local board = getElementData(ped,"dyom:board") or getElementData(ped,"dyom:followBoard")
    local clip = getElementData(ped,"dyom:anim")
    if type(board)~="table" or type(board.seat)~="number" or not clip or clip.b~="ped" or not isElement(board.vehicle)
        or not isElementStreamedIn(ped) or not isElementSyncer(ped) then return end
    local side = board.seat%2==0 and "LHS" or "RHS"
    local entering = clip.a=="CAR_getin_"..side
    if not entering and clip.a~="CAR_open_"..side then return end
    local car = board.vehicle
    local previous = entries[ped]
    if previous then release(ped,previous) end
    local width,along = measure(car,board.seat,"Automobile")
    local row = Doors.along(board.seat,"Automobile")
    local x,y,z = getElementPosition(ped)
    local m = getElementMatrix(car)
    if not m then return end
    local restore = isElementCollidableWith(ped,car)
    if restore then setElementCollidableWith(ped,car,false) end
    entries[ped] = {
        car=car, seat=board.seat, serial=clip.n, start=getTickCount(), duration=clip.t,
        entering=entering, restore=restore, x=x, y=y, z=z, height=z-m[4][3],
        width=math.max(0.7,math.min(1.55,width)), along=math.max(row-0.4,math.min(row+0.4,along or row))
    }
end

addEventHandler("onClientElementDataChange",resourceRoot,function(key)
    if key=="dyom:anim" then trackEntry(source) end
end)

local function smooth(t)
    t = math.max(0,math.min(1,t))
    return t*t*(3-2*t)
end

addEventHandler("onClientPreRender",root,function()
    local now = getTickCount()
    for ped,e in pairs(entries) do
        local clip = isElement(ped) and getElementData(ped,"dyom:anim")
        local m = isElement(e.car) and getElementMatrix(e.car)
        if not clip or clip.n~=e.serial or not m or moving(e.car) or not isElementSyncer(ped)
            or not isElementStreamedIn(ped) or isPedDead(ped) or getPedOccupiedVehicle(ped) then
            release(ped,e,true)
        else
            local t = (now-e.start)/e.duration
            local align = smooth(t*4)
            local sit = e.entering and smooth((t-0.18)/0.82) or 0
            if sit>0 and not e.outside then
                e.outside = {Doors.toWorld(m,Doors.side(e.seat,"Automobile")*(e.width+Doors.gap),e.along,e.height)}
            end
            local lateral = e.width + Doors.gap - (Doors.gap + e.width*0.52)*sit
            local x,y,z = Doors.toWorld(m,Doors.side(e.seat,"Automobile")*lateral,e.along,e.height-0.22*sit)
            setElementRotation(ped,0,0,Doors.heading(m),"default",true)
            setElementPosition(ped,e.x+(x-e.x)*align,e.y+(y-e.y)*align,e.z+(z-e.z)*align,false)
        end
    end
end)

addEventHandler("onClientResourceStop",resourceRoot,function()
    for ped,e in pairs(entries) do release(ped,e,true) end
end)
