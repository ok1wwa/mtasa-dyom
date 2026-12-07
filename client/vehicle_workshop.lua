local D,layout,colors = DyomOptions,DyomLayout,DyomColors
local workshop

local parts = {
    {"bonnet_dummy","Hood",0,{"hood","bonnet","vent"}},
    {"boot_dummy","Trunk",1,{"spoiler","exhaust","rear bumper"}},
    {"door_lf_dummy","L. door",2,{"sideskirt"}},
    {"door_rf_dummy","R. door",3,{"sideskirt"}},
    {"door_lr_dummy","L. rear",4,{"sideskirt"}},
    {"door_rr_dummy","R. rear",5,{"sideskirt"}},
    {"wheel_lf_dummy","Wheels",nil,{"wheel"}},
    {"wheel_rf_dummy","Wheels",nil,{"wheel"}},
    {"bump_front_dummy","Front bumper",nil,{"front bumper","bullbar","lamp"}},
    {"bump_rear_dummy","Rear bumper",nil,{"rear bumper","exhaust"}},
}

function dyomVehicleWorkshopOpen() return workshop ~= nil end

local function closeWorkshop(applied,quiet)
    local w = workshop
    if not w then return end
    workshop = nil
    dyomCloseVehicleColorPicker(false)
    if isElement(w.vehicle) then destroyElement(w.vehicle) end
    if isElement(w.window) then destroyElement(w.window) end
    if not quiet then
        if isElement(w.target) then setCameraTarget(w.target) else setCameraMatrix(unpack(w.camera)) end
        setCameraInterior(w.cameraInterior)
        layout.setVisible(w.wasVisible)
        if w.onClose then w.onClose(applied) end
    end
end

local function updateCamera(w)
    local distance = w.distance*w.zoom
    local shift = math.max(0,0.5-(w.left-14)/w.sw*0.5)*distance*0.98
    setCameraMatrix(w.x+shift,w.y-distance,w.z+distance*0.32,w.x+shift,w.y,w.z+0.25,0,50)
end

function dyomOpenVehicleWorkshop(row,basePalette,onApply,onClose)
    if workshop or dyomCameraBusy() or dyomColorPickerOpen() then return false end
    local x,y,z = getElementPosition(localPlayer)
    z = z+85
    local car = createVehicle(row.model,x,y,z,0,0,35)
    if not car then return false end
    setElementDimension(car,getElementDimension(localPlayer))
    setElementInterior(car,0)
    setElementFrozen(car,true)
    setElementCollisionsEnabled(car,false)
    if basePalette then setVehicleColor(car,unpack(basePalette)) end
    local draft = {}
    for k,v in pairs(row) do draft[k] = v end
    local baseColors,baseLights = {getVehicleColor(car,true)},{getVehicleHeadLightColor(car)}
    D.applyVehiclePaint(car,draft)
    D.applyVehicleParts(car,draft)
    local slots = D.vehicleUpgradeCatalog(car)
    local choices = {
        {name="Body paint",hex="paintPrimaryHex",preset="paintPrimary"},
        {name="Accent paint",hex="paintSecondaryHex",preset="paintSecondary"},
        {name="Headlights",hex="headlightHex"},
        {name="Paintjobs",paint=true},
        {name="Number plate",plate=true},
    }
    local installed = {}
    for slot=0,16 do
        if slots[slot] then
            choices[#choices+1] = {name=getVehicleUpgradeSlotName(slot) or ("Slot " .. slot),slot=slot}
            local id = getVehicleUpgradeOnSlot(car,slot)
            if id and id >= 1000 then installed[slot] = id end
        end
    end

    local sw,sh = guiGetScreenSize()
    local width,height = math.min(390,math.floor(sw*0.46)),math.min(525,sh-28)
    local left,top = sw-width-14,math.floor((sh-height)/2)
    local window = guiCreateWindow(left,top,width,height,"Vehicle workshop",false)
    guiWindowSetSizable(window,false)
    guiWindowSetMovable(window,false)
    local w = {
        vehicle=car,window=window,sw=sw,sh=sh,left=left,x=x,y=y,z=z,yaw=35,zoom=1,distance=11,
        camera={getCameraMatrix()},target=getCameraTarget(),cameraInterior=getCameraInterior(),
        wasVisible=guiGetVisible(layout.window),onClose=onClose,draft=draft,hotspots={},doors={},
    }
    workshop = w
    layout.setVisible(false)
    showCursor(true)
    setCameraInterior(0)
    updateCamera(w)

    local function clicked(element,fn)
        addEventHandler("onClientGUIClick",element,function(button,state)
            if button=="left" and (not state or state=="up") then fn() end
        end,false)
    end
    local title = guiCreateLabel(14,32,width-28,22,getVehicleNameFromModel(row.model),false,window)
    guiSetFont(title,"default-bold-small")
    guiLabelSetColor(title,235,201,138)
    local category = guiCreateComboBox(14,62,width-28,190,"",false,window)
    for _,entry in ipairs(choices) do guiComboBoxAddItem(category,entry.name) end
    local list = guiCreateGridList(14,96,width-28,height-231,false,window)
    guiGridListSetSortingEnabled(list,false)
    guiGridListAddColumn(list,"Option",0.76)
    guiGridListAddColumn(list,"ID",0.16)
    local plate = guiCreateEdit(14,99,width-28,30,draft.plateText or "",false,window)
    guiEditSetMaxLength(plate,8)
    local status = guiCreateLabel(14,height-126,width-28,35,"",false,window)
    guiLabelSetHorizontalAlign(status,"left",true)
    local colours = guiCreateButton(14,height-89,math.floor(width*0.52)-14,28,"Custom RGB",false,window)
    local rotate = guiCreateCheckBox(math.floor(width*0.52)+4,height-87,math.floor(width*0.48)-18,24,"Auto rotate",true,false,window)
    local apply = guiCreateButton(14,height-43,math.floor(width/2)-19,29,"Apply",false,window)
    local cancel = guiCreateButton(math.floor(width/2)+5,height-43,math.floor(width/2)-19,29,"Cancel",false,window)
    w.rotate = rotate

    local current,ids = 1,{}
    local function selectCategory(index)
        local entry = choices[index]
        if not entry then return end
        current,ids = index,{}
        setVehicleOverrideLights(car,entry.hex=="headlightHex" and 2 or 0)
        guiComboBoxSetSelected(category,index-1)
        guiSetVisible(list,not entry.plate)
        guiSetVisible(plate,entry.plate==true)
        guiGridListClear(list)
        local function add(label,id,selected)
            local line = guiGridListAddRow(list)
            ids[line] = id
            guiGridListSetItemText(list,line,1,label,false,false)
            if id >= 0 then guiGridListSetItemText(list,line,2,tostring(id),false,true) end
            if selected then guiGridListSetSelectedItem(list,line,1) end
        end
        if entry.hex then
            local chosen = draft[entry.hex] or ""
            local rgb = entry.preset and colors.resolveChannel(chosen,draft[entry.preset])
            if rgb then chosen = colors.toHex(unpack(rgb)) end
            for i,preset in ipairs(colors.PRESETS) do
                add(preset.name,-i,chosen==preset.hex)
                local red,green,blue = colors.parseHex(preset.hex)
                if red then
                    local line = guiGridListGetRowCount(list)-1
                    guiGridListSetItemText(list,line,2,"■",false,false)
                    guiGridListSetItemColor(list,line,2,red,green,blue)
                end
            end
            guiSetText(status,"Choose a colour or open Custom RGB.")
        elseif entry.paint then
            local jobs = D.vehiclePaintjobs(row.model)
            for _,id in ipairs(jobs) do
                add(id<0 and "Default paint" or ("Paintjob " .. (id+1)),id,
                    id == ((draft.paintjob or -1) == 3 and -1 or (draft.paintjob or -1)))
            end
            guiSetText(status,#jobs==1 and "This model has no factory paintjobs." or "Select a paintjob to preview it.")
        elseif entry.plate then
            guiSetText(status,"Up to 8 characters. Leave blank for the original plate.")
        else
            add("Factory part",-1,not installed[entry.slot])
            for _,id in ipairs(slots[entry.slot]) do
                local name = engineGetModelNameFromID(id)
                add(name and name ~= "" and name or ("Part " .. id),id,installed[entry.slot]==id)
            end
            guiSetText(status,"Select a compatible part to preview it.")
        end
    end
    addEventHandler("onClientGUIComboBoxAccepted",category,function()
        selectCategory(guiComboBoxGetSelected(category)+1)
    end,false)
    clicked(list,function()
        local line = guiGridListGetSelectedItem(list)
        local id,entry = ids[line],choices[current]
        if id == nil or entry.plate then return end
        if entry.hex then
            local preset = colors.PRESETS[-id]
            draft[entry.hex] = preset.hex
            if entry.preset then draft[entry.preset] = "Default" end
            setVehicleColor(car,unpack(baseColors))
            setVehicleHeadLightColor(car,unpack(baseLights))
            D.applyVehiclePaint(car,draft)
            setVehicleOverrideLights(car,entry.hex=="headlightHex" and 2 or 0)
        elseif entry.paint then
            if setVehiclePaintjob(car,id < 0 and 3 or id) then
                draft.paintjob = id
            else guiSetText(status,"This paintjob could not be applied.") end
        else
            local previous = installed[entry.slot]
            if previous then removeVehicleUpgrade(car,previous) end
            if id < 0 or addVehicleUpgrade(car,id) then
                installed[entry.slot] = id >= 0 and id or nil
            else
                if previous then addVehicleUpgrade(car,previous) end
                guiSetText(status,"This part could not be fitted.")
            end
        end
    end)
    local factoryPlate = getVehiclePlateText(car)
    addEventHandler("onClientGUIChanged",plate,function()
        local value = guiGetText(plate)
        if value:find("[^A-Za-z0-9 %-]") then return end
        setVehiclePlateText(car,value=="" and (factoryPlate or " ") or value)
    end,false)
    clicked(colours,function()
        guiSetVisible(window,false)
        setVehicleOverrideLights(car,2)
        dyomOpenVehicleColorPicker(draft,car,nil,{
            right=true,defaultColors=baseColors,defaultHeadlights=baseLights,
            onClose=function()
                if workshop ~= w then return end
                setVehicleOverrideLights(car,0)
                selectCategory(current)
                guiSetVisible(window,true)
                guiBringToFront(window)
            end,
        })
    end)
    clicked(cancel,function() closeWorkshop(false) end)
    clicked(apply,function()
        local value = guiGetText(plate)
        if value:find("[^A-Za-z0-9 %-]") then return guiSetText(status,"Use letters, digits, spaces or hyphens on the plate.") end
        local changes = {
            paintPrimary=draft.paintPrimary,paintSecondary=draft.paintSecondary,
            paintPrimaryHex=draft.paintPrimaryHex,paintSecondaryHex=draft.paintSecondaryHex,
            headlightHex=draft.headlightHex,paintjob=draft.paintjob or -1,
            upgrades=D.vehicleUpgradeList(installed),rims=0,plateText=value,
        }
        local ok,reason = onApply(changes)
        if ok == false then return guiSetText(status,reason or "Could not apply the changes.") end
        closeWorkshop(true)
    end)
    w.selectPart = function(part)
        local _,_,door,hints = unpack(part)
        if door then
            w.doors[door] = not w.doors[door]
            setVehicleDoorOpenRatio(car,door,w.doors[door] and 1 or 0,280)
        end
        for _,hint in ipairs(hints) do
            for i,entry in ipairs(choices) do
                if entry.slot and entry.name:lower():find(hint,1,true) then return selectCategory(i) end
            end
        end
        if door==0 then selectCategory(1) end
    end
    selectCategory(1)
    guiBringToFront(window)
    return true
end

addEventHandler("onClientPreRender",root,function(ms)
    local w = workshop
    if not w then return end
    if not isElement(w.vehicle) then return closeWorkshop(false) end
    if not w.measured then
        local a,b,c,d,e,f = getElementBoundingBox(w.vehicle)
        if a then
            w.distance = math.max(6.2,math.max(d-a,e-b,f-c)*2.22)
            w.measured = true
        end
    end
    if guiCheckBoxGetSelected(w.rotate) and not dyomColorPickerOpen() then w.yaw = (w.yaw+ms*0.018)%360 end
    setElementRotation(w.vehicle,0,0,w.yaw)
    updateCamera(w)
end)

addEventHandler("onClientRender",root,function()
    local w = workshop
    if not w then return end
    dxDrawRectangle(14,14,w.left-28,38,tocolor(17,21,23,230))
    dxDrawRectangle(14,14,4,38,tocolor(232,185,93))
    dxDrawText("Drag to rotate  /  Scroll to zoom  /  Click a part",28,14,w.left-14,52,
        tocolor(241,234,216),1,"default-bold","left","center",true)
    w.hotspots = {}
    if dyomColorPickerOpen() then return end
    local components = getVehicleComponents(w.vehicle) or {}
    for _,part in ipairs(parts) do
        if components[part[1]] ~= nil then
            local x,y,z = getVehicleComponentPosition(w.vehicle,part[1],"world")
            local sx,sy,depth
            if x then sx,sy,depth = getScreenFromWorldPosition(x,y,z) end
            if sx and sx>35 and sx<w.left-70 and sy>66 and sy<w.sh-28 then
                w.hotspots[#w.hotspots+1] = {part=part,x=sx,y=sy,depth=depth or 0}
            end
        end
    end
    table.sort(w.hotspots,function(a,b) return a.depth > b.depth end)
    for _,spot in ipairs(w.hotspots) do
        dxDrawRectangle(spot.x-4,spot.y-9,90,19,tocolor(24,28,30,215))
        dxDrawRectangle(spot.x-4,spot.y-9,3,19,tocolor(232,185,93))
        dxDrawText(spot.part[2],spot.x+6,spot.y-9,spot.x+82,spot.y+10,
            tocolor(246,239,220),1,"default","left","center")
    end
end)

addEventHandler("onClientClick",root,function(button,state,x,y)
    local w = workshop
    if not w or button ~= "left" then return end
    if state=="down" and x<w.left-12 and y>56 and not dyomColorPickerOpen() then
        w.drag = {x=x,y=y,last=x,moved=false}
    elseif state=="up" and w.drag then
        if not w.drag.moved then
            for i=#w.hotspots,1,-1 do
                local spot = w.hotspots[i]
                if x>=spot.x-4 and x<=spot.x+86 and math.abs(y-spot.y)<=10 then
                    w.selectPart(spot.part)
                    break
                end
            end
        end
        w.drag = nil
    end
end)

addEventHandler("onClientCursorMove",root,function(_,_,x,y)
    local w = workshop
    local drag = w and w.drag
    if not drag or not getKeyState("mouse1") then return end
    if math.abs(x-drag.x)+math.abs(y-drag.y)>5 then drag.moved = true end
    if drag.moved then
        guiCheckBoxSetSelected(w.rotate,false)
        w.yaw = (w.yaw+(x-drag.last)*0.45)%360
    end
    drag.last = x
end)

addEventHandler("onClientKey",root,function(key,down)
    if not workshop or not down or isMTAWindowActive() then return end
    if key==dyomEditorMenuKey() then
        cancelEvent()
        if dyomColorPickerOpen() then dyomCloseVehicleColorPicker(false)
        else closeWorkshop(false) end
    elseif not dyomColorPickerOpen() and (key=="mouse_wheel_up" or key=="mouse_wheel_down") then
        local x = getCursorPosition()
        if x and x*workshop.sw<workshop.left then
            workshop.zoom = math.max(0.62,math.min(1.7,workshop.zoom+(key=="mouse_wheel_up" and -0.10 or 0.10)))
            cancelEvent()
        end
    end
end)

addEventHandler("dyom:started",resourceRoot,function() closeWorkshop(false,true) end,true,"high")
addEventHandler("onClientResourceStop",resourceRoot,function() closeWorkshop(false) end)
