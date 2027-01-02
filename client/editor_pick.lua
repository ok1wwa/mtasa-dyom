-- Point at something in the world to edit it: with the mouse while the editor is open, or with the middle of the screen
-- while it is closed (E). Actors, vehicles, pick-ups and objects of the mission, in both editor styles.
-- client/editor.lua fills DyomPickHost: ready(), menu() = open / closed / nil, covers(x,y), visit(fn), name(group,id),
-- open(group,id), add(group,id) = select it as well.
DyomWorldPick = {RANGE=150,AIM_RANGE=45}
local K = DyomWorldPick
local host = DyomPickHost
local sw,sh = guiGetScreenSize()
local target,checked,menuWasOpen = nil,0,false

local function size(element) return math.max(0.4,math.min(12,getElementRadius(element) or 1)) end

-- what is under this spot of the screen: first what the line hits, else what stands closest to the spot (pick-ups,
-- and actors without collisions)
function K.find(x,y,range,reach)
    local cx,cy,cz = getCameraMatrix()
    local wx,wy,wz = getWorldFromScreenPosition(x,y,range)
    if not cx or not wx then return end
    local interior,dimension = getElementInterior(localPlayer),getElementDimension(localPlayer)
    local _,hx,hy,hz,hitElement = processLineOfSight(cx,cy,cz,wx,wy,wz,true,true,true,true,false,false,false,false,localPlayer)
    local wall = hx and getDistanceBetweenPoints3D(cx,cy,cz,hx,hy,hz) or range
    local exact,best,bestDistance
    host.visit(function(group,index,element)
        if exact or not isElement(element) or getElementInterior(element) ~= interior or getElementDimension(element) ~= dimension then return end
        if element == hitElement then exact = {group=group,index=index,element=element}; return end
        local ex,ey,ez = getElementPosition(element)
        local away = getDistanceBetweenPoints3D(cx,cy,cz,ex,ey,ez)
        if away > range or away-size(element) > wall+1 then return end
        local sx,sy = getScreenFromWorldPosition(ex,ey,ez,0.05)
        if not sx then return end
        local _,top = getScreenFromWorldPosition(ex,ey,ez+size(element)*0.7,0.05)
        local allowed = math.max(reach or 16,math.min(sh*0.12,top and math.abs(top-sy) or 0))
        local distance = math.sqrt((sx-x)^2+(sy-y)^2)
        if distance <= allowed and (not bestDistance or distance < bestDistance) then
            best,bestDistance = {group=group,index=index,element=element},distance
        end
    end)
    return exact or best
end

local function place()
    if not host.ready() or isMTAWindowActive() or (DyomTools and DyomTools.isOpen and DyomTools.isOpen()) then return end
    local menu = host.menu()
    if menu == "open" then
        if not isCursorShowing() then return end
        local x,y = getCursorPosition()
        if not x then return end
        x,y = x*sw,y*sh
        if host.covers(x,y) then return end
        return x,y,K.RANGE,menu
    elseif menu == "closed" and not isCursorShowing() then return sw/2,sh/2,K.AIM_RANGE,menu end
end

-- what E would edit while the menu is closed
function K.aimed() return target and target.menu == "closed" and isElement(target.element) and target or nil end

addEventHandler("onClientRender",root,function()
    local x,y,range,menu = place()
    menuWasOpen = host.listMenu()
    if not x then target = nil; return end
    local now = getTickCount()
    if now-checked >= 80 then
        checked = now
        target = K.find(x,y,range,menu == "closed" and 10 or 16)
        if target then target.menu = menu end
    end
    if not target or not isElement(target.element) then return end
    local ex,ey,ez = getElementPosition(target.element)
    local sx,sy = getScreenFromWorldPosition(ex,ey,ez+size(target.element)*0.8,0.1)
    if not sx then return end
    local text = (menu == "closed" and "E: edit " or "")..host.name(target.group,target.index)
    for _,shadow in ipairs({true,false}) do
        local by = shadow and 1 or 0
        dxDrawText(text,sx-150+by,sy-24+by,sx+150+by,sy-6+by,shadow and tocolor(0,0,0,220) or tocolor(255,215,70,255),
            1,"default-bold","center","center")
    end
end)

addEventHandler("onClientClick",root,function(button,state)
    if button ~= "left" or state ~= "down" or menuWasOpen then return end
    local x,y,range,menu = place()
    if menu ~= "open" then return end
    local found = K.find(x,y,range,16)
    if not found then return end
    if getKeyState("lctrl") or getKeyState("rctrl") then host.add(found.group,found.index)
    else host.open(found.group,found.index) end
end)
