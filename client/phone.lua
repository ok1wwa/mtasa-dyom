-- Use the replicated clip for co-op spectators and late stream-ins too.
local phones = {}
local clips = {phone_in=true, phone_talk=true, phone_out=true}

-- Model 330 includes a long antenna. Centre the grip on the casing and
-- compensate for the model origin after rotating it into the hand.
local gripX,gripY,gripZ
local tilt = math.rad(-22)
local function placePhone(player,phone)
    local x,y,z = getPedBonePosition(player,24)
    local fx,fy,fz = getPedBonePosition(player,25)
    local body = getElementMatrix(player)
    if not x or not fx or not body then return false end
    x,y,z = x+(fx-x)*0.6,y+(fy-y)*0.6,z+(fz-z)*0.6

    -- Face inwards while lifting the hand. Near the ear, follow the head
    -- without letting the handset flip when the wrist crosses the body.
    local nx,ny = -body[1][1],-body[1][2]
    local hx,hy,hz = getPedBonePosition(player,8)
    if hx then
        local dx,dy,dz = hx-x,hy-y,hz-z
        local distance = math.sqrt(dx*dx+dy*dy+dz*dz)
        local weight = math.max(0,math.min(1,(0.32-distance)/0.14))
        if dx*nx+dy*ny > 0.04 then
            nx,ny = nx+weight*dx/0.15,ny+weight*dy/0.15
        end
    end
    local yaw = math.atan2(-nx,ny)
    if not gripX then
        local x0,y0,z0,x1,y1,z1 = getElementBoundingBox(phone)
        if not x0 then return false end
        gripX,gripY,gripZ = (x0+x1)/2,(y0+y1)/2,z0+(z1-z0)*0.31
    end
    -- ZYX rotation. Place the handset 3 cm inside the palm, toward the ear.
    local a = gripX*math.cos(tilt)+gripZ*math.sin(tilt)
    local b = gripY-0.03
    local c = gripZ*math.cos(tilt)-gripX*math.sin(tilt)
    setElementRotation(phone,0,math.deg(tilt),math.deg(yaw),"ZYX")
    setElementPosition(phone,x-a*math.cos(yaw)+b*math.sin(yaw),y-a*math.sin(yaw)-b*math.cos(yaw),z-c)
    return true
end

local function removePhone(player)
    local phone = phones[player]
    phones[player] = nil
    if isElement(phone) then destroyElement(phone) end
end

local function refresh(player)
    local clip = getElementData(player,"dyom:anim")
    if type(clip) ~= "table" or clip.b ~= "ped" or not clips[clip.a] then
        return removePhone(player)
    end
    if phones[player] or not isElementStreamedIn(player) then return end
    local phone = createObject(330,getElementPosition(player))
    if not phone then return end
    setElementAlpha(phone,0)
    setElementCollisionsEnabled(phone,false)
    setElementInterior(phone,getElementInterior(player))
    setElementDimension(phone,getElementDimension(player))
    phones[player] = phone
end

addEventHandler("onClientElementDataChange",root,function(key)
    if key == "dyom:anim" and getElementType(source) == "player" then refresh(source) end
end)
addEventHandler("onClientElementStreamIn",root,function()
    if getElementType(source) == "player" then refresh(source) end
end)
for _,event in ipairs({"onClientElementStreamOut","onClientPlayerQuit","onClientPlayerWasted"}) do
    addEventHandler(event,root,function() if phones[source] then removePhone(source) end end)
end

addEventHandler("onClientPedsProcessed",root,function()
    for player,phone in pairs(phones) do
        local clip = getElementData(player,"dyom:anim")
        local _,anim = getPedAnimation(player)
        local moving = isPedInVehicle(player) or not isPedOnGround(player)
        -- Waiting for velocity deadlocks a full-body animation. Release on input.
        if clip.i and (moving or getPedControlState(player,"forwards") or getPedControlState(player,"backwards")
            or getPedControlState(player,"left") or getPedControlState(player,"right")) then
            if anim and clips[anim:lower()] then setPedAnimation(player) end
            setElementAlpha(phone,0)
        else
            if clip.i and clip.a == "phone_talk" and not anim then
                setPedAnimation(player,"ped","phone_talk",-1,true,false,true,false)
            end
            local visible = not moving and placePhone(player,phone)
            setElementAlpha(phone,visible and getElementAlpha(player) or 0)
        end
    end
end)
