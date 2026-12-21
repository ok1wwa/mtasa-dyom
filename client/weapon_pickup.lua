-- Weapon pick-ups in missions are taken with TAB (server.lua offerWeapon): walking onto one shows a hint
-- instead of switching the player's weapon in the middle of a fight.
local _,sh = guiGetScreenSize()
local scale = math.max(1,sh/900)
local yellow = tocolor(255,215,95)
local white = tocolor(248,246,236)
local shadow = tocolor(0,0,0,215)
local near = {}   -- [pickup or col shape] = {weapon=id, x,y,z (where the hint was given)}
local REACH = 2.2
local lightTexture, lightTick
addEvent("dyom:ended",true)

addEvent("dyom:weaponNear",true)
addEventHandler("dyom:weaponNear",resourceRoot,function(element,weapon)
    if not isElement(element) then return end
    local x,y,z = getElementPosition(element)
    near[element] = {weapon=tonumber(weapon) or 0,x=x,y=y,z=z}
end)

-- the closest offered weapon within reach, or nil
local function closest()
    if isPedInVehicle(localPlayer) or isPedDead(localPlayer) then return nil end
    local px,py,pz = getElementPosition(localPlayer)
    local best,bestDistance
    for element,offer in pairs(near) do
        if not isElement(element) then
            near[element] = nil
        else
            local x,y,z = getElementPosition(element)
            if x == 0 and y == 0 then x,y,z = offer.x,offer.y,offer.z end
            offer.x,offer.y,offer.z = x,y,z
            local d = getDistanceBetweenPoints3D(px,py,pz,x,y,z)
            if d > REACH + 3 then near[element] = nil
            elseif d <= REACH and (not bestDistance or d < bestDistance) then best,bestDistance = element,d end
        end
    end
    return best
end

addEventHandler("onClientKey",root,function(key,down)
    if key ~= "tab" or not down then return end
    if isMTAWindowActive() or isCursorShowing() then return end
    local element = closest()
    if element then
        cancelEvent()
        triggerServerEvent("dyom:takeWeapon",resourceRoot,element)
        near[element] = nil
    end
end)

-- Use the trunk light facing the camera, centred on the floating weapon.
local function drawLights(target)
    local now = getTickCount()
    local elapsed = now - (lightTick or now)
    lightTick = now
    for element,offer in pairs(near) do
        local brightness = offer.brightness or 0
        if element == target then
            brightness = math.min(1,brightness + elapsed/75)
        else
            brightness = math.max(0,brightness - elapsed/30)
        end
        offer.brightness = brightness
        if brightness > 0 and isElement(element) then
            if lightTexture == nil then lightTexture = dxCreateTexture("client/ui/trunk-light.png","argb",false,"clamp") end
            if not lightTexture then return end
            local x,y,z = offer.x,offer.y,offer.z
            dxDrawMaterialLine3D(x,y,z+0.45,x,y,z-0.45,lightTexture,0.9,
                tocolor(255,215,95,math.floor(210*brightness)),"prefx")
        end
    end
end

local function drawLabel(text,x,y,color,size)
    dxDrawText(text,x+1,y+1,x+1,y+1,shadow,size,"default-bold","center","center")
    dxDrawText(text,x,y,x,y,color,size,"default-bold","center","center")
end

addEventHandler("onClientRender",root,function()
    if not next(near) then lightTick = nil; return end
    local element = closest()
    drawLights(element)
    if not element then return end
    local offer = near[element]
    local sx,sy = getScreenFromWorldPosition(offer.x,offer.y,offer.z+0.55)
    if not sx then return end
    local name = getWeaponNameFromID(offer.weapon) or "weapon"
    drawLabel("▼",sx,sy,yellow,1.3*scale)
    drawLabel(("Press TAB to pick up the %s"):format(name),sx,sy-22*scale,white,scale)
end)

addEventHandler("dyom:ended",resourceRoot,function() near = {} end)
