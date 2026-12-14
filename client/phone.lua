-- Use the replicated clip for co-op spectators and late stream-ins too.
local phones = {}
local clips = {phone_in=true, phone_talk=true, phone_out=true}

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
            local x,y,z = getPedBonePosition(player,24)
            if x then
                setElementPosition(phone,x,y,z)
                setElementRotation(phone,0,0,getPedRotation(player))
            end
            setElementAlpha(phone,x and not moving and getElementAlpha(player) or 0)
        end
    end
end)
