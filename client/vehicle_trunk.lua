local T = DyomTrunk
local inMission, pending, view, returning = false
local selected, hovered, candidate = 1
local yellow = tocolor(255,215,95)
local white = tocolor(248,246,236)
local muted = tocolor(176,178,180)
local hitAreas, modelAreas = {},{}
local lightOnMs, lightOffMs = 75,30
local lightTexture
local panelControls = {"fire","aim_weapon","next_weapon","previous_weapon","enter_exit"}
local columns = 3
local rows = T.slotCount/columns
local shortcuts = {}
for i=1,T.slotCount do shortcuts[tostring(i)] = i end
local directions = {
    arrow_l={-1,0},arrow_r={1,0},arrow_u={0,-1},arrow_d={0,1},
    pov_left={-1,0},pov_right={1,0},pov_up={0,-1},pov_down={0,1},
}

-- Spectating can start while the trunk is still blending back to GTA.
local function watchingOther()
    local target = getCameraTarget()
    return target and target~=localPlayer
end

local function blocked()
    return not inMission or isPedDead(localPlayer) or isPedInVehicle(localPlayer) or watchingOther()
        or getElementData(localPlayer,"dyom:incapacitated") or isElementFrozen(localPlayer)
        or (dyomCameraBusy and dyomCameraBusy())
end

local function cameraOwnedElsewhere()
    return dyomCameraBusy and dyomCameraBusy()
end

local function resetCamera()
    if not watchingOther() and not cameraOwnedElsewhere() then setCameraTarget(localPlayer) end
end

local pickupModels = {health=1240,armour=1242}

-- Distances are in vehicle-local units. Each model can independently override
-- the tray depth and height, slot spacing, prop size, and camera position.
local modelLayouts = {
    [404]={trayDepth=0.62, rowGap=0.40, cameraHeight=1.75}, -- Perennial
    [405]={trayDepth=0.88, rowGap=0.28, columnOffset=0.31, propSize=0.30}, -- Sentinel
    [409]={trayDepth=0.72, columnOffset=0.34, cameraDistance=2.95}, -- Stretch
    [458]={trayDepth=0.64, rowGap=0.42, cameraHeight=1.75}, -- Solair
    [489]={trayDepth=0.66, columnOffset=0.36, floorOffset=0.34, cameraHeight=1.80}, -- Rancher
    [505]={trayDepth=0.66, columnOffset=0.36, floorOffset=0.34, cameraHeight=1.80}, -- Rancher
    [561]={trayDepth=0.60, rowGap=0.40, cameraHeight=1.70}, -- Stratum
}

local function removeTrunkProp(state, index)
    local prop = state.props[index]
    if prop and isElement(prop.object) then destroyElement(prop.object) end
    state.props[index] = nil
end

local function syncTrunkProps(state)
    local vehicle = state.vehicle
    if not isElement(vehicle) then return end
    local matrix = getElementMatrix(vehicle)
    if not matrix then return end
    for i=1,T.slotCount do
        local slot = state.slots[i]
        local pickup = slot and pickupModels[slot.item]
        local model = pickup or (slot and T.weaponModel(T.base(slot.item)))
        if model and not pickup and type(slot.item)=="string" then
            model=DyomMissionModels.id("weapons",model,slot.item)
        end
        local old = state.props[i]
        if old and (old.model ~= model or not isElement(old.object)) then
            removeTrunkProp(state,i)
        end
        if model and not state.props[i] then
            local x = ((i-1)%columns-1)*state.columnOffset
            local y = state.bootY+(i <= columns and 0.5 or -0.5)*state.rowGap
            local z = state.bootZ
            local wx,wy,wz = T.world(matrix,x,y,z)
            local object = createObject(model,wx,wy,wz)
            if object then
                setElementDimension(object,getElementDimension(vehicle))
                setElementInterior(object,getElementInterior(vehicle))
                setElementCollisionsEnabled(object,false)
                local minX,minY,minZ,maxX,maxY,maxZ = getElementBoundingBox(object)
                local scale,pitch,yaw = state.propSize or 0.55,0,i%2 == 1 and -12 or 12
                if minX then
                    local width,length,height = maxX-minX,maxY-minY,maxZ-minZ
                    local size = math.max(width,length,height)
                    if size > 0 then scale = math.min(1,(state.propSize or 0.34)/size) end
                    if not pickup then
                        -- Orient long weapons down the tray to keep both columns clear.
                        if width > length and width >= height then yaw = yaw+90
                        elseif height > length then pitch = 90 end
                    end
                end
                -- Stand the two GTA pickup models upright on the tray.
                if pickup then z = z+(minZ and -minZ*scale or 0.12) end
                setObjectScale(object,scale)
                if attachElements(object,vehicle,x,y,z,pitch,0,yaw) then
                    state.props[i] = {object=object,model=model,x=x,y=y,centerZ=pickup and (minZ and (minZ+maxZ)*scale/2 or 0) or 0}
                else
                    destroyElement(object)
                end
            end
        end
    end
end

-- Only expose visual props that this client can see in the trunk view.
function T.visitVisibleProps(visit)
    if not view then return end
    for _,prop in pairs(view.props) do
        if isElement(prop.object) then
            visit(prop.object,view.vehicle,getElementAttachedOffsets(prop.object))
        end
    end
end

local function closeView(smooth, notify)
    local current = view
    if not current then
        if not smooth and returning then returning = nil; resetCamera() end
        return
    end
    view,hitAreas,modelAreas = nil,{},{}
    for i=1,T.slotCount do removeTrunkProp(current,i) end
    showCursor(false)
    if not cameraOwnedElsewhere() then
        for control,enabled in pairs(current.controls) do toggleControl(control,enabled) end
    end
    if notify then triggerServerEvent("dyom:trunkClose",resourceRoot,current.token) end
    if not current.camera then return end
    if smooth and not cameraOwnedElsewhere() then
        returning = {from={getCameraMatrix()},target=current.standard,start=getTickCount()}
    else
        resetCamera()
    end
end

local function acceptsInput()
    return not (isMTAWindowActive() or guiGetInputEnabled())
end

local function clearPath(ax,ay,az,bx,by,bz,vehicle,checkPeds)
    return isLineOfSightClear(ax,ay,az,bx,by,bz,true,true,checkPeds == true,true,false,false,false,vehicle)
end

local function textAt(text,x,y,w,h,color,scale,align)
    dxDrawText(text,x+1,y+1,x+w+1,y+h+1,tocolor(0,0,0,215),scale,"default-bold",align,"center",true)
    dxDrawText(text,x,y,x+w,y+h,color,scale,"default-bold",align,"center",true)
end

local function baseModel(vehicle)
    return DyomMissionModels and DyomMissionModels.base(vehicle) or getElementModel(vehicle)
end

local function findTrunk()
    candidate = nil
    if blocked() or pending or view or returning or not acceptsInput() or isCursorShowing() then return end
    local px,py,pz = getElementPosition(localPlayer)
    local limit = T.openRadius
    for _,vehicle in ipairs(getElementsByType("vehicle",root,true)) do
        if getElementDimension(vehicle) == getElementDimension(localPlayer)
            and getElementInterior(vehicle) == getElementInterior(localPlayer) then
            local data = getElementData(vehicle,T.dataKey,false)
            local spec = data and T.profile(baseModel(vehicle))
            local matrix = spec and getElementMatrix(vehicle)
            if matrix then
                local x,y,z = T.point(matrix,spec)
                local range = getDistanceBetweenPoints3D(x,y,z,px,py,pz)
                if range <= limit and T.isBehind(matrix,spec,px,py) then
                    local bx,by,bz = T.world(matrix,0,-spec.rear,spec.height)
                    local available,reason = T.vehicleAvailable(vehicle,matrix,spec)
                    if available and not clearPath(px,py,pz,bx,by,bz,vehicle) then
                        available,reason = false,"No room to open the trunk"
                    end
                    candidate = {vehicle=vehicle,data=data,matrix=matrix,spec=spec,available=available,reason=reason}
                    limit = range
                end
            end
        end
    end
    return candidate
end

-- Keep E from firing a second mission interaction in the same frame.
function dyomTrunkCapturesInteract()
    return view ~= nil or pending ~= nil
end

-- The close animation still owns the camera after the keys are released.
function dyomTrunkCameraBusy()
    return dyomTrunkCapturesInteract() or returning ~= nil
end

local function drawPrompt(sw,sh)
    if not candidate then return end
    local c = candidate
    local prompt = c.reason or (c.data.locked and "Locked trunk [E]" or "Open trunk [E]")
    if c.data.marker then
        local _,rear = getElementBoundingBox(c.vehicle)
        local bootX,_,bootZ = getVehicleComponentPosition(c.vehicle,"boot_dummy","root")
        local height = math.min(bootZ or c.spec.height,c.spec.height)-0.24
        local bx,by,bz = T.world(c.matrix,bootX or 0,(rear or -c.spec.rear)-0.08,height)
        local x,y = getScreenFromWorldPosition(bx,by,bz)
        if x then
            textAt("▼",x-18,y-12,36,24,yellow,1.3,"center")
            textAt(prompt,x-125,y+11,250,24,white,1,"center")
            return
        end
    end
    textAt(prompt,sw/2-145,sh*0.69,290,24,white,1,"center")
end

local function equippedWeapon()
    local weaponSlot = getPedWeaponSlot(localPlayer)
    local weapon = getPedWeapon(localPlayer,weaponSlot)
    if not T.weaponModel(weapon) then return end
    if T.weaponUsesAmmo(weaponSlot) and (getPedTotalAmmo(localPlayer,weaponSlot) or 0) < 1 then return end
    return weapon
end

local function slotDetails(slot, equipped)
    if not slot then
        if equipped then
            local tag=getElementData(localPlayer,"dyom:weaponVariant",false)
            return "Empty","Store "..T.itemName(T.equippedItem(localPlayer,equipped,tag)),true
        end
        return "Empty","",false
    end
    local item, amount = slot.item,slot.amount
    local name = T.itemName(item)
    if item == "health" then
        local full = getElementHealth(localPlayer) >= DyomOptions.healthLimit(localPlayer)-0.01
        return name,full and "Health already full" or "+"..amount.." health",not full
    elseif item == "armour" then
        local full = getPedArmor(localPlayer) >= 100
        return name,full and "Armour already full" or "+"..amount.." armour",not full
    end
    item=T.base(item)
    local weaponSlot = getSlotFromWeapon(item)
    if not weaponSlot then return name,"Unavailable in MTA",false end
    local previous = getPedWeapon(localPlayer,weaponSlot)
    local ammo = T.weaponUsesAmmo(weaponSlot)
    local replacement=T.replacement(localPlayer,previous,slot.item,getElementData(localPlayer,"dyom:weaponVariant",false))
    if replacement then
        return name,("Replaces %s%s"):format(T.itemName(replacement),ammo and (" · "..amount.." ammo") or ""),true,replacement
    end
    return name,ammo and ((previous == item and "+" or "")..amount.." ammo") or "Equip",true
end

local function pick(index)
    if not view or getTickCount()-view.start < T.openDuration or not view.loaded then return end
    local slot = view.slots[index]
    if not slot then
        local weapon = equippedWeapon()
        if weapon then triggerServerEvent("dyom:trunkStore",resourceRoot,view.token,index,weapon) end
        return
    end
    local _,_,usable,replacement = slotDetails(slot)
    if not usable then return end
    if replacement and (view.confirmIndex ~= index or view.confirmWeapon ~= replacement) then
        view.confirmIndex,view.confirmWeapon = index,replacement
        return
    end
    view.confirmIndex = nil
    triggerServerEvent("dyom:trunkTake",resourceRoot,view.token,index,replacement,slot.revision)
end

local function blend(from,to,t)
    local matrix = {}
    local eased = t*t*(3-2*t)
    for i=1,6 do matrix[i] = from[i]+(to[i]-from[i])*eased end
    setCameraMatrix(unpack(matrix))
end

local function drawSlotIcon(item, x,y,size,color)
    dxDrawRectangle(x,y,size,size,tocolor(17,19,21,230))
    if item == "health" then
        local center = size/2
        dxDrawRectangle(x+center-size*0.26,y+center-size*0.07,size*0.52,size*0.14,color)
        dxDrawRectangle(x+center-size*0.07,y+center-size*0.26,size*0.14,size*0.52,color)
    elseif item == "armour" then
        dxDrawImage(x+size*0.12,y+size*0.12,size*0.76,size*0.76,"client/ui/armour.png",0,0,0,color)
    elseif item then
        dxDrawImage(x+size*0.08,y+size*0.08,size*0.84,size*0.84,("client/ui/weapons/%d.png"):format(T.base(item)),0,0,0,color)
    else
        dxDrawRectangle(x+size*0.33,y+size*0.48,size*0.34,size*0.04,color)
    end
end

local function drawPanel(sw,sh)
    local scale = math.max(0.55,math.min(1.5,sh/850,sw/864))
    local w,h = 840*scale,212*scale
    local x,y = (sw-w)/2,sh-h-18*scale
    dxDrawRectangle(x,y,w,h,tocolor(17,19,21,230))
    textAt("TRUNK",x+12*scale,y+6*scale,w-24*scale,20*scale,yellow,1.12*scale,"left")

    local gap,pad = 8*scale,12*scale
    local cellW,cellH = (w-2*pad-(columns-1)*gap)/columns,66*scale
    local iconSize = 48*scale
    local equipped = equippedWeapon()
    for i=1,T.slotCount do
        local slot = view.slots[i]
        local name,detail,usable = slotDetails(slot,equipped)
        local left = x+pad+((i-1)%columns)*(cellW+gap)
        local top = y+32*scale+math.floor((i-1)/columns)*(cellH+gap)
        local active = selected == i
        local border = active and yellow or tocolor(86,89,92)
        local iconColor = usable and (active and yellow or white) or muted
        dxDrawRectangle(left,top,cellW,cellH,border)
        dxDrawRectangle(left+1,top+1,cellW-2,cellH-2,active and tocolor(42,43,42) or tocolor(31,34,37))
        drawSlotIcon(slot and slot.item,left+gap,top+(cellH-iconSize)/2,iconSize,iconColor)

        local labelX = left+iconSize+2*gap
        local labelW = cellW-iconSize-5*gap
        local nameY = top+(detail ~= "" and 10 or 21)*scale
        textAt(name,labelX,nameY,labelW,24*scale,slot and white or muted,1.18*scale,"left")
        if view.confirmIndex == i then detail = "Replace your equipped weapon?" end
        if detail ~= "" then
            textAt(detail,labelX,top+35*scale,cellW-iconSize-3*gap,20*scale,
                usable and white or muted,1.04*scale,"left")
        end
        textAt(tostring(i),left+cellW-3*gap,top+9*scale,2*gap,20*scale,
            active and yellow or muted,1.0*scale,"right")
        hitAreas[#hitAreas+1] = {i=i,x=left,y=top,w=cellW,h=cellH}
    end
    local action = view.confirmIndex == selected and "Confirm (LMB)"
        or (not view.slots[selected] and equipped and "Store (LMB)" or "Take (LMB)")
    local footerY = y+179*scale
    local footerW = (w-2*pad-gap)/2
    textAt(action,x+pad,footerY,footerW,24*scale,white,1.0*scale,"center")
    textAt("Close (RMB)",x+pad+footerW+gap,footerY,footerW,24*scale,white,1.0*scale,"center")
end

local function drawSlotLight(matrix, prop, brightness)
    if lightTexture == nil then lightTexture = dxCreateTexture("client/ui/trunk-light.png","argb",false,"clamp") end
    if not lightTexture then return end
    local z = view.bootZ+0.015
    local ax,ay,az = T.world(matrix,prop.x,prop.y-0.13,z)
    local bx,by,bz = T.world(matrix,prop.x,prop.y+0.13,z)
    local fx,fy,fz = T.world(matrix,prop.x,prop.y,z+1)
    -- The prefx stage depth-tests against vehicles and characters.
    dxDrawMaterialLine3D(ax,ay,az,bx,by,bz,lightTexture,0.26,tocolor(255,215,95,math.floor(210*brightness)),"prefx",fx,fy,fz)
end

local function drawModelTargets(sh)
    modelAreas = {}
    if not view.camera then return end
    local cx,cy,cz = getCameraMatrix()
    for i,prop in pairs(view.props) do
        if isElement(prop.object) then
            local x,y,z = getElementPosition(prop.object)
            z = z+prop.centerZ
            local sx,sy = getScreenFromWorldPosition(x,y,z)
            if sx and clearPath(cx,cy,cz,x,y,z,view.vehicle,true) then
                local distance = getDistanceBetweenPoints3D(cx,cy,cz,x,y,z)
                local radius = math.max(12,math.min(sh*0.05,sh*0.11/math.max(distance,1)))
                modelAreas[i] = {x=sx,y=sy,radius=radius}
            end
        end
    end
end

local function pointer(x,y)
    for _,area in ipairs(hitAreas) do
        if x >= area.x and x <= area.x+area.w and y >= area.y and y <= area.y+area.h then return area.i end
    end
    local nearest, best
    for i,area in pairs(modelAreas) do
        local dx,dy = x-area.x,y-area.y
        local distance = dx*dx+dy*dy
        if distance <= area.radius*area.radius and (not best or distance < best) then
            nearest,best = i,distance
        end
    end
    return nearest
end

local function animateSlotLights(sw,sh,matrix,now)
    local elapsed = now-(view.lightTick or now)
    view.lightTick = now
    local x,y = getCursorPosition()
    local target = x and pointer(x*sw,y*sh)
    for i,prop in pairs(view.props) do
        if isElement(prop.object) then
            local brightness = prop.brightness or 0
            if target == i then
                brightness = math.min(1,brightness+elapsed/lightOnMs)
            else
                brightness = math.max(0,brightness-elapsed/lightOffMs)
            end
            prop.brightness = brightness
            if brightness > 0 then drawSlotLight(matrix,prop,brightness) end
        end
    end
end

for _,name in ipairs({"trunkOpened","trunkSlots","trunkClosed","trunkRejected"}) do addEvent("dyom:"..name,true) end

addEventHandler("dyom:trunkRejected",resourceRoot,function() pending = nil end)

addEventHandler("dyom:trunkOpened",resourceRoot,function(vehicle,token)
    local request = pending
    pending = nil
    if not request or request.vehicle ~= vehicle or blocked() or not isElement(vehicle) or isCursorShowing() then
        return triggerServerEvent("dyom:trunkClose",resourceRoot,token)
    end
    local matrix = getElementMatrix(vehicle)
    local model = baseModel(vehicle)
    local spec = T.profile(model)
    if not matrix or not spec then return triggerServerEvent("dyom:trunkClose",resourceRoot,token) end
    local _,rear = getElementBoundingBox(vehicle)
    rear = rear or -spec.rear
    local bootX,_,bootZ = getVehicleComponentPosition(vehicle,"boot_dummy","root")
    local layout = modelLayouts[model] or {}
    local trayY,trayZ = rear+(layout.trayDepth or 0.57),spec.height-0.18
    if bootX then trayZ = bootZ-(layout.floorOffset or 0.24) end
    local cameraX = layout.cameraX or spec.width*0.65
    local cameraY = rear-(layout.cameraDistance or 2.65)
    local cameraZ = trayZ+(layout.cameraHeight or 1.6)
    local cx,cy,cz = T.world(matrix,cameraX,cameraY,cameraZ)
    local lx,ly,lz = T.world(matrix,0,trayY,trayZ+0.06)
    local camera = bootX and clearPath(lx,ly,lz,cx,cy,cz,vehicle)
    returning = nil
    local px,py = getElementPosition(localPlayer)
    view = {vehicle=vehicle,token=token,spec=spec,start=getTickCount(),slots={},camera=camera,
        standard={getCameraMatrix()},target={cx,cy,cz,lx,ly,lz},origin=matrix[4],controls={},
        playerStart={px,py},bootY=trayY,bootZ=trayZ,props={},
        columnOffset=layout.columnOffset or spec.width*0.66,rowGap=layout.rowGap or 0.36,propSize=layout.propSize}
    for _,control in ipairs(panelControls) do
        view.controls[control] = isControlEnabled(control)
        toggleControl(control,false)
    end
    selected,hovered = 1,nil
    -- Keep movement active so stepping away can close the view.
    showCursor(true,false)
end)

addEventHandler("dyom:trunkSlots",resourceRoot,function(token,slots)
    if view and view.token == token then
        view.slots,view.loaded = slots,true
        view.confirmIndex = nil
        modelAreas = {}
        syncTrunkProps(view)
    end
end)
addEventHandler("dyom:modelFallbacks",resourceRoot,function()
    if view and view.loaded then syncTrunkProps(view) end
end,true,"low")
addEventHandler("dyom:trunkClosed",resourceRoot,function(token,smooth)
    if view and view.token == token then closeView(smooth,false) end
end)

addEventHandler("onClientRender",root,function()
    local now = getTickCount()
    local sw,sh = guiGetScreenSize()
    if returning then
        local t = (now-returning.start)/250
        if t >= 1 or blocked() then returning = nil; resetCamera()
        else blend(returning.from,returning.target,t) end
    end
    if pending and now-pending.start > 2000 then pending = nil end
    if not view then
        if dyomInputUses and dyomInputUses("e") then return end
        findTrunk()
        drawPrompt(sw,sh)
        return
    end

    local vehicle,spec = view.vehicle,view.spec
    if blocked() or not isElement(vehicle) or not isElementStreamedIn(vehicle)
        or getElementDimension(vehicle) ~= getElementDimension(localPlayer)
        or getElementInterior(vehicle) ~= getElementInterior(localPlayer) then
        return closeView(false,true)
    end
    local matrix = getElementMatrix(vehicle)
    if not T.vehicleAvailable(vehicle,matrix,spec) or T.vehicleMoved(matrix,view.origin) then
        return closeView(false,true)
    end
    local x,y,z = T.point(matrix,spec)
    local px,py,pz = getElementPosition(localPlayer)
    local elapsed = now-view.start
    if elapsed < T.openDuration then view.playerStart[1],view.playerStart[2] = px,py end
    local walking = getPedControlState(localPlayer,"forwards") or getPedControlState(localPlayer,"backwards")
        or getPedControlState(localPlayer,"left") or getPedControlState(localPlayer,"right")
    local threshold = walking and T.walkAwayDistance or T.syncAwayDistance
    if getDistanceBetweenPoints3D(px,py,pz,x,y,z) > T.leaveRadius
        or (elapsed >= T.openDuration and T.playerMoved(px,py,view.playerStart,threshold)) then
        return closeView(true,true)
    end

    if view.camera then blend(view.standard,view.target,math.min(1,elapsed/T.openDuration)) end
    if elapsed < 400 or not view.loaded then return end
    hitAreas = {}
    if elapsed >= T.openDuration then drawModelTargets(sh) end
    drawPanel(sw,sh)
    if elapsed >= T.openDuration then animateSlotLights(sw,sh,matrix,now) end
end)

addEventHandler("onClientCursorMove",root,function(_,_,x,y)
    if not view then return end
    local index = pointer(x,y)
    if index and index ~= hovered then
        selected = index
        if view.confirmIndex ~= selected then view.confirmIndex = nil end
    end
    hovered = index
end)

addEventHandler("onClientClick",root,function(button,state,x,y)
    if not view or state ~= "down" or not acceptsInput() then return end
    if button == "right" then return closeView(true,true) end
    if button ~= "left" then return end
    local index = pointer(x,y)
    if index then selected = index; pick(index) end
end)

addEventHandler("onClientKey",root,function(key,down)
    if down and dyomInputUses and dyomInputUses(key) then return end
    if not acceptsInput() then return end
    if view then
        local direction, shortcut = directions[key],shortcuts[key]
        local confirm = key == "enter" or key == "num_enter" or key == "joy1"
        local exit = key == "backspace" or key == "joy2"
        if not (confirm or direction or shortcut or exit) then return end
        if not down then return end
        cancelEvent()
        if exit then closeView(true,true)
        elseif confirm then pick(selected)
        elseif shortcut then selected = shortcut; view.confirmIndex = nil
        else
            local col,row = (selected-1)%columns,math.floor((selected-1)/columns)
            selected = 1+(col+direction[1])%columns+columns*((row+direction[2])%rows)
            view.confirmIndex = nil
        end
    elseif down and key == "e" and findTrunk() and candidate.available then
        cancelEvent()
        if dyomReleaseFirstPerson then dyomReleaseFirstPerson() end
        pending = {vehicle=candidate.vehicle,start=getTickCount()}
        triggerServerEvent("dyom:interactMission",resourceRoot,candidate.vehicle)
    end
end,true,"high+1")

local function finishMissionView()
    inMission,pending,candidate = false,nil,nil
    closeView(false,false)
end
addEventHandler("dyom:started",resourceRoot,function() inMission = true end)
addEventHandler("dyom:ended",resourceRoot,finishMissionView,false,"high")
addEventHandler("dyom:banner",resourceRoot,finishMissionView,false,"high")
addEventHandler("dyom:objective",resourceRoot,function()
    pending = nil
    closeView(false,true)
end,false,"high")
addEventHandler("onClientResourceStop",resourceRoot,finishMissionView)
