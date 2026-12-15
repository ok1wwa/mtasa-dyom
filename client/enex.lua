-- Resolve the floor only after the doorway has streamed in. The map contains
-- both floor and player-origin Z values. Keep the server's warp coordinates.
local sw, sh = guiGetScreenSize()
local current, label, alpha, lastTick, retryAt = nil, nil, 0, 0, 0
local aligned = setmetatable({}, {__mode="k"})

local function inside(marker)
    return isElement(marker) and getElementDimension(marker) == getElementDimension(localPlayer)
        and getElementInterior(marker) == getElementInterior(localPlayer) and isElementWithinMarker(localPlayer, marker)
end

-- MarkerHit can be missed when the dimension/interior changes around the player.
setTimer(function()
    local px,py,pz = getElementPosition(localPlayer)
    local best, range = nil, math.huge
    for _,m in ipairs(getElementsByType("marker",resourceRoot,true)) do
        if getElementDimension(m)==getElementDimension(localPlayer) and getElementInterior(m)==getElementInterior(localPlayer)
            and getElementData(m,"dyom:enex") then
            local x,y,z = getElementPosition(m)
            local d = (x-px)^2+(y-py)^2
            if d<30^2 and math.abs(pz-z)<5 then
                if not aligned[m] then
                    local hit,_,_,floor = processLineOfSight(x,y,z+1,x,y,z-2.5,true,false,false,true,false)
                    if hit and setElementPosition(m,x,y,floor+1.25) then aligned[m]=true end
                end
                if d<range and inside(m) then best,range=m,d end
            end
        end
    end
    current=best
end,200,0)

local function usable()
    return current and not (dyomInputUses and dyomInputUses("e")) and inside(current) and not isPedInVehicle(localPlayer) and not isPedDead(localPlayer)
        and not dyomCutsceneActive and not isCursorShowing() and not isMTAWindowActive() and not guiGetInputEnabled()
        and getTickCount()>=retryAt
end

addEventHandler("onClientKey", root, function(key, down)
    if key ~= "e" or not down or not usable() then return end
    cancelEvent()
    retryAt = getTickCount()+900
    triggerServerEvent("dyom:enexUse", resourceRoot, current)
end, true, "high+2")

addEventHandler("onClientRender", root, function()
    local now = getTickCount()
    local dt = math.min(60,now-lastTick)
    lastTick = now
    if usable() then
        label = getElementData(current,"dyom:enex")=="exit" and "Press E to Leave" or "Press E to Enter"
        alpha = math.min(1,alpha+dt/180)
    else
        alpha = math.max(0,alpha-dt/140)
    end
    if alpha<=0 or not label then return end
    local scale = math.max(1,math.min(1.6,sh/800))
    local w,h = 170*scale,36*scale
    local x,y = (sw-w)/2,sh*0.72+6*(1-alpha)
    dxDrawRectangle(x,y,w,h,tocolor(13,19,29,210*alpha))
    dxDrawRectangle(x,y,3*scale,h,tocolor(255,215,65,255*alpha))
    dxDrawText(label,x,y,x+w,y+h,tocolor(255,236,163,255*alpha),scale,"default-bold","center","center")
end)
