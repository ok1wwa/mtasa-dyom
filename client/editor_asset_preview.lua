-- The catalogue uses a fixed stage and a temporary camera, like Vehicle Workshop.
DyomAssetPreview = {}
local P = DyomAssetPreview
local L = DyomLayout
local sw,sh = guiGetScreenSize()
local session
local skinModels

function P.skins()
    if skinModels then return skinModels end
    local models = getValidPedModels(false)
    table.sort(models)
    skinModels = {}
    for _,id in ipairs(models) do
        local name = DyomSkinNames[id] or ("Skin "..id)
        local cop = name:match("^Cop (%d+)$")
        local keywords = cop and ("police"..cop.." police "..cop)
        skinModels[#skinModels+1] = {model=id,name=name,keywords=keywords}
    end
    return skinModels
end

function P.vehicles()
    local rows = {}
    for id=400,611 do
        local name = getVehicleNameFromModel(id)
        if name then rows[#rows+1] = {model=id,name=name} end
    end
    return rows
end

function P.destroy(asset)
    if isElement(asset.element) then destroyElement(asset.element) end
    asset.element,asset.kind = nil,nil
end

function P.model(asset,kind,model)
    P.destroy(asset)
    if type(model) ~= "number" or model % 1 ~= 0 then return end
    local spawn = kind == "ped" and createPed or kind == "vehicle" and createVehicle or createObject
    local stage = asset.stage
    local x,y,z = getElementPosition(localPlayer)
    if stage then x,y,z = stage.x,stage.y,stage.z end
    local element = spawn(model,x,y,z)
    if not isElement(element) then return end
    asset.element,asset.kind = element,kind
    setElementInterior(element,stage and 0 or getElementInterior(localPlayer))
    setElementDimension(element,getElementDimension(localPlayer))
    setElementCollisionsEnabled(element,false)
    if kind ~= "ped" or stage then setElementFrozen(element,true) end
    if stage and kind=="ped" then
        if asset.light == nil then asset.light = dxCreateShader("client/ui/preview_skin.fx",0,0,false,"ped") end
        if isElement(asset.light) then engineApplyShaderToWorldTexture(asset.light,"*",element) end
    end
    return element
end

function P.draw(asset,side,size,spin)
    local el = asset.element
    if not isElement(el) then return end
    local cx,cy,cz,lx,ly,lz,_,fov = getCameraMatrix()
    local fx,fy,fz = lx-cx,ly-cy,lz-cz
    local length = math.sqrt(fx*fx+fy*fy+fz*fz)
    local horizontal = math.sqrt(fx*fx+fy*fy)
    if length < 0.001 or horizontal < 0.001 then return end
    local rx,ry = fy/horizontal,-fx/horizontal
    fx,fy,fz = fx/length,fy/length,fz/length
    local radius = math.max(0.3,math.min(60,getElementRadius(el) or 1))
    local _,_,minZ,_,_,maxZ = getElementBoundingBox(el)
    local centerZ = minZ and maxZ and (minZ+maxZ)/2 or 0
    local half = math.tan(math.rad((fov or 70)/2))
    local distance = radius/(size*half)
    local sideways = side*half*distance*(sw/sh)
    setElementPosition(el,cx+fx*distance+rx*sideways,cy+fy*distance+ry*sideways,cz+fz*distance-centerZ,false)
    local heading = spin and (getTickCount()*0.06)%360 or math.deg(math.atan2(fx,fy))+150
    setElementRotation(el,0,0,heading,"default",asset.kind=="ped")
end

function P.isOpen() return session ~= nil end

function P.close(restore)
    if not session then return end
    local old = session
    session = nil
    P.destroy(old)
    if isElement(old.light) then destroyElement(old.light) end
    destroyElement(old.window)
    if old.stage then
        local cx,cy,cz = getCameraMatrix()
        local ownsCamera = old.stage.cameraZ and math.abs(cz-old.stage.cameraZ)<1
            and math.abs(cx-old.stage.x)<1 and cy<old.stage.y
        if ownsCamera then
            if isElement(old.target) then setCameraTarget(old.target) else setCameraMatrix(unpack(old.camera)) end
        end
        if ownsCamera or not old.stage.cameraZ then setCameraInterior(old.interior) end
    end
    if restore ~= false then
        L.setVisible(old.showEditor)
        if old.onClose then old.onClose() end
    end
end

local function open(title,height,onClose,showStage)
    if session then return end
    local w,h = math.floor(math.min(324,sw*(showStage and 0.235 or 0.43))),math.min(height,sh-24)
    local left,top = sw-w-16,math.floor((sh-h)/2)
    local state = {showEditor=guiGetVisible(L.window),onClose=onClose}
    if showStage then
        local x,y,z = getElementPosition(localPlayer)
        state.camera,state.target,state.interior = {getCameraMatrix()},getCameraTarget(),getCameraInterior()
        state.stage = {x=x,y=y,z=math.max(z+85,1000),yaw=35,zoom=1,autoRotate=true}
        state.viewport = {x=sw-left,y=top,w=2*left-sw,h=h}
        setCameraInterior(0)
    end
    L.setVisible(false)
    state.window = guiCreateWindow(left,top,w,h,title,false)
    guiWindowSetSizable(state.window,false)
    guiWindowSetMovable(state.window,false)
    state.status = guiCreateLabel(12,h-66,w-24,24,"",false,state.window)
    session = state
    return state,w,h
end

local function button(state,text,x,y,w,fn)
    local control = guiCreateButton(x,y,w,25,text,false,state.window)
    addEventHandler("onClientGUIClick",control,function(button)
        if button == "left" then fn() end
    end,false)
    return control
end

function P.browse(title,kind,rows,initial,onChoose,onClose)
    local state,w,h = open(title,470,onClose,true)
    if not state then return false end
    local filter = guiCreateEdit(12,31,w-24,25,"",false,state.window)
    local grid = guiCreateGridList(12,64,w-24,h-138,false,state.window)
    guiGridListAddColumn(grid,"ID",0.22)
    guiGridListAddColumn(grid,"Model",0.67)
    guiGridListSetSortingEnabled(grid,false)
    local items,selected = {},false
    local use = button(state,"Use model",12,h-36,(w-30)/2,function()
        if not selected or not isElement(state.element) then return end
        local item = selected
        P.close()
        onChoose(item)
    end)
    button(state,"Close",18+(w-30)/2,h-36,(w-30)/2,P.close)
    local function select(item)
        if item == selected then return end
        selected = item
        local loaded = item and P.model(state,kind,item.model)
        if not item then P.destroy(state) end
        state.stage.distance,state.stage.centerZ = nil,0
        guiSetEnabled(use,loaded and true or false)
        state.caption = item and (loaded and (item.name.." ["..item.model.."]") or "This model could not be loaded.")
            or "No matching models."
        guiSetText(state.status,state.caption)
    end
    local function fill()
        local query = guiGetText(filter):lower():match("^%s*(.-)%s*$")
        local previous = selected and selected.model or initial
        guiGridListClear(grid)
        items = {}
        local target
        for _,item in ipairs(rows) do
            if item.name:lower():find(query,1,true) or tostring(item.model):find(query,1,true)
                or (item.keywords and item.keywords:find(query,1,true)) then
                local row = guiGridListAddRow(grid)
                guiGridListSetItemText(grid,row,1,tostring(item.model),false,true)
                guiGridListSetItemText(grid,row,2,item.name,false,false)
                items[row] = item
                if item.model == previous and not target then target = row end
            end
        end
        target = target or 0
        if items[target] then guiGridListSetSelectedItem(grid,target,1) end
        select(items[target])
    end
    addEventHandler("onClientGUIChanged",filter,fill,false)
    addEventHandler("onClientGUIClick",grid,function(button)
        if button == "left" then select(items[guiGridListGetSelectedItem(grid)]) end
    end,false)
    fill()
    return true
end

function P.animation(model,block,clip,onClose)
    local state,w,h = open("Animation preview",122,onClose)
    if not state then return false end
    local ped = P.model(state,"ped",model)
    local function play()
        local ok = ped and setPedAnimation(ped,block,clip,-1,true,false,false)
        guiSetText(state.status,ok and (block.." / "..clip) or "This animation could not be played.")
    end
    button(state,"Replay",12,h-36,(w-30)/2,play)
    button(state,"Back to edit",18+(w-30)/2,h-36,(w-30)/2,P.close)
    play()
    return true
end

local function drawStage(state,ms)
    local el,stage,viewport = state.element,state.stage,state.viewport
    if isElement(el) then
        if not stage.distance then
            local minX,minY,minZ,maxX,maxY,maxZ = getElementBoundingBox(el)
            if minX then
                local width = math.sqrt((maxX-minX)^2+(maxY-minY)^2)
                local height = maxZ-minZ
                stage.centerZ = (minZ+maxZ)/2
                -- Fit the full rotation in the panel, including the elevated camera angle.
                local viewSize = math.min(viewport.w,viewport.h-82)/sw
                stage.distance = math.max(3,math.max(width,height+width*0.25)/(viewSize*0.73))
            end
        end
        if stage.autoRotate and not stage.dragX then stage.yaw = (stage.yaw+(ms or 0)*0.024)%360 end
        setElementRotation(el,0,0,stage.yaw,"default",state.kind=="ped")
        if type(setElementLighting) == "function" then setElementLighting(el,1) end
    end
    local distance = (stage.distance or 7)*stage.zoom
    local centerZ = stage.z+(stage.centerZ or 0)
    stage.cameraZ = centerZ+distance*0.23
    setCameraMatrix(stage.x,stage.y-distance,stage.cameraZ,stage.x,stage.y,centerZ,0,50)
end

addEventHandler("onClientPreRender",root,function(ms)
    if not session then return end
    if session.stage then drawStage(session,ms)
    else P.draw(session,-0.43,0.27,false) end
end)

addEventHandler("onClientRender",root,function()
    local state = session
    if not state or not state.viewport then return end
    local v = state.viewport
    local outside = tocolor(12,15,20,245)
    dxDrawRectangle(0,0,sw,v.y,outside)
    dxDrawRectangle(0,v.y+v.h,sw,sh-v.y-v.h,outside)
    dxDrawRectangle(0,v.y,v.x,v.h,outside)
    dxDrawRectangle(v.x+v.w,v.y,sw-v.x-v.w,v.h,outside)
    local bar = tocolor(24,30,39,255)
    local border = tocolor(103,125,155,255)
    dxDrawRectangle(v.x,v.y,v.w,32,bar)
    dxDrawRectangle(v.x,v.y+v.h-48,v.w,48,bar)
    dxDrawRectangle(v.x,v.y,1,v.h,border)
    dxDrawRectangle(v.x,v.y+v.h-1,v.w,1,border)
    dxDrawText("Model preview",v.x+8,v.y,v.x+v.w-8,v.y+32,
        tocolor(230,239,250),1,"default-bold","center","center",true)
    local bottom = v.y+v.h
    dxDrawText(state.caption or "",v.x+8,bottom-45,v.x+v.w-8,bottom-24,
        tocolor(230,239,250),1,"default-bold","center","center",true)
    dxDrawText("Drag to rotate  /  Scroll to zoom",v.x+8,bottom-24,v.x+v.w-8,bottom-4,
        tocolor(175,193,215),0.9,"default","center","center",true)
end)

local function inViewport(v,x,y)
    return x and x>=v.x and x<v.x+v.w and y>=v.y+32 and y<v.y+v.h-48
end

addEventHandler("onClientClick",root,function(button,state,x,y)
    if not session or not session.stage or button ~= "left" then return end
    local stage = session.stage
    if state=="down" and inViewport(session.viewport,x,y) then stage.dragX = x
    elseif state=="up" then stage.dragX = nil end
end)
addEventHandler("onClientCursorMove",root,function(_,_,x)
    local stage = session and session.stage
    if not stage or not stage.dragX or x == stage.dragX then return end
    stage.yaw = (stage.yaw+(x-stage.dragX)*0.45)%360
    stage.dragX,stage.autoRotate = x,false
end)
addEventHandler("onClientKey",root,function(key,down)
    if not session or not down or isMTAWindowActive() then return end
    if key == "escape" or key == dyomEditorMenuKey() then
        P.close()
        cancelEvent()
    elseif session.stage and (key=="mouse_wheel_up" or key=="mouse_wheel_down") then
        local x,y = getCursorPosition()
        if x and inViewport(session.viewport,x*sw,y*sh) then
            local stage = session.stage
            stage.zoom = math.max(0.7,math.min(1.7,stage.zoom+(key=="mouse_wheel_up" and -0.10 or 0.10)))
            cancelEvent()
        end
    end
end,true,"high")
addEventHandler("onClientResourceStop",resourceRoot,function() P.close(false) end)
