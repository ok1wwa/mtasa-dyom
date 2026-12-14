-- Cache still portraits. Keep the catalogue stage live while dressing the player.
-- While the camera is on the stage, retain the previous world view behind the editor.
DyomPlayerPreview = {}
local V = DyomPlayerPreview
local P,L,D = DyomAssetPreview,DyomLayout,DyomOptions
local sw,sh = guiGetScreenSize()
local feedWidth = math.min(sw,960)
local feedHeight = math.floor(feedWidth*sh/sw)
local crop = math.floor(math.min(feedWidth,feedHeight)*0.63)
local bg,feed
local backgroundWidth = math.min(sw,1280)
local backgroundHeight = math.floor(backgroundWidth*sh/sw)
local appearance,capture,status
local showBackground = false
local dressing,chooseSlot,viewport,drag
local yaw = 180
local animation -- {model,block,clip,applied}: live preview of an actor animation instead of the still portrait

local function subject()
    if animation then return {model=animation.model,outfit="",weapon=0} end
    return appearance
end

function V.interrupt()
    drag,viewport = nil,nil
    if dressing and status=="ready" then status = nil end
    if not capture then return end
    local previous = capture
    capture = nil
    P.releaseStage(previous)
end

-- Play an animation on a skin in the right-hand preview panel while the animation browser is open.
function V.animation(model,block,clip)
    model = tonumber(model) or 0
    if animation and animation.model == model then
        animation.block,animation.clip,animation.applied = block,clip,false
        return
    end
    V.interrupt()
    animation = {model=model,block=block,clip=clip,applied=false}
    status = nil
end

function V.stopAnimation()
    if not animation then return end
    animation = nil
    V.interrupt()
    status = nil
end

function V.animationActive() return animation ~= nil end
function V.animationLabel()
    return animation and animation.block and animation.clip and (animation.block.." / "..animation.clip) or ""
end

function V.dress(enabled,selectSlot)
    if enabled == dressing then return end
    V.interrupt()
    dressing,chooseSlot,yaw,status = enabled,selectSlot,180,nil
end

function V.front()
    yaw = 180
end

function V.style(ped,outfit,fat,muscle)
    if getPedStat(ped,21)~=(fat or 0) then setPedStat(ped,21,fat or 0) end
    if getPedStat(ped,23)~=(muscle or 0) then setPedStat(ped,23,muscle or 0) end
    local slots = {}
    for _,piece in ipairs(D.clothing(outfit or "") or {}) do slots[piece[1]] = piece end
    for slot=0,17 do
        local texture,model = getPedClothes(ped,slot)
        local piece = slots[slot]
        if piece then
            if piece[2]~=texture or piece[3]~=model then addPedClothes(ped,piece[2],piece[3],slot) end
        elseif texture then removePedClothes(ped,slot) end
    end
end

function V.set(model,outfit,weapon,fat,muscle)
    if appearance and appearance.model==model and appearance.outfit==outfit and appearance.weapon==weapon
        and appearance.fat==fat and appearance.muscle==muscle then return end
    if dressing and not animation and capture and appearance and model==appearance.model then
        capture.styledAt = nil
    else
        V.interrupt()
        status = nil
        yaw = 180
    end
    appearance = {model=model,outfit=outfit,weapon=weapon,fat=fat,muscle=muscle}
end

local function canCapture()
    if animation then
        return not L.classic and guiGetVisible(L.window) and isCursorShowing() and not isMTAWindowActive()
            and not dyomCameraBusy() and not P.isOpen()
    end
    return appearance and not L.classic and guiGetVisible(L.window) and L.selectedPage()==L.player and isCursorShowing()
        and not isMTAWindowActive() and not (L.blocked and L.blocked()) and not dyomCameraBusy()
end

local function startStage(portrait)
    local size = crop*sw/feedWidth
    -- Give the model breathing room for hand-held equipment of different lengths.
    P.prepareStage(portrait,{w=size*0.82,h=size*0.82+82},163,false)
    if dressing and not animation then
        portrait.stage.level = true
        portrait.stage.yaw = yaw
        portrait.stage.zoom = 0.85
    end
    local ped = P.model(portrait,"ped",subject().model)
    if not ped then return false end
    portrait.started = getTickCount()
    return true
end

addEventHandler("onClientPreRender",root,function(ms)
    showBackground = false
    if not canCapture() then
        V.interrupt()
        if animation then status = nil end
        return
    end
    if status and not ((animation or dressing) and capture) then return end
    if not capture then
        bg = isElement(bg) and bg or dxCreateScreenSource(backgroundWidth,backgroundHeight)
        feed = isElement(feed) and feed or dxCreateScreenSource(feedWidth,feedHeight)
        if not isElement(bg) or not isElement(feed) then
            status = "unavailable"
            return
        end
        capture = {frames=0}
        return
    end
    if capture.stage then
        local ped = capture.element
        if animation and not animation.applied and isElement(ped) and isElementStreamedIn(ped)
            and animation.block and animation.clip then
            animation.applied = setPedAnimation(ped,animation.block,animation.clip,-1,true,false,false) and true or false
        end
        if not capture.styledAt and isElementStreamedIn(ped) then
            if not animation and appearance.model==0 then
                V.style(ped,appearance.outfit,appearance.fat,appearance.muscle)
            end
            if not animation and not dressing and appearance.weapon>0 then givePedWeapon(ped,appearance.weapon,1,true) end
            capture.styledAt = capture.frames
        end
        if dressing and not animation then capture.stage.yaw = yaw end
        P.drawStage(capture,ms)
        capture.frames = capture.frames+1
    end
end)

addEventHandler("onClientHUDRender",root,function()
    local portrait = capture
    if not portrait then return end
    if not portrait.stage then
        if not dxUpdateScreenSource(bg,true) or not startStage(portrait) then
            status = "unavailable"
            V.interrupt()
        end
        return
    end
    if portrait.frames == 0 then return end
    showBackground = true
    if portrait.styledAt and (status=="ready" or portrait.frames >= portrait.styledAt+3) and portrait.stage.distance then
        status = dxUpdateScreenSource(feed,true) and "ready" or "unavailable"
        if not (animation or dressing) or status ~= "ready" then V.interrupt() end
    elseif getTickCount()-portrait.started > 450 and status ~= "ready" then
        status = "unavailable"
        V.interrupt()
    end
end)

addEventHandler("onClientRender",root,function()
    if (showBackground or (capture and capture.stage)) and isElement(bg) then dxDrawImage(0,0,sw,sh,bg) end
end,true,"high+2")

-- Project the skeleton through the same screen-source crop as the portrait. Each
-- segment carries its clothes slot and a hit radius relative to portrait height.
local regions = {
    {8,5,1,0.065},{4,3,13,0.036},{3,2,0,0.105},{2,1,0,0.09},
    {22,23,0,0.05},{32,33,0,0.05},{23,24,14,0.041},{33,34,14,0.041},
    {24,25,14,0.04},{34,35,14,0.04},
    {41,42,2,0.068},{51,52,2,0.068},{42,43,2,0.052},{52,53,2,0.052},
    {43,44,3,0.05},{53,54,3,0.05},
}
local function slotAt(mx,my)
    local v = viewport
    if not v or not capture or not isElement(capture.element) or appearance.model~=0 then return end
    local points = {}
    local function point(id)
        if points[id] then return points[id] end
        local x,y,z = getPedBonePosition(capture.element,id)
        if not x then return end
        local px,py,depth = getScreenFromWorldPosition(x,y,z)
        if not px then return end
        points[id] = {v.x+v.w/2+(px/sw-0.5)*feedWidth*v.factor,
            v.y+v.h/2+(py/sh-0.5)*feedHeight*v.factor,depth}
        return points[id]
    end
    local best,slot
    for _,part in ipairs(regions) do
        local a,b = point(part[1]),point(part[2])
        if a and b then
            local dx,dy = b[1]-a[1],b[2]-a[2]
            local t = math.max(0,math.min(1,((mx-a[1])*dx+(my-a[2])*dy)/math.max(1,dx*dx+dy*dy)))
            local d = ((mx-a[1]-dx*t)^2+(my-a[2]-dy*t)^2)/(v.h*part[4])^2
            local score = d+0.35*(a[3]+t*(b[3]-a[3]))
            if d<=1 and (not best or score<best) then best,slot = score,part[3] end
        end
    end
    return slot
end

local function inside(x,y)
    local v = viewport
    return v and x>=v.x and x<v.x+v.w and y>=v.y and y<v.y+v.h
end

addEventHandler("onClientCursorMove",root,function(_,_,x,y)
    if not drag then return end
    if not getKeyState("mouse1") then return end
    if math.abs(x-drag.x)+math.abs(y-drag.y)>4 then drag.moved=true end
    if drag.moved then yaw = (drag.yaw+(x-drag.x)*360/viewport.w)%360 end
end)

addEventHandler("onClientClick",root,function(button,state,x,y)
    if button~="left" or not dressing or animation then return end
    local start = drag
    drag = nil
    if not inside(x,y) or not canCapture() then return end
    if state=="down" then
        drag = {x=x,y=y,yaw=yaw}
    elseif start and not start.moved and math.abs(x-start.x)+math.abs(y-start.y)<=4 then
        local slot = slotAt(x,y)
        if slot then chooseSlot(slot) end
    end
end)

function V.draw(x,y,size,postGUI,width)
    local cropHeight = width and (not dressing or animation) and crop*0.75 or crop
    width = width or size
    if status == "ready" then
        local cropWidth = math.min(feedWidth,cropHeight*width/size)
        dxDrawImageSection(x,y,width,size,(feedWidth-cropWidth)/2,(feedHeight-cropHeight)/2,cropWidth,cropHeight,feed,0,0,0,
            tocolor(255,255,255),postGUI)
        if dressing and not animation then
            viewport = {x=x,y=y,w=width,h=size,factor=size/cropHeight}
            local mx,my = getCursorPosition()
            if mx and not drag and inside(mx*sw,my*sh) then
                local slot = slotAt(mx*sw,my*sh)
                if slot then
                    local label = getClothesTypeName(slot) or ("Slot "..slot)
                    dxDrawRectangle(x+6,y+6,108,24,tocolor(32,53,127,235))
                    dxDrawText(label,x+6,y+6,x+114,y+30,tocolor(255,255,255),1,"default-bold","center","center")
                end
            end
        end
    else
        local text = status == "unavailable" and "Preview unavailable" or "Loading preview..."
        dxDrawText(text,x,y,x+width,y+size,tocolor(230,232,242),1,"default","center","center",false,false,postGUI)
    end
end

addEventHandler("onClientRestore",root,function(cleared)
    if not cleared then return end
    V.interrupt()
    status = nil
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    V.interrupt()
    if isElement(bg) then destroyElement(bg) end
    if isElement(feed) then destroyElement(feed) end
end)
