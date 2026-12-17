-- Adapted from the supplied nametag/Tag.lua. Keep the compact artwork above
-- the head and suppress GTA's own name/health display after server restores.
local hidden = {}
local function hideNative(player)
    if isPlayerNametagShowing(player) then
        setPlayerNametagShowing(player,false)
        hidden[player] = true
    end
end

addEventHandler("onClientPlayerQuit",root,function() hidden[source]=nil end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    for player in pairs(hidden) do
        if isElement(player) and getElementAlpha(player)>0 then
            setPlayerNametagShowing(player,true)
        end
    end
end)

local function bar(x,y,percent,alpha,armour)
    local fill = math.max(0,math.min(100,percent))
    local color = armour and tocolor(255,255,255,alpha)
        or tocolor((100-fill)*2.55,fill*2.55,0,alpha)
    dxDrawRectangle(x-21,y,42,5,tocolor(0,0,0,alpha))
    dxDrawRectangle(x-20,y+1,fill*0.4,3,color)
end

local function drawTag(player,cx,cy,cz)
    local hx,hy,hz = getPedBonePosition(player,8)
    if not hx then return end
    local distance = getDistanceBetweenPoints3D(cx,cy,cz,hx,hy,hz)
    if distance>=70 then return end
    local x,y = getScreenFromWorldPosition(hx,hy,hz+0.3)
    if not x or not isLineOfSightClear(cx,cy,cz,hx,hy,hz,true,false,false) then return end

    local name = getPlayerName(player)
    local plain = name:gsub("#%x%x%x%x%x%x","")
    local left = x-dxGetTextWidth(plain,1,"default-bold")/2
    local top = y-12-dxGetFontHeight(1,"default-bold")
    dxDrawText(plain,left-1,top-1,x+150,y,tocolor(0,0,0),1,"default-bold")
    dxDrawText(name,left,top,x+150,y,tocolor(getPlayerNametagColor(player)),1,"default-bold",
        "left","top",false,false,false,true)
    local health = getElementHealth(player)
    if health<=0 then return end
    local maximum = DyomOptions and DyomOptions.healthLimit(player)
        or 100+math.max(0,(getPedStat(player,24)-569)/4.31)
    bar(x,y-6,health*100/maximum,255-distance,false)
    local armour = getPedArmor(player)
    if armour>0 then bar(x,y-12,armour,255-distance,true) end
end

addEventHandler("onClientRender",root,function()
    local interior,dimension = getElementInterior(localPlayer),getElementDimension(localPlayer)
    -- If the original resource is running, let it own the drawing.
    local external = DyomOptions and getResourceFromName("nametag")
    local draw = not external and not dyomCutsceneActive and not (DyomReplay and DyomReplay.playing)
    local cx,cy,cz = getCameraMatrix()
    for _,player in ipairs(getElementsByType("player",root,true)) do
        if player~=localPlayer then
            hideNative(player)
            if draw and getElementAlpha(player)>0 and getElementInterior(player)==interior
                and getElementDimension(player)==dimension then
                drawTag(player,cx,cy,cz)
            end
        end
    end
end)
