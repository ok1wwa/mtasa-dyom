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

-- GTA mirrors the passenger seat dummy for the left side.
local function seatPosition(vehicle,seat,width,along)
    if getVehicleDummyPosition then
        local x,y = getVehicleDummyPosition(vehicle,seat<2 and "seat_front" or "seat_rear")
        if x and math.abs(x)>0.15 and math.abs(x)<width and math.abs(y-along)<0.9 then
            return math.abs(x),y
        end
    end
    return width*0.48,along
end

local function clearOfPlayers(vehicle,x,y,z)
    for _,player in ipairs(getElementsByType("player",root,true)) do
        if not getPedOccupiedVehicle(player) and getElementDimension(player)==getElementDimension(vehicle)
            and getElementInterior(player)==getElementInterior(vehicle) then
            local px,py,pz = getElementPosition(player)
            if math.abs(pz-z)<1.5 and (px-x)^2+(py-y)^2<1.05^2 then return false end
        end
    end
    return true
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
    local first,clearPath
    for _,x in ipairs({rightX,-rightX}) do
        local wx,wy,wz = Doors.toWorld(matrix,x,along,0.4)
        first = first or {wx,wy,wz}
        -- Step away from the adjacent row before trying the opposite side.
        local direction = seat>=2 and -1 or 1
        for _,shift in ipairs(kind=="Automobile" and {0,0.35,0.7} or {0}) do
            local tx,ty,tz = Doors.toWorld(matrix,x,along+direction*shift,0.4)
            if reachable(vehicle,fromX,fromY,fromZ,tx,ty,tz) then
                clearPath = clearPath or {tx,ty,tz}
                if kind~="Automobile" or clearOfPlayers(vehicle,tx,ty,tz) then
                    return tx,ty,grounded(tx,ty,tz),Doors.heading(matrix)
                end
            end
        end
    end
    -- both doors blocked: still use the seat's own door, as GTA does when it squeezes an actor out
    first = clearPath or first
    return first[1],first[2],grounded(first[1],first[2],first[3]),Doors.heading(matrix)
end

addEvent("dyom:doorSpot",true)
addEventHandler("dyom:doorSpot",resourceRoot,function(ped,vehicle,seat)
    -- an unstreamed vehicle has no collision around it: let the server use its own estimate
    if not isElement(ped) or not isElement(vehicle) or not isElementStreamedIn(vehicle) then return end
    local x,y,z,rotation = DyomDoors.spot(vehicle,tonumber(seat) or 0)
    if x then triggerServerEvent("dyom:doorSpot",resourceRoot,ped,x,y,z,rotation) end
end)

-- Move the syncing actor relative to the
-- assigned door until the server confirms the seat or cancels the entry.
local entries,poses = {},{}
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

local function trackDoorAnimation(ped,poseOnly)
    local board = getElementData(ped,"dyom:board") or getElementData(ped,"dyom:followBoard")
    local clip = getElementData(ped,"dyom:anim")
    if not clip or clip.b~="ped" or not isElementStreamedIn(ped) then return end
    if clip.exitOffset then
        -- A late viewer sees the current exit spot without restarting the slide.
        local pose = {serial=clip.n,start=not poseOnly and getTickCount() or nil}
        poses[ped] = pose
        local offset = clip.exitOffset
        if pose.start and isElement(offset.car) then
            local m = getElementMatrix(offset.car)
            if m then
                local width,along = measure(offset.car,offset.seat,"Automobile")
                local sx,sy = seatPosition(offset.car,offset.seat,width,along or Doors.along(offset.seat,"Automobile"))
                pose.sx,pose.sy = Doors.toWorld(m,sx*offset.side,sy)
            end
        end
        return
    end
    if type(board)~="table" or type(board.seat)~="number" or not isElement(board.vehicle) then return end
    local side = board.seat%2==0 and "LHS" or "RHS"
    local entering = clip.a=="CAR_getin_"..side
    if not entering and clip.a~="CAR_open_"..side then return end
    -- Each viewer evaluates GTA's skeleton locally, including co-op guests.
    poses[ped] = {serial=clip.n}
    if poseOnly or not isElementSyncer(ped) then return end
    local car = board.vehicle
    local previous = entries[ped]
    if previous then release(ped,previous) end
    local width,along = measure(car,board.seat,"Automobile")
    local row = Doors.along(board.seat,"Automobile")
    local sx,sy = seatPosition(car,board.seat,width,along or row)
    local x,y,z = getElementPosition(ped)
    local m = getElementMatrix(car)
    if not m then return end
    local restore = isElementCollidableWith(ped,car)
    if restore then setElementCollidableWith(ped,car,false) end
    entries[ped] = {
        car=car, seat=board.seat, serial=clip.n, start=getTickCount(), duration=clip.t,
        entering=entering, restore=restore, x=x, y=y, z=z, height=z-m[4][3],
        sx=sx, sy=math.max(row-0.5,math.min(row+0.5,sy)),
        width=math.max(0.7,math.min(1.55,width)), along=math.max(row-0.4,math.min(row+0.4,along or row))
    }
end

addEventHandler("onClientElementDataChange",resourceRoot,function(key)
    if key=="dyom:anim" then
        poses[source] = nil
        trackDoorAnimation(source)
    end
end)

addEventHandler("onClientElementStreamIn",resourceRoot,function()
    if getElementType(source)=="ped" then trackDoorAnimation(source,true) end
end)

local function smooth(t)
    t = math.max(0,math.min(1,t))
    return t*t*(3-2*t)
end

-- CAR_getin can carry the skeleton forward through the windscreen even
-- with animation position updates disabled. Remove horizontal travel after
-- GTA evaluates the pose. Translate every joint equally to keep the bend,
-- hand reach and vertical motion, without changing the network position.
local joints={0,1,2,3,4,5,6,7,8,21,22,23,24,25,26,31,32,33,34,35,36,41,42,43,44,51,52,53,54,201,301,302}
local function alignPose(ped,pose,clip)
    local hx,hy,hz = getElementBonePosition(ped,1)
    if not hx then return end
    local x,y,z = getElementPosition(ped)
    if (x-hx)^2+(y-hy)^2>4 or math.abs(z-hz)>1.5 then return end
    if pose.start then
        local remaining = 1-smooth((getTickCount()-pose.start)/clip.t)
        local sx = pose.sx or x+clip.exitOffset[1]
        local sy = pose.sy or y+clip.exitOffset[2]
        x,y = x+(sx-x)*remaining,y+(sy-y)*remaining
    end
    local dx,dy = x-hx,y-hy
    local distance = math.sqrt(dx*dx+dy*dy)
    -- Leave a little natural sway. Reject stale poses after streaming.
    if distance<=0.06 then return end
    local scale = 1-0.06/distance
    for _,bone in ipairs(joints) do
        local bx,by,bz = getElementBonePosition(ped,bone)
        if bx then setElementBonePosition(ped,bone,bx+dx*scale,by+dy*scale,bz) end
    end
end

addEventHandler("onClientPedsProcessed",root,function()
    for ped,pose in pairs(poses) do
        local clip = isElement(ped) and getElementData(ped,"dyom:anim")
        if not clip or clip.n~=pose.serial or not isElementStreamedIn(ped) or isPedDead(ped) then
            poses[ped] = nil
        elseif getPedOccupiedVehicle(ped) then
            -- The animation packet can arrive before the vehicle removal.
            if clip.exitOffset then pose.start=getTickCount() else poses[ped]=nil end
        elseif getElementBonePosition and setElementBonePosition then
            alignPose(ped,pose,clip)
        end
    end
end)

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
            local lateral = e.width + Doors.gap - (Doors.gap + e.width-e.sx)*sit
            local along = e.along+(e.sy-e.along)*sit
            local x,y,z = Doors.toWorld(m,Doors.side(e.seat,"Automobile")*lateral,along,e.height-0.22*sit)
            setElementRotation(ped,0,0,Doors.heading(m),"default",true)
            setElementPosition(ped,e.x+(x-e.x)*align,e.y+(y-e.y)*align,e.z+(z-e.z)*align,false)
        end
    end
end)

addEventHandler("onClientResourceStop",resourceRoot,function()
    for ped,e in pairs(entries) do release(ped,e,true) end
end)
