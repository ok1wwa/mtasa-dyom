-- Row IDs are positions in the mission arrays. Plan changes before touching the mission.
DyomEditorWorkflow = {}
local W = DyomEditorWorkflow
local D,O = DyomOptions,DyomObjects

W.labels = {objectives="Objective",peds="Actor",vehicles="Vehicle",pickups="Pick-up",objects="Object"}
W.limits = {objectives=100,peds=100,vehicles=50,pickups=20,objects=O.MAX_OBJECTS}

function W.copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key,item in pairs(value) do copy[key] = W.copy(item) end
    return copy
end

local function references(kind,row,visit)
    if kind == "objectives" then
        local actorIds = row.type == "kill" and D.ids(row.actors or "",100)
        if D.refsActor(row) and not (actorIds and #actorIds>0) then visit("peds","target") end
        if D.vehicleTargets[row.type] and not (row.type == "gunner" and row.gunnerAnchor == "ground") then visit("vehicles","target") end
        if row.type == "warp" and row.warpPlayer == "separate" then
            for slot=2,4 do visit("vehicles","warpVehicle"..slot) end
        end
        if O.OBJECTIVE_TYPES[row.type] then visit("objects","target") end
        if row.type == "board" then visit("vehicles","vehicle") end
        if row.type == "kill" then visit("peds","actors",true) end
        if row.pickups then visit("pickups","pickups",true) end
        if row.type == "parallel" then
            for _,suffix in ipairs({"A","B"}) do
                local task = D.parallelTasks[row["task"..suffix]]
                if task then visit(task.group,"ref"..suffix) end
            end
        end
    else
        for _,field in ipairs({"spawn","hide","survive"}) do visit("objectives",field) end
        if kind == "peds" then visit("vehicles","vehicle"); visit("vehicles","glue") end
        if kind == "objects" then visit("vehicles","car") end
    end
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
