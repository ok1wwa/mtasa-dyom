-- Client effects used by the server's objective runner.
local active, photo, tail
local sw,sh = guiGetScreenSize()
local dialogue
local personalPickups = {}

local function removePersonalPickup(shape)
    local pickup = personalPickups[shape]
    if isElement(pickup) then destroyElement(pickup) end
    personalPickups[shape] = nil
end

local function clearPersonalPickups()
    for shape in pairs(personalPickups) do removePersonalPickup(shape) end
end

addEvent("dyom:personalPickup",true)
addEventHandler("dyom:personalPickup",resourceRoot,function(shape,visible,kind,amount,rot)
    if not isElement(shape) then return end
    removePersonalPickup(shape)
    if not visible then return end
    local model = kind == 2 and getOriginalWeaponProperty(amount,"std","model")
        or (kind == 0 and 1240 or kind == 1 and 1242 or kind == 3 and amount)
    local x,y,z = getElementPosition(shape)
    local pickup = createPickup(x,y,z,3,model or 1274)
    if not pickup then return end
    setElementDimension(pickup,getElementDimension(shape))
    setElementInterior(pickup,getElementInterior(shape))
    setElementRotation(pickup,0,0,rot or 0)
    personalPickups[shape] = pickup
end)
addEventHandler("onClientElementDestroy",resourceRoot,function()
    if personalPickups[source] then removePersonalPickup(source) end
end)
addEvent("dyom:actorDialogue",true)
addEventHandler("dyom:actorDialogue",resourceRoot,function(actor,text,seconds)
    dialogue = {actor=actor,text=text,untilTick=getTickCount()+seconds*1000}
end)
local bullets = {}
for weapon=22,34 do bullets[weapon] = true end
bullets[38] = true
local explosive = {[16]=true,[35]=true,[36]=true,[39]=true,[51]=true}

addEventHandler("dyom:started",resourceRoot,function()
    clearPersonalPickups()
    active,photo,tail = true,nil,nil
end)

addEventHandler("dyom:objective",resourceRoot,function()
    tail,photo = nil,nil
end)

local function clear()
    clearPersonalPickups()
    active,photo,tail = nil,nil,nil
end
addEventHandler("dyom:ended",resourceRoot,clear)
addEventHandler("dyom:banner",resourceRoot,clear)

addEvent("dyom:tail",true)
addEventHandler("dyom:tail",resourceRoot,function(suspicion,progress,message)
    tail = {suspicion/100,progress,message}
end)

-- Photograph objective: no camera is handed out. Every player of the mission can take the
-- picture with the photo key while the vehicle is in the middle of the screen.
local PHOTO_KEY = "p"
local flashUntil = 0
addEvent("dyom:photoTarget",true)
addEventHandler("dyom:photoTarget",resourceRoot,function(vehicle,stage,maximum)
    photo = {vehicle=vehicle,stage=stage,maximum=tonumber(maximum) or 35}
end)

-- the element in the centre of the screen, if it is the photo target (or someone in it)
local function photoAim()
    if not photo or not isElement(photo.vehicle) then return end
    local x,y,z = getCameraMatrix()
    local tx,ty,tz = getWorldFromScreenPosition(sw/2,sh/2,photo.maximum+40)
    if not tx then return end
    local collided,_,_,_,element = processLineOfSight(x,y,z,tx,ty,tz,true,true,true,true,false,false,false,false,localPlayer)
    if not collided or not element then return end
    if element ~= photo.vehicle and not (getElementType(element) == "ped" and getPedOccupiedVehicle(element) == photo.vehicle) then return end
    local px,py,pz = getElementPosition(localPlayer)
    local vx,vy,vz = getElementPosition(photo.vehicle)
    return true,getDistanceBetweenPoints3D(px,py,pz,vx,vy,vz) <= photo.maximum
end

local function takePhoto()
    if not photo or getElementData(localPlayer,"dyom:incapacitated") then return end
    flashUntil = getTickCount()+220
    local aimed,inRange = photoAim()
    if aimed and inRange then
        triggerServerEvent("dyom:photographed",resourceRoot,photo.vehicle,photo.stage)
    elseif aimed then
        outputChatBox("Too far away for a usable photo - get closer.",255,200,80)
    end
end

addEventHandler("onClientKey",root,function(key,down)
    if key ~= PHOTO_KEY or not down or not photo or isMTAWindowActive() or guiGetInputEnabled() or isCursorShowing() then return end
    takePhoto()
end)

-- a camera the player owns still works as well
addEventHandler("onClientPlayerWeaponFire",localPlayer,function(weapon)
    if weapon == 43 and photo then
        local aimed,inRange = photoAim()
        if aimed and inRange then triggerServerEvent("dyom:photographed",resourceRoot,photo.vehicle,photo.stage) end
    end
end)

addEventHandler("onClientRender",root,function()
    if not photo or not isElement(photo.vehicle) or dyomCutsceneActive then return end
    local aimed,inRange = photoAim()
    local size = math.floor(sh*0.12)
    local x,y = sw/2-size,sh/2-size*0.7
    local w,h = size*2,size*1.4
    local color = aimed and (inRange and tocolor(110,230,120,230) or tocolor(255,200,80,230)) or tocolor(240,240,240,170)
    local c = math.floor(size*0.25)
    for _,corner in ipairs({{x,y,1,1},{x+w,y,-1,1},{x,y+h,1,-1},{x+w,y+h,-1,-1}}) do
        local cx,cy,dx,dy = corner[1],corner[2],corner[3],corner[4]
        dxDrawLine(cx,cy,cx+c*dx,cy,color,2)
        dxDrawLine(cx,cy,cx,cy+c*dy,color,2)
    end
    local label = aimed and (inRange and "Press P to take the photo" or "Too far - get closer") or "Aim at the vehicle and press P"
    dxDrawText(label,0,y+h+8,sw,y+h+30,color,1,"default-bold","center","top")
    local now = getTickCount()
    if now < flashUntil then
        dxDrawRectangle(0,0,sw,sh,tocolor(255,255,255,math.floor(200*(flashUntil-now)/220)))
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
                local sx,sy = getScreenFromWorldPosition(x,y,z+2)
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
                local sx,sy = getScreenFromWorldPosition(x,y,z+1.05)
                if sx then
                    dxDrawText(data[1],sx-65,sy-19,sx+65,sy,tocolor(245,243,210),DyomTextScale or 1,
                        "default-bold","center","bottom",true)
                    bar(sx-28,sy+1,56,5,getElementHealth(ped)/data[2],145,194,88)
                end
            end
        end
    end
end)

