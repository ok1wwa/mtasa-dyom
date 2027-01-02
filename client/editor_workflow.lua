-- Row IDs are positions in the mission arrays. Plan changes before touching the mission.
DyomEditorWorkflow = {}
local W = DyomEditorWorkflow
local D,O = DyomOptions,DyomObjects

W.labels = {settings="Mission audio",objectives="Objective",peds="Actor",vehicles="Vehicle",pickups="Pick-up",objects="Object"}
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

function W.trailerChoices(vehicles,model,selected)
    local compatible=D.trailerTows[model]
    local ids,labels={0},{[0]="None"}
    for id,row in ipairs(vehicles) do
        if compatible and compatible[row.model] then
            ids[#ids+1]=id
            labels[id]=targetLabel("vehicles",id,row)
        end
    end
    if compatible and selected and not labels[selected] then
        ids[#ids+1]=selected
        labels[selected]=targetLabel("vehicles",selected)
    end
    return ids,labels
end

-- Check both sides when editing a truck's model, interior or lifetime.
function W.checkTrailerChange(vehicles,index,changes)
    return W.checkVehicleEdits({vehicles=vehicles},{index},changes)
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
        if (group~="objects" or O.isTarget(row)) and (not breakable or row.breakable) then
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

-- The picker can show the same name for different actions (e.g. Enter vehicle).
W.objectiveDescriptions = {
    -- Original
    checkpoint="The team must reach a location. You can require a vehicle or specific pick-ups and save a respawn point on arrival.",
    cutscene="Show a timed camera shot. Use a fixed angle, move along a path or follow a character. You can add subtitles and sound.",
    message="Show a subtitle for a set time before the next objective starts. Leave the text empty for a pause.",
    collectSet="Choose placed pick-ups and how many the player must collect. Set the number to 0 to require all of them.",
    countdown="Show a countdown and start the next objective when it reaches zero.",
    changeEnvironment="Change the time of day, the weather or both. The new settings stay in effect until you change them again.",

    teleport="Move the team to a location or interior. You can set a GTA or mission skin for everyone and change their facing direction, health and weapon. Co-op players 2 to 4 can have places and skins of their own.",
    stripWeapons="Take all weapons away from every player on the team.",
    animation="Play an animation on the player. Choose whether to loop it and whether the next objective waits for it to finish.",
    money="Add to or subtract from the final mission reward. This never takes cash from the player's wallet.",
    kill="The player must kill a single actor, a list of actors, an enemy group or all enemies.",

    enter="A player must take the driver's seat in the selected vehicle. You can block them from getting out.",
    destroy="The player must blow up the selected vehicle. Use Damage vehicle if partial damage is enough.",
    deliver="A player must drive the selected vehicle to the destination. Set the radius to control how close it must get.",
    warp="Place a player directly in a vehicle seat. In co-op you can put the team in one vehicle or assign separate vehicles.",
    setWantedLevel="Set the wanted level from 1 to 6 stars. You can limit how low it can fall or how high it can rise.",
    clearWantedLevel="Clear all wanted stars and reset the star limits. Players can earn stars again if the wanted system is active.",
    disableWantedLevel="Clear all stars and prevent new ones for the rest of the mission. Use Set wanted level to turn the system back on.",
    setRiot="Turn riot mode on or off. Pedestrians fight each other, passers-by and sometimes the players, and drivers speed through red lights.",
    setTraffic="Turn civilian traffic on or off. Adjust the density of vehicles and pedestrians separately.",

    -- Optional
    parallel="Start two tasks at once. A solo player can do them in either order, or teammates can split up. Both tasks must be done.",
    keyInput="Wait for a player to press a key or type 1 to 16 letters. You can hide the letters on the HUD and give a clue instead.",
    missionItemCollect="Place a named item for a player to pick up on foot. Use its ID in Deliver mission item to set a destination.",
    missionItemDeliver="The player carrying the specified item must reach the destination. Choose whether the carrier keeps the item.",
    retryPoint="Save the current mission state so the team can retry from here after a failure. You can name this respawn point.",
    missionTimer="Start, adjust or stop a countdown that fails the mission at zero. You can also start a stopwatch to track elapsed time.",
    picture="Display an image or GIF from a mission file or link. Set its size, position and duration, and choose whether to wait.",
    pov="Switch to a fixed camera that tracks the player or a 2D side view with left and right movement. Use End point of view to reset.",
    povOff="Restore the normal gameplay camera and movement after a Point of view objective.",

    playerDialogue="Show a line of dialogue above the player's head for a set time. In co-op the host speaks.",
    phoneCall="Show a caller's name and dialogue. On foot the player uses a phone. Chain several lines to keep the call going.",
    pager="Show a message on a pager. Choose the pager design and how long the message stays on screen.",
    playerRoute="Move the player along waypoints on foot, outdoors or in an interior. Choose the pace and whether a following cutscene films the walk.",
    gunner="Mount or dismount a gunner on a vehicle or at a fixed spot on the ground. In co-op the game picks a random player.",

    photoDeadActor="A player must photograph the marked actor's body within the chosen range. Provide a camera in the mission.",
    stalkActor="Follow the actor for the required time. Stay between the distance limits to avoid being spotted or losing the target.",
    approach="The team must get close to the selected actor. Set the radius to decide how close everyone needs to be.",
    board="Send an actor to a specific vehicle seat. Disable Wait for actor to enter to start the next objective while the actor approaches.",
    dialogue="Show a line of dialogue above the selected actor's head. Set how long the line stays visible.",
    actorTask="Tell an actor to move, patrol, hold position or pursue the player by vehicle. You can also clear the current task.",
    actorAnimation="Play an animation on the selected actor for a set time. Enable looping to repeat the animation during that time.",

    damage="Reduce the selected vehicle's integrity to the chosen percentage or below. Destroying it also counts.",
    photo="A player must photograph the marked vehicle from within camera range. Provide a camera in the mission.",
    stalkVehicle="Follow the vehicle for the required time. Getting too close or falling too far behind raises suspicion.",
    modifyVehicle="Change the vehicle's integrity, paintjob, door locks or engine state. You can leave individual settings unchanged.",
    vehicleRoute="Start or stop a vehicle driving along a route. Record with Carrec Path or draw with the free camera. Wait for route completion starts the next objective after one full pass.",
    glue="Attach a player to a vehicle or release them. You can set the player's position, play an animation and lock controls.",
    lowrider="Bounce a lowrider in time with a song. Every player gets a copy of the car and plays against the goal and a rival opposite the host. The moves are made from the song or recorded by you.",
    race="Race through checkpoints on a recorded course. Choose rival drivers, the number of laps and the required finishing place.",

    photoObject="A player must photograph the marked object within the chosen range. Players get a camera if they need one.",
    shootObject="The player must shoot the selected object a set number of times. The object can remain intact.",
    destroyObject="The player must destroy the selected object. Enable Breakable on the object first. Its health bar shows the damage.",
    touchObject="Approach the object on foot or in a vehicle. Set the touch radius to control how close the player must get.",

    -- Older missions can also contain these two types.
    collect="Place a weapon or object for the player to pick up on foot.",
    wait="Wait for a set time before continuing. You can display a subtitle during the pause.",
}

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
    if kind == "settings" then
        visit("objectives","musicMuteFrom")
        visit("objectives","musicMuteTo")
    elseif kind == "objectives" then
        local actorIds = row.type == "kill" and D.ids(row.actors or "",math.huge)
        if D.refsActor(row) and not (actorIds and #actorIds>0) then visit("peds","target") end
        if D.refsVehicle(row) then visit("vehicles","target") end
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
            visit("objectives","actionStart")
            visit("objectives","flavourUntil")
            visit("vehicles","vehicle")
            visit("vehicles","glue")
            visit("pickups","dropPickup")
        end
        if kind == "objects" then visit("vehicles","car") end
        if kind == "vehicles" then
            visit("vehicles", D.isTrain(row.model) and "trainAttach" or "trailerAttach")
        end
    end
end

-- Validate the final state of a single form or a batch change. A change to
-- the car can invalidate a previously valid seat, stage or recorded drive.
local function checkVehicles(groups,vehicles,edited)
    for i,car in ipairs(vehicles) do
        if edited[i] or edited[car.trailerAttach] or edited[car.trainAttach] then
            local ok,reason=D.checkTrailer(vehicles,i,car)
            if not ok then return false,reason end
        end
    end

    local function check(id,stage,seat)
        if not edited[id] then return end
        local before,after=groups.vehicles[id],vehicles[id]
        if O.inStage(before,stage) and not O.inStage(after,stage) then
            return ("Vehicle ID %d must be available at stage %d."):format(id,stage)
        end
        if seat and after.model~=before.model then
            local capacity=getVehicleMaxPassengers(after.model)
            if not capacity or seat>capacity then
                return ("The new model of vehicle ID %d has no seat %d."):format(id,seat)
            end
        end
    end
    for i,ped in ipairs(groups.peds or {}) do
        local reason=check(ped.vehicle,ped.spawn or 0,ped.seat or 0) or check(ped.glue,ped.spawn or 0)
        if reason then return false,("Actor ID %d: %s"):format(i,reason) end
    end
    for i,obj in ipairs(groups.objects or {}) do
        local reason=check(obj.car,obj.spawn or 0)
        if reason then return false,("Object ID %d: %s"):format(i,reason) end
    end
    for i,o in ipairs(groups.objectives or {}) do
        local problem
        references("objectives",o,function(group,key)
            local id=o[key]
            if group~="vehicles" or not edited[id] or problem then return end
            problem=check(id,i,o.seat)
            if problem then return end
            local car=vehicles[id]
            if o.stay and (o.type=="warp" or o.type=="enter") and car.hide==i and groups.vehicles[id].hide~=i then
                problem="This vehicle must remain available after the objective."
            elseif o.type=="vehicleRoute" and o.routeAction=="drive" and car.model~=groups.vehicles[id].model then
                local encoded=o.routeRec or ""
                if (encoded~="" and (not DyomCarrec.canRecordModel(car.model) or not DyomCarrec.validate(encoded,car.model)))
                    or (encoded=="" and not D.canDriveRoute(car.model)) then
                    problem="The new model does not support this objective's route."
                end
            end
        end)
        if problem then return false,("Objective ID %d: %s"):format(i,problem) end
    end
    return true
end

-- Where a point belongs in a route: between the two points whose line passes closest to it (the index it gets)
function W.waypointSlot(points,point)
    local best,bestDistance
    for i=1,#points-1 do
        local a,b = points[i],points[i+1]
        local dx,dy,dz = b[1]-a[1],b[2]-a[2],b[3]-a[3]
        local length = dx*dx+dy*dy+dz*dz
        local u = length > 0 and math.max(0,math.min(1,((point[1]-a[1])*dx+(point[2]-a[2])*dy+(point[3]-a[3])*dz)/length)) or 0
        local distance = (a[1]+dx*u-point[1])^2+(a[2]+dy*u-point[2])^2+(a[3]+dz*u-point[3])^2
        if not bestDistance or distance < bestDistance then best,bestDistance = i+1,distance end
    end
    return best or #points+1
end

function W.checkVehicleEdits(groups,ids,changes)
    local vehicles={unpack(groups.vehicles)}
    local edited={}
    for _,id in ipairs(ids) do
        local saved=vehicles[id]
        if not saved then return false,"Select a vehicle first." end
        local car=setmetatable({},{__index=saved})
        for key,value in pairs(changes) do car[key]=value end
        vehicles[id],edited[id]=car,true
    end
    return checkVehicles(groups,vehicles,edited)
end

-- Plan all the spawn changes together. A car and its occupants can move
-- to another stage in one edit, without invalidating the old mission on error.
function W.assignSpawn(groups,changes)
    local draft={}
    for k,v in pairs(groups) do draft[k]=v end
    for group,edits in pairs(changes) do
        draft[group]={unpack(groups[group])}
        for id,stage in pairs(edits) do
            local row=groups[group][id]
            if not row or stage~=0 and not groups.objectives[stage] then return nil,"The selection has changed." end
            if ((row.hide or 0)>0 and row.hide<stage) or ((row.survive or 0)>0 and row.survive<stage) then
                return nil,("%s %d would appear after its hide or protection stage."):format(W.labels[group],id)
            end
            draft[group][id]=W.copy(row)
            draft[group][id].spawn=stage
        end
    end
    local ok,reason
    if changes.vehicles then
        local before=setmetatable({vehicles=groups.vehicles},{__index=draft})
        ok,reason=checkVehicles(before,draft.vehicles,changes.vehicles)
        if not ok then return nil,reason end
    end
    for id in pairs(changes.peds or {}) do
        ok,reason=DyomActorPanel.checkChange(draft.peds[id],{},draft)
        if not ok then return nil,reason end
    end
    for id,stage in pairs(changes.objects or {}) do
        local car=draft.objects[id].car
        if car and car>0 and not O.inStage(draft.vehicles[car],stage) then
            return nil,"The attached vehicle must be available at this stage."
        end
    end
    for i,objective in ipairs(groups.objectives) do
        references("objectives",objective,function(group,key,multiple)
            if not changes[group] then return end
            local ids=multiple and D.ids(objective[key] or "",#groups[group]) or {objective[key]}
            for _,id in ipairs(ids) do
                if changes[group][id] and O.inStage(groups[group][id],i) and not O.inStage(draft[group][id],i) then
                    reason=("Objective %d requires %s ID %d."):format(i,W.labels[group],id)
                end
            end
        end)
        if reason then return nil,reason end
    end
    local encoded
    if changes.objects then
        encoded,reason=O.encode(draft.objects)
        if not encoded then return nil,reason end
    end
    return draft,encoded
end

W.targetLabel=targetLabel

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
            elseif group=="objects" and not O.isTarget(item,index,groups.vehicles) then
                problem=("Object ID %d is unavailable at this objective."):format(id)
            elseif group=="objects" and not item.breakable and (row.type=="destroyObject"
                or row["task"..key:sub(-1)]=="Destroy object") then
                problem=("Object ID %d requires the Breakable flag."):format(id)
            end
        end
    end)
    return not problem,problem
end

local function remap(kind,row,group,map,limit)
    local updates,invalid,reason = {}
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
            if not ids then invalid=true; reason="Check the "..key.." list."; return end
            local changed
            for i,old in ipairs(ids) do
                ids[i] = id(old)
                changed = changed or ids[i] ~= old
            end
            if changed then
                -- A change from a one-digit ID to a longer ID can push a
                -- complete selection past the text field's storage limit.
                updates[key] = table.concat(ids,",")
                for _,field in ipairs(D.objective(row.type)) do
                    if field.key==key and field.length and #updates[key]>field.length then
                        invalid=true
                        reason=("The %s list would exceed %d characters."):format(key,field.length)
                    end
                end
            end
        else
            local nextId = id(value)
            if nextId ~= value then updates[key] = nextId end
        end
    end)
    if (kind=="peds" or kind=="vehicles") and group=="objectives" then
        for i,step in ipairs(row.actions or {}) do
            local mapped=id(step.objective)
            if mapped~=step.objective then
                updates.actions=updates.actions or W.copy(row.actions)
                updates.actions[i].objective=mapped
            end
        end
    end
    -- the player's sequence: its steps follow their objectives
    if kind=="settings" and group=="objectives" and type(row.player)=="table" then
        for i,step in ipairs(row.player.actions or {}) do
            local before=invalid
            local mapped=id(step.objective)
            if invalid and not before then reason=("Player sequence step %d plays at this objective."):format(i) end
            if mapped~=step.objective then
                updates.player=updates.player or W.copy(row.player)
                updates.player.actions[i].objective=mapped
            end
        end
    end
    if group=="objectives" and not invalid and next(updates) and kind~="settings" then
        local spawn=updates.spawn or row.spawn or 0
        local hide=updates.hide or row.hide or 0
        local survive=updates.survive or row.survive or 0
        if (hide>0 and hide<math.max(spawn,survive)) or (survive>0 and survive<spawn) then
            return nil,"This would reverse the spawn, hide or protection stages."
        end
        if (kind=="peds" or kind=="vehicles") and hide>0 then
            if (updates.actionStart or row.actionStart or 0)>hide then
                return nil,"The sequence would start after this actor disappears."
            end
            for i,step in ipairs(updates.actions or row.actions or {}) do
                if (step.objective or 0)>hide then
                    return nil,"Sequence step "..i.." would start after this "..(kind=="peds" and "actor" or "vehicle").." disappears."
                end
            end
        end
    end
    if kind=="settings" and group=="objectives" and not invalid then
        local mute=updates.musicMuteFrom or row.musicMuteFrom or 0
        local resume=updates.musicMuteTo or row.musicMuteTo or 0
        if resume>0 and resume<=mute then return nil,"Resume music after the mute objective." end
    end
    return not invalid and updates or nil,reason
end

-- Links inside a selection refer to clipboard slots. Only external links
-- should follow changes to mission IDs while the clipboard is in use.
function W.captureVehicleLinks(rows,ids)
    local slots,links={},{}
    for slot,id in ipairs(ids) do slots[id]=slot end
    for i,row in ipairs(rows) do
        local key=D.isTrain(row.model) and "trainAttach" or "trailerAttach"
        local slot=slots[row[key]]
        if slot then links[i],row[key]=slot,0 end
    end
    return links
end

function W.prepareVehicleCopies(vehicles,anchor,rows,links)
    local detached=false
    for i,row in ipairs(rows) do
        local key=D.isTrain(row.model) and "trainAttach" or "trailerAttach"
        if links[i] then
            row[key]=anchor+links[i]
        elseif (row[key] or 0)>0 then
            -- A cut trailer can rejoin its original truck. A duplicate cannot
            -- use a hitch already occupied by the original.
            if not D.checkTrailer(vehicles,#vehicles+1,row) then
                row[key],detached=0,true
            elseif row[key]>anchor then
                row[key]=row[key]+#rows
            end
        end
    end
    return detached
end

-- Plan all reference updates before committing a splice or a drag.
local function applyOrder(groups,group,output,map,remove,clipboard)
    local rows,limit=groups[group],W.limits[group]
    local changes = {}
    for kind,list in pairs(groups) do
        for index,row in ipairs(list) do
            if kind ~= group or not remove[index] then
                local updates,reason = remap(kind,row,group,map,limit)
                if not updates then
                    local label=kind=="settings" and W.labels[kind] or ("%s ID %d"):format(W.labels[kind],index)
                    if reason then return nil,(reason:find("^Player sequence") and reason) or label..": "..reason end
                    return nil,label.." references this row or would exceed the ID limit."
                end
                changes[row] = updates
            end
        end
    end
    local nextClipboard = clipboard
    if clipboard then
        nextClipboard = W.copy(clipboard)
        for _,row in ipairs(nextClipboard.rows) do
            local updates,reason = remap(clipboard.group,row,group,map,limit)
            -- Removing a referenced row clears the clipboard. A drag must
            -- never discard a copied or cut selection just to make it fit.
            if reason then return nil,"Clipboard: "..reason end
            if not updates then nextClipboard = nil; break end
            for key,value in pairs(updates) do row[key] = value end
        end
    end
    local encoded
    if groups.objects and (group=="objects" or group=="objectives" or group=="vehicles") then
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
    return true,nil,nextClipboard,encoded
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
    local ok,err,nextClipboard,encoded=applyOrder(groups,group,output,map,remove,clipboard)
    if not ok then return nil,err end
    return newIds,nil,nextClipboard,encoded
end

-- order[newIndex] = oldIndex. Reject partial, sparse, and duplicate orders
-- before touching any references or replacing the live array.
function W.reorder(groups,group,order,clipboard)
    local rows = groups[group]
    local invalid="The new order must include each row exactly once."
    if type(order)~="table" then return nil,invalid end
    local output,newId,count = {},{},0
    local function valid(i)
        return type(i)=="number" and i%1==0 and i>=1 and i<=#rows
    end
    for new,old in pairs(order) do
        if not valid(new) or not valid(old) or newId[old] then return nil,invalid end
        newId[old],output[new]=new,rows[old]
        count=count+1
    end
    if count~=#rows then return nil,invalid end
    local function map(id) return newId[id] or id end
    local ok,err,nextClipboard,encoded=applyOrder(groups,group,output,map,{},clipboard)
    if not ok then return nil,err end
    return newId,nil,encoded,nextClipboard
end
