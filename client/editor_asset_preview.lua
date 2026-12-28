-- The catalogue uses a fixed stage and a temporary camera, like Vehicle Workshop.
DyomAssetPreview = {}
local P = DyomAssetPreview
local L = DyomLayout
local sw,sh = guiGetScreenSize()
local session
local skinModels
local policeSkinNumbers = {[280]=1, [281]=2, [282]=3, [283]=4, [284]=5, [288]=6}

function P.skins()
    if skinModels then return skinModels end
    local models = getValidPedModels(false)
    table.sort(models)
    skinModels = {}
    for _,id in ipairs(models) do
        local name = DyomSkinNames[id] or ("Skin "..id)
        local cop = policeSkinNumbers[id]
        local keywords = cop and ("cop %d police%d police %d"):format(cop,cop,cop)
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
    asset.element,asset.kind,asset.pendingCJ = nil,nil,nil
end

-- Frozen, non-colliding preview peds can miss GTA's ground lighting.
-- Restrict the shared catalogue shader to individual editor elements.
local previewLight
function P.lightPed(ped)
    if not isElement(ped) then return end
    if previewLight==nil then previewLight=dxCreateShader("client/ui/preview_skin.fx",0,0,false,"ped") end
    if isElement(previewLight) then engineApplyShaderToWorldTexture(previewLight,"*",ped) end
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
    if kind=="ped" then P.lightPed(element) end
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

function P.besidePanel(left,right)
    local freeLeft,freeRight = math.max(0,left),math.max(0,sw-right)
    local useLeft = freeLeft >= freeRight
    local room = useLeft and freeLeft or freeRight
    if room < 48 then return nil end
    local x = useLeft and room/2 or sw-room/2
    return 2*x/sw-1,math.min(0.32,room/sh*0.65)
end

function P.workshopWindow(title,raise)
    local w,h = math.min(390,math.floor(sw*0.46)),math.min(525,sh-28)
    local left,top = sw-w-14,math.max(14,math.floor((sh-h)/2)-(raise or 0))
    local window = guiCreateWindow(left,top,w,h,title,false)
    DyomLayout.styleWindow(window)
    guiWindowSetMovable(window,false)
    return window,w,h,left
end

function P.workshopCamera(x,y,z,distance,left)
    local shift = math.max(0,0.5-(left-14)/sw*0.5)*distance*0.98
    local cx,cy,cz = x+shift,y-distance,z+distance*0.32
    setCameraMatrix(cx,cy,cz,x+shift,y,z+0.25,0,50)
    return cx,cy,cz
end

function P.workshopHint(left,text)
    dxDrawRectangle(14,14,left-28,38,tocolor(25,30,44,246))
    dxDrawRectangle(14,14,4,38,tocolor(81,118,255))
    dxDrawText(text,28,14,left-14,52,tocolor(236,240,251),1,"default-bold","left","center",true)
end

-- Allow a frame for setCameraTarget and another for world markers to return.
-- Keep the original camera across an immediate portrait -> catalogue handoff.
local restoring
function P.worldReady() return not restoring end

function P.prepareStage(state,viewport,yaw,rotate)
    local x,y,z = getElementPosition(localPlayer)
    if restoring then
        state.camera,state.target,state.interior=restoring.camera,restoring.target,restoring.interior
    else
        state.camera,state.target,state.interior = {getCameraMatrix()},getCameraTarget(),getCameraInterior()
    end
    state.stage = {x=x,y=y,z=state.workshopLeft and z+85 or math.max(z+85,1000),yaw=yaw,zoom=1,autoRotate=rotate}
    state.viewport = viewport
end

function P.releaseStage(state)
    P.destroy(state)
    local stage = state.stage
    if not stage or not stage.cameraZ then return end
    local cx,cy,cz = getCameraMatrix()
    if math.abs(cz-stage.cameraZ)<1 and math.abs(cx-stage.cameraX)<1 and math.abs(cy-stage.cameraY)<1 then
        if isElement(state.target) then setCameraTarget(state.target) else setCameraMatrix(unpack(state.camera)) end
        setCameraInterior(state.interior)
        restoring={camera=state.camera,target=state.target,interior=state.interior,frames=2}
    end
end

function P.isOpen() return session ~= nil end

function P.close(restore,keepModel)
    if not session then return end
    local old = session
    session = nil
    P.releaseStage(old)
    if old.releaseModel then old.releaseModel(keepModel) end
    destroyElement(old.window)
    if restore ~= false then
        L.setVisible(old.showEditor)
        if old.onClose then old.onClose() end
    end
end

local function open(title,onClose,showStage,raise)
    if session then return end
    local state = {showEditor=guiGetVisible(L.window),onClose=onClose}
    L.setVisible(false)
    local w,h
    if showStage then
        state.window,w,h,state.workshopLeft = P.workshopWindow(title,raise)
        P.prepareStage(state,nil,35,true)
    else
        w,h = math.floor(math.min(324,sw*0.43)),math.min(122,sh-24)
        state.window = guiCreateWindow(sw-w-16,math.floor((sh-h)/2),w,h,title,false)
        DyomLayout.styleWindow(state.window)
        guiWindowSetMovable(state.window,false)
    end
    state.status = guiCreateLabel(14,h-99,w-28,27,"",false,state.window)
    if not showStage then guiSetPosition(state.status,12,h-66,false) end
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

function P.browse(title,kind,rows,initial,onChoose,onClose,browser)
    local vehicleBrowser = kind=="vehicle" and browser
    local state,w,h = open(title,onClose,true,browser and 64)
    if not state then return false end
    local catalog=browser and browser.catalog or DyomMissionModels
    local dir=vehicleBrowser and "vehicles" or "actors"
    local custom=browser and browser.customModel and true or false
    local offset=browser and 32 or 0
    local gta,mission,refresh,base
    local manualBases={}
    guiSetPosition(state.status,14,h-116,false)
    local name = guiCreateLabel(14,32,w-28,22,"",false,state.window)
    guiSetFont(name,"default-bold-small")
    guiLabelSetColor(name,143,178,255)
    local filter = guiCreateEdit(14,62+offset,w-28,25,"",false,state.window)
    addEventHandler("onClientGUIFocus",filter,function() state.typing = true end,false)
    addEventHandler("onClientGUIBlur",filter,function() state.typing = false end,false)
    local grid = guiCreateGridList(14,96+offset,w-28,h-offset-(browser and 168 or 217),false,state.window)
    if vehicleBrowser then
        guiSetPosition(state.status,14,h-96,false)
        guiSetText(filter,vehicleBrowser.filter or "")
    end
    local idColumn=guiGridListAddColumn(grid,"ID",0.22)
    guiGridListAddColumn(grid,"Model",0.67)
    guiGridListSetSortingEnabled(grid,false)
    local items,selected = {},false
    local buttonY = browser and h-66 or h-43
    local middleWidth = vehicleBrowser and not vehicleBrowser.selectOnly and math.floor((w-44)*0.43) or 0
    local sideWidth = middleWidth>0 and math.floor((w-44-middleWidth)/2) or math.floor(w/2)-19
    local use = button(state,vehicleBrowser and "Use vehicle" or browser and "Use skin" or "Use model",14,buttonY,sideWidth,function()
        if not selected or not isElement(state.element) then return end
        local item = selected
        P.close(nil,not (browser and browser.catalog))
        onChoose(item)
    end)
    local workshopButton
    if middleWidth>0 then
        workshopButton = button(state,"Vehicle workshop",22+sideWidth,buttonY,middleWidth,function()
            if not selected or not isElement(state.element) then return end
            local item = selected
            local draft,palette = {model=item.model,customModel=item.customModel},{getVehicleColor(state.element,true)}
            vehicleBrowser.customModel=item.customModel
            vehicleBrowser.filter,vehicleBrowser.rotate = guiGetText(filter),state.stage.autoRotate
            -- The workshop borrows the preview until a placement is accepted.
            local release=state.releaseModel
            state.releaseModel=nil
            P.close()
            local function reopen()
                if release then release() end
                P.browse(title,kind,rows,item.model,onChoose,onClose,vehicleBrowser)
            end
            if not dyomOpenVehicleWorkshop(draft,palette,function(changes)
                for key,value in pairs(changes) do draft[key] = value end
                return true
            end,function(applied)
                if not applied then return reopen() end
                if release then release(true) end
                onChoose(item,draft,palette)
            end,"Apply & place") then reopen() end
        end)
    end
    button(state,"Close",middleWidth>0 and 30+sideWidth+middleWidth or math.floor(w/2)+5,buttonY,sideWidth,P.close)
    local rotate = not vehicleBrowser or vehicleBrowser.rotate~=false
    state.stage.autoRotate = rotate
    state.rotate = guiCreateCheckBox(14,
        browser and h-36 or h-72,w-28,24,"Auto rotate",rotate,false,state.window)
    addEventHandler("onClientGUIClick",state.rotate,function(button)
        if button == "left" then state.stage.autoRotate = guiCheckBoxGetSelected(state.rotate) end
    end,false)
    local function status(message,ready)
        guiSetEnabled(use,ready==true)
        if workshopButton then guiSetEnabled(workshopButton,ready==true) end
        guiSetText(state.status,message)
        if browser then
            local extra=base and guiGetVisible(base) and 31 or 0
            guiSetSize(grid,w-28,h-offset-168-extra-(message~="" and 28 or 0),false)
            guiSetPosition(state.status,14,h-96,false)
            if extra>0 then guiSetPosition(base,14,h-99-(message~="" and 28 or 0),false) end
        end
    end
    local function select(item,reason)
        if selected==item and item then return end
        selected=item
        P.destroy(state)
        if state.releaseModel then state.releaseModel(); state.releaseModel=nil end
        state.stage.distance,state.stage.centerZ=nil,0
        guiSetText(name,item and item.name or "")
        if base then
            guiSetVisible(base,custom and item and item.manual==true or false)
            if item and item.manual then guiComboBoxSetSelected(base,item.model and item.model-400 or -1) end
        end
        if not item then return status(reason or "No matching models.") end
        if item.error then return status(item.error) end
        if not item.model then return status("Choose a compatible GTA base vehicle.") end
        local function preview(id)
            if session~=state or selected~=item then return end
            if id and P.model(state,kind,id) then
                state.pendingCJ=kind=="ped" and id==0 and not custom
                status("",true)
            else status("This model could not be loaded.") end
        end
        if custom then
            status("Loading model...")
            state.releaseModel=DyomMissionModels.load(dir,item,item.model,preview,browser.catalog and "lobby" or true)
        else preview(item.model) end
    end
    local function fill()
        local query=guiGetText(filter):lower():match("^%s*(.-)%s*$")
        local previous=selected and (selected.customModel or selected.model) or custom and browser.customModel or initial
        guiGridListClear(grid)
        items={}
        local target,reason
        local list=rows
        if custom then list,reason=catalog.rows(dir) end
        for _,entry in ipairs(list) do
            local item=entry
            if custom and vehicleBrowser and not item.model then
                item=setmetatable({manual=true,model=manualBases[entry.id] or (entry.id==browser.customModel and initial or nil)},{__index=entry})
            end
            if item.name:lower():find(query,1,true) or tostring(item.model or ""):find(query,1,true)
                or (item.keywords and item.keywords:find(query,1,true)) then
                local row=guiGridListAddRow(grid)
                local label=custom and (item.error and "!" or not vehicleBrowser and "-" or tostring(item.model or "?")) or tostring(item.model)
                guiGridListSetItemText(grid,row,1,label,false,false)
                guiGridListSetItemText(grid,row,2,item.name,false,false)
                items[row]=item
                if (item.customModel or item.model)==previous and not target then target=row end
            end
        end
        target=target or 0
        if items[target] then guiGridListSetSelectedItem(grid,target,1) end
        select(items[target],reason or (custom and #list==0 and "Place DFF and TXD files in "..dir.."/ and refresh."))
    end
    if browser then
        local function switch(value)
            custom=value
            selected=nil
            guiSetEnabled(gta,custom)
            guiSetEnabled(mission,not custom and not (browser.catalog and not browser.catalog.key))
            guiSetVisible(refresh,custom)
            guiSetSize(filter,w-28-(custom and 80 or 0),25,false)
            guiGridListSetColumnTitle(grid,idColumn,custom and (vehicleBrowser and "Base" or "") or "ID")
            guiSetText(filter,"")
            fill()
            if custom then catalog.scan(false) end
        end
        gta=button(state,vehicleBrowser and "GTA SA vehicles" or "GTA SA skins",14,59,w/2-17,function() switch(false) end)
        mission=button(state,vehicleBrowser and "Mission vehicles" or "Mission skins",w/2+3,59,w/2-17,function() switch(true) end)
        refresh=button(state,"Refresh",w-88,94,74,function() catalog.scan(true) end)
        if vehicleBrowser then
            base=guiCreateComboBox(14,h-99,w-28,155,"Base vehicle",false,state.window)
            for _,row in ipairs(rows) do guiComboBoxAddItem(base,row.model.." - "..row.name) end
            addEventHandler("onClientGUIComboBoxAccepted",base,function()
                local choice=rows[guiComboBoxGetSelected(base)+1]
                if not choice or not selected or not selected.manual then return end
                manualBases[selected.id]=choice.model
                local item=setmetatable({manual=true,model=choice.model},getmetatable(selected))
                items[guiGridListGetSelectedItem(grid)]=item
                guiGridListSetItemText(grid,guiGridListGetSelectedItem(grid),1,tostring(choice.model),false,false)
                select(item)
            end,false)
        end
        state.catalog=catalog
        state.catalogChanged=function(reason)
            if not custom then return end
            if reason then guiSetText(state.status,reason); return end
            fill()
        end
        switch(custom)
        if vehicleBrowser then guiSetText(filter,vehicleBrowser.filter or "") end
    end
    addEventHandler("onClientGUIChanged",filter,fill,false)
    addEventHandler("onClientGUIClick",grid,function(button)
        if button == "left" then select(items[guiGridListGetSelectedItem(grid)]) end
    end,false)
    fill()
    return true
end

function P.refreshCatalog(catalog,reason)
    if session and session.catalog==catalog and session.catalogChanged then session.catalogChanged(reason) end
end

addEvent("dyom:visualsChanged",false)
addEventHandler("dyom:visualsChanged",resourceRoot,function(reason)
    P.refreshCatalog(DyomMissionModels,reason)
end)

function P.browseActorSkins(initial,onChoose,customModel)
    return P.browse("Actor skins","ped",P.skins(),initial,onChoose,nil,{customModel=customModel})
end

function P.browsePlayerSkins(player,onChoose,onClose)
    return P.browse("Player skins","ped",P.skins(),player.skin or 0,onChoose,onClose,{customModel=player.customModel})
end

function P.browseVehicles(initial,onChoose,customModel)
    return P.browse("Vehicle catalogue","vehicle",P.vehicles(),initial,onChoose,nil,{customModel=customModel})
end

-- Keep placement choices outside saved mission data. Editing an existing
-- actor or vehicle still opens its own model.
local actorChoices=setmetatable({},{__mode="k"})
function P.actorChoice(mission)
    if not actorChoices[mission] then
        actorChoices[mission]={model=0,weapon=0,ammo=500,group="neutral",health=100}
    end
    return actorChoices[mission]
end

function P.browseNewActor(mission,selected,onChoose)
    local choice=P.actorChoice(mission)
    local initial=selected or choice
    return P.browseActorSkins(initial.model,function(item)
        choice.model,choice.customModel=item.model,item.customModel
        onChoose(item)
    end,initial.customModel)
end

local vehicleChoices=setmetatable({},{__mode="k"})
function P.vehicleChoice(mission)
    if not vehicleChoices[mission] then vehicleChoices[mission]={model=410} end
    return vehicleChoices[mission]
end

function P.browseNewVehicle(mission,onChoose)
    local choice=P.vehicleChoice(mission)
    return P.browseVehicles(choice.model,function(item,draft,palette)
        choice.model,choice.customModel=item.model,item.customModel
        onChoose(item,draft,palette)
    end,choice.customModel)
end

function P.animation(model,block,clip,onClose)
    local state,w,h = open("Animation preview",onClose)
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

function P.drawStage(state,ms)
    local el,stage,viewport = state.element,state.stage,state.viewport
    if isElement(el) then
        if not stage.distance then
            local minX,minY,minZ,maxX,maxY,maxZ = getElementBoundingBox(el)
            if minX then
                local width = math.sqrt((maxX-minX)^2+(maxY-minY)^2)
                local height = maxZ-minZ
                stage.centerZ = (minZ+maxZ)/2
                if state.workshopLeft then
                    stage.distance = math.max(state.kind=="vehicle" and 6.2 or 3,math.max(maxX-minX,maxY-minY,height)*2.22)
                    if state.kind=="ped" then stage.distance = stage.distance*1.35 end
                else
                    local viewSize = math.min(viewport.w,viewport.h-82)/sw
                    stage.distance = math.max(3,math.max(width,height+width*0.25)/(viewSize*0.73))
                end
            end
        end
        if stage.autoRotate and not stage.dragX then stage.yaw = (stage.yaw+(ms or 0)*0.024)%360 end
        setElementRotation(el,0,0,stage.yaw,"default",state.kind=="ped")
        if type(setElementLighting) == "function" then setElementLighting(el,1) end
    end
    local distance = (stage.distance or 7)*stage.zoom
    local centerZ = stage.z+(stage.centerZ or 0)
    if not stage.cameraZ then setCameraInterior(0) end
    if state.workshopLeft then
        stage.cameraX,stage.cameraY,stage.cameraZ = P.workshopCamera(stage.x,stage.y,centerZ-0.25,distance,state.workshopLeft)
    else
        local x = stage.x+(stage.panX or 0)
        local y = stage.y+(stage.panY or 0)
        centerZ = centerZ+(stage.panZ or 0)
        stage.cameraX,stage.cameraY,stage.cameraZ = x,y-distance,centerZ+distance*(stage.level and 0 or 0.23)
        setCameraMatrix(stage.cameraX,stage.cameraY,stage.cameraZ,x,y,centerZ,0,stage.fov or 50)
    end
end

addEventHandler("onClientPreRender",root,function(ms)
    -- A release in HUDRender is still displaying the outgoing stage. Only
    -- count complete frames that started after the restore request.
    if restoring then restoring.inFrame=true end
    if not session then return end
    -- The catalogue stage can be outside streaming range until the camera moves.
    if session.pendingCJ and isElement(session.element) and isElementStreamedIn(session.element) then
        DyomPlayerPreview.style(session.element,DyomOptions.defaultCJ)
        session.pendingCJ=nil
    end
    if session.stage then P.drawStage(session,ms)
    else P.draw(session,-0.43,0.27,false) end
end)

addEventHandler("onClientRender",root,function()
    if restoring and restoring.inFrame then
        restoring.inFrame=false
        restoring.frames=restoring.frames-1
        if restoring.frames==0 then restoring=nil end
    end
    if session and session.workshopLeft then P.workshopHint(session.workshopLeft,"Drag to rotate  /  Scroll to zoom") end
end)

addEventHandler("onClientClick",root,function(button,state,x,y)
    if not session or not session.workshopLeft or button ~= "left" then return end
    local stage = session.stage
    if state=="down" and x<session.workshopLeft-12 and y>56 then stage.dragX = x
    elseif state=="up" then stage.dragX = nil end
end)
addEventHandler("onClientCursorMove",root,function(_,_,x)
    local stage = session and session.stage
    if not stage or not stage.dragX or x == stage.dragX then return end
    stage.yaw = (stage.yaw+(x-stage.dragX)*0.45)%360
    stage.dragX,stage.autoRotate = x,false
    guiCheckBoxSetSelected(session.rotate,false)
end)
addEventHandler("onClientKey",root,function(key,down)
    if not session or not down or isMTAWindowActive() then return end
    if key == "escape" or (not session.typing and key:lower() == dyomEditorMenuKey()) then
        P.close()
        cancelEvent()
    elseif session.workshopLeft and (key=="mouse_wheel_up" or key=="mouse_wheel_down") then
        local x = getCursorPosition()
        if x and x*sw<session.workshopLeft then
            local stage = session.stage
            stage.zoom = math.max(0.62,math.min(1.7,stage.zoom+(key=="mouse_wheel_up" and -0.10 or 0.10)))
            cancelEvent()
        end
    end
end,true,"high")
addEventHandler("onClientResourceStop",resourceRoot,function() P.close(false) end)
