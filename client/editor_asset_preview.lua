-- Client-only catalogue models use the current camera, with no change to the mission.
DyomAssetPreview = {}
local P = DyomAssetPreview
local L = DyomLayout
local sw,sh = guiGetScreenSize()
local session
local skinModels

function P.skins()
    if skinModels then return skinModels end
    local named = {}
    for _,actor in ipairs(DyomOptions.specialActors) do named[actor[2]] = actor[1] end
    local models = getValidPedModels(false)
    table.sort(models)
    skinModels = {}
    for _,id in ipairs(models) do
        skinModels[#skinModels+1] = {model=id,name=named[id] or (id == 0 and "CJ" or "Skin")}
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
    local x,y,z = getElementPosition(localPlayer)
    local element = spawn(model,x,y,z)
    if not isElement(element) then return end
    asset.element,asset.kind = element,kind
    setElementInterior(element,getElementInterior(localPlayer))
    setElementDimension(element,getElementDimension(localPlayer))
    setElementCollisionsEnabled(element,false)
    if kind ~= "ped" then setElementFrozen(element,true) end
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
    destroyElement(old.window)
    if restore ~= false then
        L.setVisible(old.showEditor)
        if old.onClose then old.onClose() end
    end
end

local function open(title,height,onClose)
    if session then return end
    local w,h = math.min(324,sw*0.43),math.min(height,sh-24)
    local state = {showEditor=guiGetVisible(L.window),onClose=onClose}
    L.setVisible(false)
    state.window = guiCreateWindow(sw-w-16,(sh-h)/2,w,h,title,false)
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
    local state,w,h = open(title,392,onClose)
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
        guiSetEnabled(use,loaded and true or false)
        guiSetText(state.status,item and (loaded and (item.name.." ["..item.model.."]") or "This model could not be loaded.")
            or "No matching models.")
    end
    local function fill()
        local query = guiGetText(filter):lower():match("^%s*(.-)%s*$")
        local previous = selected and selected.model or initial
        guiGridListClear(grid)
        items = {}
        local target
        for _,item in ipairs(rows) do
            if item.name:lower():find(query,1,true) or tostring(item.model):find(query,1,true) then
                local row = guiGridListAddRow(grid,tostring(item.model),item.name)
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
    state.animation = true
    local function play()
        local ok = ped and setPedAnimation(ped,block,clip,-1,true,false,false)
        guiSetText(state.status,ok and (block.." / "..clip) or "This animation could not be played.")
    end
    button(state,"Replay",12,h-36,(w-30)/2,play)
    button(state,"Back to edit",18+(w-30)/2,h-36,(w-30)/2,P.close)
    play()
    return true
end

addEventHandler("onClientPreRender",root,function()
    if session then P.draw(session,-0.43,0.27,not session.animation) end
end)
addEventHandler("onClientKey",root,function(key,down)
    if session and down and key == "escape" and not isMTAWindowActive() then
        P.close()
        cancelEvent()
    end
end,true,"high")
addEventHandler("onClientResourceStop",resourceRoot,function() P.close(false) end)
