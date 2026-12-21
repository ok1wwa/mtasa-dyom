-- Row IDs are positions in the mission arrays. Plan changes before touching the mission.
DyomEditorWorkflow = {}
local W = DyomEditorWorkflow
local D,O = DyomOptions,DyomObjects

W.labels = {objectives="Objective",peds="Actor",vehicles="Vehicle",pickups="Pick-up",objects="Object"}
W.limits = {objectives=100,peds=100,vehicles=50,pickups=20,objects=O.MAX_OBJECTS}

-- The crosshair already gives us the surface, including ramps and props.
-- Read the live preview each frame so a streamed-in custom model supplies
-- its own offset. MTA returns zero until the vehicle exists in GTA.
local roadVehicles = {Automobile=true, Bike=true, BMX=true, Quad=true, ["Monster Truck"]=true, Trailer=true}
function W.placementOffset(element,groundMarker,baseModel)
    if groundMarker then return 0 end
    if getElementType(element)~="vehicle" or not roadVehicles[getVehicleType(baseModel)] then return 1 end
    local base=getElementDistanceFromCentreOfMassToBaseOfModel(element)
    return base and base>0 and base or 0.6
end

-- Match the persistent mission arrows in server.lua and server_objects.lua.
local arrowStyles = {
    peds={height=2.4,color={255,100,80}},
    vehicles={height=2.5,color={110,210,255}},
    pickups={height=1.2,color={255,220,100}},
    objects={height=1.4,color={255,195,70},scale=0.7,alpha=230},
}

function W.previewArrow(group,element,row,marker)
    if not row.arrow or not isElement(element) then
        if isElement(marker) then destroyElement(marker) end
        return nil
    end
    local style=arrowStyles[group]
    local rgb=D.arrowColors[row.arrowColor] or style.color
    local size=(row.arrowSize or 1)*(style.scale or 1)
    local alpha=style.alpha or 210
    if isElement(marker) then
        setMarkerColor(marker,rgb[1],rgb[2],rgb[3],alpha)
        setMarkerSize(marker,size)
    else
        local x,y,z=getElementPosition(element)
        marker=createMarker(x,y,z+style.height,"arrow",size,rgb[1],rgb[2],rgb[3],alpha)
        if not marker then return nil end
        attachElements(marker,element,0,0,style.height)
    end
    setElementInterior(marker,getElementInterior(element))
    setElementDimension(marker,getElementDimension(element))
    return marker
end

function W.copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key,item in pairs(value) do copy[key] = W.copy(item) end
    return copy
end

-- Build fresh UI choices. Some objective types return shared validation fields.
local function targetLabel(group,id,row)
    if not row then return ("%d: Unavailable"):format(id) end
    local name = row.name
    if not name or name=="" or name==W.labels[group] then
        name = group=="vehicles" and row.model and getVehicleNameFromModel(row.model)
            or group=="pickups" and (row.kind=="weapon" and getWeaponNameFromID(row.weapon) or row.kind)
            or W.labels[group]
    end
    return ("%d: %s%s"):format(id,name,row.model and (" ["..row.model.."]") or "")
end

function W.pickupCarrier(peds,id)
    if not id or id==0 then return end
    for index,ped in ipairs(peds) do
        if ped.dropPickup==id then return index end
    end
end

function W.dropChoices(peds,pickups,actor)
    local ids,labels = {0},{[0]="None"}
    for id,row in ipairs(pickups) do
        local carrier=W.pickupCarrier(peds,id)
        if not carrier or peds[carrier]==actor then
            ids[#ids+1]=id
            labels[id]=targetLabel("pickups",id,row)
        end
    end
    local current=actor and actor.dropPickup or 0
    if not labels[current] then
        ids[#ids+1]=current
        labels[current]=targetLabel("pickups",current)
    end
    return ids,labels
end

local function targetChoices(field,group,rows,current,zero,breakable)
    local labels = {[0]=zero}
    -- Classic menu cycles the same table even after changing a parallel task.
    local ids = field.values or {}
    for i=#ids,1,-1 do ids[i]=nil end
    if zero then ids[1]=0 end
    for id,row in ipairs(rows) do
        if not breakable or row.breakable then
            ids[#ids+1]=id
            labels[id]=targetLabel(group,id,row)
        end
    end
    if not labels[current] then
        ids[#ids+1]=current
        labels[current]=targetLabel(group,current)
    end
    field.values=ids
    field.optionLabel=function(id) return labels[id] end
end

function W.availableItems(objectives,index)
    local items={}
    for i=1,index-1 do
        local o=objectives[i]
        if o.type=="missionItemCollect" then items[o.itemId or 1]=o.itemName or "Item"
        elseif o.type=="missionItemDeliver" and o.consumeItem~=false then items[o.itemId or 1]=nil end
    end
    return items
end

function W.objectiveFields(row,groups,index)
    local kind = row.type
    if kind=="cutscene" then return dyomCutsceneFields(row,groups.peds) end
    local fields = {}
    for i,spec in ipairs(D.inspector(kind)) do
        local field = W.copy(spec)
        fields[i]=field
        local key = field.key
        local current = row[key] or field.default
        local group,zero
        if kind=="parallel" and (key:match("^[xyz][AB]$") or key:match("^interior[AB]$")) then
            local suffix=key:sub(-1)
            field.enabledBy="task"..suffix
            field.initialMode=row[field.enabledBy]
            field.enabledValue="Checkpoint"
            if key=="x"..suffix then field.checkpoint=suffix end
        elseif kind=="keyInput" and (key=="inputKey" or key=="inputLetters" or key=="showLetters") then
            field.enabledBy="inputMode"
            field.initialMode=row.inputMode or "Press key"
            field.enabledValue=key=="inputKey" and "Press key" or "Type letters"
        elseif key=="target" then
            group = D.actorTargets[kind] and "peds" or D.vehicleTargets[kind] and "vehicles"
                or O.OBJECTIVE_TYPES[kind] and "objects"
            if kind=="kill" then zero="Enemy group" end
        elseif key=="vehicle" then group="vehicles"
        elseif key:match("^warpVehicle") then group,zero="vehicles","Skip"
        elseif key=="actors" or key=="pickups" or key=="rivals" then
            local actors=key~="pickups"
            field.label=key=="rivals" and "Rival actors (each at the wheel of a car)"
                or actors and "Actor list (overrides single target)" or "Pick-ups"
            field.multiple={}
            for id,item in ipairs(actors and groups.peds or groups.pickups) do
                field.multiple[id]={value=id,label=targetLabel(actors and "peds" or "pickups",id,item)}
            end
        elseif key=="refA" or key=="refB" then
            field.dependsOn="task"..key:sub(-1)
            field.updateChoices=function(task,id)
                local spec=D.parallelTasks[task or "Use object"]
                if spec.action=="checkpoint" then
                    local ids=field.values or {}
                    for i=#ids,1,-1 do ids[i]=nil end
                    ids[1]=id
                    field.values=ids
                    field.optionLabel=function() return "Use coordinates below" end
                    return
                end
                targetChoices(field,spec.group,groups[spec.group],id,nil,spec.group=="objects" and spec.action=="destroy")
            end
            field.updateChoices(row[field.dependsOn],current)
        elseif kind=="missionItemDeliver" and key=="itemId" then
            local items=W.availableItems(groups.objectives,index)
            field.values={}
            for id in pairs(items) do field.values[#field.values+1]=id end
            if not items[current] then field.values[#field.values+1]=current end
            table.sort(field.values)
            field.optionLabel=function(id) return ("%d: %s"):format(id,items[id] or "Unavailable") end
        end
        if group then
            if key=="target" or key=="vehicle" then field.label=W.labels[group] end
            targetChoices(field,group,groups[group],current,zero,kind=="destroyObject")
        end
    end
    if kind=="checkpoint" or kind=="retryPoint" then
        local checkpoint=kind=="checkpoint"
        local labels={off="Disabled",auto=("Objective %d (auto)"):format(index),custom="Custom name"}
        local mode={key="retryMode",label=checkpoint and "Respawn on completion" or "Respawn point",
            default=checkpoint and not row.saveRetryPoint and "off" or (row.retryName or "")~="" and "custom" or "auto",
            values=checkpoint and {"off","auto","custom"} or {"auto","custom"},
            optionLabel=function(value) return labels[value] end}
        for i,field in ipairs(fields) do
            if field.key=="saveRetryPoint" then fields[i]=mode end
            if field.key=="retryName" then
                field.label="Custom respawn name"
                field.enabledBy="retryMode"
                field.enabledValue="custom"
                field.initialMode=mode.default
                if not checkpoint then table.insert(fields,i,mode) end
                break
            end
        end
    end
    return fields
end

-- Only the existing checkpoint flag and label belong in the mission.
function W.applyRetryMode(kind,values)
    local mode=values.retryMode
    if mode=="custom" and not (values.retryName or ""):find("%S") then
        return false,"Enter a respawn name or choose the automatic name."
    end
    if kind=="checkpoint" then values.saveRetryPoint=mode~="off" end
    if mode=="auto" then values.retryName="" end
    values.retryMode=nil
    return true
end

local function references(kind,row,visit)
    if kind == "objectives" then
        local actorIds = row.type == "kill" and D.ids(row.actors or "",math.huge)
        if D.refsActor(row) and not (actorIds and #actorIds>0) then visit("peds","target") end
        if D.vehicleTargets[row.type] and not (row.type == "gunner" and row.gunnerAnchor == "ground") then visit("vehicles","target") end
        if row.type == "warp" and row.warpPlayer == "separate" then
            for slot=2,4 do visit("vehicles","warpVehicle"..slot) end
        end
        if O.OBJECTIVE_TYPES[row.type] then visit("objects","target") end
        if row.type == "board" then visit("vehicles","vehicle") end
        if row.type == "kill" then visit("peds","actors",true) end
        if row.type == "race" then visit("peds","rivals",true) end
        if row.pickups then visit("pickups","pickups",true) end
        if row.type == "parallel" then
            for _,suffix in ipairs({"A","B"}) do
                local task = D.parallelTasks[row["task"..suffix]]
                if task and task.group then visit(task.group,"ref"..suffix) end
            end
        end
    else
        for _,field in ipairs({"spawn","hide","survive"}) do visit("objectives",field) end
        if kind == "peds" then
            visit("vehicles","vehicle")
            visit("vehicles","glue")
            visit("pickups","dropPickup")
        end
        if kind == "objects" then visit("vehicles","car") end
    end
end

-- Keep unavailable IDs visible on load, but require valid active references on Apply.
function W.checkObjectiveTargets(groups,row,index)
    if row.type=="collectSet" and row.pickups=="" then return false,"Select at least one pick-up." end
    if row.type=="missionItemDeliver" and not W.availableItems(groups.objectives,index)[row.itemId] then
        return false,"Collect this mission item before delivering it."
    end
    local problem
    references("objectives",row,function(group,key,isList)
        local id=row[key]
        if isList then
            if not D.ids(id or "",#groups[group]) then problem="Check the selected "..W.labels[group].." list." end
        elseif id and id>0 then
            local item=groups[group][id]
            if not item then
                problem=("%s ID %d does not exist."):format(W.labels[group],id)
            elseif group=="objects" and not item.breakable and (row.type=="destroyObject"
                or row["task"..key:sub(-1)]=="Destroy object") then
                problem=("Object ID %d requires the Breakable flag."):format(id)
            end
        end
    end)
    return not problem,problem
end

local function remap(kind,row,group,map,limit)
    local updates,invalid = {}
    local function id(value)
        if type(value) ~= "number" or value <= 0 then return value end
        local nextId = map(value)
        if not nextId or nextId > limit then invalid = true; return value end
        return nextId
    end
    references(kind,row,function(target,key,isList)
        if target ~= group then return end
        local value = row[key]
        if isList then
            local ids = D.ids(value or "",W.limits[group])
            if not ids then return end
            local changed
            for i,old in ipairs(ids) do
                ids[i] = id(old)
                changed = changed or ids[i] ~= old
            end
            if changed then updates[key] = table.concat(ids,",") end
        else
            local nextId = id(value)
            if nextId ~= value then updates[key] = nextId end
        end
    end)
    return not invalid and updates or nil
end

function W.splice(groups,group,at,insert,remove,clipboard)
    local rows,limit = groups[group],W.limits[group]
    local output,newIds,oldIds = {},{},{}
    for i=1,#rows+1 do
        if i==at then
            for _,row in ipairs(insert) do
                output[#output+1] = row
                newIds[#newIds+1] = #output
            end
        end
        if rows[i] and not remove[i] then
            output[#output+1] = rows[i]
            oldIds[i] = #output
        end
    end
    if #output > limit then return nil,("%s limit reached (%d)."):format(W.labels[group],limit) end
    if group == "objectives" then
        local removedItems = {}
        for i in pairs(remove) do
            local row = rows[i]
            if row and row.type == "missionItemCollect" and row.itemId then removedItems[row.itemId] = true end
        end
        for i,row in ipairs(rows) do
            if not remove[i] and row.type == "missionItemDeliver" and removedItems[row.itemId] then
                return nil,("Objective ID %d delivers an item from the selected rows."):format(i)
            end
        end
    end
    local function map(id)
        if id <= #rows then return oldIds[id] end
        if id >= at then return id + #output - #rows end
        return id
    end
    local changes = {}
    for kind,list in pairs(groups) do
        for index,row in ipairs(list) do
            if kind ~= group or not remove[index] then
                local updates = remap(kind,row,group,map,limit)
                if not updates then
                    return nil,("%s ID %d references this row or would exceed the ID limit."):format(W.labels[kind],index)
                end
                changes[row] = updates
            end
        end
    end
    local nextClipboard = clipboard
    if clipboard then
        nextClipboard = W.copy(clipboard)
        for _,row in ipairs(nextClipboard.rows) do
            local updates = remap(clipboard.group,row,group,map,limit)
            if not updates then nextClipboard = nil; break end
            for key,value in pairs(updates) do row[key] = value end
        end
    end
    local encoded
    if group == "objects" or group == "objectives" then
        local objectDrafts = {}
        for i,row in ipairs(group == "objects" and output or groups.objects) do
            local copy = W.copy(row)
            for key,value in pairs(changes[row] or {}) do copy[key] = value end
            objectDrafts[i] = copy
        end
        local err
        encoded,err = O.encode(objectDrafts)
        if not encoded then return nil,err end
    end
    for row,updates in pairs(changes) do
        for key,value in pairs(updates) do row[key] = value end
    end
    -- Keep the array and retained rows alive for placement tools and inspectors.
    for i=#rows,1,-1 do rows[i] = nil end
    for i,row in ipairs(output) do rows[i] = row end
    return newIds,nil,nextClipboard,encoded
end

-- Move rows inside one group. order[newIndex] = oldIndex. References in every group are renumbered.
function W.reorder(groups,group,order)
    local rows,limit = groups[group],W.limits[group]
    local newId = {}
    for new,old in ipairs(order) do newId[old] = new end
    local function map(id) return newId[id] or id end
    local changes = {}
    for kind,list in pairs(groups) do
        for index,row in ipairs(list) do
            local updates = remap(kind,row,group,map,limit)
            if not updates then
                return nil,("%s ID %d references a row that cannot be renumbered."):format(W.labels[kind],index)
            end
            changes[row] = updates
        end
    end
    local encoded
    if group == "objects" or group == "objectives" then
        local objectDrafts = {}
        local source = {}
        if group == "objects" then for i,old in ipairs(order) do source[i] = rows[old] end else source = groups.objects end
        for i,row in ipairs(source) do
            local copy = W.copy(row)
            for key,value in pairs(changes[row] or {}) do copy[key] = value end
            objectDrafts[i] = copy
        end
        local err
        encoded,err = O.encode(objectDrafts)
        if not encoded then return nil,err end
    end
    for row,updates in pairs(changes) do
        for key,value in pairs(updates) do row[key] = value end
    end
    local output = {}
    for new,old in ipairs(order) do output[new] = rows[old] end
    for i=#rows,1,-1 do rows[i] = nil end
    for i,row in ipairs(output) do rows[i] = row end
    return newId,nil,encoded
end
