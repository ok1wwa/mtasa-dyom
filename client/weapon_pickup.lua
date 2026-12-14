-- Weapon pick-ups in missions are taken with TAB (server.lua offerWeapon): walking onto one shows a hint
-- instead of switching the player's weapon in the middle of a fight.
local sw,sh = guiGetScreenSize()
local near = {}   -- [pickup or col shape] = {weapon=id, x,y,z (where the hint was given)}
local REACH = 2.2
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
            local d = getDistanceBetweenPoints3D(px,py,pz,x,y,z)
            if d > REACH + 3 then near[element] = nil
            elseif d <= REACH and (not bestDistance or d < bestDistance) then best,bestDistance = element,d end
        end
    end
    return best
end

bindKey("tab","down",function()
    if isMTAWindowActive() or isCursorShowing() then return end
    local element = closest()
    if element then
        triggerServerEvent("dyom:takeWeapon",resourceRoot,element)
        near[element] = nil
    end
end)

addEventHandler("onClientRender",root,function()
    if not next(near) then return end
    local element = closest()
    if not element then return end
    local weapon = near[element].weapon
    local name = getWeaponNameFromID(weapon) or "weapon"
    local text = ("Press TAB to pick up the %s"):format(name)
    local scale = math.max(1,sh/900)
    local y = sh*0.78
    dxDrawText(text,1,y+1,sw+1,y+31,tocolor(0,0,0,220),scale,"default-bold","center","top")
    dxDrawText(text,0,y,sw,y+30,tocolor(255,255,255,235),scale,"default-bold","center","top")
end)

addEventHandler("dyom:ended",resourceRoot,function() near = {} end)
