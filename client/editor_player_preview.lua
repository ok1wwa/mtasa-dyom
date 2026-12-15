-- Cache the portrait and its hit regions whenever the preview stops moving.
-- While the camera is on the stage, retain the previous world view behind the editor.
DyomPlayerPreview = {}
local V = DyomPlayerPreview
local P,L,D = DyomAssetPreview,DyomLayout,DyomOptions
local sw,sh = guiGetScreenSize()
local feedWidth = math.min(sw,960)
local feedHeight = math.floor(feedWidth*sh/sw)
local crop = math.floor(math.min(feedWidth,feedHeight)*0.63)
local bg,feed
local function createBackground()
    local source = dxCreateScreenSource(sw,sh)
    -- Keep the preview usable on clients with limited video memory.
    if not source and sw>1280 then return dxCreateScreenSource(1280,math.floor(1280*sh/sw)) end
    return source
end
local appearance,capture,status
local showBackground = false
local dressing,chooseSlot,viewport,drag
local view,walk
local function resetCamera()
    view = {yaw=180,zoom=1,x=0,z=-0.05,targetZoom=1}
end
resetCamera()
local animation -- {model,block,clip,applied}: live preview of an actor animation instead of the still portrait

local function subject()
    if animation then return {model=animation.model,outfit="",weapon=0} end
    return appearance
end

local function releaseCapture()
    if not capture then return end
    local previous = capture
    capture = nil
    P.releaseStage(previous)
end

function V.interrupt()
    drag,viewport,walk = nil,nil,nil
    if dressing and status=="ready" then status = nil end
    releaseCapture()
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
    dressing,chooseSlot,status = enabled,selectSlot,nil
    resetCamera()
end

-- Clothing slots use MTA bone IDs. Track the midpoint of two bones when
-- framing a limb, so it remains centred as the user turns the model.
local head = {zoom=4,a=8}
local chest = {zoom=3.5,a=3,yaw=180}
local shots = {
    [0]={zoom=2,a=2,b=3}, [1]=head, [2]={zoom=2,a=41,b=43,center=true},
    [3]={zoom=3.5,a=43,b=53,lift=0.11},
    [4]={zoom=3.5,a=32,b=33,yaw=90}, [5]={zoom=3.5,a=33,b=34,yaw=90},
    [6]={zoom=3.5,a=22,b=23,yaw=270}, [7]={zoom=3.5,a=23,b=24,yaw=270},
    [8]={zoom=3,a=2,b=3,yaw=0}, [9]=chest, [10]=chest,
    [11]={zoom=3.5,a=2,yaw=180}, [12]={zoom=3.5,a=2,yaw=0},
    [13]={zoom=3.5,a=4,b=3}, [14]={zoom=4,a=34,yaw=90},
    [15]=head, [16]=head,
}

local function transition(slot,zoom,yaw,duration)
    local v=view
    v.slot,v.targetZoom=slot,zoom
    v.move={elapsed=0,duration=duration or 350,x=v.x,z=v.z,zoom=v.zoom,yaw=v.yaw,
        turn=((yaw or v.yaw)-v.yaw+180)%360-180}
end

function V.fullBody()
    transition(nil,1)
end

function V.resetView()
    transition(view.slot,view.targetZoom,180)
end

function V.focus(slot)
    if not dressing or not appearance or appearance.model~=0 then return end
    local shot=shots[slot]
    if not shot then V.fullBody(); return end
    local previous=shots[view.slot]
    local yaw=shot.yaw
    if not yaw and previous and previous.yaw then yaw=180 end
    transition(slot,shot.zoom,yaw)
end

function V.resetAppearance()
    -- A rebuilt CJ can retain the idle animation of his old body type.
    -- Release the stage as well as clearing the saved stats and walking style.
    V.interrupt()
    status=nil
    resetCamera()
end

local function anchor(stage,ped,shot)
    if not shot or not isElementStreamedIn(ped) then return 0,-0.05 end
    local x,_,z=getPedBonePosition(ped,shot.a)
    if not x then return view.x,view.z end
    if shot.b then
        local bx,_,bz=getPedBonePosition(ped,shot.b)
        if bx then x,z=(x+bx)/2,(z+bz)/2 end
    end
    local dx,dz=x-stage.x,z-stage.z
    if math.abs(dx)>2 or math.abs(dz)>2 then return view.x,view.z end
    return shot.center and 0 or dx,dz-(stage.centerZ or 0)+(shot.lift or 0)
end

local function framePlayer(stage,ped,ms)
    local v=view
    local shot=shots[v.slot]
    local x,z=anchor(stage,ped,shot)
    -- Ease the centre back towards the full figure when scrolling out.
    if shot and v.targetZoom<shot.zoom then
        local weight=(1-1/v.targetZoom)/(1-1/shot.zoom)
        x,z=x*weight,-0.05+(z+0.05)*weight
    end
    local move=v.move
    if move then
        move.elapsed=move.elapsed+ms
        local t=math.min(1,move.elapsed/move.duration)
        t=t<0.5 and 2*t*t or 1-2*(1-t)^2
        v.yaw=(move.yaw+move.turn*t)%360
        v.zoom=move.zoom+(v.targetZoom-move.zoom)*t
        -- Interpolate in screen space to keep the selected point in frame.
        local weight=t*v.targetZoom/v.zoom
        v.x,v.z=move.x+(x-move.x)*weight,move.z+(z-move.z)*weight
        if t>=1 then v.move=nil end
    else
        v.x,v.z=x,z
    end
    stage.panX,stage.panY,stage.panZ,stage.yaw=v.x,0,v.z,v.yaw
    if walk and walk.started and not shot then
        -- Some clips move the skeleton inside the frozen ped. Cancel only
        -- forward travel, keeping the natural side-to-side sway and bounce.
        local bx,by=getPedBonePosition(ped,1)
        if bx and math.abs(bx-stage.x)<4 and math.abs(by-stage.y)<4 then
            local angle=math.rad(v.yaw)
            local fx,fy=-math.sin(angle),math.cos(angle)
            local forward=(bx-stage.x)*fx+(by-stage.y)*fy
            stage.panX,stage.panY=v.x+fx*forward,fy*forward
        end
    end
    -- Narrow the camera lens instead of enlarging pixels from the screen source.
    stage.fov=2*math.deg(math.atan(math.tan(math.rad(25))/v.zoom))
end

local walkDuration=1000
local walks={
    [0]="WALK_player",[54]="WALK_player",[55]="FatWalk",[56]="MuscleWalk",
    [57]="WALK_rocket",[58]="FatWalk_Rocket",[59]="Musclewalk_rocket",
    [60]="WALK_armed",[61]="FatWalk_armed",[62]="MuscleWalk_armed",
    [63]="WALK_player",[64]="FatWalk",[65]="MuscleWalk",
    [66]="WALK_csaw",[67]="FatWalk_Csaw",[68]="Musclewalk_Csaw",
    [69]="Player_Sneak",[70]="WALK_player",
    [118]="WALK_civi",[119]="WALK_shuffle",[120]="WALK_old",[121]="WALK_gang1",
    [122]="WALK_gang2",[123]="WALK_fatold",[124]="WALK_fat",[125]="JOG_maleA",
    [126]="WALK_drunk",[127]="Walk_Wuzi",[128]="WALK_armed",[129]="WOMAN_walknorm",
    [130]="WOMAN_walkshop",[131]="WOMAN_walkbusy",[132]="WOMAN_walksexy",
    [133]="WOMAN_walkpro",[134]="WOMAN_walkold",[135]="WOMAN_walkfatold",
    [136]="JOG_femaleA",[137]="WOMAN_walkfatold",[138]="skate_run",
}

function V.walk(style)
    if not dressing or not walks[style] then return end
    V.fullBody()
    walk={style=style}
end

local function previewWalk(ped,stage)
    if not walk or not isElementStreamedIn(ped) then return end
    local x,y,z=getElementPosition(ped)
    if x~=stage.x or y~=stage.y or z~=stage.z then
        setElementPosition(ped,stage.x,stage.y,stage.z,false)
    end
    if not walk.started then
        local clip=walks[walk.style]
        local block=clip:find("^Fat") and "FAT" or clip:find("^Muscle") and "MUSCULAR"
            or walk.style==138 and "SKATE" or "ped"
        setPedAnimation(ped,block,clip,walkDuration,true,false,false,false,100)
        walk.started=getTickCount()
    elseif getTickCount()-walk.started>=walkDuration then
        setPedAnimation(ped)
        walk=nil
    end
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

function V.set(model,outfit,weapon,fat,muscle,variant)
    if appearance and appearance.model==model and appearance.outfit==outfit and appearance.weapon==weapon and appearance.variant==variant
        and appearance.fat==fat and appearance.muscle==muscle then return end
    if dressing and not animation and appearance and model==appearance.model then
        if capture then capture.styledAt=nil end
        view.dirty=true
    else
        V.interrupt()
        status = nil
        resetCamera()
    end
    appearance = {model=model,outfit=outfit,weapon=weapon,fat=fat,muscle=muscle,variant=variant}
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
        portrait.stage.yaw = view.yaw
        portrait.stage.zoom = 0.63
    end
    local ped = P.model(portrait,"ped",subject().model)
    if not ped then return false end
    portrait.started = getTickCount()
    return true
end

addEventHandler("onClientPreRender",root,function(ms)
    -- Keep covering the outgoing stage even if the portrait was interrupted
    -- or the editor closed. A catalogue takes over the screen itself.
    if not capture and (P.worldReady() or P.isOpen()) then showBackground = false end
    if not canCapture() then
        V.interrupt()
        if animation then status = nil end
        return
    end
    if not capture then
        if not P.worldReady() then return end
        if status=="unavailable" then return end
        if status=="ready" and not (dressing and (view.move or view.dirty or walk)) then return end
        feed = isElement(feed) and feed or dxCreateScreenSource(feedWidth,feedHeight)
        bg = isElement(bg) and bg or createBackground()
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
            if not animation and not dressing and appearance.weapon>0 then
                givePedWeapon(ped,appearance.weapon,1,true)
                DyomMissionModels.previewWeapon(ped,appearance.variant)
            end
            capture.styledAt = capture.frames
        end
        if dressing and not animation then
            if drag and not getKeyState("mouse1") then drag=nil end
            if view.move or view.dirty or drag or walk then capture.idle=0
            else capture.idle=(capture.idle or 0)+ms end
            view.dirty=nil
            previewWalk(ped,capture.stage)
            framePlayer(capture.stage,ped,ms)
        end
        P.drawStage(capture,ms)
        showBackground = true
        capture.frames = capture.frames+1
    end
end)

-- Project the skeleton through the same screen-source crop as the portrait. Each
-- segment carries its clothes slot and a hit radius relative to portrait height.
local regions = {
    {8,5,1,0.065},{4,3,13,0.036},{3,2,0,0.105},{2,1,0,0.09},
    {22,23,0,0.05},{32,33,0,0.05},{23,24,14,0.041},{33,34,14,0.041},
    {24,25,14,0.04},{34,35,14,0.04},
    {41,42,2,0.068},{51,52,2,0.068},{42,43,2,0.052},{52,53,2,0.052},
    {43,44,3,0.05},{53,54,3,0.05},
}
local function cacheBones(ped)
    local points={}
    for _,part in ipairs(regions) do
        for i=1,2 do
            local id=part[i]
            if not points[id] then
                local x,y,z=getPedBonePosition(ped,id)
                if x then
                    local px,py,depth=getScreenFromWorldPosition(x,y,z,sw,false)
                    if px then points[id]={(px/sw-0.5)*feedWidth,(py/sh-0.5)*feedHeight,depth} end
                end
            end
        end
    end
    view.points,view.frameZoom=points,view.zoom
end

addEventHandler("onClientHUDRender",root,function()
    local portrait = capture
    if not portrait or portrait.frames == 0 then return end
    if portrait.styledAt and (portrait.ready or portrait.frames>=portrait.styledAt+3) and portrait.stage.distance then
        portrait.ready=true
        status = dxUpdateScreenSource(feed,true) and "ready" or "unavailable"
        if status~="ready" or not (animation or dressing) then V.interrupt()
        elseif dressing and not animation then
            if appearance.model==0 then cacheBones(portrait.element) end
            if portrait.idle>=250 then releaseCapture() end
        end
    elseif not portrait.ready and getTickCount()-portrait.started > 1500 then
        status = "unavailable"
        V.interrupt()
    end
end)

addEventHandler("onClientRender",root,function()
    -- Save the world after GTA draws its radar but before the editor draws.
    -- The portrait itself is still sampled before the HUD.
    if capture and not capture.stage then
        if not dxUpdateScreenSource(bg,true) or not startStage(capture) then
            status = "unavailable"
            V.interrupt()
        end
    elseif showBackground and isElement(bg) then
        dxDrawImage(0,0,sw,sh,bg)
    end
end,true,"high+2")

local function slotAt(mx,my)
    local v = viewport
    if not v or not view.points or appearance.model~=0 then return end
    -- Hit-test in feed pixels so a cached portrait also works after moving the editor.
    mx,my=(mx-v.x-v.w/2)/v.factor,(my-v.y-v.h/2)/v.factor
    local best,slot
    for _,part in ipairs(regions) do
        local a,b = view.points[part[1]],view.points[part[2]]
        if a and b then
            local dx,dy = b[1]-a[1],b[2]-a[2]
            local t = math.max(0,math.min(1,((mx-a[1])*dx+(my-a[2])*dy)/math.max(1,dx*dx+dy*dy)))
            local d = ((mx-a[1]-dx*t)^2+(my-a[2]-dy*t)^2)/(crop*part[4]*view.frameZoom)^2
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
    if drag.moved then
        view.dirty=true
        view.yaw=(drag.yaw+(x-drag.x)*360/viewport.w)%360
        if view.move then view.move.yaw,view.move.turn=view.yaw,0 end
    end
end)

addEventHandler("onClientClick",root,function(button,state,x,y)
    if not dressing or animation then return end
    if button=="right" and state=="down" and inside(x,y) and canCapture() then
        drag=nil
        V.fullBody()
    end
    if button~="left" then return end
    local start = drag
    drag = nil
    if not inside(x,y) or not canCapture() then return end
    if state=="down" then
        drag = {x=x,y=y,yaw=view.yaw}
    elseif start and not start.moved and math.abs(x-start.x)+math.abs(y-start.y)<=4 then
        local slot = slotAt(x,y)
        if slot then chooseSlot(slot) end
    end
end)

addEventHandler("onClientKey",root,function(key,down)
    if not down or (key~="mouse_wheel_up" and key~="mouse_wheel_down") then return end
    if not dressing or animation or not viewport or not canCapture() then return end
    local x,y=getCursorPosition()
    if not x or not inside(x*sw,y*sh) then return end
    local zoom=math.max(1,math.min(5,view.targetZoom+(key=="mouse_wheel_up" and 0.25 or -0.25)))
    if zoom~=view.targetZoom then transition(zoom>1 and view.slot or nil,zoom,nil,120) end
    cancelEvent()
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
            local slot = mx and not drag and inside(mx*sw,my*sh) and slotAt(mx*sw,my*sh) or view.slot
            if slot then
                local label = getClothesTypeName(slot) or ("Slot "..slot)
                dxDrawRectangle(x+6,y+6,132,24,tocolor(32,53,127,235))
                dxDrawText(label,x+6,y+6,x+138,y+30,tocolor(255,255,255),1,"default-bold","center","center")
            end
            dxDrawRectangle(x+width-62,y+6,56,24,tocolor(17,19,28,185))
            dxDrawText(("%.2fx"):format(view.zoom),x+width-62,y+6,x+width-6,y+30,
                tocolor(255,255,255),1,"default-bold","center","center")
        end
    else
        local text = status == "unavailable" and "Preview unavailable" or "Loading preview..."
        dxDrawText(text,x,y,x+width,y+size,tocolor(230,232,242),1,"default","center","center",false,false,postGUI)
    end
end

addEventHandler("onClientRestore",root,function(cleared)
    if not cleared then return end
    V.interrupt()
    showBackground = false
    status = nil
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    V.interrupt()
    if isElement(bg) then destroyElement(bg) end
    if isElement(feed) then destroyElement(feed) end
end)
