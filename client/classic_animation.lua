-- Classic menu: the animation under the cursor plays at once. The actor being edited does it when the author can
-- see him; otherwise a double with the same skin stands beside the author for as long as it is needed.
--
-- source: ped()          the placed actor (or the player at the start), if there is one
--         restore(ped)   gives the placed actor back the animation he has in the editor
--         skin()         model of the double
DyomClassicAnimation = {}
local A = DyomClassicAnimation
local MENU_EDGE = 0.35          -- the menu covers the left of the screen
local SIGHT = 25
local sw = guiGetScreenSize()
local now                       -- {source,block,clip,ped,double}

local function clear(x,y,z,tx,ty,tz)
    return isLineOfSightClear(x,y,z,tx,ty,tz,true,false,false,true,false)
end

local function inView(ped)
    if not isElement(ped) or not isElementStreamedIn(ped) or getPedOccupiedVehicle(ped) then return false end
    local x,y,z = getElementPosition(ped)
    local sx = getScreenFromWorldPosition(x,y,z,0,false)
    if not sx or sx < sw*MENU_EDGE then return false end
    local cx,cy,cz = getCameraMatrix()
    return getDistanceBetweenPoints3D(cx,cy,cz,x,y,z) <= SIGHT and clear(cx,cy,cz,x,y,z+0.5)
end

-- in front of the author and a little to the right, on the ground, facing the camera
local places = {{2.5,1.2},{1.5,1.6},{3.5,0.7},{0.3,1.8},{1.2,0.8}}
local function placeDouble(ped)
    local cx,cy,_,lx,ly = getCameraMatrix()
    local fx,fy = lx-cx,ly-cy
    local length = math.sqrt(fx*fx+fy*fy)
    if length < 0.001 then fx,fy = 0,1 else fx,fy = fx/length,fy/length end
    local px,py,pz = getElementPosition(localPlayer)
    local x,y
    for _,place in ipairs(places) do
        x,y = px+fx*place[1]+fy*place[2],py+fy*place[1]-fx*place[2]
        if clear(px,py,pz+0.5,x,y,pz+0.5) then break end
    end
    local hit,_,_,ground = processLineOfSight(x,y,pz+1,x,y,pz-5,true,false,false,true,false)
    setElementPosition(ped,x,y,hit and ground+1 or pz)
    setElementRotation(ped,0,0,-math.deg(math.atan2(cx-x,cy-y))%360,"default",true)
end

local function createDouble(source)
    local placed = source.ped and source.ped()
    local model = source.skin and source.skin() or isElement(placed) and getElementModel(placed) or 0
    local x,y,z = getElementPosition(localPlayer)
    local ped = createPed(model,x,y,z)
    if not ped then return end
    setElementInterior(ped,getElementInterior(localPlayer))
    setElementDimension(ped,getElementDimension(localPlayer))
    setElementFrozen(ped,true)
    setElementCollisionsEnabled(ped,false)
    if model == 0 then
        if isElement(placed) and getElementModel(placed) == 0 then
            for slot = 0,17 do
                local texture,clothes = getPedClothes(placed,slot)
                if texture then addPedClothes(ped,texture,clothes,slot) end
            end
        else DyomPlayerPreview.style(ped,DyomOptions.defaultCJ) end
    end
    DyomAssetPreview.lightPed(ped)
    return ped
end

local function release()
    if now.double then
        if isElement(now.ped) then destroyElement(now.ped) end
    elseif isElement(now.ped) and now.source.restore then now.source.restore(now.ped) end
    now.ped,now.double = nil,nil
end

function A.stop()
    if not now then return end
    release()
    now = nil
end

-- called every frame with the animation under the cursor ("" = none)
function A.play(source,block,clip)
    if now and now.source ~= source then A.stop() end
    now = now or {source=source}
    local same = now.block == block and now.clip == clip
    if same and (now.ped == nil and now.idle or isElement(now.ped)) then return end
    now.block,now.clip = block,clip
    local none = block == "" or clip == ""
    local placed = source.ped and source.ped()
    if not isElement(placed) then placed = nil end
    if none or inView(placed) then
        if now.ped ~= placed then release() end
        now.ped = placed
    elseif not now.double or not isElement(now.ped) then
        release()
        now.ped = createDouble(source)
        now.double = now.ped and true or nil
        if now.ped then placeDouble(now.ped) end
    elseif not inView(now.ped) then placeDouble(now.ped) end
    now.idle = now.ped == nil       -- nobody to show it on: do not try again every frame
    if now.ped then dyomPreviewActorAnimation(now.ped,{block=block,anim=clip}) end
end
