-- Client effects used by the server's objective runner.
local active, photo, tail
local sw,sh = guiGetScreenSize()
local dialogue
local personalPickups = {}
function dyomVisitPersonalPickups(visit)
    for _,pickup in pairs(personalPickups) do
        -- Scaled models are already recorded as objects, including their scale.
        if isElement(pickup) and getElementType(pickup)=="pickup" then visit(pickup) end
    end
end

local function removePersonalPickup(shape)
    local pickup = personalPickups[shape]
    if isElement(pickup) then destroyElement(pickup) end
    personalPickups[shape] = nil
end

local function clearPersonalPickups()
    for shape in pairs(personalPickups) do removePersonalPickup(shape) end
end

-- Load the jetpack as a regular object so it does not depend on native
-- pickup streaming. Its collection zone stays on the server.
local spinningObjects = {}
function dyomCreatePickupVisual(model,x,y,z,scale,variant)
    local pickup
    local canUseNative = not variant and (scale or 1) == 1
    if model == 370 or not canUseNative then
        pickup = createObject(model or 1274,x,y,z)
        if pickup then
            setElementCollisionsEnabled(pickup,false)
            setElementFrozen(pickup,true)
            if variant then DyomMissionModels.pickup(pickup,variant) end
            setObjectScale(pickup,scale or 1)
            spinningObjects[pickup] = true
        end
    end
    if not pickup and canUseNative then
        pickup = createPickup(x,y,z,3,model or 1274)
    end
    return pickup
end

addEvent("dyom:personalPickup",true)
addEventHandler("dyom:personalPickup",resourceRoot,function(shape,visible,kind,amount,rot,scale,variant)
    if not isElement(shape) then return end
    removePersonalPickup(shape)
    if not visible then return end
    local model = kind == 2 and DyomOptions.weaponModel(amount)
        or (kind == 0 and 1240 or kind == 1 and 1242 or kind == 3 and amount)
    local x,y,z = getElementPosition(shape)
    local pickup = dyomCreatePickupVisual(model,x,y,z,scale,variant)
    if not pickup then return end
    setElementDimension(pickup,getElementDimension(shape))
    setElementInterior(pickup,getElementInterior(shape))
    setElementRotation(pickup,0,0,rot or 0)
    personalPickups[shape] = pickup
end)
addEventHandler("onClientElementDestroy",resourceRoot,function()
    spinningObjects[source] = nil
    if personalPickups[source] then removePersonalPickup(source) end
end)
addEvent("dyom:actorDialogue",true)
addEventHandler("dyom:actorDialogue",resourceRoot,function(actor,text,seconds,translations)
    text = DyomMissionAssets.translate(text,translations)
    dialogue = {actor=actor,text=text,untilTick=getTickCount()+seconds*1000}
end)
local bullets = {}
for weapon=22,34 do bullets[weapon] = true end
bullets[38] = true
local explosive = {[16]=true,[35]=true,[36]=true,[39]=true,[51]=true}

addEventHandler("dyom:started",resourceRoot,function()
    clearPersonalPickups()
    active,photo,tail,dialogue = true,nil,nil,nil
end)

addEventHandler("dyom:objective",resourceRoot,function()
    tail,photo,dialogue = nil,nil,nil
end)

local function clear()
    clearPersonalPickups()
    active,photo,tail,dialogue = nil,nil,nil,nil
end
addEventHandler("dyom:ended",resourceRoot,clear)
addEventHandler("dyom:banner",resourceRoot,clear)

addEvent("dyom:tail",true)
addEventHandler("dyom:tail",resourceRoot,function(suspicion,progress,message)
    tail = {suspicion/100,progress,message}
end)

-- Photograph objective: the objective does not hand out a camera. Every player of the mission who has a
-- camera (from a pick-up, the start weapons...) can take the picture with it.
addEvent("dyom:photoTarget",true)
addEventHandler("dyom:photoTarget",resourceRoot,function(target,stage,maximum)
    if not isElement(target) then return end
    local actor = getElementType(target) == "ped"
    photo = {target=target,actor=actor,stage=stage,maximum=tonumber(maximum) or 35}
    if actor then
        outputChatBox("Use a camera to photograph the marked actor after death.",255,200,80)
    elseif getPedWeapon(localPlayer,9) ~= 43 then
        outputChatBox("Photograph the vehicle with a camera.",255,200,80)
    end
end)

-- Dead peds can be missed by the camera ray. Check visible points along
-- the actual pose, since a prone actor's origin may be above the body.
local function bodyInFrame(actor,x,y,z)
    for _,bone in ipairs({8,3,1,42,52}) do
        local bx,by,bz = getPedBonePosition(actor,bone)
        if bx then
            local sx,sy = getScreenFromWorldPosition(bx,by,bz)
            if sx and math.abs(sx-sw/2)<=sw*0.06 and math.abs(sy-sh/2)<=sh*0.06 then
                local blocked,_,_,_,hit = processLineOfSight(x,y,z,bx,by,bz,true,true,true,true,false,false,false,false,localPlayer)
                if not blocked or hit==actor then return true end
            end
        end
    end
end

local function photoAim()
    if not photo or not isElement(photo.target) then return end
    local target = photo.target
    if photo.actor and (not isElementStreamedIn(target) or not isPedDead(target)) then return end
    local x,y,z = getCameraMatrix()
    local tx,ty,tz = getWorldFromScreenPosition(sw/2,sh/2,photo.maximum+40)
    if not tx then return end
    local collided,_,_,_,element = processLineOfSight(x,y,z,tx,ty,tz,true,true,true,true,false,false,false,false,localPlayer)
    if photo.actor then
        if element~=target and not bodyInFrame(target,x,y,z) then return end
    elseif not collided or not element or (element~=target and not
        (getElementType(element)=="ped" and getPedOccupiedVehicle(element)==target)) then return end
    local px,py,pz = getElementPosition(localPlayer)
    local vx,vy,vz = getElementPosition(target)
    return true,getDistanceBetweenPoints3D(px,py,pz,vx,vy,vz) <= photo.maximum
end

addEventHandler("onClientPlayerWeaponFire",localPlayer,function(weapon)
    if weapon ~= 43 or not photo then return end
    local aimed,inRange = photoAim()
    if aimed and inRange then
        triggerServerEvent("dyom:photographed",resourceRoot,photo.target,photo.stage)
    elseif aimed then
        outputChatBox("Too far away for a usable photo - get closer.",255,200,80)
    end
end)

addEventHandler("onClientVehicleDamage",resourceRoot,function(_,weapon,_,_,_,_,tyre)
    local protection = getElementData(source,"dyom:protection")
    if type(protection) ~= "table" then return end
    if protection[4] or (protection[1] and bullets[weapon]) or (protection[2] and explosive[weapon]) then
        cancelEvent()
    end
    if (protection[3] or protection[4]) and type(tyre) == "number" and tyre >= 0 and tyre <= 3 then
        cancelEvent()
        local vehicle,wheel = source,tyre+1
        setTimer(function()
            if not isElement(vehicle) or isVehicleBlown(vehicle) then return end
            local states = {-1,-1,-1,-1}
            states[wheel] = 0
            setVehicleWheelStates(vehicle,unpack(states))
        end,50,1)
    end
end)

local function bar(x,y,w,h,progress,r,g,b)
    dxDrawRectangle(x-1,y-1,w+2,h+2,tocolor(8,10,9,220))
    dxDrawRectangle(x,y,w*math.max(0,math.min(1,progress)),h,tocolor(r,g,b,240))
end

dyomHudProviders = dyomHudProviders or {}
dyomHudProviders[#dyomHudProviders+1] = function()
    if not active or not tail then return nil end
    return {{text="Spook-o-meter   /   " .. tail[3],color=tocolor(255,230,135),bar={tail[1],236,77,64}},
        {text="",bar={tail[2],135,198,91}}}
end

addEventHandler("onClientRender",root,function()
    if next(spinningObjects) then
        local angle = (getTickCount()%2048)*360/2048
        for pickup in pairs(spinningObjects) do
            if isElement(pickup) then setElementRotation(pickup,0,0,angle) end
        end
    end
    if not active then dialogue = nil; return end
    local px,py,pz = getElementPosition(localPlayer)
    local interior,dim = getElementInterior(localPlayer),getElementDimension(localPlayer)
    if dialogue and isElement(dialogue.actor) and getTickCount() < dialogue.untilTick
        and getElementDimension(dialogue.actor) == dim and getElementInterior(dialogue.actor) == interior then
        local x,y,z = getElementPosition(dialogue.actor)
        local sx,sy = getScreenFromWorldPosition(x,y,z+1.05)
        if sx then
            local bottom = sy - 26
            dxDrawRectangle(sx-125,bottom-39,250,42,tocolor(15,13,22,220))
            dxDrawText(dialogue.text,sx-120,bottom-37,sx+120,bottom,tocolor(255,255,255),DyomTextScale or 1,
                "default-bold","center","center",true,true)
        end
    end
    local wave = math.sin(getTickCount()*math.pi*2/2400)*0.22
    for _,marker in ipairs(getElementsByType("marker",resourceRoot,true)) do
        local offset = getElementData(marker,"dyom:arrowOffset")
        if type(offset) == "number" and isElementAttached(marker) then
            setElementAttachedOffsets(marker,0,0,offset+wave)
        end
    end
    for _, vehicle in ipairs(getElementsByType("vehicle",resourceRoot,true)) do
        local data = getElementData(vehicle,"dyom:healthbar")
        if type(data) == "table" and getElementInterior(vehicle) == interior and getElementDimension(vehicle) == dim then
            local x,y,z = getElementPosition(vehicle)
            if getDistanceBetweenPoints3D(x,y,z,px,py,pz) <= 45 then
                local _,_,_,_,_,maxZ = getElementBoundingBox(vehicle)
                local offset = math.max(0.5,math.min(4.5,(maxZ or 0.8)+0.25))
                local sx,sy = getScreenFromWorldPosition(x,y,z+offset)
                if sx then
                    dxDrawText(data[1],sx-65,sy-19,sx+65,sy,tocolor(245,243,210),DyomTextScale or 1,
                        "default-bold","center","bottom",true)
                    bar(sx-35,sy+1,70,6,math.max(0,getElementHealth(vehicle)-250)/(data[2]-250),110,185,235)
                end
            end
        end
    end
    for _, ped in ipairs(getElementsByType("ped",resourceRoot,true)) do
        local data = getElementData(ped,"dyom:healthbar")
        if type(data) == "table" and not isPedDead(ped) and getElementInterior(ped) == interior
            and getElementDimension(ped) == dim then
            local x,y,z = getElementPosition(ped)
            if getDistanceBetweenPoints3D(x,y,z,px,py,pz) <= 35 then
                local hx,hy,hz = getPedBonePosition(ped,8)
                local sx,sy = getScreenFromWorldPosition(hx or x,hy or y,(hz or (z+0.75))+0.32)
                if sx then
                    dxDrawText(data[1],sx-65,sy-19,sx+65,sy,tocolor(245,243,210),DyomTextScale or 1,
                        "default-bold","center","bottom",true)
                    bar(sx-28,sy+1,56,5,getElementHealth(ped)/data[2],145,194,88)
                end
            end
        end
    end
end)

