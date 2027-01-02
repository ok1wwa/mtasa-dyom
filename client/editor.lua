-- Mission editor (client)
-- /dyom or F7 (default) = toggle editor | U = show/hide menu | LMB = place at crosshair
-- /missions = browse saved missions | /exitmission = quit a running mission

local sw, sh = guiGetScreenSize()
local D = DyomOptions
local O,W,P,V = DyomObjects,DyomEditorWorkflow,DyomAssetPreview,DyomPlayerPreview
local defaultVehicleModel = 410
local cutsceneCameraModel = 1253 -- camerapickup
local validPlayerSkins = {}
for _, id in ipairs(getValidPedModels(false)) do validPlayerSkins[id] = true end
DyomLayout.setVisible(false)
local editor = { active = false, testing = false, tool = nil }
local gui, listGui, clicks, reverseClicks = {}, {}, {}, {}
local missionRows = {}
local invitePrompt
local setCursor = showCursor
local function showCursor(visible)
    -- the classic DYOM menu is keyboard driven: it shows the cursor itself when it is needed
    if visible and editor.active and DyomLayout.classic and DyomClassicMenu and not DyomClassicMenu.wantsCursor() then visible = false end
    if invitePrompt then
        invitePrompt.restoreCursor = visible
    else
        setCursor(visible)
    end
end
local function closeInvitePrompt()
    if not invitePrompt then return end
    local prompt=invitePrompt
    invitePrompt=nil
    if isTimer(prompt.countdownTimer) then killTimer(prompt.countdownTimer) end
    if isElement(prompt.window) then destroyElement(prompt.window) end
    setCursor(prompt.restoreCursor)
end
local preview = {}
local waypointRoutes = {}
local cameraGuides = {}
local showWaypointGuides = true
local previewActors = {}
local previewPlayer
local previewElements = {peds={},vehicles={},pickups={}}
local previewVehicleColors = setmetatable({},{__mode="k"})
local approachMarkers = {}
local placementVehicle, placementRotation, placementModel, placementKind, placementGlow
local actorSkin = 0
local pickupDraft = {model=1274,weapon=0,ammo=500}   -- spawn nil: at the objective placed last
local M
local layout = DyomLayout
local preferencePath = "@dyom-interface.xml"
local keys = {menuKey="u",homeKey="f1",toolsKey="f2",testKey="f3",exitKey="f4",passKey="f6"}
function dyomEditorMenuKey() return keys.menuKey end
-- the five editor shortcuts as bound now (the F9 help reads them: client/help_menu.lua)
function dyomEditorShortcuts()
    local copy = {}
    for id,key in pairs(keys) do copy[id] = key end
    return copy
end
-- read-only access for the route ghost preview (client/carrec_ghost.lua)
function dyomEditorMission() return M end
function dyomEditorPreviewing() return editor.active and not editor.testing end

local function getPreference(name)
    if not fileExists(preferencePath) then return end
    local preferences = xmlLoadFile(preferencePath,true)
    if not preferences then return end
    local value = xmlNodeGetAttribute(preferences,name)
    xmlUnloadFile(preferences)
    return value
end

local function savePreference(name,value)
    local preferences = (fileExists(preferencePath) and xmlLoadFile(preferencePath))
        or xmlCreateFile(preferencePath,"interface")
    if not preferences then return false end
    local saved = xmlNodeSetAttribute(preferences,name,value) and xmlSaveFile(preferences)
    xmlUnloadFile(preferences)
    return saved
end

local function textPercent(value)
    return math.max(80,math.min(140,math.floor((tonumber(value) or 100)+0.5)))
end
DyomTextScale = textPercent(getPreference("textSize"))/100

-- ORIGINAL = objective kinds the original DYOM has; OPTIONAL = new in MTA DYOM.
-- `name` is shown in the category list, `label` in the objectives table.
-- Not in the lists any more, but still played and editable in missions that have them (DYOM Legacy ones too): the
-- actor and vehicle windows have sequences, animations and routes of their own.
local retiredObjectives = {animation="Player",actorTask="Actors",actorAnimation="Actors",vehicleRoute="Vehicles"}
local objectiveCategories = {
    {name="Original: Events",label="Events",types={checkpoint=true,collect=true,collectSet=true,countdown=true,cutscene=true,message=true,wait=true,changeEnvironment=true,missionTimer=true}},
    -- (the player animation objective is left to DYOM Legacy missions: the Player tab's sequence does it here)
    {name="Original: Player",label="Player",types={teleport=true,stripWeapons=true,money=true,phoneCall=true,playerRoute=true}},
    {name="Original: Actors",label="Actors",types={kill=true}},
    {name="Original: Vehicles",label="Vehicles",types={enter=true,destroy=true,deliver=true,warp=true,damage=true,photo=true}},
    {name="Original: Objects",label="Objects",types=O.OBJECTIVE_TYPES},
    {name="Original: Wanted",label="Police",types=DyomWanted.OBJECTIVE_TYPES},
    {name="Original: Traffic",label="Traffic",types=DyomTraffic.OBJECTIVE_TYPES},
    {name="Optional: Events",label="Events",types={parallel=true,keyInput=true,retryPoint=true,missionItemCollect=true,missionItemDeliver=true,picture=true,pov=true,povOff=true}},
    {name="Optional: Player",label="Player",types={playerDialogue=true,pager=true,gunner=true}},
    {name="Optional: Actors",label="Actors",types={photoDeadActor=true,stalkActor=true,approach=true,board=true,dialogue=true}},
    {name="Optional: Vehicles",label="Vehicles",types={stalkVehicle=true,modifyVehicle=true,glue=true,race=true,lowrider=true}},
}

for _,category in ipairs(objectiveCategories) do
    category.section,category.shortName=category.name:match("^([^:]+): (.+)$")
end
DyomObjectiveCategories = objectiveCategories   -- read by the F9 help (client/help_menu.lua)

local function objectiveCategory(kind)
    for _, category in ipairs(objectiveCategories) do
        if category.types[kind] then return category.label or category.name end
    end
    return retiredObjectives[kind] or "Unknown"
end

local function scaledControl(create,x,y,w,h,...)
    local parent = select(select("#",...),...)
    local scale = layout.isPanel(parent) and layout.scale or 1
    return create(x*scale,y*scale,w*scale,h*scale,...)
end
local nativeLabel,nativeEdit,nativeButton = guiCreateLabel,guiCreateEdit,guiCreateButton
local nativeCombo,nativeGrid,nativeMemo = guiCreateComboBox,guiCreateGridList,guiCreateMemo
local function guiCreateLabel(...) return scaledControl(nativeLabel,...) end
local function guiCreateEdit(...) return scaledControl(nativeEdit,...) end
local function guiCreateButton(...) return scaledControl(nativeButton,...) end
local function guiCreateComboBox(...) return scaledControl(nativeCombo,...) end
local function guiCreateGridList(...) return scaledControl(nativeGrid,...) end
local function guiCreateMemo(...) return scaledControl(nativeMemo,...) end

local GROUP_COLORS = { enemy = {255,90,90}, enemy1 = {255,90,90}, enemy2 = {255,165,65},
    enemy3 = {210,100,255}, friend = { 90, 255, 120 },
    follow = { 110, 220, 255 }, neutral = { 200, 200, 200 } }

local function newMission()
    return { name = "My mission", combatMode = "Enhanced", meleeLimit = 0, reward = 0, weather = 0, snowMode = "default", hour = 12, showMissionTime = false,
             player = { skin = 0, clothes = D.defaultCJ, weapon = 0, ammo = 100, health = 100 },
             start = nil, peds = {}, vehicles = {}, pickups = {}, objectives = {} }
end
M = newMission()

local refresh, rebuildPreview, clearPreview
local showEditor, editObjective, syncMeta, record, updatePlayerPortrait, testMission
local clipboard
local editButtons = {}
local rowGroups = {
    [layout.actors]="peds",[layout.vehicles]="vehicles",[layout.pickups]="pickups",
    [layout.objects]="objects",[layout.objectives]="objectives",
}
local groupPages = {}
for page,group in pairs(rowGroups) do groupPages[group] = page end

local function missionRowsByGroup()
    return {peds=M.peds,vehicles=M.vehicles,pickups=M.pickups,objectives=M.objectives,
        objects=DyomObjectsEditor.rows(),settings={M}}
end

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------
local function say(text) outputChatBox("[Editor] " .. text, 120, 220, 255) end

-- Inline panels keep edits outside M until Apply. Check them before
-- snapshotting, switching documents or replacing the selected rows.
function editor.panelsReady(allowActorCopy)
    local panel
    if not allowActorCopy and gui.actorPanel and gui.actorPanel.actor and gui.actorPanel.dirty then panel="actor"
    elseif gui.vehiclePanel and gui.vehiclePanel.vehicle and gui.vehiclePanel.dirty then panel="vehicle"
    elseif gui.pickupForm and gui.pickupForm.dirty then panel="pick-up"
    elseif DyomObjectsEditor.dirty and DyomObjectsEditor.dirty() then panel="object" end
    if not panel then return true end
    say("Apply or cancel "..panel.." changes first.")
    return false
end

-- "Design together" (client/design.lua): is a group of rows free, or is the other player working on it?
function editor.free(group) return not DyomDesign or DyomDesign.ready(group) end
-- after a change to the lists: false when it had to be taken back because of the other player
function editor.shared() return not DyomDesign or DyomDesign.commit() end

local combos = {}
local function fieldNum(edit, default)
    if combos[edit] then return combos[edit][guiComboBoxGetSelected(edit)] or default end
    return tonumber(guiGetText(edit)) or default
end
local function selectNumber(control, value)
    for row,id in pairs(combos[control]) do
        if id == value then guiComboBoxSetSelected(control,row); return end
    end
    guiComboBoxSetSelected(control,0)
end

local function fieldText(edit)
    local s = guiGetText(edit):gsub("[\r\n]", "")
    return s
end

local function addRow(grid, ...)
    local row = guiGridListAddRow(grid)
    for i, v in ipairs({ ... }) do guiGridListSetItemText(grid, row, i, tostring(v), false, false) end
end

local function selectedIndex(grid)
    local row = guiGridListGetSelectedItem(grid)
    if row and row >= 0 then return row + 1 end
end

local function describe(o)
    local t, d = o.type, D.names[o.type] or o.type
    if O.OBJECTIVE_TYPES[t] then d = ("%s (ID %s)"):format(d,tostring(o.target or "-"))
    elseif t == "setWantedLevel" then
        local stars,minStars,maxStars = DyomWanted.starRange(o)
        d = ("Set wanted: %d★"):format(stars)
        if minStars > 0 or maxStars < 6 then d = d .. (" (min %d, max %d)"):format(minStars,maxStars) end
        if o.lockWanted then d = d .. " (Locked)" end
    elseif t == "disableWantedLevel" then d = "Turn off wanted level"
    elseif t == "setTraffic" then
        d = o.trafficEnabled ~= false
            and ("Traffic: ON (cars %.1f, peds %.1f)"):format(o.carDensity or 1,o.pedDensity or 0.5)
            or "Traffic: OFF"
    elseif t == "setRiot" then d = o.riotEnabled ~= false and "Riot mode: ON" or "Riot mode: OFF"
    elseif t=="keyInput" then
        d=o.inputMode=="Type letters" and ("Type "..(o.inputLetters or "DYOM")) or ("Press "..D.keyLabel(o.inputKey or "e"))
    elseif t == "checkpoint" then d = "Go to checkpoint"
    elseif t == "collect" then
        d = (o.weapon and o.weapon > 0)
            and ("Collect weapon " .. o.weapon .. " (" .. tostring(o.ammo or 500) .. " ammo)")
            or ("Collect pickup (obj " .. tostring(o.model) .. ")")
    elseif t == "kill" then
        if o.actors and o.actors ~= "" then d = "Kill actor IDs " .. o.actors
        elseif o.target == 0 then
            d = o.enemyGroup and o.enemyGroup ~= "all" and ("Kill " .. (D.groupLabels[o.enemyGroup] or o.enemyGroup))
                or "Kill all enemies"
        else d = "Kill actor ID " .. tostring(o.target or 0) end
    elseif t == "collectSet" then d = "Collect pick-up IDs " .. (o.pickups or "")
    elseif t == "missionItemCollect" then d = "Collect " .. (o.itemName or "item")
    elseif t == "missionItemDeliver" then d = ("Deliver item ID %d"):format(o.itemId or 1)
    elseif t == "retryPoint" and o.retryName and o.retryName ~= "" then d = o.retryName
    elseif t == "enter" then d = "Enter Vehicle ID " .. tostring(o.target)
    elseif t == "warp" then
        if o.warpPlayer == "separate" then
            local assignments = {"P1: "..o.target}
            for slot=2,4 do
                local id = o["warpVehicle"..slot] or 0
                if id > 0 then assignments[#assignments+1] = "P"..slot..": "..id end
            end
            d = "Vehicle IDs ("..table.concat(assignments,", ")..")"
        else
            local who = (o.warpPlayer or 0) == 0 and "Team" or ("Player "..o.warpPlayer)
            d = who.." in Vehicle ID "..tostring(o.target)
        end
    elseif t == "photoDeadActor" then d = "Photograph dead actor ID " .. tostring(o.target)
    elseif t == "destroy" then d = "Destroy Vehicle ID " .. tostring(o.target)
    elseif t == "cutscene" then d = "Cutscene: " .. tostring(o.mode) .. " (" .. tostring(o.seconds) .. "s)"
    elseif t == "vehicleRoute" and o.routeAction == "stop" then d = "Stop route"
    elseif t == "gunner" then
        d = o.gunnerAction == "dismount" and "Leave the mounted gun" or (o.gunnerAnchor == "ground" and "Mounted gunner on the ground" or ("Mounted gunner on Vehicle ID " .. tostring(o.target)))
    elseif t == "glue" then
        d = o.glueAction == "detach" and "Release player from vehicle" or ("Glue player to Vehicle ID " .. tostring(o.target))
    elseif t == "lowrider" then
        d = ("Lowrider challenge with Vehicle ID %s (%s %%)"):format(tostring(o.target),tostring(o.lowScore or 60))
    elseif t == "wait" or t == "message" then
        d = D.names[t] .. " (" .. tostring(o.seconds) .. "s)"
    end
    if (o.timeLimit or 0) > 0 then d = d .. "  [limit " .. o.timeLimit .. "s]" end
    return d
end

local PackageEditor = DyomMissionPackageEditor

local function restoreEditorCursor()
    showCursor(DyomHome.inMenu() or editor.active and isElement(gui.window) and guiGetVisible(gui.window))
end

-------------------------------------------------------------------------------
-- Crosshair placement
-------------------------------------------------------------------------------
local function crosshairPos()
    local cx, cy, cz = getCameraMatrix()
    local tx, ty, tz = getWorldFromScreenPosition(sw / 2, sh / 2, 300)
    local hit, x, y, z = processLineOfSight(cx, cy, cz, tx, ty, tz, true, true, false, true,
        false, false, false, false, localPlayer)
    if hit then return x, y, z end
    local px, py, pz = getElementPosition(localPlayer)
    return px, py, pz - 1
end

local function spliceRows(group,index,insert,remove)
    if not editor.panelsReady(group=="peds" and not next(remove)) or not editor.free(group) then return end
    local ids,err,nextClipboard,encoded = W.splice(missionRowsByGroup(),group,index,insert,remove,clipboard)
    if not ids then say(err); return end
    if clipboard and not nextClipboard then say("Clipboard cleared because a referenced row was removed.") end
    clipboard = nextClipboard
    if encoded then DyomObjectsEditor.commit(M,encoded) end
    if not editor.shared() then return end
    return ids
end

local rotatingPlacement = {actor=true,vehicle=true,start=true,teleport=true,pickup=true}
local mousePlacement = {moveEntity=true,patrolWaypoints=true}
local repeatable = {checkpoint=true,deliver=true}
for kind in pairs(rotatingPlacement) do mousePlacement[kind] = true end
for kind in pairs(D.positions) do mousePlacement[kind] = true end
local function teleportPlacement(kind)
    local move = editor.entityMove
    return kind == "teleport" or kind == "moveEntity" and move and move.group == "objectives" and move.row.type == "teleport"
end

local function groundPlacement(kind)
    return kind == "patrolWaypoints" or D.positions[kind] and kind ~= "teleport"
        or kind == "moveEntity" and editor.entityMove and editor.entityMove.group == "objectives" and not teleportPlacement(kind)
end

local function clearPlacementPreview()
    if isElement(editor.placementTrailer) then destroyElement(editor.placementTrailer) end
    editor.placementTrailer = nil
    if isElement(placementVehicle) then destroyElement(placementVehicle) end
    if DyomTrains then DyomTrains.clear() end
    if isElement(placementGlow) then destroyElement(placementGlow) end
    placementVehicle,placementGlow = nil,nil
end

-- New actors, vehicles, pick-ups and objects appear at the objective placed last (the last one in the list
-- after loading a mission, 0 = mission start when there is none). The author can still change it.
function DyomEditorDefaultSpawn()
    if not M or type(M.objectives) ~= "table" then return 0 end
    for i,row in ipairs(M.objectives) do
        if row == editor.latestObjective then return math.min(100,i) end
    end
    return math.min(100,#M.objectives)
end
-- the default spawn, unless it would come after the row's own hide / protection objective
local function defaultSpawn(row)
    local spawn = DyomEditorDefaultSpawn()
    if (row.hide or 0) > 0 and row.hide < spawn then return 0 end
    if (row.survive or 0) > 0 and row.survive < spawn then return 0 end
    return spawn
end

local function insertObjective(objective,anchor,repeatPlacement)
    local index = #M.objectives+1
    local previous
    if anchor then
        for i,row in ipairs(M.objectives) do
            if row == anchor then previous,index = i,i+1; break end
        end
    end
    local ids = spliceRows("objectives",index,{objective},{})
    if not ids then return end
    editor.latestObjective = objective
    if repeatPlacement then
        editor.placementAnchor = objective
        refresh()
    elseif editor.tool then
        editor.tool,editor.placement,editor.placementAnchor = nil,nil,nil
        clearPlacementPreview()
        showEditor(true)
    else
        refresh(true)
    end
    layout.selectRows(layout.objectives,{index},index,true)
    if not repeatPlacement then editObjective(index,nil,{selected=previous}) end
end

local function setTool(id,placement,anchor)
    if dyomFreeCamActive() then return say("Close freecam with Enter or Backspace before placing elements.") end
    if not editor.free(({actor="peds",vehicle="vehicles",pickup="pickups",start="player"})[id] or "objectives") then return end
    clearPlacementPreview()
    editor.tool,editor.placement,editor.placementAnchor = id,placement,anchor
    layout.setVisible(false)
    showCursor(false)
    if rotatingPlacement[id] then
        local _,_,rot = getElementRotation(localPlayer)
        placementRotation = (rot + (id == "actor" and 180 or 0)) % 360
    end
    if layout.classic then return end       -- the keys are on the screen while placing
    say(rotatingPlacement[id] and "Place with LMB. Rotate with mouse wheel. RMB returns to the editor."
        or "Place with LMB. RMB returns to the editor.")
end

local function finishEntityMove()
    local move = editor.entityMove
    if not move or (move.releaseKey and getKeyState(move.releaseKey)) then return end
    editor.tool,editor.entityMove = nil,nil
    clearPlacementPreview()
    layout.setVisible(true)
    showCursor(true)
    if isCursorShowing() then setCursorPosition(math.floor(sw/2),math.floor(sh/2)) end
    if M[move.group][move.index] == move.row then move.onFinish(move.position) end
end

-- Keep the Move button hidden until the click that placed the entity is over.
addEventHandler("onClientPreRender",root,function()
    local move=editor.entityMove
    if move and move.releaseKey and not isMTAWindowActive() then finishEntityMove() end
end)

-- Classic placing from the keyboard: the point on the ground a thing starts from. offset = its origin above that
-- point. nil for a new one, or when it is in another interior.
function editor.placementStart(offset)
    local row,interior
    if editor.tool == "moveEntity" then
        row = editor.entityMove and editor.entityMove.draft
        interior = row and row.interior
    elseif editor.tool == "patrolWaypoints" then
        local points = editor.patrolRow and D.waypoints(editor.patrolRow[editor.patrolField] or "")
        local last = points and points[#points]
        row = last and {x=last[1],y=last[2],z=last[3]}
        interior = editor.routeInterior()
    end
    if not row or not row.x or interior and interior >= 0 and interior ~= getElementInterior(localPlayer) then return nil end
    return {x=row.x,y=row.y,z=row.z-offset}
end

local function beginEntityMove(group,index,draft,onFinish)
    local row = index and M[group][index]
    if not row then return false,"Select a placed row first." end
    if not editor.free(group) then return false,"Work on something else for now." end
    if group=="peds" and ((draft or row).glue or 0)>0 then
        return false,"Use Glue position to move an attached actor, or detach the actor first."
    end
    if group == "peds" and (row.vehicle or 0) > 0 then
        return false,"Remove the actor from its vehicle seat before moving it."
    end
    if group == "vehicles" and ((draft or row).trailerAttach or 0) > 0 then
        return false,"Move the towing vehicle, or select Attach to → None before moving this trailer separately."
    end
    if dyomCameraBusy() or dyomVehicleWorkshopOpen() then return false,"Close the camera preview first." end
    clearPlacementPreview()
    editor.tool,editor.placement = "moveEntity",nil
    editor.entityMove = {group=group,index=index,row=row,draft=draft or row,onFinish=onFinish or function(position)
        if not position then return end
        if group=="vehicles" and position.interior~=(row.interior or 0) then
            local valid,reason=W.checkTrailerChange(M.vehicles,index,position)
            if not valid then return say(reason) end
        end
        for key,value in pairs(position) do row[key] = value end
        refresh()
    end}
    placementRotation = (tonumber((draft or row).rot) or 0)%360
    layout.setVisible(false)
    showCursor(false)
    return true
end

local function placeObject()
    if not editor.active or editor.testing or not editor.tool or dyomCameraBusy()
        or dyomVehicleWorkshopOpen() or isMTAWindowActive() then return end
    if guiGetVisible(gui.window) then return end
    local x,y,z
    local interior = getElementInterior(localPlayer)
    local t = editor.tool
    if t == "moveEntity" then
        local move = editor.entityMove
        if not move or not isElement(placementVehicle) then return end
        x,y,z = getElementPosition(placementVehicle)
        if groundPlacement(t) then z=z+1 end
        move.position={x=x,y=y,z=z,rot=not groundPlacement(t) and placementRotation or nil,
            interior=getElementInterior(placementVehicle)}
        if move.group == "vehicles" and D.isTrain(placementModel) then
            local spot,reason = DyomTrains.placement(placementVehicle)
            if not spot then move.position = nil; return say(reason) end
            for key,value in pairs(spot) do move.position[key] = value end
        end
        move.releaseKey="mouse1"
        return
    end
    if t == "patrolWaypoints" then
        local row = editor.patrolRow
        if not row then return end
        if not isElement(placementVehicle) then return end
        local there = editor.routeInterior()
        if interior ~= there then
            if editor.patrolWalk then
                return say(("This route is in %s. Go there, or remove its points to start it here."):format(
                    there == 0 and "the normal world" or "interior "..there))
            end
            return say("Place waypoints in the same interior as the route target.")
        end
        local key = editor.patrolField
        local path = row[key] or ""
        x,y,z = getElementPosition(placementVehicle)
        local point = ("%.2f,%.2f,%.2f"):format(x,y,z+1)
        local updated = path == "" and point or path .. ";" .. point
        local points = (getKeyState("lshift") or getKeyState("rshift")) and D.waypoints(path)
        if points and #points > 1 then
            -- Shift: between the two points it lies closest to
            local entries = {}
            for entry in path:gmatch("[^;]+") do entries[#entries+1] = entry end
            table.insert(entries,W.waypointSlot(points,{x,y,z+1}),point)
            updated = table.concat(entries,";")
        end
        if #updated > D.maxPath then return say("Waypoint limit reached.") end
        row[key] = updated
        if editor.patrolWalk then row.pathInterior = interior end
        refresh()
        return
    end

    if t == "start" then
        if not isElement(placementVehicle) then return end
        x,y,z = getElementPosition(placementVehicle)
        M.start = { x = x, y = y, z = z, rot = placementRotation, int = interior }
    elseif t == "actor" then
        if #M.peds >= 100 then return say("Actor limit reached.") end
        if not isElement(placementVehicle) then return end
        local actor = gui.readActor(true)
        if not actor then return end
        actor.x,actor.y,actor.z = getElementPosition(placementVehicle)
        actor.rot,actor.interior,actor.model = placementRotation,interior,placementModel
        M.peds[#M.peds+1] = actor
    elseif t == "vehicle" then
        if #M.vehicles >= 50 then return say("Vehicle limit reached.") end
        if not isElement(placementVehicle) then return end
        x,y,z = getElementPosition(placementVehicle)
        local model = placementModel
        local row = editor.placement and W.copy(editor.placement.row) or {}
        local spawn = defaultSpawn(row)
        row.x,row.y,row.z,row.rot = x,y,z,placementRotation
        row.model,row.interior,row.spawn = model,interior,spawn
        if D.isTrain(model) then
            local spot,reason = DyomTrains.placement(placementVehicle)
            if not spot then return say(reason) end
            for key,value in pairs(spot) do row[key] = value end
        end
        M.vehicles[#M.vehicles + 1] = row
        previewVehicleColors[row] = {getVehicleColor(placementVehicle,true)}
    elseif t == "pickup" then
        if #M.pickups >= 20 then return say("Pick-up limit reached.") end
        if not isElement(placementVehicle) then return end
        local spawn = pickupDraft.spawn or DyomEditorDefaultSpawn()
        if not spawn or spawn % 1 ~= 0 or spawn < 0 or spawn > 100 then return say("Spawn objective ID must be between 0 and 100.") end
        local weapon = pickupDraft.weapon
        x,y,z = getElementPosition(placementVehicle)
        M.pickups[#M.pickups+1] = {x=x,y=y,z=z,rot=placementRotation,interior=interior,
            kind=weapon>0 and "weapon" or (pickupDraft.kind or "object"),model=pickupDraft.model,name=pickupDraft.name,
            weapon=weapon>0 and weapon or 28,customWeapon=pickupDraft.customWeapon,ammo=pickupDraft.ammo,spawn=spawn}
    elseif editor.placement then
        if #M.objectives >= 100 then return say("Objective limit reached.") end
        if not isElement(placementVehicle) then return end
        local objective = W.copy(editor.placement)
        x,y,z = getElementPosition(placementVehicle)
        objective.x,objective.y,objective.z = x,y,z+(groundPlacement(t) and 1 or 0)
        objective.interior = getElementInterior(placementVehicle)
        if t == "teleport" then objective.rot = placementRotation end
        return insertObjective(objective,editor.placementAnchor,repeatable[t] and (getKeyState("lshift") or getKeyState("rshift")))
    end
    refresh()
    -- the classic menu works on the selected row: select what was just placed, like the original DYOM
    local placedGroup = t=="pickup" and "pickups" or layout.classic and (t == "actor" and "peds" or t == "vehicle" and "vehicles")
    if placedGroup and #M[placedGroup] > 0 then
        layout.selectRows(groupPages[placedGroup],{#M[placedGroup]},#M[placedGroup],true)
    end
end

-------------------------------------------------------------------------------
-- Preview (client-side only copies of what you placed)
-------------------------------------------------------------------------------
editor.arrows,editor.towed = {},{}
function editor.previewArrow(group,element,row)
    if not isElement(element) then return end
    editor.arrows[element]=W.previewArrow(group,element,row,editor.arrows[element])
end

function clearPreview()
    editor.towed = {}
    for _,marker in pairs(editor.arrows) do if isElement(marker) then destroyElement(marker) end end
    editor.arrows = {}
    for _, e in pairs(previewElements.pickups) do if isElement(e) then destroyElement(e) end end
    previewElements.pickups = {}
    for _, e in ipairs(preview) do if isElement(e) then destroyElement(e) end end
    preview = {}
    waypointRoutes = {}
    cameraGuides = {}
    previewPlayer = nil
    if dyomSyncCarrecPreviews then dyomSyncCarrecPreviews(nil,false) end
end

function editor.checkVehicleEdits(ids,changes)
    return W.checkVehicleEdits(missionRowsByGroup(),ids,changes)
end

function gui.vehiclePreview(row)
    local panel=gui.vehiclePanel
    if panel and panel.dirty and panel.vehicle==row then return panel.draft end
    return row
end

function gui.previewVehicleField(key,value,draft)
    local id=selectedIndex(gui.vehicles)
    local vehicle=M.vehicles[id]
    if not vehicle or vehicle~=gui.vehiclePanel.vehicle then return end
    local element=previewElements.vehicles[id]
    if key:match("^arrow") then return editor.previewArrow("vehicles",element,draft) end
    if key=="trailerAttach" then return editor.syncTrailers(id,draft) end
    if key=="model" and isElement(element) and setElementModel(element,DyomMissionModels.id("vehicles",value,draft.customModel)) then
        D.applyVehiclePaint(element,draft)
        D.applyVehicleParts(element,draft)
        editor.syncTrailers(id,draft)
    end
end

-- Only the local copies move. The trailer keeps its independent placement for None/Cancel.
function editor.syncTrailers(index,draft)
    local elements=previewElements.vehicles
    local function display(id)
        if id==index and draft then return draft end
        return gui.vehiclePreview(M.vehicles[id])
    end
    local links={}
    for id in ipairs(M.vehicles) do
        local row=display(id)
        local front=row.trailerAttach or 0
        local compatible=D.trailerTows[row.model]
        -- A truck may have different trailers at different mission stages.
        -- Show the one being edited when both are visible in the editor.
        local selected=id==index or (not index and gui.vehiclePanel and gui.vehiclePanel.vehicle==M.vehicles[id])
        if compatible and isElement(elements[id]) and isElement(elements[front])
            and compatible[display(front).model] and (not links[front] or selected) then
            links[front]=id
        end
    end
    for front,id in pairs(editor.towed) do
        local truck,trailer=elements[front],elements[id]
        if links[front]~=id or front==index or id==index then
            if isElement(truck) and isElement(trailer) then detachTrailerFromVehicle(truck,trailer) end
            if links[front]~=id and isElement(trailer) and M.vehicles[id] then
                local row=display(id)
                setElementPosition(trailer,row.x,row.y,row.z)
                setElementRotation(trailer,0,0,row.rot or 0)
            end
            editor.towed[front]=nil
        end
    end
    for front,id in pairs(links) do
        if not editor.towed[front] then
            local truck,trailer=elements[front],elements[id]
            D.placeTrailer(truck,trailer,display(id).model)
            attachTrailerToVehicle(truck,trailer)
        end
    end
    editor.towed=links
end

function editor.createPlacementVehicle(model,appearance,colors)
    local vehicle=createVehicle(DyomMissionModels.id("vehicles",model,appearance and appearance.customModel),0,0,0)
    if appearance and isElement(vehicle) then
        if colors then setVehicleColor(vehicle,unpack(colors)) end
        D.applyVehiclePaint(vehicle,appearance)
        D.applyVehicleParts(vehicle,appearance)
    end
    return vehicle
end

-- Move uses a translucent copy. Keep the saved rig in place until the click
-- is confirmed, and mirror its hitch offset even on large cursor jumps.
function editor.previewMovingTrailer(move,truck)
    local id=editor.towed[move.index]
    if not id then return end
    local row=M.vehicles[id]
    if not D.trailerTows[row.model][move.draft.model] then return end
    if not isElement(editor.placementTrailer) then
        local trailer=editor.createPlacementVehicle(row.model,row,previewVehicleColors[row])
        if not trailer then return end
        editor.placementTrailer=trailer
        setElementFrozen(trailer,true)
        setElementCollisionsEnabled(trailer,false)
        setElementAlpha(trailer,150)
        local x,y,z=getElementPosition(previewElements.vehicles[move.index])
        local tx,ty,tz=getElementPosition(previewElements.vehicles[id])
        move.hitchLength=math.sqrt((tx-x)^2+(ty-y)^2)
        move.hitchHeight=tz-z
    end
    setElementInterior(editor.placementTrailer,getElementInterior(truck))
    setElementDimension(editor.placementTrailer,getElementDimension(truck))
    D.placeTrailer(truck,editor.placementTrailer,row.model,move.hitchLength,move.hitchHeight)
end

-- Preview vehicle assignments without changing the saved actor position.
function gui.actorPreview(actor)
    local panel=gui.actorPanel
    if panel and panel.dirty and panel.actor==actor then return panel.draft end
    return actor
end

-- For DyomGlueEditor: who is placed (an actor, or a double of the player that goes away afterwards) looks and moves
-- like in the mission. The editor's own preview of the car makes way until the tool closes (showEditor rebuilds it).
function editor.glueOptions(car,row,player)
    local look = player and M.player or row
    if car then
        for id,other in ipairs(M.vehicles) do
            local element = other==car and previewElements.vehicles[id]
            if isElement(element) then setElementAlpha(element,0) end
        end
    end
    return {
        -- (a train is made where it stands: it snaps to the track)
        vehicle=car and not D.isTrain(car.model) and function() return editor.createPlacementVehicle(car.model,car,previewVehicleColors[car]) end,
        dress=function(ped)
            if (player and look.skin or look.model)==0 and not look.customModel then
                V.style(ped,look.clothes,look.fat,look.muscle)
            end
            P.lightPed(ped)
            dyomPreviewActorAnimation(ped,{block=row.block,anim=row.anim})
        end,
    }
end

local function previewActorVehicle(index,actor)
    local vehicleId,seat,glueId=actor.vehicle,actor.seat,actor.glue
    local ped=previewElements.peds[index]
    if not isElement(ped) then return end
    if isElementAttached(ped) then detachElements(ped) end
    if isPedInVehicle(ped) then removePedFromVehicle(ped) end
    setElementInterior(ped,(actor.interior and actor.interior>=0 and actor.interior) or (M.start and M.start.int) or getElementInterior(localPlayer))
    setElementPosition(ped,actor.x,actor.y,actor.z)
    setElementRotation(ped,0,0,actor.rot or 0)
    setElementFrozen(ped,true)
    if (tonumber(vehicleId) or 0)<=0 then
        if (glueId or 0)<=0 then return true end
        local vehicle=previewElements.vehicles[glueId]
        if not isElement(vehicle) then return false end
        setElementInterior(ped,getElementInterior(vehicle))
        setElementFrozen(ped,false)     -- frozen, he would stay where he is instead of on the vehicle
        return attachElements(ped,vehicle,actor.glueX or 0,actor.glueY or 0,actor.glueZ or 0,
            actor.glueRx or 0,actor.glueRy or 0,actor.glueRz or 0)
    end
    local vehicle=previewElements.vehicles[vehicleId]
    if not isElement(vehicle) then return false end
    setElementInterior(ped,getElementInterior(vehicle))
    if warpPedIntoVehicle(ped,vehicle,tonumber(seat) or 0) then return true end
    setElementInterior(ped,(actor.interior and actor.interior>=0 and actor.interior) or (M.start and M.start.int) or getElementInterior(localPlayer))
    return false
end

local function cutscenePoints(o,visit)
    if o.mode=="linear" or o.mode=="static" then
        if D.framed(o,false) then
            visit(o.cx,o.cy,o.cz,o.cameraInterior,"",o.lx,o.ly,o.lz,o.fov)
        end
        if o.mode=="linear" and D.framed(o,true) then
            for index,p in ipairs(D.cameraPoints(o.cameraPath) or {}) do
                visit(p[1],p[2],p[3],p[8]," · "..(index+1),p[4],p[5],p[6],p[7])
            end
            visit(o.ex,o.ey,o.ez,o.endCameraInterior," END",o.elx,o.ely,o.elz,D.cameraEndFov(o))
        end
        return
    end
    local actorMode = D.cameraActorModes[o.mode]
    local subject = actorMode and M.peds[o.target or 0] or (not actorMode and M.start)
    local tracked = D.cameraFrameModes[o.mode]
    if tracked and not D.framed(o,false) then return end
    local x,y,z,lx,ly,lz = dyomCameraSubjectPose(o,previewActors[o.target],previewPlayer)
    if x then
        local int = tracked and o.cameraInterior or (subject and (subject.interior or subject.int))
        visit(x,y,z,int,"",lx,ly,lz,o.fov)
    elseif tracked then
        visit(o.cx,o.cy,o.cz,o.cameraInterior,"",o.lx,o.ly,o.lz,o.fov)
    elseif subject then
        visit(subject.x,subject.y,subject.z+1.4,subject.interior or subject.int,"")
    end
end

-- Actors in seats, hitched trailers and attached objects can be far from
-- the coordinates saved for their detached state. Use the same position
-- for Go to and for objectives pointing at the selected entity.
function editor.entityPoint(group,id)
    if not id then return end
    if group=="objects" then
        return DyomObjectsEditor.anchor and DyomObjectsEditor.anchor(id) or DyomObjectsEditor.rows()[id]
    end
    local row=M[group] and M[group][id]
    if not row then return end
    if group=="peds" then
        local actor=gui.actorPreview(row)
        if (actor.vehicle or 0)>0 then return editor.entityPoint("vehicles",actor.vehicle) or row end
        if (actor.glue or 0)==0 then return row end
    end
    local element=previewElements[group] and previewElements[group][id]
    if isElement(element) then
        local x,y,z=getElementPosition(element)
        return {x=x,y=y,z=z,interior=getElementInterior(element)}
    end
    return row
end

local function objectivePoint(o)
    if o.type == "cutscene" then
        local position
        cutscenePoints(o,function(x,y,z,interior)
            if not position then position = {x=x,y=y,z=z,interior=interior} end
        end)
        return position
    end
    if D.positions[o.type] then return o end
    if o.type == "race" then
        local points = DyomRaceCourse.points(o)
        if points then return {x=points[1][1],y=points[1][2],z=points[1][3]} end
    end
    if o.type == "playerRoute" then
        local points = D.waypoints(o.path or "")
        if points and points[1] then
            return {x=points[1][1],y=points[1][2],z=points[1][3],interior=editor.walkInterior(o)}
        end
    end
    if o.type == "actorTask" or (o.type == "vehicleRoute" and o.routeAction == "drive") then
        local points = D.waypoints((o.type=="actorTask" and o.path or o.drivePath) or "")
        local subject = (o.type=="actorTask" and M.peds or M.vehicles)[o.target]
        if points and points[1] then
            return {x=points[1][1],y=points[1][2],z=points[1][3],interior=subject and subject.interior}
        end
    end
    if O.OBJECTIVE_TYPES[o.type] then return editor.entityPoint("objects",o.target) end
    if o.type == "parallel" then
        for _,suffix in ipairs({"A","B"}) do
            local task = D.parallelTasks[o["task"..suffix]]
            if task and task.action=="checkpoint" then return D.parallelPoint(o,suffix,M.start and M.start.int) end
            local point = task and editor.entityPoint(task.group,o["ref"..suffix])
            if point then return point end
        end
    end
    if o.type == "board" then return editor.entityPoint("vehicles",o.vehicle) or editor.entityPoint("peds",o.target) end
    if o.type == "kill" then
        local ids = D.ids(o.actors or "",100)
        if ids and ids[1] then return editor.entityPoint("peds",ids[1]) end
        if o.target and o.target > 0 then return editor.entityPoint("peds",o.target) end
        for id, ped in ipairs(M.peds) do
            if D.enemyMatch(ped.group,o.enemyGroup or "all") then return editor.entityPoint("peds",id) end
        end
        return
    end
    if D.actorTargets[o.type] then return editor.entityPoint("peds",o.target) end
    if D.refsVehicle(o) then return editor.entityPoint("vehicles",o.target) end
    if o.type == "collectSet" then
        local ids = D.ids(o.pickups or "",20)
        if ids and ids[1] then return editor.entityPoint("peds",W.pickupCarrier(M.peds,ids[1])) or M.pickups[ids[1]] end
    end
end

local function objectiveAnchor(index)
    for i=index,1,-1 do
        local position = objectivePoint(M.objectives[i])
        if position then return position end
    end
    return M.start
end

local function previewClothes(ped)
    if (M.player.skin or 0)==0 then V.style(ped,M.player.clothes,M.player.fat,M.player.muscle) end
end

local function createTeleportGlow(x,y,z,objective)
    return createMarker(x,y,z,"corona",objective.size or 2,255,200,0,120)
end

-- Changing scale or weapon can switch between a native pickup and an object.
-- Replace just this preview and its attached arrow, including on Cancel.
function editor.previewPickup(id,row)
    local old = previewElements.pickups[id]
    local e = dyomCreatePickupVisual(gui.pickupRow(row).model,row.x,row.y,row.z,
        row.scale,row.kind=="weapon" and row.customWeapon)
    if not e then return end
    if old then
        if isElement(editor.arrows[old]) then destroyElement(editor.arrows[old]) end
        editor.arrows[old] = nil
        if isElement(old) then destroyElement(old) end
    end
    previewElements.pickups[id] = e
    setElementInterior(e,(row.interior and row.interior>=0 and row.interior) or (M.start and M.start.int) or getElementInterior(localPlayer))
    setElementDimension(e,getElementDimension(localPlayer))
    editor.previewArrow("pickups",e,row)
end

function rebuildPreview()
    clearPreview()
    approachMarkers = {}
    previewActors = {}
    previewElements = {peds={},vehicles={},pickups={}}
    if not editor.active or editor.testing then return end
    -- Route lines first, so a failure while building the preview elements cannot hide them.
    if dyomSyncCarrecPreviews then dyomSyncCarrecPreviews(M,true,previewElements.vehicles) end
    local function add(e,int)
        if not e then return nil end
        preview[#preview + 1] = e
        setElementInterior(e,(int and int >= 0 and int) or (M.start and M.start.int) or getElementInterior(localPlayer))
        setElementDimension(e,getElementDimension(localPlayer))
        return e
    end
    -- GTA draws 175 blips at most and drops the ones on top first. The start and the objectives always get
    -- theirs, above the rest; the actors, vehicles, pick-ups and then the objects share what is left.
    local anchors,spots = {},0
    for i in ipairs(M.objectives) do
        local point = objectiveAnchor(i)
        local key = point and point.x and ("%.1f %.1f %.1f"):format(point.x,point.y,point.z or 0)
        if key and not anchors[key] then anchors[key],anchors[i],spots = true,point,spots+1 end
    end
    local blipsLeft = 165-spots
    for _,o in ipairs(M.objectives) do if o.type=="parallel" then blipsLeft = blipsLeft-1 end end
    local function mapPoint(point,size,r,g,b,order)
        if order < 4 then
            if blipsLeft <= 0 then return end
            blipsLeft = blipsLeft-1
        end
        if point and point.x and point.y and point.z then
            return add(createBlip(point.x,point.y,point.z,0,size,r,g,b,255,order,65535),point.interior or point.int)
        end
    end
    local function addWaypointRoute(row,path,interior,label,loop)
        -- The summary of a recording is only a fallback for playback.
        -- Its straight lines cut across the actual recorded path.
        if (row.routeRec or "")~="" and row.type~="race" then return end
        local points = D.waypoints(path or "")
        if not points or #points == 0 then return end
        local markers={}
        waypointRoutes[row] = {points=points,interior=interior,label=label,loop=loop,markers=markers}
        for _, point in ipairs(points) do
            local marker=add(createMarker(point[1],point[2],point[3]-1,"cylinder",0.7,70,200,255,140),interior)
            if marker then
                markers[#markers+1]=marker
                if not showWaypointGuides then setMarkerColor(marker,70,200,255,0) end
            end
        end
    end
    local function addPlayerPed(position,interior,look)
        look = look or M.player
        local ped = add(createPed(DyomMissionModels.id("actors",look.skin,look.customModel),position.x,position.y,position.z,position.rot),interior)
        if ped then
            if look.skin==0 then V.style(ped,M.player.clothes,M.player.fat,M.player.muscle) end
            P.lightPed(ped)
            setElementFrozen(ped,true)
            setElementCollisionsEnabled(ped,false)
            local equipped = D.initialEquipped(M.player)
            DyomMissionModels.previewWeapon(ped,D.equippedVariant(M.player,equipped))
            if equipped > 0 then givePedWeapon(ped,equipped,1,true) end
        end
        return ped
    end

    -- co-op players with a place of their own, in what they will wear there
    local function addTeam(text,look)
        for _,own in pairs(DyomCoopPlayers.read(text) or {}) do
            if own.x then
                addPlayerPed(own,own.interior,own.skin and own or look)
                add(createMarker(own.x,own.y,own.z-1,"cylinder",1.2,90,160,255,110),own.interior)
            end
        end
    end
    if M.start then
        addTeam(M.player.coopPlayers)
        mapPoint(M.start,3,111,232,92,5)
        add(createMarker(M.start.x, M.start.y, M.start.z - 1, "cylinder", 1.5, 0, 255, 0, 120),M.start.int)
        previewPlayer = addPlayerPed(M.start,M.start.int)
    end
    -- the walks of the player's sequence (Player tab), drawn like the actors' steps
    for j,step in ipairs(M.player and M.player.actions or {}) do
        if step.kind=="move" then
            addWaypointRoute(step,step.path,editor.walkInterior(step),("Player · Step %d"):format(j),false)
        end
    end
    for i, p in ipairs(M.peds) do
        p=gui.actorPreview(p)
        mapPoint(p,2,236,108,105,1)
        local e = add(createPed(DyomMissionModels.id("actors",p.model,p.customModel), p.x, p.y, p.z, p.rot),p.interior)
        if e then
            P.lightPed(e)
            if p.model==0 and not p.customModel then V.style(e,p.clothes) end
            setElementFrozen(e,true)
            setElementCollisionsEnabled(e,false)
            DyomMissionModels.previewWeapon(e,p.customWeapon)
            if p.weapon > 0 then givePedWeapon(e,p.weapon,math.max(1,p.ammo or 1),true) end
            previewActors[i] = e
            previewElements.peds[i] = e
        end
        addWaypointRoute(p,p.patrolPath,p.interior,"Actor "..i,p.behaviour=="PATROL" and p.patrolLoop~=false)
        for j,step in ipairs(p.actions or {}) do
            if step.kind=="move" then addWaypointRoute(step,step.path,p.interior,("A%d · Step %d"):format(i,j),false) end
        end
    end
    for i, v in ipairs(M.vehicles) do
        local blip=mapPoint(v,2,86,163,245,2)
        addWaypointRoute(v,v.drivePath,v.interior,"Vehicle "..i,v.routeLoop)
        for j,step in ipairs(v.actions or {}) do
            if step.kind=="drive" then addWaypointRoute(step,step.drivePath,v.interior,("V%d · Step %d"):format(i,j),step.routeLoop) end
        end
        local display=gui.vehiclePreview(v)
        local heading=D.isTrain(display.model) and 0 or v.rot
        local e = add(createVehicle(DyomMissionModels.id("vehicles",display.model,display.customModel), v.x, v.y, v.z, 0, 0, heading),v.interior)
        if e then
            local savedColor = previewVehicleColors[v]
            if savedColor then
                setVehicleColor(e,unpack(savedColor))
            else
                previewVehicleColors[v] = {getVehicleColor(e,true)}
            end
            D.applyVehiclePaint(e,display)
            D.applyVehicleParts(e,display)
            previewElements.vehicles[i] = e
            if blip then attachElements(blip,e) end
            editor.previewArrow("vehicles",e,display)
            if D.isTrain(display.model) then
                setTrainDirection(e,display.trainDirection ~= "backward")
                DyomTrainRide.place(e,v)
                setTrainSpeed(e,0)
            end
            setElementFrozen(e,true)
            setElementCollisionsEnabled(e,false)
        end
    end
    editor.syncTrailers()
    if DyomObjectsEditor.syncVehicles then DyomObjectsEditor.syncVehicles(previewElements.vehicles) end
    for i,actor in ipairs(M.peds) do
        actor=gui.actorPreview(actor)
        if (actor.vehicle or 0)>0 or (actor.glue or 0)>0 then
            previewActorVehicle(i,actor)
        end
        dyomPreviewActorAnimation(previewElements.peds[i],actor)
        editor.previewArrow("peds",previewElements.peds[i],actor)
    end
    for i, o in ipairs(M.objectives) do
        if anchors[i] then mapPoint(anchors[i],2,246,190,67,4) end
        if o.type == "cutscene" then
            local guides = {}
            cameraGuides[o] = guides
            cutscenePoints(o,function(x,y,z,int,suffix,lx,ly,lz,fov)
                local camera = add(createObject(cutsceneCameraModel,x,y,z),int)
                guides[#guides+1] = {x,y,z,interior=int,suffix=suffix,lx=lx,ly=ly,lz=lz,fov=fov,camera=camera}
                if camera then
                    setElementCollisionsEnabled(camera,false)
                    setElementFrozen(camera,true)
                end
            end)
        elseif o.type == "actorTask" and o.path and o.path ~= "" then
            local actor = M.peds[o.target]
            addWaypointRoute(o,o.path,actor and actor.interior,"Sequence "..i,o.task=="patrol" and o.patrolLoop~=false)
        elseif o.type == "playerRoute" and o.path and o.path ~= "" then
            addWaypointRoute(o,o.path,editor.walkInterior(o),"Player route "..i,false)
        elseif o.type == "race" and DyomRaceCourse.points(o) then
            -- the checkpoints laid along the recorded course
            local parts = {}
            for _,point in ipairs(DyomRaceCourse.lap(DyomRaceCourse.points(o),o.raceSpacing)) do
                parts[#parts+1] = ("%.2f,%.2f,%.2f"):format(point[1],point[2],point[3])
            end
            addWaypointRoute(o,table.concat(parts,";"),M.start and M.start.int,"Race "..i,(o.laps or 1)>1)
        elseif o.type == "pov" then
            -- the camera of the point of view, above its spot
            local camera = add(createObject(cutsceneCameraModel,o.x,o.y,o.z+(o.povHeight or 4)),o.interior)
            if camera then
                setElementCollisionsEnabled(camera,false)
                setElementFrozen(camera,true)
            end
        elseif o.type == "vehicleRoute" and o.routeAction == "drive" then
            local vehicle = M.vehicles[o.target]
            addWaypointRoute(o,o.drivePath,vehicle and vehicle.interior,"Drive route "..i,o.routeLoop)
        elseif o.type == "approach" and M.peds[o.target] then
            local actor = M.peds[o.target]
            approachMarkers[i] = add(createMarker(actor.x,actor.y,actor.z-1,"cylinder",o.radius or 3,255,200,0,85),actor.interior)
        elseif o.type == "teleport" then
            addPlayerPed(o,o.interior)
            addTeam(o.coopPlayers,(o.skin or -1)>=0 and o or nil)
            add(createTeleportGlow(o.x,o.y,o.z,o),o.interior)
        elseif o.type=="parallel" then
            for _,suffix in ipairs({"A","B"}) do
                if o["task"..suffix]=="Checkpoint" then
                    local point=D.parallelPoint(o,suffix,M.start and M.start.int)
                    add(createMarker(point.x,point.y,point.z-1,"cylinder",point.size,255,200,0,120),point.interior)
                    if suffix=="B" then mapPoint(point,2,246,190,67,4) end
                end
            end
        elseif o.type == "checkpoint" or o.type == "deliver" or D.itemObjectives[o.type] then
            local style = o.marker == "invisible" and "corona" or (o.marker or "cylinder")
            add(createMarker(o.x,o.y,o.z-(style == "cylinder" and 1 or 0),style,
                o.size or 2,255,200,0,120),o.interior)
        elseif o.type == "collect" then
            if o.weapon and o.weapon > 0 then
                add(createMarker(o.x, o.y, o.z, "corona", 0.6, 255, 255, 255, 200),o.interior)
            else
                local e = add(createObject(o.model or 1274, o.x, o.y, o.z),o.interior)
                if e then setElementCollisionsEnabled(e, false) end
            end
        end
    end
    for i, pk in ipairs(M.pickups) do
        mapPoint(pk,2,183,120,255,3)
        pk=gui.pickupForm and gui.pickupForm.draftRow(i) or pk
        editor.previewPickup(i,pk)
    end
    if DyomObjectsEditor.limitBlips then DyomObjectsEditor.limitBlips(blipsLeft) end
end

local function nearbyElement()
    if not editor.active or editor.testing or editor.tool or dyomCameraBusy() or layout.blocked()
        or isMTAWindowActive() or isCursorShowing() or guiGetInputEnabled() then return end
    local px,py,pz = getElementPosition(localPlayer)
    local interior,dimension = getElementInterior(localPlayer),getElementDimension(localPlayer)
    local best,bestDistance
    local function consider(group,index,element)
        if not isElement(element) or getElementInterior(element)~=interior
            or getElementDimension(element)~=dimension then return end
        local x,y,z = getElementPosition(element)
        local distance = getDistanceBetweenPoints3D(px,py,pz,x,y,z)
        local radius = 0
        if group=="vehicles" then radius = math.min(8,getElementRadius(element) or 2)
        elseif group=="objects" then radius = math.min(4,getElementRadius(element) or 1) end
        local separation = math.max(0,distance-radius)
        local reach = group=="peds" and 3 or 1.5
        if separation <= reach and (not bestDistance or separation < bestDistance) then
            best,bestDistance = {group=group,index=index,element=element},separation
        end
    end
    for _,group in ipairs({"peds","vehicles","pickups"}) do
        for index,element in pairs(previewElements[group]) do consider(group,index,element) end
    end
    DyomObjectsEditor.visitPreviews(consider)
    return best
end

local function drawRadiusOutline(x,y,z,size,color,segments)
    for i=0,segments-1 do
        local a,b = i*math.pi*2/segments,(i+1)*math.pi*2/segments
        dxDrawLine3D(x+math.cos(a)*size,y+math.sin(a)*size,z,
            x+math.cos(b)*size,y+math.sin(b)*size,z,color,3)
    end
end

local function drawNearby(element)
    local x,y,z = getElementPosition(element)
    local size = math.max(0.7,math.min(8,getElementRadius(element) or 1))
    local color = tocolor(255,215,70,230)
    drawRadiusOutline(x,y,z-0.8,size,color,32)
    local sx,sy = getScreenFromWorldPosition(x,y,z+size+0.8)
    if sx then
        dxDrawText("E: edit   DELETE",sx-50,sy-14,sx+50,sy+14,color,1,"default-bold","center","center")
    end
end

local attackRadiusPreview

local function drawWaypointArrow(from,to,color)
    local x,y,z = unpack(from)
    local tx,ty,tz = unpack(to)
    local dx,dy,dz = tx-x,ty-y,tz-z
    local length = math.sqrt(dx*dx+dy*dy)
    if length < 0.05 then return end
    dx,dy,dz = dx/length,dy/length,dz/length
    local tip = length*0.68
    local tail = tip-math.min(0.75,length*0.26)
    local width = math.min(0.36,length*0.17)
    local ax,ay,az = x+dx*tip,y+dy*tip,z+dz*tip
    local bx,by,bz = x+dx*tail,y+dy*tail,z+dz*tail
    dxDrawLine3D(x,y,z,tx,ty,tz,color,2)
    dxDrawLine3D(ax,ay,az,bx-dy*width,by+dx*width,bz,color,3)
    dxDrawLine3D(ax,ay,az,bx+dy*width,by-dx*width,bz,color,3)
end

addEventHandler("onClientRender", root, function()
    local placing = editor.active and not editor.testing and mousePlacement[editor.tool]
        and not guiGetVisible(gui.window) and not dyomCameraBusy() and not P.isOpen()
    if not placing and layout.classic then DyomClassicPlacement.reset() end
    if not placing or placementKind ~= editor.tool then clearPlacementPreview() end
    if placing and not (editor.entityMove and editor.entityMove.releaseKey) then
        local teleport = teleportPlacement(editor.tool)
        local playerPlacement = editor.tool == "start" or teleport
        if not isElement(placementVehicle) then
            placementKind = editor.tool
            local move = placementKind == "moveEntity" and editor.entityMove
            if playerPlacement then placementModel = M.player.skin
            elseif move and move.group=="pickups" then placementModel = gui.pickupRow(move.draft).model
            elseif move then placementModel = move.draft.model
            elseif placementKind == "vehicle" then placementModel = editor.placement and editor.placement.row.model
                or defaultVehicleModel
            elseif groundPlacement(placementKind) then placementModel = 0
            elseif placementKind == "pickup" then
                local weapon = pickupDraft.weapon
                placementModel = weapon > 0 and D.weaponModel(weapon) or pickupDraft.model
            else placementModel = actorSkin end
            local _,_,rot = getElementRotation(localPlayer)
            placementRotation = placementRotation or rot
            if placementKind == "vehicle" or move and move.group == "vehicles" then
                local preset = placementKind == "vehicle" and editor.placement
                local appearance = move and move.draft or preset and preset.row
                local colors = move and previewVehicleColors[move.row] or preset and preset.palette
                placementVehicle = editor.createPlacementVehicle(placementModel,appearance,colors)
            elseif placementKind ~= "patrolWaypoints" and groundPlacement(placementKind) then
                local objective = move and move.draft or editor.placement
                placementVehicle = createMarker(0,0,0,"cylinder",objective.size or 3,255,200,0,100)
            elseif placementKind == "patrolWaypoints" then
                placementVehicle = createMarker(0,0,0,"cylinder",0.7,70,200,255,100)
            elseif placementKind == "pickup" or move and move.group=="pickups" then
                local item=move and move.draft or pickupDraft
                if placementModel then
                    placementVehicle=dyomCreatePickupVisual(placementModel,0,0,0,item.scale,item.customWeapon)
                end
            else
                local appearance=playerPlacement and M.player or move and move.draft or gui.actorPanel
                placementVehicle = createPed(DyomMissionModels.id("actors",placementModel,appearance and appearance.customModel),0,0,0,placementRotation)
                if isElement(placementVehicle) then
                    local weapon = playerPlacement and D.initialEquipped(M.player) or (gui.actorPanel and gui.actorPanel.value("weapon") or 0)
                    local ammo = playerPlacement and fieldNum(gui.pAmmo,100) or (gui.actorPanel and gui.actorPanel.value("ammo") or 500)
                    local variant=appearance and appearance.customWeapon
                    if playerPlacement then variant=D.equippedVariant(M.player,weapon) end
                    DyomMissionModels.previewWeapon(placementVehicle,variant)
                    if playerPlacement then previewClothes(placementVehicle)
                    elseif placementModel==0 and appearance and not appearance.customModel then
                        V.style(placementVehicle,move and (move.draft.clothes or "") or gui.actorPanel.value("clothes"))
                    end
                    P.lightPed(placementVehicle)
                    if weapon > 0 then givePedWeapon(placementVehicle,weapon,math.max(1,ammo),true) end
                end
            end
            if isElement(placementVehicle) and not groundPlacement(placementKind) then
                -- (a train is not frozen: it rides on the rails, see client/trains.lua)
                if getElementType(placementVehicle)~="pickup" then
                    setElementFrozen(placementVehicle,true)
                    setElementCollisionsEnabled(placementVehicle,false)
                end
                setElementAlpha(placementVehicle,150)
                if move and move.group=="peds" then dyomPreviewActorAnimation(placementVehicle,move.draft) end
            end
        end
        if isElement(placementVehicle) then
            local groundMarker = groundPlacement(placementKind)
            local offset = W.placementOffset(placementVehicle,groundMarker,placementModel)
            local x,y,z
            if layout.classic then
                x,y,z,placementRotation = DyomClassicPlacement.update(placementVehicle,
                    editor.placementStart(groundMarker and 1 or offset),placementRotation)
            else x,y,z = crosshairPos() end
            z = z+offset
            local movingActor=editor.entityMove and editor.entityMove.group=="peds"
            local train = getElementType(placementVehicle) == "vehicle" and D.isTrain(placementModel)
            if train then
                -- trains go on the railway only: the nearest track at the cursor
                local dimension,interior = getElementDimension(localPlayer),getElementInterior(localPlayer)
                setElementDimension(placementVehicle,dimension)
                setElementInterior(placementVehicle,interior)
                placementVehicle = DyomTrains.follow(placementVehicle,x,y,z-W.placementOffset(placementVehicle,groundMarker,placementModel))
            else
                setElementPosition(placementVehicle,x,y,z,not movingActor)
            end
            local pickup = placementKind=="pickup" or (editor.entityMove and editor.entityMove.group=="pickups")
            if not groundMarker and not train and not pickup then
                local ped = getElementType(placementVehicle) == "ped"
                setElementRotation(placementVehicle,0,0,placementRotation,"default",ped)
            end
            local dimension,interior = getElementDimension(localPlayer),getElementInterior(localPlayer)
            setElementDimension(placementVehicle,dimension)
            setElementInterior(placementVehicle,interior)
            if editor.entityMove and editor.entityMove.group=="vehicles" then
                editor.previewMovingTrailer(editor.entityMove,placementVehicle)
            end
            if teleport then
                if not isElement(placementGlow) then
                    local objective = placementKind == "moveEntity" and editor.entityMove.draft or editor.placement
                    placementGlow = createTeleportGlow(x,y,z,objective)
                end
                if isElement(placementGlow) then
                    setElementPosition(placementGlow,x,y,z)
                    setElementDimension(placementGlow,dimension)
                    setElementInterior(placementGlow,interior)
                end
            end
        end
    end
    if not editor.active or editor.testing or dyomCameraBusy() then return end
    if DyomTools and DyomTools.cleanView() then return end
    local nearby = nearbyElement()
    if nearby then drawNearby(nearby.element) end
    local px, py, pz = getElementPosition(localPlayer)
    local interior = getElementInterior(localPlayer)
    local radiusView = attackRadiusPreview
    if not radiusView and guiGetVisible(gui.window) and layout.selectedPage()==layout.actors and not dyomInspectorOpen() then
        local index = selectedIndex(gui.actors)
        local row = index and M.peds[index]
        if row then radiusView = {index=index,radius=row.attackRadius or D.attackRadius.default,visible=row.showAttackRadius~=false,mode=row.sightMode,angle=row.coneAngle} end
    end
    if radiusView and radiusView.visible then
        local ped = previewElements.peds[radiusView.index]
        if isElement(ped) and getElementInterior(ped)==interior
            and getElementDimension(ped)==getElementDimension(localPlayer) then
            local x,y,z = getElementPosition(ped)
            if radiusView.mode == "cone" then
                local _,_,rz = getElementRotation(ped)
                local half = math.rad((tonumber(radiusView.angle) or 90)/2)
                local heading,r,color = math.rad(rz),radiusView.radius,tocolor(235,45,50,235)
                local steps = 24
                local function point(a) return x+(-math.sin(heading+a))*r,y+math.cos(heading+a)*r end
                for i=0,steps-1 do
                    local ax,ay = point(-half+(2*half)*i/steps)
                    local bx,by = point(-half+(2*half)*(i+1)/steps)
                    dxDrawLine3D(ax,ay,z-0.8,bx,by,z-0.8,color,3)
                end
                local lx,ly = point(-half)
                local rx,ry = point(half)
                dxDrawLine3D(x,y,z-0.8,lx,ly,z-0.8,color,3)
                dxDrawLine3D(x,y,z-0.8,rx,ry,z-0.8,color,3)
            else
                drawRadiusOutline(x,y,z-0.8,radiusView.radius,tocolor(235,45,50,235),80)
            end
        end
    end

    local function tag(text, x, y, z, r, g, b, int)
        if DyomTools and not DyomTools.labels() then return end
        if ((int and int >= 0 and int) or (M.start and M.start.int) or interior) ~= interior
            or getDistanceBetweenPoints3D(px, py, pz, x, y, z) > 120 then return end
        local sx, sy = getScreenFromWorldPosition(x, y, z)
        if sx and not layout.covers(sx,sy,90,12) then
            dxDrawText(text, sx - 60, sy - 10, sx + 60, sy + 10, tocolor(r, g, b, 255),
                1, "default-bold", "center", "center")
        end
    end

    if M.start then
        tag("Objective 0 · Player start",M.start.x,M.start.y,M.start.z+1.5,90,232,92,M.start.int)
        for id,own in pairs(DyomCoopPlayers.read(M.player.coopPlayers) or {}) do
            if own.x then tag(("Player %d start"):format(id),own.x,own.y,own.z+1.5,150,186,255,own.interior) end
        end
    end
    for i, p in ipairs(M.peds) do
        p=gui.actorPreview(p)
        local c = GROUP_COLORS[p.group] or GROUP_COLORS.neutral
        tag("Actor ID " .. i .. " (" .. (D.groupLabels[p.group] or "Neutral") .. ")", p.x, p.y, p.z + 1.2, c[1], c[2], c[3],p.interior)
    end
    for i,v in ipairs(M.vehicles) do
        local x,y,z=v.x,v.y,v.z
        local train=previewElements.vehicles[i]
        if D.isTrain(v.model) and isElement(train) then x,y,z=getElementPosition(train) end
        tag("Vehicle ID " .. i,x,y,z+2,120,200,255,v.interior)
    end
    for i, pk in ipairs(M.pickups) do tag("Pick-up #" .. i,pk.x,pk.y,pk.z+1.1,100,220,255,pk.interior) end
    for i, o in ipairs(M.objectives) do
        if o.type == "cutscene" then
            local previous
            for _,p in ipairs(cameraGuides[o] or {}) do
                local x,y,z = p[1],p[2],p[3]
                tag("CUTSCENE ID "..i..p.suffix,x,y,z+0.45,220,165,255,p.interior)
                local int = (p.interior and p.interior>=0 and p.interior) or (M.start and M.start.int) or interior
                if o.showCameraCone~=false and int==interior and p.lx and getDistanceBetweenPoints3D(px,py,pz,x,y,z)<120 then
                    dyomDrawCameraCone(x,y,z,p.lx,p.ly,p.lz,p.fov)
                    if previous then drawWaypointArrow(previous,p,tocolor(205,146,255,200)) end
                    previous = p
                else
                    previous = nil
                end
            end
        elseif o.type=="parallel" then
            for _,suffix in ipairs({"A","B"}) do
                if o["task"..suffix]=="Checkpoint" then
                    local p=D.parallelPoint(o,suffix,M.start and M.start.int)
                    tag("Checkpoint "..i..suffix,p.x,p.y,p.z+1,255,220,80,p.interior)
                end
            end
        elseif o.x then
            tag("Obj " .. i,o.x,o.y,o.z+1,255,220,80,o.interior)
            if o.type=="teleport" then
                for id,own in pairs(DyomCoopPlayers.read(o.coopPlayers) or {}) do
                    if own.x then tag(("Obj %d · Player %d"):format(i,id),own.x,own.y,own.z+1,150,186,255,own.interior) end
                end
            end
        end
    end

    if showWaypointGuides then
        local routeColor = tocolor(70,200,255,225)
        local loopColor = tocolor(160,205,255,190)
        for _, route in pairs(waypointRoutes) do
            local routeInterior = (route.interior and route.interior>=0 and route.interior)
                or (M.start and M.start.int) or interior
            if routeInterior == interior then
                local points = route.points
                for j, point in ipairs(points) do
                    tag(("%s · WP %d"):format(route.label,j),point[1],point[2],point[3]+0.45,70,200,255,routeInterior)
                    if points[j+1] then drawWaypointArrow(point,points[j+1],routeColor) end
                end
                if route.loop and #points>1 then drawWaypointArrow(points[#points],points[1],loopColor) end
            end
        end
        if placing and editor.tool=="patrolWaypoints" and editor.routeInterior()==interior and isElement(placementVehicle) then
            local route = waypointRoutes[editor.patrolRow]
            local waypoints = route and #route.points or 0
            local x,y,z = getElementPosition(placementVehicle)
            local slot = waypoints+1
            if waypoints>1 and (getKeyState("lshift") or getKeyState("rshift")) then slot = W.waypointSlot(route.points,{x,y,z+1}) end
            tag(("Place WP %d"):format(slot),x,y,z+1.45,255,210,90,interior)
            if waypoints>0 then drawWaypointArrow(route.points[slot-1],{x,y,z+1},tocolor(255,210,90,220)) end
            if route and route.points[slot] then drawWaypointArrow({x,y,z+1},route.points[slot],tocolor(255,210,90,220)) end
        end
    end

    if editor.tool and layout.classic and not guiGetVisible(gui.window) then
        local waypoints = editor.tool == "patrolWaypoints"
        local text = DyomClassicPlacement.hint(not groundPlacement(editor.tool),
            waypoints and "add a waypoint" or editor.tool == "moveEntity" and "confirm" or "place",
            waypoints and "Shift + SPACE: between two points   BACKSPACE: remove the last" or editor.tool ~= "moveEntity" and editor.tool ~= "start" and "Shift + SPACE: place another")
        for _,shadow in ipairs({true,false}) do
            local by = shadow and 1 or 0
            dxDrawText(text,by,sh*0.86+by,sw+by,sh*0.95+by,shadow and tocolor(0,0,0,230) or tocolor(255,255,255,255),
                1.2*math.max(0.8,sh/1080),"default-bold","center","center")
        end
    elseif editor.tool and not guiGetVisible(gui.window) then
        dxDrawText("+", sw / 2 - 20, sh / 2 - 20, sw / 2 + 20, sh / 2 + 20, tocolor(255, 255, 255, 255),
            1.6, "default-bold", "center", "center")
        local hint = editor.tool == "patrolWaypoints"
            and "Waypoints: [LMB] add   [Shift + LMB] between two points   [Backspace] remove last   [RMB / " .. keys.menuKey:upper() .. "] finish"
            or editor.tool == "moveEntity" and ("Move: [LMB] confirm%s   [RMB / %s] cancel"):format(
                groundPlacement(editor.tool) and "" or "   [Wheel] rotate",keys.menuKey:upper())
            or ("[LMB] place%s   [RMB / %s] cancel"):format(
                repeatable[editor.tool] and "   [Shift + LMB] place another" or rotatingPlacement[editor.tool] and "   [Wheel] rotate" or "",
                keys.menuKey:upper())
        dxDrawText(hint, 0, sh * 0.55, sw, sh * 0.6,
            tocolor(255, 255, 255, 255), 1.1, "default-bold", "center", "center")
    end
end)

-------------------------------------------------------------------------------
-- Editing operations
-------------------------------------------------------------------------------
local function removeRows(group,ids)
    if not editor.panelsReady() then return end
    if #ids == 0 then return say("Select a row first.") end
    if not editor.free(group) then return end
    syncMeta()
    record()
    local remove = {}
    for _,id in ipairs(ids) do remove[id] = true end
    if not spliceRows(group,ids[1],{},remove) then return end
    refresh()
    local nextId = math.min(ids[1],#missionRowsByGroup()[group])
    layout.selectRows(groupPages[group],nextId > 0 and {nextId} or {},nil,true)
    return true
end

local function removeSelected(group)
    removeRows(group,layout.rowSelection(groupPages[group]))
end

local openActionQueue
local function editEntity(group,index,title)
    local row = index and M[group][index]
    if not row then return say("Select a row first.") end
    if not editor.free(group) then return end
    local originalRotation = row.rot or 0
    local vehicleDraft=group=="vehicles" and setmetatable({},{__index=row})
    local clip=group=="peds" and {}       -- the animation chosen in the form, until it is applied or cancelled
    local function previewClip(ped)
        dyomPreviewActorAnimation(ped,{block=clip.block or row.block,anim=clip.anim or row.anim,actions=row.actions,vehicle=row.vehicle})
    end
    local function previewRotation(rotation)
        local element = previewElements[group][index]
        if isElement(element) then setElementRotation(element,0,0,rotation,"default",group == "peds") end
        if vehicleDraft then
            vehicleDraft.rot=rotation
            editor.syncTrailers(index,vehicleDraft)
        end
    end
    local fields = {}
    for _,field in ipairs(D[group]) do
        if field.key=="trailerAttach" then
            field=W.copy(field)
            field.hidden=not D.trailerTows[row.model]
            local ids,labels=W.trailerChoices(M.vehicles,row.model,row.trailerAttach)
            field.values=ids
            field.optionLabel=function(id) return labels[id] end
        end
        if field.key=="dropPickup" then
            field=W.copy(field)
            local ids,labels=W.dropChoices(M.peds,M.pickups,row)
            field.values=ids
            field.optionLabel=function(id) return labels[id] end
        end
        if field.key ~= "patrolPath" and field.key ~= "drivePath" then fields[#fields+1] = field end
    end
    local function apply(values)
        if group == "vehicles" then
            if not D.trailerTows[values.model] then values.trailerAttach=0 end
            if not D.isTrain(values.model) then values.trainAttach=0 end
            local compatible,reason=DyomVehiclePanel.checkModelChange(row,values)
            if not compatible then return false,reason end
            local valid,err=editor.checkVehicleEdits({index},values)
            if not valid then return false,err end
            local ok, reason = DyomTrunk.validate(values)
            if not ok then return false,reason end
        end
        if group=="peds" then
            local valid,err=DyomActorPanel.checkChange(row,values,M)
            if not valid then return false,err end
        end
        if group == "peds" and values.special and values.special ~= "None" and values.special ~= (row.special or "None") then
            -- a new special character: take its skin, use its name (unless a custom one was typed) and show the caption
            values.model = D.specialSkin[values.special] or values.model
            local old = row.special or "None"
            if values.name == nil or values.name == "" or values.name == "Actor" or values.name == old then
                values.name = values.special
            end
            values.bar = true
        end
        if group=="peds" or group=="vehicles" then
            if values.special and values.special~="None" and values.special~=row.special then values.customModel=nil end
            row.customModel=values.customModel or nil
            if row.customModel and group=="vehicles" then values.rims,values.upgrades=0,{} end
            if row.customModel and group=="peds" then values.special="None" end
        end
        for key,value in pairs(values) do row[key] = value end
        if group=="peds" then row.customWeapon=values.customWeapon or nil end
        if group=="pickups" then
            row.customWeapon=row.kind=="weapon" and values.customWeapon or nil
            row.model=gui.pickupRow(row).model
        end
        attackRadiusPreview = nil
        refresh()
        if group == "vehicles" and gui.showVehicle then gui.showVehicle(true) end
        if group == "peds" and gui.showActor then gui.showActor(true) end
    end
    local queueButton = group=="peds" and {label="Action queue",run=function(values)
        local ok,err=apply(values)
        if ok==false then return false,err end
        return true,nil,function() openActionQueue(index,row) end
    end}
    local catalogue = group == "peds" and {title="Actor skins",kind="ped",rows=P.skins}
        or group == "vehicles" and {title="Vehicle catalogue",kind="vehicle",rows=P.vehicles}
    dyomOpenInspector(title .. " ID " .. index,fields,row,apply,previewRotation,function()
        attackRadiusPreview = nil
        if vehicleDraft then
            local element=previewElements.vehicles[index]
            if isElement(element) then setElementPosition(element,row.x,row.y,row.z) end
            vehicleDraft=setmetatable({},{__index=row})
        end
        if clip then
            clip={}
            previewClip(previewElements.peds[index])
        end
        previewRotation(originalRotation)
    end,queueButton,function(key,value)
        -- the block always comes first, then the animation
        if clip and key=="block" then clip.block=value end
        if clip and key=="anim" then
            clip.anim=value
            previewClip(previewElements.peds[index])
        end
        if vehicleDraft and (key=="trailerAttach" or key=="x" or key=="y" or key=="z") and tonumber(value) then
            vehicleDraft[key]=tonumber(value)
            local element=previewElements.vehicles[index]
            if key~="trailerAttach" and isElement(element) then
                setElementPosition(element,vehicleDraft.x,vehicleDraft.y,vehicleDraft.z)
            end
            editor.syncTrailers(index,vehicleDraft)
        end
        if not attackRadiusPreview or value == nil then return end
        if key == "attackRadius" then attackRadiusPreview.radius = value end
        if key == "showAttackRadius" then attackRadiusPreview.visible = value end
        if key == "sightMode" then attackRadiusPreview.mode = value end
        if key == "coneAngle" then attackRadiusPreview.angle = value end
    end,group=="vehicles" and function(draft,onFinish)
        return beginEntityMove("vehicles",index,draft,onFinish)
    end,{catalogue=catalogue,pickup=group=="pickups",
        animation=clip and {ped=function() return previewElements.peds[index] end,restore=previewClip}})
    if group == "peds" then
        attackRadiusPreview = {index=index,radius=row.attackRadius or D.attackRadius.default,visible=row.showAttackRadius~=false,mode=row.sightMode,angle=row.coneAngle}
    end
end

-------------------------------------------------------------------------------
-- Cutscene camera: frame positioning (free camera) and preview
-------------------------------------------------------------------------------
function showEditor(skipHistory)
    if editor.active and isElement(gui.window) then
        layout.setVisible(true)
        showCursor(true)
    end
    refresh(skipHistory == true)
end

-- The interior of a player's walk. nil = no points yet: the first one decides it, so a walk can follow a
-- teleport or a doorway into another interior.
function editor.walkInterior(row)
    if (row.path or "") == "" then return nil end
    local interior = row.pathInterior or -1
    return interior >= 0 and interior or M.start and M.start.int or 0
end

-- the interior the route being edited takes its points in
function editor.routeInterior()
    if not editor.patrolWalk then return editor.patrolInterior end
    return editor.walkInterior(editor.patrolRow) or getElementInterior(localPlayer)
end

-- subject = who follows the route ("player" = the player on foot)
local function beginWaypoints(row,key,subject,onFinish)
    if dyomCameraBusy() then return end
    if key=="drivePath" and (row.routeRec or "")~="" then
        return say("Clear the recording in objective details before placing manual waypoints.")
    end
    editor.tool,editor.patrolRow,editor.patrolField = "patrolWaypoints",row,key
    editor.patrolWalk = subject == "player"
    editor.patrolInterior = type(subject) == "table" and subject.interior or (M.start and M.start.int) or getElementInterior(localPlayer)
    editor.onWaypointsDone = onFinish
    layout.setVisible(false)
    showCursor(false)
    if layout.classic then return end
    say("Left click to place waypoints. Backspace removes the last point. Right click or " .. keys.menuKey:upper() .. " finishes.")
end

-- Race course: the author drives it (in the vehicle they sit in, else the first rival's vehicle, else an Infernus);
-- a train records a ride, anything else a car recording. The checkpoints are laid along it.
local function recordRaceCourse(row,onRecorded)
    local mission=M
    if dyomCameraBusy() then return say("Finish the current camera session first.") end
    local spec
    local current = getPedOccupiedVehicle(localPlayer)
    if current then
        local x,y,z = getElementPosition(current)
        local _,_,rot = getElementRotation(current)
        spec = {model=getElementModel(current),x=x,y=y,z=z,rot=rot,interior=getElementInterior(current)}
    else
        for part in tostring(row.rivals or ""):gmatch("%d+") do
            local ped = M.peds[tonumber(part)]
            local car = ped and M.vehicles[ped.vehicle or 0]
            if car then spec = {model=car.model,x=car.x,y=car.y,z=car.z,rot=car.rot,interior=car.interior,trainDirection=car.trainDirection,
                railTrack=car.railTrack,railPosition=car.railPosition}; break end
        end
        if not spec then
            local x,y,z = getElementPosition(localPlayer)
            local _,_,rot = getElementRotation(localPlayer)
            spec = {model=411,x=x,y=y,z=z,rot=rot,interior=getElementInterior(localPlayer)}
        end
    end
    local function done(encoded)
        if M~=mission or not editor.active or editor.testing then return end
        if not encoded or encoded=="" then return showEditor(true) end
        row.routeRec = encoded
        showEditor(onRecorded~=nil)
        if onRecorded then onRecorded() end
        say("Race course recorded.")
    end
    layout.setVisible(false); showCursor(false)
    local started
    if D.isTrain(spec.model) then started = DyomTrains.record(spec,done)
    elseif DyomCarrec.canRecordModel(spec.model) then started = dyomStartVehicleRecord(spec,{label="Race course"},done)
    else showEditor(); return say("This vehicle cannot record a course: use a car, bike, boat, aircraft or train.") end
    if not started then showEditor(); say("Finish the current camera or route tool first.") end
end

openActionQueue = function(index,actor,selection,onBack)
    if M.peds[index]~=actor then return end
    actor.actions = actor.actions or {}
    local queue = actor.actions
    local function reopen(selected)
        openActionQueue(index,actor,selected,onBack)
    end
    dyomOpenActorActions(index,queue,function(selected,kind)
        local position = selected or #queue+1
        local step = selected and queue[selected] or {kind=kind}
        dyomOpenInspector(("Actor ID %d – Step %d"):format(index,position),D.actorActionFields[step.kind],step,function(values)
            if step.kind=="animation" and (values.block=="" or values.anim=="") then
                return false,"Select an animation block and name."
            end
            for key,value in pairs(values) do step[key] = value end
            queue[position] = step
            refresh()
            return true,nil,function() reopen(position) end
        end,nil,function() reopen(selected) end,nil,nil,nil,{skin=function() return DyomMissionModels.id("actors",actor.model,actor.customModel) end,
            animation={ped=function() return previewElements.peds[index] end,
                restore=function(ped) dyomPreviewActorAnimation(ped,actor) end}})
    end,function(selected)
        if dyomCameraBusy() then return end
        dyomCloseInspector()
        beginWaypoints(queue[selected],"path",actor,function() reopen(selected) end)
    end,refresh,function()
        if onBack then dyomCloseInspector(); onBack() else editEntity("peds",index,"Actor") end
    end,selection)
end

function editor.vehicleSequence(index)
    if not editor.panelsReady() or not editor.free("vehicles") then return end
    local car = index and M.vehicles[index]
    if not car then return say("Select a vehicle first.") end
    if not DyomCarrec.canRecordModel(car.model) then return say("This vehicle does not support routes. A train follows its track or a recorded ride.") end
    if dyomCameraBusy() then return say("Finish the current camera session first.") end
    syncMeta()
    DyomVehicleSequenceEditor.open(index,car,{say=say,refresh=function() refresh() end,
        hide=function() layout.setVisible(false); showCursor(false) end,
        show=function() showEditor(true) end,
        valid=function(row,id) return editor.active and not editor.testing and M.vehicles[id]==row end},nil,function()
        if gui.showVehicle then gui.showVehicle(true) end
        if layout.classic and DyomClassicMenu then DyomClassicMenu.show() end
    end)
end

local function finishWaypoints()
    local onFinish = editor.onWaypointsDone
    editor.tool,editor.patrolRow,editor.patrolField,editor.onWaypointsDone = nil,nil,nil,nil
    say("Waypoint editing finished. Save the mission to keep the route.")
    showEditor()
    if onFinish then onFinish() end
end

local function cutsceneReady(row)
    if D.cameraFrameModes[row.mode] and not D.framed(row,false) then return false,"Set the camera frame first." end
    if row.mode == "linear" and not D.framed(row,true) then return false,"Set the end frame first." end
    return true
end

-- showEditor rebuilds the preview objects when the camera session ends.
local function enterCameraView()
    editor.tool,editor.placement = nil,nil
    layout.setVisible(false)
    showCursor(false)
    for _,guides in pairs(cameraGuides) do
        for _,point in ipairs(guides) do
            if isElement(point.camera) then setElementAlpha(point.camera,0) end
        end
    end
end

local function setCutsceneCamera(index,draft,onReturn)
    local row = draft or (index and M.objectives[index])
    if not row or row.type ~= "cutscene" then return say("Select a cutscene objective first.") end
    if not D.cameraFrameModes[row.mode] then
        return say("This camera mode follows its subject and needs no camera frame.")
    end
    if dyomCameraBusy() then return end
    if not draft then dyomCloseInspector() end
    enterCameraView()
    dyomCaptureCamera(row,row.cameraMoves,function(captured)
        showEditor(onReturn ~= nil)
        if onReturn and editor.active and not editor.testing then onReturn(captured) end
    end)
end

-- Validate before closing the form so an incomplete shot keeps its edits.
local function prepareCutscenePreview(row,onReturn)
    if dyomCameraBusy() then return false,"Finish the current camera session first." end
    local ready, reason = cutsceneReady(row)
    if not ready then return false,reason end
    local actor
    if D.cameraActorModes[row.mode] then
        actor = previewActors[row.target]
        if not isElement(actor) then return false,("Actor ID %s does not exist."):format(tostring(row.target)) end
    end
    local function finish()
        showEditor(onReturn ~= nil)
        if onReturn and editor.active and not editor.testing then onReturn() end
    end
    return true,nil,function()
        enterCameraView()
        if not dyomStartCutscene(row,actor,{preview=true,onFinish=finish}) then finish() end
    end
end

local function previewCutscene()
    local i = selectedIndex(gui.objectives)
    local row = i and M.objectives[i]
    if not row or row.type ~= "cutscene" then return say("Select a cutscene objective first.") end
    local ok,reason,play = prepareCutscenePreview(row)
    if not ok then return say(reason) end
    dyomCloseInspector()
    play()
end

local function cameraLengthChanged(draft,values)
    return values.mode=="linear" and values.cameraMoves~=1+#(D.cameraPoints(draft.cameraPath) or {})
end

function editObjective(index, draft, pending)
    local i = index or selectedIndex(gui.objectives)
    local row = i and M.objectives[i]
    if not row then return say("Select an objective first.") end
    if not editor.free("objectives") then return end
    -- Only the initial inspector can roll back an insertion, even across camera sessions.
    local function markChanged()
        if pending then pending.changed = true end
    end
    local function reopen(changed)
        if changed then markChanged() end
        if M.objectives[i] == row then editObjective(i,draft,pending) end
    end
    local function cancel()
        if not pending or M.objectives[i] ~= row then return end
        if pending.changed then record(); return end
        if not spliceRows("objectives",i,{},{[i]=true}) then return end
        refresh()
        local previous = pending.selected
        layout.selectRows(layout.objectives,previous and {previous} or {},previous,true)
    end
    local cameraAction, radiusMarker
    local radiusTarget, radiusValue = row.target, row.radius or 3
    local originalMarker = approachMarkers[i]
    if isElement(originalMarker) then setElementAlpha(originalMarker,0) end
    local function clearRadius()
        if isElement(radiusMarker) then destroyElement(radiusMarker) end
        radiusMarker = nil
    end
    local function closeRadius()
        clearRadius()
        if isElement(originalMarker) then setElementAlpha(originalMarker,255) end
    end
    local function updateRadius(key,value)
        if key == "target" then radiusTarget = value end
        if key == "radius" then radiusValue = value end
        clearRadius()
        local actor = radiusTarget and M.peds[radiusTarget]
        if not actor then return end
        radiusMarker = createMarker(actor.x,actor.y,actor.z-1,"cylinder",radiusValue,255,200,0,100)
        if isElement(radiusMarker) then
            setElementDimension(radiusMarker,getElementDimension(localPlayer))
            setElementInterior(radiusMarker,actor.interior or (M.start and M.start.int) or getElementInterior(localPlayer))
        end
    end
    if row.type == "approach" then updateRadius("radius",radiusValue) end
    if row.type == "glue" or row.type == "gunner" then
        if not draft then
            draft = {}
            for key,value in pairs(row) do draft[key] = value end
        end
        local gunner = row.type == "gunner"
        cameraAction = {label="Place visually (camera)",run=function(values)
            if values.glueAction=="detach" or values.gunnerAction=="dismount" then
                return false,"Select Attach or Mount to place the player."
            end
            if gunner and values.gunnerAnchor == "ground" then
                if dyomCameraBusy() then return false,"Finish the current camera session first." end
                for key,value in pairs(values) do draft[key] = value end
                return true,nil,function()
                    layout.setVisible(false)
                    showCursor(false)
                    local started = DyomGlueEditor.startGround(("Objective ID %d - gunner position"):format(i),DyomMissionModels.id("actors",M.player.skin,M.player.customModel),
                        {x=draft.gunnerGX,y=draft.gunnerGY,z=draft.gunnerGZ,rz=draft.gunnerRz},function(result)
                        if result then
                            markChanged()
                            draft.gunnerGX,draft.gunnerGY,draft.gunnerGZ,draft.gunnerRz = result.x,result.y,result.z,result.rz
                        end
                        showEditor(pending ~= nil)
                        reopen()
                    end,editor.glueOptions(nil,draft,true))
                    if not started then
                        showEditor(pending ~= nil)
                        say("Finish the current camera or route tool first.")
                        reopen()
                    end
                end
            end
            local car = M.vehicles[values.target]
            if not car then return false,("Vehicle ID %d does not exist."):format(values.target or 0) end
            if dyomCameraBusy() then return false,"Finish the current camera session first." end
            for key,value in pairs(values) do draft[key] = value end
            local initial = gunner and {x=draft.gunnerX,y=draft.gunnerY,z=draft.gunnerZ,rx=0,ry=0,rz=draft.gunnerRz}
                or {x=draft.glueX,y=draft.glueY,z=draft.glueZ,rx=draft.glueRx,ry=draft.glueRy,rz=draft.glueRz}
            return true,nil,function()
                layout.setVisible(false)
                showCursor(false)
                local started = DyomGlueEditor.start(("Objective ID %d - position on the vehicle"):format(i),car,DyomMissionModels.id("actors",M.player.skin,M.player.customModel),initial,
                    editor.glueOptions(car,draft,true),function(result)
                    if result then
                        markChanged()
                        if gunner then
                            draft.gunnerX,draft.gunnerY,draft.gunnerZ,draft.gunnerRz = result.x,result.y,result.z,result.rz
                        else
                            draft.glueX,draft.glueY,draft.glueZ = result.x,result.y,result.z
                            draft.glueRx,draft.glueRy,draft.glueRz = result.rx,result.ry,result.rz
                        end
                    end
                    showEditor(pending ~= nil)
                    reopen()
                end)
                if not started then
                    showEditor(pending ~= nil)
                    say("Finish the current camera or route tool first.")
                    reopen()
                end
            end
        end}
    end
    if row.type == "cutscene" then
        if not draft then
            draft = {}
            for key,value in pairs(row) do draft[key] = value end
        end
        local function updateDraft(values)
            for key,value in pairs(values) do draft[key] = value end
        end
        cameraAction = {label="Set camera position",run=function(values)
            if not D.cameraFrameModes[values.mode] then
                return false,"Select a camera mode with an editable frame."
            end
            if dyomCameraBusy() then return false,"Finish the current camera session first." end
            if (values.cameraPoint or 0)>0 and cameraLengthChanged(draft,values) then
                return false,"Select Entire path to change the number of moves."
            end
            updateDraft(values)
            return true,nil,function() setCutsceneCamera(i,draft,reopen) end
        end}
        cameraAction.second = {label="Preview",run=function(values)
            if cameraLengthChanged(draft,values) then
                return false,"Record the new path before previewing it."
            end
            updateDraft(values)
            return prepareCutscenePreview(draft,reopen)
        end}
        cameraAction.more = {{label="Copy last frame and camera settings of the previous cutscene",run=function(values)
            local changes,reason = D.copyPreviousShot(M.objectives,i,values.mode)
            if not changes then return false,reason end
            updateDraft(values)
            updateDraft(changes)
            -- a moving shot starts there; its end stays, or is the same frame until it is recorded
            if draft.mode=="linear" and not D.framed(draft,true) then
                draft.ex,draft.ey,draft.ez,draft.elx,draft.ely,draft.elz = draft.cx,draft.cy,draft.cz,draft.lx,draft.ly,draft.lz
                draft.endCameraInterior = draft.cameraInterior
            end
            return true,nil,function() reopen(true) end
        end}}
    end
    if row.type == "vehicleRoute" then
        if not draft then
            draft = {}
            for key,value in pairs(row) do draft[key] = value end
        end
        local function startRoute(values,recordDrive)
            if values.routeAction ~= "drive" then return false,"Set the action to drive first." end
            local car = M.vehicles[values.target]
            if not car then return false,("Vehicle ID %d does not exist."):format(values.target or 0) end
            if not DyomCarrec.canRecordModel(car.model) then return false,"This vehicle model does not support routes." end
            if dyomCameraBusy() then return false,"Finish the current camera session first." end
            for key,value in pairs(values) do draft[key] = value end
            return true,nil,function()
                layout.setVisible(false)
                showCursor(false)
                local label = ("Objective %d route"):format(i)
                local function done(changes)
                    if changes then
                        markChanged()
                        for key,value in pairs(changes) do draft[key] = value end
                    end
                    showEditor(pending ~= nil)
                    reopen()
                end
                local started
                if recordDrive then
                    started = dyomStartVehicleRecord(dyomObjectiveRecordingSpec(car),
                        {label=label,owner=car,loop=draft.routeLoop,scale=draft.routeScale},function(encoded)
                            done(encoded and {routeRec=encoded,routePoints="",drivePath=DyomCarrec.summaryWaypoints(encoded)})
                        end)
                else
                    started = DyomVehicleDraw.draw(draft,car,label,done)
                end
                if not started then
                    showEditor(pending ~= nil)
                    say("Finish the current camera or route tool first.")
                    reopen()
                end
            end
        end
        cameraAction = {label="Draw route (free camera)",run=function(values) return startRoute(values,false) end,
            second={label="Carrec Path",run=function(values) return startRoute(values,true) end}}
    end
    if row.type == "lowrider" then
        if not draft then
            draft = {}
            for key,value in pairs(row) do draft[key] = value end
        end
        cameraAction = DyomLowriderEditor.actions(draft,M.vehicles,{
            reopen=function() if editor.active and not editor.testing then reopen() end end,
            changed=markChanged,createVehicle=editor.createPlacementVehicle,
            hide=function() layout.setVisible(false); showCursor(false) end,
            show=function() showEditor(pending ~= nil) end,
        })
    end
    if row.type == "teleport" then
        if not draft then
            draft = {}
            for key,value in pairs(row) do draft[key] = value end
        end
        cameraAction = DyomCoopEditor.action(draft,M.player,{
            reopen=function() if editor.active and not editor.testing then reopen() end end,
            changed=markChanged,cancel=cancel,
            hide=function() layout.setVisible(false); showCursor(false) end,
            show=function() showEditor(pending ~= nil) end,
        })
    end
    if row.type == "picture" then
        cameraAction = {label="Preview picture",run=function(values)
            return PackageEditor.previewPicture(values.image,{pos=values.picturePos,
                size=values.pictureSize,seconds=values.seconds,fade=values.pictureFade})
        end}
    end
    local inspectorFields = W.objectiveFields(draft or row,missionRowsByGroup(),i)
    local function changed(key,value)
        if pending and not pending.changed then
            local initial = (draft or row)[key]
            if initial == nil then
                for _,field in ipairs(inspectorFields) do
                    if field.key == key then initial = field.default; break end
                end
            end
            if tostring(initial) ~= tostring(value) then markChanged() end
        end
        if row.type == "approach" and (key == "target" or (key == "radius" and type(value) == "number")) then
            updateRadius(key,value)
        end
    end
    dyomOpenInspector(("Objective ID %d – %s"):format(i,D.names[row.type]),inspectorFields,draft or row,function(values)
        if row.type=="cutscene" then
            if cameraLengthChanged(draft,values) then
                return false,"Use Set camera position to record the new number of moves."
            end
            draft.cameraMoves,values.cameraMoves = nil,nil
            draft.cameraPoint,values.cameraPoint = nil,nil
        end
        if row.type=="warp" and values.warpPlayer~="separate" then
            for slot=2,4 do values["warpVehicle"..slot]=0 end
        end
        if values.retryMode then
            local ok,reason=W.applyRetryMode(row.type,values)
            if not ok then return false,reason end
        end
        values.type=row.type
        local ok,reason=W.checkObjectiveTargets(missionRowsByGroup(),values,i)
        if not ok then return false,reason end
        if draft then for key,value in pairs(draft) do row[key] = value end end
        for key,value in pairs(values) do row[key] = value end
        closeRadius()
        refresh()
    end,nil,function()
        closeRadius()
        cancel()
    end,cameraAction,changed,nil,{skin=function(target)
        local actor = row.type == "actorAnimation" and M.peds[target]
        return actor and DyomMissionModels.id("actors",actor.model,actor.customModel) or DyomMissionModels.id("actors",M.player.skin,M.player.customModel)
    end,animation=row.type=="animation" and {ped=function() return previewPlayer end,
        restore=function(ped) dyomPreviewActorAnimation(ped,{}) end}})
end

local function addObjective(kind)
    if #M.objectives >= 100 then return say("Objective limit reached.") end
    local selected = selectedIndex(gui.objectives)
    local anchor = selected and M.objectives[selected] or nil
    local o = {type=kind}
    local ok,reason = D.apply(D.objective(kind),o,o)
    if not ok then return say(reason) end
    if O.OBJECTIVE_TYPES[kind] then
        local objects = DyomObjectsEditor.rows()
        if #objects == 0 then return say("Place at least one object in the Objects tab first.") end
        local preferred = layout.rowSelection(layout.objects)[1] or 1
        local function eligible(object)
            return O.isTarget(object) and (kind~="destroyObject" or object.breakable)
        end
        if not eligible(objects[preferred]) then
            preferred = nil
            for id,object in ipairs(objects) do
                if eligible(object) then preferred = id; break end
            end
            if not preferred then
                return say(kind=="destroyObject" and "Destroy object requires a placed object with the Breakable flag enabled."
                    or "Place a physical object in the Objects tab first.")
            end
        end
        o.target = preferred
    end
    if kind=="missionItemCollect" then
        local used = {}
        for _,row in ipairs(M.objectives) do
            if row.type=="missionItemCollect" then used[row.itemId or 1]=true end
        end
        while used[o.itemId] do o.itemId = o.itemId+1 end
    elseif kind=="missionItemDeliver" then
        local last=selected or #M.objectives
        local items=W.availableItems(M.objectives,last+1)
        for i=last,1,-1 do
            local row=M.objectives[i]
            if row.type=="missionItemCollect" and items[row.itemId or 1] then o.itemId=row.itemId or 1; break end
        end
    end
    if D.actorTargets[kind] then o.target = selectedIndex(gui.actors) or (kind == "kill" and 0 or 1) end
    if D.vehicleTargets[kind] then o.target = selectedIndex(gui.vehicles) or 1 end
    if kind == "board" then o.vehicle = selectedIndex(gui.vehicles) or 1 end
    if kind == "cutscene" then o.target = selectedIndex(gui.actors) or 1 end
    if kind == "collectSet" or kind == "checkpoint" then
        o.pickups = table.concat(layout.rowSelection(layout.pickups),",")
    elseif kind=="kill" then
        local ids=layout.rowSelection(layout.actors)
        local list=table.concat(ids,",")
        if #ids>1 and #list<=120 then o.actors=list end
    end
    if D.positions[kind] then return setTool(kind,o,anchor) end
    if kind == "race" then
        -- rivals: the selected actors; then place the checkpoints
        local ids=layout.rowSelection(layout.actors)
        local list=table.concat(ids,",")
        if #list<=120 then o.rivals=list end
        -- A cancelled or refused recording must never insert a provisional race.
        return recordRaceCourse(o,function() insertObjective(o,anchor) end)
    end
    insertObjective(o,anchor)
end


local function moveObjective(dir)
    if #layout.rowSelection(layout.objectives) > 1 then return say("Select one objective to move.") end
    local i = selectedIndex(gui.objectives)
    if not i then return end
    local j = i + dir
    if j < 1 or j > #M.objectives then return end
    layout.onRowMove(layout.objectives,i,dir>0 and j or j-1)
end

local function clockField(control, default, maximum)
    return math.max(0,math.min(maximum,math.floor(fieldNum(control,default))))
end

-- The Hour box also takes a full time such as 21:30 and fills in the minutes from it.
local function clockSettings()
    local h,m=tostring(guiGetText(gui.hour) or ""):match("^%s*(%d%d?)%s*[:.]%s*(%d%d?)%s*$")
    if h then return math.min(23,tonumber(h)),math.min(59,tonumber(m)) end
    if not fieldNum(gui.hour) or not fieldNum(gui.minute) then return end
    return clockField(gui.hour,12,23),clockField(gui.minute,0,59)
end

function editor.previewEnvironment()
    if not editor.active or editor.testing then return end
    DyomSnow.preview(M.snowMode or "default")
    -- Leave the current preview intact while a time field is being replaced.
    local hour,minute=clockSettings()
    if not hour then return end
    local weather=fieldNum(gui.weather,0)
    DyomEnvironment.apply(weather,hour,minute)
    if DyomTools then DyomTools.environment(weather,hour,minute) end
end

function syncMeta()
    M.name = fieldText(gui.name)
    M.reward = guiCheckBoxGetSelected(gui.rewardEnabled) and fieldNum(gui.reward,0) or 0
    M.weather = fieldNum(gui.weather, 0)
    local hour,minute = clockSettings()
    M.hour = hour or clockField(gui.hour,12,23)
    if gui.timerMode then
        M.timerMode = gui.timerMode.get()
        M.timerSeconds = math.max(5,math.floor(fieldNum(gui.timerSeconds,600)))
    end
    M.player.weapon = fieldNum(gui.pWeapon,0)
    if gui.weaponVariants then M.player.customWeapon=gui.weaponVariants[guiComboBoxGetSelected(gui.pWeapon)] end
    M.player.ammo = fieldNum(gui.pAmmo,100)
    M.player.minute = minute or clockField(gui.minute,0,59)
    if M.player.equippedWeapon~=nil then M.player.equippedWeapon=D.initialEquipped(M.player) end
end

local undo,redo,last = {},{},nil
local restoring = false
function record()
    if restoring then return end
    if DyomDesign and DyomDesign.active() then return DyomDesign.changed() end
    local snapshot = toJSON(M,true)
    if last and snapshot ~= last then
        undo[#undo+1] = last
        if #undo > 64 then table.remove(undo,1) end
        redo = {}
    end
    last = snapshot
end

local function stageText(row)
    if (row.hide or 0) > 0 then return ("%d–%d"):format(row.spawn or 0,row.hide) end
    return tostring(row.spawn or 0)
end

function gui.pickupRow(pk,id)
    local kind,model,name = pk.kind,pk.model,pk.name
    if kind == "weapon" then
        model = D.weaponModel(pk.weapon)
        if not name or name == "Pick-up" then name = pk.customWeapon or getWeaponNameFromID(pk.weapon) end
    elseif kind == "armour" then
        kind,model = "armour",1242
        if not name or name == "Pick-up" then name = "Armor" end
    elseif kind == "health" or kind == "bribe" or kind == "jetpack" then
        model = ({health=1240,bribe=1247,jetpack=370})[kind]
        if not name or name == "Pick-up" then name = kind:gsub("^%l",string.upper) end
    end
    local caption=("%s [%s]"):format(name or "Pick-up",tostring(model or "-"))
    local carrier=W.pickupCarrier(M.peds,id)
    if carrier then caption=caption.." · Actor #"..carrier end
    return {kind=kind,weapon=pk.weapon,model=model,caption=caption,stage=stageText(pk)}
end

local function refreshStats()
    if not gui.statsPaper then return end
    local lines = {("Objects: %d / %d"):format(#DyomObjectsEditor.rows(),O.MAX_OBJECTS),("Actors: %d / 100"):format(#M.peds),("Vehicles: %d / 50"):format(#M.vehicles),
        ("Pick-ups: %d / 20"):format(#M.pickups),("Objectives: %d / 100"):format(#M.objectives)}
    local files,bytes = PackageEditor.audioUsage()
    local limits,megabyte = D.audioLimits,1000000
    lines[#lines+1] = ("Audio files: %d / %d"):format(files,limits.files)
    lines[#lines+1] = ("Audio size: %.2f / %.2f MB"):format(bytes/megabyte,limits.totalBytes/megabyte)
    lines[#lines+1] = ("Max size per audio file: %.2f MB"):format(limits.fileBytes/megabyte)
    local routeLines,totalPoints = {},0
    for _, group in ipairs({{"Actor",M.peds,"patrolPath"},{"Vehicle",M.vehicles,"drivePath"},
        {"Objective",M.objectives,"path"},{"Objective",M.objectives,"drivePath"}}) do
        for id,row in ipairs(group[2]) do
            local path = row[group[3]]
            if path and path~="" then
                local count = #(D.waypoints(path) or {})
                totalPoints = totalPoints + count
                routeLines[#routeLines+1] = ("%s ID %d: %d points · %d / %d chars"):format(group[1],id,count,#path,D.maxPath)
            end
        end
    end
    for id,actor in ipairs(M.peds) do
        for stepIndex,step in ipairs(actor.actions or {}) do
            if step.kind=="move" and step.path and step.path~="" then
                local count = #(D.waypoints(step.path) or {})
                totalPoints = totalPoints+count
                routeLines[#routeLines+1] = ("Actor ID %d step %d: %d points · %d / %d chars"):format(id,stepIndex,count,#step.path,D.maxPath)
            end
        end
    end
    for stepIndex,step in ipairs(M.player and M.player.actions or {}) do
        if step.kind=="move" and step.path and step.path~="" then
            local count = #(D.waypoints(step.path) or {})
            totalPoints = totalPoints+count
            routeLines[#routeLines+1] = ("Player step %d: %d points · %d / %d chars"):format(stepIndex,count,#step.path,D.maxPath)
        end
    end
    lines[#lines+1] = ("Waypoints in mission: %d"):format(totalPoints)
    lines[#lines+1] = ("Per route: %d characters (about %d placed points)"):format(D.maxPath,math.floor(D.maxPath/26))
    lines[#lines+1] = "Up to 120 standalone routes and 12 actions per actor"
    lines[#lines+1] = ("Theoretical mission limit: up to %d placed points"):format(math.floor(D.maxPath/26)*600)
    for _, line in ipairs(routeLines) do lines[#lines+1] = line end
    for _, group in ipairs({{"Actor",M.peds},{"Vehicle",M.vehicles},{"Pick-up",M.pickups}}) do
        for i, row in ipairs(group[2]) do
            lines[#lines+1] = ("%s ID %d  ·  spawn %s  ·  hide %s"):format(group[1],i,row.spawn or 0,row.hide or 0)
        end
    end
    guiGridListClear(gui.statsPaper)
    for _,line in ipairs(lines) do addRow(gui.statsPaper,line) end
end

addEventHandler("dyom:missionAudioStatsChanged",resourceRoot,refreshStats)

function refresh(skipHistory)
    DyomObjectsEditor.sync(M)
    if not skipHistory then record() end
    refreshStats()
    if gui.updateLoadout then gui.updateLoadout() end
    guiGridListClear(gui.actors)
    for i, p in ipairs(M.peds) do
        addRow(gui.actors,i,stageText(p),p.name or "Actor",p.customModel or p.model,
            D.groupLabels[p.group] or "Neutral")
    end

    if gui.filterActors then gui.filterActors(false) end
    guiGridListClear(gui.vehicles)
    for i, v in ipairs(M.vehicles) do
        addRow(gui.vehicles,i,stageText(v),v.name or "Vehicle",v.customModel or v.model)
    end
    if gui.filterVehicles then gui.filterVehicles(false) end
    local pickups = {}
    for i, pk in ipairs(M.pickups) do
        pickups[i] = gui.pickupRow(pk,i)
    end
    layout.setPickups(pickups)

    guiGridListClear(gui.objectives)
    for i, o in ipairs(M.objectives) do addRow(gui.objectives, i, objectiveCategory(o.type), describe(o), o.text or "") end
    local panel=gui.actorPanel
    if panel and panel.actor and panel.dirty then
        -- A paste above the edited actor changes its ID. Keep the draft with that actor.
        for id,actor in ipairs(M.peds) do
            if actor==panel.actor then
                layout.selectRows(layout.actors,{id},id)
                break
            end
        end
    else
        layout.restoreRows(layout.actors)
    end
    layout.restoreRows(layout.vehicles)
    layout.restoreRows(layout.objectives)
    local portraitOk,portraitError = pcall(updatePlayerPortrait)
    if not portraitOk then outputDebugString("DYOM player preview failed: "..tostring(portraitError),1) end
    rebuildPreview()
end

function editor.syncMissionModes()
    guiCheckBoxSetSelected(gui.snowMode,D.snowEnabled(M.snowMode))
    guiCheckBoxSetSelected(gui.showMissionTime,M.showMissionTime==true)
    guiCheckBoxSetSelected(gui.riotMode,M.riotMode==true)
end

local function applyMissionToGui()
    local pl = M.player or { skin = 0, weapon = 0, ammo = 100, health = 100 }
    if pl.clothes==nil then pl.clothes=D.defaultCJ end
    M.player = pl
    guiSetText(gui.name, M.name or "")
    guiSetText(gui.description,M.description or "")
    guiSetText(gui.passedText,M.passedText or "")
    guiSetText(gui.failedText,M.failedText or "")
    guiSetText(gui.reward, tostring(M.reward or 0))
    guiCheckBoxSetSelected(gui.rewardEnabled,(tonumber(M.reward) or 0) ~= 0)
    guiSetEnabled(gui.reward,guiCheckBoxGetSelected(gui.rewardEnabled))
    selectNumber(gui.weather,M.weather or 0)
    editor.syncMissionModes()
    guiSetText(gui.hour, tostring(M.hour or 12))
    guiSetText(gui.minute, tostring(pl.minute or 0))
    if gui.timerMode then
        gui.timerMode.set(M.timerMode or "off")
        gui.combatMode.set(M.combatMode or "Enhanced")
        gui.meleeLimit.set(M.meleeLimit or 0)
        guiSetText(gui.timerSeconds,tostring(M.timerSeconds or 600))
    end
    gui.syncArmour(pl.armour or 0)
    if gui.refreshPickupChoices then gui.refreshPickupChoices() end
    combos[gui.pWeapon],gui.weaponVariants=DyomWeaponVariants.menu(gui.pWeapon,pl.weapon or 0,pl.customWeapon,0)
    guiSetText(gui.pAmmo, tostring(pl.ammo or 100))
    guiSetText(gui.minute,tostring(pl.minute or 0))
    editor.previewEnvironment()
    gui.playerPanel.load()
    refresh()
end

local function sameValue(a,b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key,value in pairs(a) do if not sameValue(value,b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

local function describeHistoryChange(before,after)
    local changes = {}
    for _, group in ipairs({{"peds","Actor"},{"vehicles","Vehicle"},{"pickups","Pick-up"},{"objectives","Objective"}}) do
        local old,new = before[group[1]] or {},after[group[1]] or {}
        if not sameValue(old,new) then
            local label
            if #old ~= #new then
                local longer,shorter = #old > #new and old or new,#old > #new and new or old
                local index = 1
                while index <= #shorter and sameValue(longer[index],shorter[index]) do index = index + 1 end
                local action = #new > #old and "added" or "removed"
                label = ("%s ID %d %s"):format(group[2],index,action)
            else
                local indices = {}
                for i = 1,#old do if not sameValue(old[i],new[i]) then indices[#indices+1] = i end end
                if #indices == 1 then label = ("%s ID %d changed"):format(group[2],indices[1])
                elseif group[1] == "objectives" and #indices == 2
                    and sameValue(old[indices[1]],new[indices[2]]) and sameValue(old[indices[2]],new[indices[1]]) then
                    label = ("Objectives ID %d and %d reordered"):format(indices[1],indices[2])
                else label = group[2] .. " list changed" end
            end
            changes[#changes+1] = label
        end
    end
    if not sameValue(before.start,after.start) then changes[#changes+1] = "Player start changed" end
    if not sameValue(before.player,after.player) then changes[#changes+1] = "Player settings changed" end
    for _, field in ipairs({{"name","Mission name"},{"description","Mission description"},{"weather","Weather"},
        {"passedText","Mission Passed text"},{"failedText","Mission Failed text"},
        {"combatMode","Combat mode"},{"meleeLimit","Melee attackers"},
        {"snowMode","Snow Mode"},{"hour","Hour"},{"reward","Reward"},{"showMissionTime","Completion time display"},{"riotMode","Riot mode"}}) do
        if before[field[1]] ~= after[field[1]] then changes[#changes+1] = field[2] .. " changed" end
    end
    return #changes > 0 and table.concat(changes,", ") or "Mission changed"
end

local function history(goingBack)
    if not editor.panelsReady() then return end
    if DyomDesign and DyomDesign.active() then return DyomDesign.history(goingBack) end
    syncMeta()
    record()
    local source,destination = undo,redo
    if not goingBack then source,destination = redo,undo end
    local snapshot = table.remove(source)
    if not snapshot then return say(goingBack and "Nothing to undo." or "Nothing to redo.") end
    destination[#destination+1] = last
    last = snapshot
    local previous = M
    M = fromJSON(snapshot)
    clipboard = nil
    layout.resetRightLists(true)
    editor.tool,editor.placement = nil,nil
    restoring = true
    applyMissionToGui()
    -- Restoring a snapshot may reorder JSON keys and fill in GUI defaults.
    -- Rebase here so that the next Ctrl+Y does not discard the redo stack.
    syncMeta()
    last=toJSON(M,true)
    if snapshot==DyomDrafts.saved then DyomDrafts.saved=last end
    restoring = false
    say((goingBack and "Undo: " or "Redo: ") .. describeHistoryChange(previous,M) .. ".")
end

-- "Design together" has an undo of its own; afterwards this one starts from the mission as it is
function editor.restartHistory()
    if isElement(gui.window) then syncMeta() end
    undo,redo,last = {},{},toJSON(M,true)
end

local function affectedRows(page,hover)
    local ids = layout.rowSelection(page)
    if not hover then return ids end
    for _,id in ipairs(ids) do if id == hover then return ids end end
    return {hover}
end

-- Mouse drag in a mission list: move the dragged rows so they sit after `boundary` rows.
local movableGroups = {objectives=true,peds=true,vehicles=true,pickups=true}
layout.onRowMove = function(page,row,boundary)
    if not editor.panelsReady() then return end
    local group = rowGroups[page]
    if not group or not movableGroups[group] or editor.testing or not editor.free(group) then return end
    local ids = affectedRows(page,row)
    table.sort(ids)
    local rows = missionRowsByGroup()[group]
    local moved = {}
    for _,id in ipairs(ids) do moved[id] = true end
    local order = {}
    for i=1,math.min(boundary,#rows) do if not moved[i] then order[#order+1] = i end end
    for _,id in ipairs(ids) do order[#order+1] = id end
    for i=boundary+1,#rows do if not moved[i] then order[#order+1] = i end end
    local same = true
    for i,old in ipairs(order) do if old ~= i then same = false; break end end
    if same or #order ~= #rows then return end
    syncMeta()
    record()
    local newId,err,encoded,nextClipboard = W.reorder(missionRowsByGroup(),group,order,clipboard)
    if not newId then say(err); return end
    if encoded then DyomObjectsEditor.commit(M,encoded) end
    clipboard = nextClipboard
    if not editor.shared() then return end
    refresh()
    local selection = {}
    for _,id in ipairs(ids) do selection[#selection+1] = newId[id] end
    table.sort(selection)
    layout.selectRows(page,selection,selection[1],true)
    say(("Moved %d row(s) to ID %d."):format(#selection,selection[1]))
end

local function goToRow(page,id)
    local group = rowGroups[page]
    local row = group and missionRowsByGroup()[group][id]
    if not row then return say("Select a row first.") end
    local point
    if group=="objectives" then point=objectiveAnchor(id)
    else point=editor.entityPoint(group,id) end
    if not point then return say("Place the mission start or a spatial objective first.") end
    local interior = point.interior or point.int
    if not interior or interior < 0 then interior = M.start and M.start.int or getElementInterior(localPlayer) end
    triggerServerEvent("dyom:objectiveTeleport",resourceRoot,point.x,point.y,point.z,interior)
end
layout.goToRow = goToRow

local function captureRows(group,ids)
    local rows = missionRowsByGroup()[group]
    local captured = {}
    for _,id in ipairs(ids) do
        local row=rows[id]
        if row then
            local copy=W.copy(row)
            -- The draft inherits the saved row. Snapshot the visible clip
            -- without committing the original or dropping inherited fields.
            local shown=group=="peds" and gui.actorPreview(row)
            if shown and shown~=row then
                local block,anim=shown.block or "",shown.anim or ""
                if (block=="")~=(anim=="") then
                    say("Enter both actor animation fields before copying.")
                    return
                end
                copy.block,copy.anim=block,anim
            end
            captured[#captured+1]=copy
        end
    end
    return captured,group=="vehicles" and W.captureVehicleLinks(captured,ids)
end

local function copyRows(group,ids,cut)
    local captured,links = captureRows(group,ids)
    if not captured then return end
    if #captured == 0 then return say("Select a row first.") end
    -- Let the removal splice renumber external links in the new clipboard.
    local previous=clipboard
    clipboard = {group=group,rows=captured,cut=cut,links=links}
    if cut and not removeRows(group,ids) then clipboard=previous; return end
    say(("%s %d row(s) from %s."):format(cut and "Cut" or "Copied",#captured,W.labels[group]))
end

local function prepareObjectiveCopies(rows)
    local taken,mapped = {},{}
    for _,row in ipairs(M.objectives) do
        if row.type == "missionItemCollect" and row.itemId then taken[row.itemId] = true end
    end
    for _,row in ipairs(rows) do
        if row.type == "missionItemCollect" then
            local original = row.itemId or 1
            local id = original
            if taken[id] then
                id = 1
                while taken[id] do id = id+1 end
            end
            if id > 100 then return false end
            taken[id],mapped[original],row.itemId = true,id,id
        end
    end
    for _,row in ipairs(rows) do
        if row.type == "missionItemDeliver" then row.itemId = mapped[row.itemId] or row.itemId end
    end
    return true
end

local function insertCopies(group,anchor,rows,verb,links)
    if #rows == 0 then return say("Select a row first.") end
    syncMeta()
    record()
    if group == "objectives" and not prepareObjectiveCopies(rows) then
        return say("No free mission item ID is available.")
    end
    local detached,removedDrop,unhitched
    if group == "vehicles" then
        unhitched=W.prepareVehicleCopies(M.vehicles,anchor,rows,links)
    elseif group == "peds" then
        for _,copy in ipairs(rows) do
            if W.pickupCarrier(M.peds,copy.dropPickup) then
                copy.dropPickup,removedDrop=0,true
            end
            if (copy.vehicle or 0) > 0 then
                for _,other in ipairs(M.peds) do
                    local first,lastStage = copy.spawn or 0,copy.hide or 0
                    local otherFirst,otherLast = other.spawn or 0,other.hide or 0
                    if other.vehicle == copy.vehicle and (other.seat or 0) == (copy.seat or 0)
                        and (lastStage == 0 or otherFirst <= lastStage)
                        and (otherLast == 0 or first <= otherLast) then
                        copy.vehicle,copy.seat = 0,0
                        detached = true
                        break
                    end
                end
            end
        end
    end
    local ids = spliceRows(group,anchor+1,rows,{})
    if not ids then return end
    refresh()
    local panel=gui.actorPanel
    if group~="peds" or not (panel and panel.actor and panel.dirty) then
        layout.selectRows(groupPages[group],ids,ids[1],true)
    end
    local location = anchor > 0 and ("below ID %d"):format(anchor) or "into the empty list"
    say(("%s %d row(s) %s."):format(verb,#ids,location))
    if unhitched then say("A copied vehicle starts detached. Select the towing vehicle as well to copy the link.") end
    if detached then say("A copied actor starts on foot because its vehicle seat is already occupied.") end
    if removedDrop then say("The original actor keeps the pick-up. Choose another one for the copy.") end
    return true
end

local function pasteRows(group,anchor)
    if not clipboard then return say("The mission clipboard is empty.") end
    if clipboard.group ~= group then return say("Paste into the matching mission tab.") end
    local cut = clipboard.cut
    if insertCopies(group,anchor,W.copy(clipboard.rows),"Pasted",clipboard.links) and cut then clipboard = nil end
end

local function duplicateRows(group,ids,verb)
    if #ids == 0 then return say("Select a row first.") end
    local captured,links=captureRows(group,ids)
    if captured then insertCopies(group,ids[#ids],captured,verb,links) end
end

local function cloneSelected(group)
    duplicateRows(group,layout.rowSelection(groupPages[group]),"Cloned")
end

-- spawn / hide / timeLimit of several rows; returns false,reason when a row would become invalid
local function setStage(group,ids,key,value)
    if not editor.panelsReady() or not editor.free(group) then return false end
    local rows = missionRowsByGroup()[group]
    for _,id in ipairs(ids) do
        local row = rows[id]
        if not row then return false,"Select a row first." end
        local spawn = key == "spawn" and value or row.spawn or 0
        local hide = key == "hide" and value or row.hide or 0
        local survive = row.survive or 0
        if group=="peds" and (key=="hide" or key=="spawn") then
            local ok,reason=DyomActorPanel.checkChange(row,{[key]=value},M)
            if not ok then return false,("Actor ID %d: %s"):format(id,reason) end
        end
        if key ~= "timeLimit" and ((hide>0 and hide<math.max(spawn,survive)) or (survive>0 and survive<spawn)) then
            return false,("%s ID %d would have invalid spawn, hide or protection stages."):format(W.labels[group],id)
        end
    end
    if group=="vehicles" then
        local ok,reason=editor.checkVehicleEdits(ids,{[key]=value})
        if not ok then return false,reason end
    end
    syncMeta()
    record()
    if group == "objects" then
        local draft = W.copy(rows)
        for _,id in ipairs(ids) do draft[id][key] = value end
        local encoded,err = O.encode(draft)
        if not encoded then return false,err end
        for _,id in ipairs(ids) do rows[id][key] = value end
        DyomObjectsEditor.commit(M,encoded)
    else
        for _,id in ipairs(ids) do rows[id][key] = value end
    end
    refresh()
    return true
end

local function stepValue(group,ids,key)
    if not editor.panelsReady() then return end
    local rows = missionRowsByGroup()[group]
    local label = key == "spawn" and "Spawn at objective"
        or key == "hide" and "Hide after objective" or "Time limit (seconds, 0 = off)"
    local field = {key=key,label=label,min=0,max=key=="timeLimit" and 3600 or #M.objectives,default=0}
    if key == "timeLimit" then
        for _,spec in ipairs(D.objective(rows[ids[1]].type)) do
            if spec.key == key then field = spec; break end
        end
    else
        local labels = {[0]=key=="spawn" and "Mission start" or "Never"}
        local values = {0}
        for id,objective in ipairs(M.objectives) do
            values[#values+1] = id
            labels[id] = id..": "..describe(objective)
        end
        field = {key=key,label=label,values=values,fullWidth=true,optionLabel=function(id) return labels[id] end}
    end
    local initial = rows[ids[1]][key] or 0
    for _,id in ipairs(ids) do
        if (rows[id][key] or 0) ~= initial then initial = nil; break end
    end
    dyomOpenInspector(("%s · %d selected"):format(label,#ids),{field},{[key]=initial},function(values)
        return setStage(group,ids,key,values[key])
    end)
end

-- One form for several selected rows (client/editor_bulk.lua); one step in the undo history
function editor.editSelected(group,ids)
    if not editor.panelsReady() or not editor.free(group) then return end
    local B,rows,chosen = DyomBulkEdit,missionRowsByGroup()[group],{}
    for i,id in ipairs(ids) do
        chosen[i] = rows[id]
        if not rows[id] then return say("Select a row first.") end
    end
    if #chosen == 0 then return say("Select a row first.") end
    local fields,choices = B.fields(group,chosen)
    dyomOpenInspector(("%s · %d selected"):format(W.labels[group],#ids),fields,{},function(values)
        local changes,reason = B.read(group,values,choices)
        if not changes then return false,reason end
        if not next(changes) then return false,"Change at least one setting." end
        local current,plan = missionRowsByGroup()[group],{}
        for i,id in ipairs(ids) do
            local row = chosen[i]
            if current[id] ~= row or not editor.free(group) then return false,"The list has changed. Select the rows again." end
            plan[i] = B.forRow(group,row,changes)
            local ok,err = true,nil
            if group == "peds" then ok,err = DyomActorPanel.checkChange(row,plan[i],M)
            elseif group == "vehicles" then ok,err = editor.checkVehicleEdits({id},plan[i]) end
            if not ok then return false,("%s ID %d: %s"):format(W.labels[group],id,err) end
        end
        syncMeta()
        record()
        for i,row in ipairs(chosen) do B.apply(group,row,plan[i]) end
        refresh()
        if group == "peds" and gui.showActor then gui.showActor(true) end
        if group == "vehicles" and gui.showVehicle then gui.showVehicle(true) end
        say(("Changed %d rows."):format(#chosen))
    end)
end

-- "Apply changes" of a side panel edits the whole selection when several rows are selected
function editor.bulkButton(page,control)
    if not isElement(control) then return end
    local count = #layout.rowSelection(page)
    guiSetText(control,count > 1 and ("Edit %d selected"):format(count) or "Apply changes")
    if count > 1 then guiSetEnabled(control,true) end
end

local function editRow(group,id)
    if not editor.panelsReady() or not editor.free(group) then return end
    if #layout.rowSelection(groupPages[group]) > 1 then return end
    if layout.classic and (group == "peds" or group == "vehicles") then
        -- the classic menu edits actors and vehicles as menu pages instead of the side panels
        if not id or not M[group][id] then return say("Select a row first.") end
        layout.selectRows(groupPages[group],{id},id,true)
        if DyomClassicMenu then DyomClassicMenu.show() end
        return editEntity(group,id,W.labels[group])
    end
    if group == "peds" then
        if not id then return say("Select an actor first.") end
        layout.selectPage(layout.actors)
        layout.selectRows(layout.actors,{id},id,true)
    elseif group == "vehicles" then
        if not id then return say("Select a vehicle first.") end
        layout.selectPage(layout.vehicles)
        layout.selectRows(layout.vehicles,{id},id,true)
    elseif group == "objectives" then editObjective(id)
    elseif group == "objects" then DyomObjectsEditor.edit(id)
    else editEntity(group,id,W.labels[group]) end
end

function layout.rowSelectionChanged(page,count)
    local control = editButtons[page]
    if isElement(control) then guiSetVisible(control,count < 2) end
    if page == layout.objects then DyomObjectsEditor.selectionChanged(count) end
    if page == layout.pickups and gui.pickupSelectionChanged then gui.pickupSelectionChanged(count) end
    if page == layout.actors and gui.showActor then gui.showActor() end
    if page == layout.vehicles and gui.showVehicle then gui.showVehicle() end
end

local function moveRow(group,index)
    if not editor.panelsReady() or not editor.free(group) then return end
    if group == "objects" then return DyomObjectsEditor.move(index) end
    if group == "objectives" then
        local objective = M.objectives[index]
        if not objective then return end
        if objective.type == "cutscene" then return setCutsceneCamera(index) end
        if not D.positions[objective.type] then
            local fields = {{key="destination",label="Objective number",default=index,min=1,max=#M.objectives}}
            return dyomOpenInspector("Move objective",fields,{},function(values)
                local dest = values.destination
                if dest ~= index then layout.onRowMove(layout.objectives,index,dest > index and dest or dest-1) end
            end)
        end
    end
    local ok,reason = beginEntityMove(group,index)
    if not ok then say(reason) end
end

function editor.drivePosition(index)
    if not layout.vehicleDraftClean() or not editor.free("vehicles") then return end
    local car=index and M.vehicles[index]
    if not car then return say("Select a vehicle first.") end
    if not DyomCarrec.canRecordModel(car.model) then return say("Use Move for this vehicle.") end
    syncMeta()
    layout.setVisible(false)
    showCursor(false)
    local started=dyomStartVehicleRecord(car,{positioning=true},function(position)
        if position and M.vehicles[index]==car and editor.free("vehicles") then
            for k,v in pairs(position) do car[k]=v end
        end
        showEditor()
    end)
    if not started then showEditor(true) end
end

function editor.assignElements(stage)
    if not stage or not M.objectives[stage] then return say("Select an objective first.") end
    if not editor.panelsReady() then return end
    local groups,choices,selected,items=missionRowsByGroup(),{},{},{}
    local target=M.objectives[stage]
    for _,group in ipairs({"peds","vehicles","pickups","objects"}) do
        local entries={}
        for id,row in ipairs(groups[group]) do
            local key=#items+1
            items[key]={group=group,id=id,row=row,spawn=row.spawn}
            entries[#entries+1]={value=key,label=W.targetLabel(group,id,row)}
            if row.spawn==stage then selected[#selected+1]=key end
        end
        if #entries>0 then choices[#choices+1]={name=W.labels[group],items=entries} end
    end
    if #items==0 then return say("Place some mission elements first.") end
    DyomPicker.open{title="Spawn at objective "..stage.." (uncheck to spawn at mission start)",
        groups=choices,multiple=true,current=selected,onPick=function(ids)
        if target~=M.objectives[stage] then return say("The selected objective has changed.") end
        local current,chosen,changes=missionRowsByGroup(),{},{}
        for _,id in ipairs(ids) do chosen[id]=true end
        for key,item in ipairs(items) do
            local group,id=item.group,item.id
            if (chosen[key]==true)~=(item.spawn==stage) then
                if current[group][id]~=item.row or item.row.spawn~=item.spawn or not editor.free(group) then
                    return say("Selection changed. Reopen this list.")
                end
                changes[group]=changes[group] or {}
                changes[group][id]=chosen[key] and stage or 0
            end
        end
        if not next(changes) then return end
        local draft,encoded=W.assignSpawn(current,changes)
        if not draft then return say(encoded) end
        syncMeta()
        record()
        for group,edits in pairs(changes) do
            for id,spawn in pairs(edits) do current[group][id].spawn=spawn end
        end
        if encoded then DyomObjectsEditor.commit(M,encoded) end
        refresh()
    end}
end

function layout.rowActions(page,anchor,blank)
    local group = rowGroups[page]
    if not group then return end
    local paste = clipboard and clipboard.group == group and function() pasteRows(group,anchor) end
    if blank then return paste and {{label="Paste (Ctrl+V)",run=paste}} end
    local ids = affectedRows(page,anchor)
    local items = {}
    local function add(label,run) items[#items+1] = {label=label,run=run} end
    if #ids == 1 and group~="peds" and group~="vehicles" then add("Edit",function() editRow(group,anchor) end) end
    if #ids > 1 and DyomBulkEdit.supports(group) then add(("Edit %d selected"):format(#ids),function() editor.editSelected(group,ids) end) end
    add("Copy (Ctrl+C)",function() copyRows(group,ids) end)
    add("Paste (Ctrl+V)",paste)
    add("Cut (Ctrl+X)",function() copyRows(group,ids,true) end)
    add("Duplicate",function() duplicateRows(group,ids,"Duplicated") end)
    add("Delete",function() removeRows(group,ids) end)
    if group == "peds" or group == "vehicles" or group == "objects" or group == "objectives" then
        add("Move",#ids == 1 and function() moveRow(group,anchor) end or nil)
    end
    if #ids == 1 then add("Go to",function() goToRow(page,anchor) end) end
    if group == "objectives" and #ids == 1 then
        add("Assign elements",function() editor.assignElements(anchor) end)
        add("Play from this objective",function() testMission(anchor) end)
    end
    if group ~= "objectives" then
        add("Spawn at objective",function() stepValue(group,ids,"spawn") end)
        add("Hide after objective",function() stepValue(group,ids,"hide") end)
    elseif #ids > 1 then
        for _,id in ipairs(ids) do
            if M.objectives[id].type == "retryPoint" then return items end
        end
        add("Set time limit",function() stepValue(group,ids,"timeLimit") end)
    end
    return items
end

function DyomObjectsEditor.clone() cloneSelected("objects") end
function DyomObjectsEditor.remove() removeSelected("objects") end
function DyomObjectsEditor.goTo(id) goToRow(layout.objects,id) end
function DyomObjectsEditor.recordMission() record() end

-------------------------------------------------------------------------------
-- GUI construction
-------------------------------------------------------------------------------
local function label(parent, text, x, y, w)
    local control = guiCreateLabel(x,y,w or 80,20,text,false,parent)
    if layout.isPanel(parent) then layout.styleLabel(control) end
    return control
end

local editHeight = 24

local function edit(parent, text, x, y, w)
    local input = guiCreateEdit(x, y, w, editHeight, tostring(text), false, parent)
    if layout.isPanel(parent) then layout.styleInput(input,parent) end
    return input
end

local function numberMenu(parent,x,y,w,first,last,namer,initial)
    local box = guiCreateComboBox(x,y,w,164,"",false,parent)
    combos[box] = {}
    for id=first,last do
        local name = namer(id)
        if name then combos[box][guiComboBoxAddItem(box,name)] = id end
    end
    selectNumber(box,initial)
    return box
end

local function weaponName(id)
    if id == 0 then return "Unarmed" end
    if id >= 19 and id <= 21 then return nil end
    return getWeaponNameFromID(id)
end

function updatePlayerPortrait(direction)
    if not gui.previewItem then return end
    local player = {weapon=fieldNum(gui.pWeapon,0),ammo=fieldNum(gui.pAmmo,100),
        weapons=M.player.weapons or "",equippedWeapon=M.player.equippedWeapon}
    local choices = D.availableEquipment(player)
    local equipped = D.initialEquipped(player)
    if direction and direction~=0 then
        equipped=D.cycleEquipment(player,direction)
        M.player.equippedWeapon=equipped
        syncMeta()
        record()
    elseif M.player.equippedWeapon~=nil and M.player.equippedWeapon~=equipped then
        M.player.equippedWeapon=equipped
    end
    guiSetText(gui.previewItem,"Equipped: "..(weaponName(equipped) or ("Item "..equipped)))
    guiSetEnabled(gui.previewItem,#choices>1)
    local outfit = M.player.skin==0 and M.player.clothes or ""
    V.set(DyomMissionModels.id("actors",M.player.skin or 0,M.player.customModel),outfit or "",equipped,M.player.fat,M.player.muscle,D.equippedVariant(M.player,equipped))
    if isElement(previewPlayer) then
        DyomMissionModels.previewWeapon(previewPlayer,D.equippedVariant(M.player,equipped))
        if equipped==0 then setPedWeaponSlot(previewPlayer,0)
        else givePedWeapon(previewPlayer,equipped,1,true) end
    end
    if gui.updateLoadout then gui.updateLoadout() end
end

testMission = function(startAt)
    if not editor.panelsReady() then return end
    if not editor.active or editor.testing then return end
    if editor.tool then return say("Finish placement before starting the test.") end
    if DyomTools then DyomTools.beforeTest() end
    if layout.blocked() or dyomCameraBusy() then return end
    syncMeta()
    record()
    triggerServerEvent("dyom:test",resourceRoot,M,type(startAt) == "number" and startAt or nil)
end

local function saveMission()
    if not editor.panelsReady() then return false end
    if not editor.active or editor.testing or layout.blocked() or dyomCameraBusy() then return false end
    if DyomDesign and DyomDesign.guest() then DyomDesign.requestSave(); return true end
    syncMeta()
    triggerServerEvent("dyom:save",resourceRoot,M,DyomDrafts.request(M))
    return true
end

local function button(parent, text, x, y, w, fn)
    local b = guiCreateButton(x, y, w, 26, text, false, parent)
    layout.styleButton(b,parent,text,x,y,w,26)
    clicks[b] = fn
    return b
end

-- A button that cycles through a fixed list of values when clicked.
local function cycleButton(parent, prefix, options, x, y, w, labels, changed)
    local state = { i = 1 }
    local function caption(value)
        return prefix .. ((labels and labels[value]) or value)
    end
    local b
    local function cycle(step)
        state.i = (state.i - 1 + step) % #options + 1
        guiSetText(b, caption(options[state.i]))
        if changed then changed(options[state.i]) end
    end
    b = button(parent, caption(options[1]), x, y, w, function() cycle(1) end)
    reverseClicks[b] = function() cycle(-1) end
    state.button = b
    function state.get() return options[state.i] end
    function state.set(v)
        for k, o in ipairs(options) do
            if o == v then state.i = k; guiSetText(b, caption(o)) end
        end
    end
    return state
end

function gui.syncArmour(value)
    value = tonumber(value) or 0
    local values = {}
    for amount=0,100,5 do values[#values+1]=amount end
    if value%5 ~= 0 and value>=0 and value<=100 then values[#values+1]=value; table.sort(values) end
    guiComboBoxClear(gui.pArmour)
    combos[gui.pArmour] = {}
    for _,amount in ipairs(values) do
        local index = guiComboBoxAddItem(gui.pArmour,tostring(amount))
        combos[gui.pArmour][index] = amount
    end
    selectNumber(gui.pArmour,value)
end

local function buildActorPanel(tActors,scale)
    local actorPanel
    local actorActions = {}
    local function actorAction(control)
        actorActions[#actorActions+1] = control
        return control
    end
    local function cleanActorDraft()
        if actorPanel and actorPanel.dirty and actorPanel.actor then
            say("Apply changes or cancel them before continuing.")
            return false
        end
        return true
    end
    layout.beforeSelectPage = function(from,to)
        return from~=tActors or to==from or cleanActorDraft()
    end
    layout.beforeSelectRows = function(page,rows)
        if page~=tActors or not actorPanel or not actorPanel.actor or not actorPanel.dirty then return true end
        if #rows==1 and M.peds[rows[1]]==actorPanel.actor then return true end
        return cleanActorDraft()
    end
    local function actorSelected()
        local ids = layout.rowSelection(tActors)
        return #ids==1 and M.peds[ids[1]] or nil,ids[1]
    end
    local actorOptions
    actorOptions = {
        mission=function() return M end,
        validSkin=function(id) return validPlayerSkins[id] end,
        vehicles=function() return M.vehicles end,
        dropChoices=function(actor) return W.dropChoices(M.peds,M.pickups,actor) end,
        objectives=function()
            local result={}
            for i,objective in ipairs(M.objectives) do result[i]=describe(objective) end
            return result
        end,
        preview=function(key,value,draft)
            local actor,index=actorSelected()
            if not actor or actor~=actorPanel.actor then return end
            local ped=previewElements.peds[index]
            if key:match("^arrow") then return editor.previewArrow("peds",ped,draft) end
            if key=="model" and isElement(ped) then setElementModel(ped,DyomMissionModels.id("actors",value,draft.customModel)) end
            if (key=="model" or key=="clothes") and isElement(ped) and draft.model==0 and not draft.customModel then
                V.style(ped,draft.clothes)
            end
            if (key=="model" or key=="weapon" or key=="ammo") and isElement(ped) then
                DyomMissionModels.previewWeapon(ped,draft.customWeapon)
                if (draft.weapon or 0)>0 then givePedWeapon(ped,draft.weapon,math.max(1,draft.ammo or 1),true)
                else setPedWeaponSlot(ped,0) end
            end
            if key=="model" or key=="block" or key=="anim" then
                dyomPreviewActorAnimation(ped,draft)
            end
            if key=="vehicle" or key=="seat" or key:match("^glue") then
                if not previewActorVehicle(index,draft) then
                    say("Cannot preview this vehicle assignment.")
                end
                dyomPreviewActorAnimation(ped,draft)
                editor.previewArrow("peds",ped,draft)
                return
            end
            if key~="attackRadius" and key~="showAttackRadius" and key~="sightMode" and key~="coneAngle" then return end
            attackRadiusPreview = attackRadiusPreview or {index=index,radius=actor.attackRadius or D.attackRadius.default,
                visible=actor.showAttackRadius~=false,mode=actor.sightMode,angle=actor.coneAngle}
            if key=="attackRadius" then attackRadiusPreview.radius=value
            elseif key=="showAttackRadius" then attackRadiusPreview.visible=value
            elseif key=="sightMode" then attackRadiusPreview.mode=value
            else attackRadiusPreview.angle=value end
        end,
        patrol=function()
            if not cleanActorDraft() then return end
            local actor = actorSelected()
            if not actor then return say("Select an actor first.") end
            if actor.behaviour ~= "PATROL" then return say("Set Behaviour to Patrol first.") end
            beginWaypoints(actor,"patrolPath",actor)
        end,
        glue=function()
            if not cleanActorDraft() then return end
            local row,index = actorSelected()
            if not row then return say("Select an actor first.") end
            if (row.glue or 0)<=0 then return say("Set Glue to vehicle first.") end
            local car=M.vehicles[row.glue]
            if not car then return say("The glue vehicle does not exist.") end
            if dyomCameraBusy() then return end
            syncMeta()
            layout.setVisible(false)
            showCursor(false)
            -- The placement tool creates its own actor. showEditor rebuilds the preview on exit.
            local previewPed=previewElements.peds[index]
            if isElement(previewPed) then setElementAlpha(previewPed,0) end
            local started=DyomGlueEditor.start(("Actor ID %d - glue position"):format(index),car,DyomMissionModels.id("actors",row.model,row.customModel),
                {x=row.glueX,y=row.glueY,z=row.glueZ,rx=row.glueRx,ry=row.glueRy,rz=row.glueRz},editor.glueOptions(car,row),function(result)
                if result and M.peds[index]==row then
                    actorPanel.saveGluePosition(row,result)
                    record()
                end
                showEditor()
            end)
            if not started then showEditor(); say("Finish the current camera or route tool first.") end
        end,
    }
    actorPanel = DyomActorPanel.create(tActors,scale,actorOptions)
    gui.actorOptions = actorOptions
    gui.actorPanel = actorPanel
    layout.registerFormScrollPane(tActors,actorPanel.pane,actorPanel)
    function gui.readActor()
        local changes,reason=actorPanel.read()
        if not changes then say(reason) end
        return changes
    end
    function gui.showActor(force)
        local actor=actorSelected()
        for _,control in ipairs(actorActions) do guiSetEnabled(control,actor~=nil) end
        guiSetEnabled(actorPanel.pane,actor~=nil)
        editor.bulkButton(tActors,gui.applyActor)
        if force or actorPanel.actor~=actor then
            attackRadiusPreview=nil
            actorPanel.load(actor)
            actorSkin=actor and actor.model or 0
        elseif not actorPanel.dirty then
            actorPanel.refreshTargets(actor)
            actorPanel.refreshObjectives(actor)
        end
    end
    actorAction(button(tActors,"Action queue",126,0,88,function()
        if not cleanActorDraft() then return end
        local actor,index=actorSelected()
        if not actor then return end
        openActionQueue(index,actor,nil,function() gui.showActor(true) end)
    end))
    actorAction(button(tActors,"Move",220,0,72,function()
        if not cleanActorDraft() then return end
        local ok,reason=beginEntityMove("peds",selectedIndex(gui.actors))
        if not ok then say(reason) end
    end))
    actorAction(button(tActors,"Delete",298,0,78,function()
        if cleanActorDraft() then removeSelected("peds") end
    end))
    gui.applyActor=actorAction(button(tActors,"Apply changes",10,433,201,function()
        local actor=actorSelected()
        if not actor then return editor.editSelected("peds",layout.rowSelection(tActors)) end
        local changes=gui.readActor()
        if not changes then return end
        if changes.special and changes.special~="None" and changes.special~=(actor.special or "None") then
            changes.model=D.specialSkin[changes.special] or changes.model
            if changes.name=="" or changes.name=="Actor" or changes.name==(actor.special or "None") then changes.name=changes.special end
            changes.bar=true
        end
        actor.customModel=changes.customModel
        actor.customWeapon=changes.customWeapon
        for key,value in pairs(changes) do actor[key]=value end
        actorPanel.dirty=false
        refresh()
        gui.showActor(true)
        say("Actor changes applied.")
    end))
    actorAction(button(tActors,"Cancel",220,433,156,function()
        gui.showActor(true)
        rebuildPreview()
    end))
    layout.alignFormTop(tActors,25)
    gui.actors = layout.createRightList(tActors,{draft=function(id)
        local actor=M.peds[id]
        if actor and actorPanel.dirty and actorPanel.actor==actor then
            local row=actorPanel.draft
            return {[2]=stageText(row),[3]=row.name,[4]=row.customModel or tostring(row.model),[5]=D.groupLabels[row.group] or "Neutral"}
        end
    end})
    gui.showActor(true)
    button(tActors,"Add actor",10,42,130,function()
        if not cleanActorDraft() then return end
        P.browseNewActor(M,actorPanel.actor,function(item)
            layout.clearSearch(tActors)
            layout.selectRows(tActors,{})
            gui.showActor(true)
            actorPanel.refreshObjectives({spawn=DyomEditorDefaultSpawn()})
            actorSkin=item.model
            actorPanel.setSkin(item.model,item.customModel)
            if gui.readActor() then actorPanel.dirty=false; setTool("actor") end
        end)
    end)
    local search = guiCreateEdit(148,42,232,26,"",false,tActors)
    layout.styleInput(search,tActors,"Search actors")
    layout.registerSearch(tActors,search)
    function gui.filterActors(reset)
        if reset and not cleanActorDraft() then return end
        local query = fieldText(search):lower()
        local ids
        if query~="" then
            ids = {}
            for id,actor in ipairs(M.peds) do
                local text = table.concat({id,actor.name or "Actor",actor.customModel or "",actor.model}," ")
                -- A paste can change a numeric ID while this actor has a draft.
                if (actorPanel.dirty and actorPanel.actor==actor) or text:lower():find(query,1,true) then
                    ids[#ids+1]=id
                end
            end
        end
        layout.filterRows(tActors,ids,reset)
    end
    local lastSearch = ""
    local restoringFilter
    local function filter()
        if restoringFilter then return end
        if not cleanActorDraft() then
            restoringFilter=true
            guiSetText(search,lastSearch)
            restoringFilter=false
            return
        end
        lastSearch = guiGetText(search)
        gui.filterActors(true)
    end
    addEventHandler("onClientGUIChanged",search,filter,false)

end

local function buildPickups(page)
    local pickupChoices = {
        {name="Custom model / ID",model=1274,weapon=0},
        {name="Health",model=1240,weapon=0,kind="health"},
        {name="Armour",model=1242,weapon=0,kind="armour"},
        {name="Police bribe (-1 star)",model=1247,weapon=0,kind="bribe"},
        {name="Jetpack",model=370,weapon=0,kind="jetpack"},
        {name="Briefcase",model=1210,weapon=0,kind="object"},
        {name="Keycard",model=1581,weapon=0,kind="object"},
        {name="Money",model=1212,weapon=0},
        {name="Information",model=1239,weapon=0},
        {name="Property for sale",model=1273,weapon=0},
        {name="Property",model=1272,weapon=0},
        {name="Dollar sign",model=1274,weapon=0},
    }
    for id=1,46 do
        if id<19 or id>21 then
            local name,model=getWeaponNameFromID(id),D.weaponModel(id)
            if name and model then pickupChoices[#pickupChoices+1]={name=name,model=model,weapon=id} end
        end
    end
    function gui.refreshPickupChoices()
        local choices={}
        for i,item in ipairs(pickupChoices) do choices[i]=item end
        for _,row in ipairs(DyomMissionModels.rows("weapons")) do
            if not row.error then
                choices[#choices+1]={name=getWeaponNameFromID(row.weapon).." / "..row.name,
                    model=row.model,weapon=row.weapon,customWeapon=row.id}
            end
        end
        gui.pickupChoices=choices
        if gui.pickupForm then gui.pickupForm.refreshWeapons() end
    end
    gui.refreshPickupChoices()
    function gui.setPickupDraft(choice,ammo,spawn)
        pickupDraft={model=choice.model,weapon=choice.weapon or 0,customWeapon=choice.customWeapon,ammo=ammo or 500,
            spawn=spawn,kind=choice.kind,name=choice.kind=="object" and choice.name or nil}
    end
    local function browse()
        local items,choices={},gui.pickupChoices
        for i,choice in ipairs(choices) do items[i]={label=choice.name,value=i} end
        DyomPicker.open{title="Pick-up type",items=items,onPick=function(i)
            local choice=choices[i]
            if i==1 then
                return dyomOpenInspector("Custom pick-up",{{key="model",label="Model ID",default=1274,min=321,max=19999}},choice,
                    function(values) return true,nil,function() gui.setPickupDraft(values); setTool("pickup") end end)
            end
            gui.setPickupDraft(choice)
            setTool("pickup")
        end}
    end
    local form=DyomItemPanel.create(page,{
        title="pick-ups",fields=D.pickups,labels={name="Pick-up name",model="Model ID",weapon="Weapon"},
        groups={{name="General",keys={"name","kind","model","scale","spawn","hide","respawn"}},
            {name="Contents",keys={"weapon","ammo","amount"}},
            {name="Marker",keys={"arrow","arrowSize","arrowColor"}}},
        say=say,rows=function() return M.pickups end,add=browse,
        pickupModel=function(row)
            if row.kind=="weapon" and not row.weapon then return end
            return gui.pickupRow(row).model
        end,
        caption=function(p)
            return table.concat({p.name or "",p.kind or "",p.model or "",p.customWeapon or "",p.kind=="weapon" and getWeaponNameFromID(p.weapon) or ""}," ")
        end,
        objectives=function()
            local names={}
            for i,o in ipairs(M.objectives) do names[i]=describe(o) end
            return names
        end,
        preview=function(key,value,draft)
            local e=previewElements.pickups[layout.pickupIndex]
            if key:match("^arrow") then return editor.previewArrow("pickups",e,draft) end
            if not isElement(e) then return end
            if key=="scale" or key=="model" or key=="kind" or key=="weapon" then
                editor.previewPickup(layout.pickupIndex,draft)
            end
        end,
        onLoad=function(id,item)
            if item and isElement(previewElements.pickups[id]) then editor.previewPickup(id,item) end
        end,
        details=function(id) editRow("pickups",id) end,
        move=function(id) moveRow("pickups",id) end,
        remove=function() removeSelected("pickups") end,
        apply=function(id,changes)
            local model=gui.pickupRow(changes).model
            if not model or model<=0 then return false,"Check the pick-up model." end
            changes.model=model
            for key,v in pairs(changes) do M.pickups[id][key]=v end
            M.pickups[id].customWeapon=changes.customWeapon or nil
            refresh()
            return true
        end,
    })
    gui.pickupForm=form
    layout.pickupDraft=function(id)
        local draft=form.draftRow(id)
        if draft then
            local row=gui.pickupRow(draft,id)
            return {[2]=row.stage,[3]=row.caption,kind=row.kind,weapon=row.weapon}
        end
    end
    layout.filterPickups=form.filter
    gui.pickupSelectionChanged=function() form.show() end
end

function editor.bindEnvironmentFields()
    addEventHandler("onClientGUIComboBoxAccepted",gui.weather,editor.previewEnvironment,false)
    for _,control in ipairs({gui.hour,gui.minute}) do
        addEventHandler("onClientGUIChanged",control,editor.previewEnvironment,false)
        addEventHandler("onClientGUIBlur",control,function()
            syncMeta()
            guiSetText(gui.hour,tostring(M.hour))
            guiSetText(gui.minute,tostring(M.player.minute))
            editor.previewEnvironment()
        end,false)
    end
end

function editor.buildMissionModes(page)
    local scale=layout.scale
    local g=layout.settingsGeometry
    local toggles={}
    local function toggle(title,checked)
        local y=g.toggleY+#toggles*g.toggleStep
        local control=guiCreateCheckBox(g.x*scale,y*scale,g.menuWidth*scale,26*scale,title,checked,false,page)
        toggles[#toggles+1]=control
        return control
    end
    gui.privateWorld=toggle("Solo session",editor.private==true)
    addEventHandler("onClientGUIClick",gui.privateWorld,function(button,state)
        if button ~= "left" or (state and state ~= "up") then return end
        DyomEditorApi.privateWorld(guiCheckBoxGetSelected(gui.privateWorld))
    end,false)
    gui.showMissionTime=toggle("Show mission time on completion",false)
    addEventHandler("onClientGUIClick",gui.showMissionTime,function()
        local checked=guiCheckBoxGetSelected(gui.showMissionTime)
        if checked==(M.showMissionTime==true) then return end
        M.showMissionTime=checked
        record()
    end,false)
    gui.waypointGuides=toggle("Waypoint guides",DyomEditorApi.guides())
    addEventHandler("onClientGUIClick",gui.waypointGuides,function(button,state)
        if button ~= "left" or (state and state ~= "up") then return end
        DyomEditorApi.guides(guiCheckBoxGetSelected(gui.waypointGuides))
    end,false)
    gui.riotMode=toggle("Riot mode",false)
    addEventHandler("onClientGUIClick",gui.riotMode,function()
        local checked=guiCheckBoxGetSelected(gui.riotMode)
        if checked==(M.riotMode==true) then return end
        M.riotMode=checked
        record()
    end,false)
    local box=toggle("Snow mode",false)
    gui.snowMode=box
    addEventHandler("onClientGUIClick",box,function()
        local checked=guiCheckBoxGetSelected(box)
        if checked==D.snowEnabled(M.snowMode) then return end
        M.snowMode=checked and "enabled" or "default"
        editor.previewEnvironment()
        record()
    end,false)
    editor.syncMissionModes()
    return toggles
end

local function buildGui()
    local shell = DyomLayout
    gui.window = shell.window
    local tMission,tPlayer,tActors,tVehicles,tPickups,tObjectives =
        shell.mission,shell.player,shell.actors,shell.vehicles,shell.pickups,shell.objectives

    shell.createFieldLabel(tMission,"Mission name",11,38,244)
    gui.name = edit(tMission,M.name,10,61,245)
    local scale = layout.scale
    gui.rewardEnabled = guiCreateCheckBox(265*scale,38*scale,115*scale,20*scale,"Reward ($)",
        (tonumber(M.reward) or 0) ~= 0,false,tMission)
    gui.reward = edit(tMission,M.reward or 0,265,61,115)
    guiSetEnabled(gui.reward,guiCheckBoxGetSelected(gui.rewardEnabled))
    addEventHandler("onClientGUIClick",gui.rewardEnabled,function()
        guiSetEnabled(gui.reward,guiCheckBoxGetSelected(gui.rewardEnabled))
    end,false)
    layout.registerMissionSummary(gui.name)
    local settingsPosition = layout.settingsGeometry
    local settingsX = settingsPosition.x
    local weatherX,weatherY,weatherWidth = shell.settingsField("Weather",settingsX,settingsPosition.first,settingsPosition.menuWidth,20)
    gui.weather = numberMenu(shell.settings,weatherX,weatherY,weatherWidth,0,22,
        function(id) return D.weatherNames[id+1] or ("Weather " .. id) end,M.weather)
    gui.hour = edit(shell.settings,M.hour,shell.settingsField("Hour",settingsX,settingsPosition.second,160,editHeight))
    gui.minute = edit(shell.settings,M.player.minute or 0,shell.settingsField("Minute",settingsX+180,settingsPosition.second,170,editHeight))
    editor.bindEnvironmentFields()

    shell.createFieldLabel(tMission,"Description",11,90,369)
    gui.description = guiCreateMemo(10,113,370,69,M.description or "",false,tMission)
    addEventHandler("onClientGUIChanged",gui.description,function()
        local value = guiGetText(gui.description):gsub("[\r\n]+$","")
        local length = utf8.len(value)
        if not length then return end
        if length > D.description.length then
            value = utf8.sub(value,1,D.description.length)
            guiSetText(gui.description,value)
        end
        local description = D.read(D.description,value)
        if not description then
            guiSetText(gui.description,M.description or "")
            return say("Use plain text in the mission description.")
        end
        M.description = description
    end,false)
    label(tMission,"Up to 3 lines each  |  #RRGGBB or ~g~ for colour",11,185,369)
    local function endingField(key,title,y,passed)
        shell.createFieldLabel(tMission,title,11,y,280,20)
        local memo = guiCreateMemo(10,y+20,282,46,M[key] or "",false,tMission)
        gui[key] = memo
        addEventHandler("onClientGUIChanged",memo,function()
            local value = D.read(D.endingText,(guiGetText(memo):gsub("[\r\n]+$","")))
            if not value then
                guiSetText(memo,M[key] or "")
                return say("Use up to 3 lines and 180 characters per ending.")
            end
            M[key] = value
        end,false)
        button(tMission,"Preview",298,y+29,82,function()
            dyomPreviewEnding(passed,M[key],function()
                return guiGetVisible(gui.window) and layout.selectedPage()==tMission
            end)
        end)
    end
    endingField("passedText","Mission Passed",203,true)
    endingField("failedText","Mission Failed",273,false)
    button(tMission,"Mission files",10,350,116,function()
        PackageEditor.open(function()
            syncMeta()
            return M
        end)
    end)
    button(tMission,"Undo",132,350,64,function() DyomEditorApi.undo() end)
    button(tMission,"Redo",202,350,64,function() DyomEditorApi.redo() end)
    button(tMission,"Dev tools",272,350,108,function() DyomTools.toggle() end)
    gui.playerPanel=dyomBuildPlayerPanel({
        label=label,edit=edit,button=button,combo=guiCreateComboBox,
        player=function() return M.player end,
        weapon=function(x,y,w) return numberMenu(tPlayer,x,y,w,0,46,weaponName,0) end,
        switch=function()
            if gui.previewItem then
                syncMeta()
                updatePlayerPortrait()
            end
        end,
        preview=function()
            if layout.dressing then
                local p=M.player
                V.set(DyomMissionModels.id("actors",p.skin or 0,p.customModel),p.clothes or "",D.initialEquipped(p),p.fat,p.muscle,D.equippedVariant(p,D.initialEquipped(p)))
            elseif gui.updateLoadout then gui.updateLoadout() end
        end,
        record=function()
            if layout.dressing and isElement(previewPlayer) then previewClothes(previewPlayer) end
            record()
        end,
        refresh=refresh,
        start=function() syncMeta(); setTool("start") end,
        coop=function() DyomEditorApi.coopPlayers() end,
        skin=function()
            syncMeta()
            P.browsePlayerSkins(M.player,function(item)
                DyomEditorApi.setSkin(item.model,item.customModel)
            end)
        end,
        equipment=function() DyomEditorApi.equipment() end,
        sequence=function() DyomEditorApi.playerSequence() end,
        cycle=function() updatePlayerPortrait(1) end,
    })
    gui.pArmour,gui.pWeapon=gui.playerPanel.armour,gui.playerPanel.weapon
    gui.pAmmo,gui.previewItem=gui.playerPanel.ammo,gui.playerPanel.equipped
    gui.syncArmour(M.player.armour or 0)
    addEventHandler("onClientGUIComboBoxAccepted",gui.pArmour,function()
        M.player.armour = fieldNum(gui.pArmour,0)
        refresh()
    end,false)
    addEventHandler("onClientGUIComboBoxAccepted",gui.pWeapon,function()
        syncMeta()
        refresh()
    end,false)
    addEventHandler("onClientGUIChanged",gui.pAmmo,function() updatePlayerPortrait() end,false)
    reverseClicks[gui.previewItem] = function() updatePlayerPortrait(-1) end

    local versionLabel = label(shell.settings,"Version: "..tostring(getElementData(resourceRoot,"dyom:version") or "unknown"),
        settingsX,settingsPosition.versionY,270)
    addEventHandler("onClientElementDataChange",resourceRoot,function(key)
        if key == "dyom:version" then
            guiSetText(versionLabel,"Version: "..tostring(getElementData(resourceRoot,key) or "unknown"))
        end
    end,false)
    gui.timerMode = cycleButton(shell.settings,"Mission timer: ",{"off","countdown","stopwatch"},settingsPosition.right,settingsPosition.first,settingsPosition.menuWidth,
        {off="Off",countdown="Countdown (fail at 0)",stopwatch="Stopwatch (counts up)"})
    gui.combatMode = cycleButton(shell.settings,"Combat: ",D.combatModes,
        settingsPosition.right,settingsPosition.toggleY,settingsPosition.menuWidth,nil,
        function(mode) M.combatMode=mode; record() end)
    gui.meleeLimit = cycleButton(shell.settings,"Melee attackers: ",D.meleeLimits,
        settingsPosition.right,settingsPosition.toggleY+44,settingsPosition.menuWidth,D.meleeLabels,
        function(limit) M.meleeLimit=limit; record() end)
    gui.timerSeconds = edit(shell.settings,M.timerSeconds or 600,
        shell.settingsField("Countdown seconds",settingsPosition.right,settingsPosition.second,settingsPosition.menuWidth,editHeight))
    -- mission audio: music link, volume, preview and the objectives where the music is muted
    button(shell.settings,"Audio...",settingsPosition.right,settingsPosition.third,settingsPosition.menuWidth,function()
        local draft = {music=M.music or "",musicVolume=M.musicVolume or 60,
            musicMuteFrom=M.musicMuteFrom or 0,musicMuteTo=M.musicMuteTo or 0}
        dyomOpenInspector("Mission audio",{
            {key="music",label="Audio source",default="",length=400,filePicker=true},
            {key="musicVolume",label="Volume (%)",default=60,min=0,max=100},
            {key="musicMuteFrom",label="Mute the music from objective (0 = never)",default=0,min=0,max=100},
            {key="musicMuteTo",label="Resume the music at objective (0 = stay muted)",default=0,min=0,max=100},
        },draft,function(values)
            local url,reason = D.musicUrl(values.music)
            if not url then return false,reason end
            if values.musicMuteTo > 0 and values.musicMuteTo <= values.musicMuteFrom then
                return false,"\"Resume at\" has to be higher than \"Mute from\"."
            end
            DyomMusic.stop()
            M.music,M.musicVolume = url,values.musicVolume
            M.musicMuteFrom,M.musicMuteTo = values.musicMuteFrom,values.musicMuteTo
            record()
        end,nil,function() DyomMusic.stop() end,{label="Preview music",run=function(values)
            local url,reason = D.musicUrl(values.music)
            if not url then return false,reason end
            DyomMusic.preview(url,values.musicVolume)
            return true
        end})
    end)
    button(shell.settings,"Browse interiors...",settingsX,settingsPosition.third,settingsPosition.menuWidth,function()
        dyomOpenInteriorBrowser(function()
            layout.setVisible(false)
            showCursor(false)
            say("Teleported. Press "..keys.menuKey:upper().." to reopen the editor.")
        end)
    end)
    local function openMissions()
        triggerServerEvent("dyom:requestList",resourceRoot)
    end
    layout.registerSettingsControls(editor.buildMissionModes(shell.settings),versionLabel)

    buildActorPanel(tActors,scale)

    local vehicleControls = {}
    local vehiclePanel
    local function selectedVehicle()
        local ids = layout.rowSelection(tVehicles)
        return #ids == 1 and M.vehicles[ids[1]] or nil
    end
    local function vehicleControl(control)
        vehicleControls[#vehicleControls+1] = control
        return control
    end
    layout.registerVehicleAction = vehicleControl
    vehicleControl(button(tVehicles,"Workshop",137,0,77,function()
        if not layout.vehicleDraftClean() then return end
        local row=selectedVehicle(); if not row then return end
        dyomOpenVehicleWorkshop(row,previewVehicleColors[row],function(changes)
            for key,value in pairs(changes) do row[key]=value end
            refresh(); gui.showVehicle(true); return true
        end)
    end))
    vehicleControl(button(tVehicles,"Move",220,0,72,function()
        if not layout.vehicleDraftClean() then return end
        local ok,reason = beginEntityMove("vehicles",selectedIndex(gui.vehicles))
        if not ok then say(reason) end
    end))
    vehicleControl(button(tVehicles,"Delete",298,0,78,function() if layout.vehicleDraftClean() then removeSelected("vehicles") end end))
    local function drawVehicleRoute()
        if not layout.vehicleDraftClean() then return end
        local index=selectedIndex(gui.vehicles)
        local vehicle=index and M.vehicles[index]
        if not vehicle then return say("Select a vehicle first.") end
        if not DyomCarrec.canRecordModel(vehicle.model) then return say("This vehicle model does not support routes.") end
        if dyomCameraBusy() then return say("Finish the current camera session first.") end
        syncMeta(); layout.setVisible(false); showCursor(false)
        local started=DyomVehicleDraw.draw(vehicle,vehicle,("Vehicle %d route"):format(index),function(changes)
            if changes and M.vehicles[index]==vehicle then
                for key,value in pairs(changes) do vehicle[key]=value end
                if dyomAddCarrecPreview then dyomAddCarrecPreview(vehicle,changes.routeRec,vehicle.interior,"Vehicle "..index,changes.routeLoop) end
                record()
            end
            showEditor()
        end)
        if not started then showEditor(); say("Finish the current camera or route tool first.") end
    end
    vehiclePanel=DyomVehiclePanel.create(tVehicles,scale,{vehicles=function() return M.vehicles end,actions={
        drivePosition=function() editor.drivePosition(selectedIndex(gui.vehicles)) end,
        record=function()
            if not layout.vehicleDraftClean() then return end
            local index=selectedIndex(gui.vehicles); local vehicle=index and M.vehicles[index]
            if not vehicle then return say("Select a vehicle first.") end
            if not DyomCarrec.canRecordModel(vehicle.model) then return say("This vehicle model does not support route recording.") end
            layout.setVisible(false); showCursor(false)
            local started=dyomStartVehicleRecord(vehicle,{label="Vehicle "..index,loop=vehicle.routeLoop},function(encoded)
                if encoded and M.vehicles[index]==vehicle then
                    vehicle.routeRec=encoded; vehicle.routePoints=""; vehicle.drivePath=DyomCarrec.summaryWaypoints(encoded)
                    dyomAddCarrecPreview(vehicle,encoded,vehicle.interior,"Vehicle "..index,vehicle.routeLoop); record()
                end
                showEditor()
            end)
            if not started then showEditor(); say("Finish the current camera or route tool first.") end
        end,
        clear=function()
            if not layout.vehicleDraftClean() then return end
            local index=selectedIndex(gui.vehicles); local vehicle=index and M.vehicles[index]
            if not vehicle then return say("Select a vehicle first.") end
            vehicle.routeRec=""; vehicle.drivePath=""; vehicle.routePoints=""
            refresh()
            say("Vehicle "..index.." route cleared.")
        end,
        draw=drawVehicleRoute,
        sequence=function() if layout.vehicleDraftClean() then editor.vehicleSequence(selectedIndex(gui.vehicles)) end end,
        ghost=function() if dyomGhostToggle then dyomGhostToggle() end end,
        trainRecord=function()
            if not layout.vehicleDraftClean() then return end
            local index=selectedIndex(gui.vehicles); local vehicle=index and M.vehicles[index]
            if not vehicle then return say("Select a vehicle first.") end
            if not D.isTrain(vehicle.model) then return say("Only trains and trams record rides.") end
            if D.TRAINS[vehicle.model]=="carriage" then return say("Carriages follow the train they are attached to.") end
            if dyomCameraBusy() then return say("Finish the current camera session first.") end
            layout.setVisible(false); showCursor(false)
            local started=DyomTrains.record(vehicle,function(encoded)
                if encoded and M.vehicles[index]==vehicle then
                    vehicle.trainRide=encoded; vehicle.trainMode="ride"; record()
                    say(("Vehicle %d: ride recorded, the train is set to Recorded ride."):format(index))
                end
                showEditor()
            end)
            if not started then showEditor(); say("Finish the current recording first.") end
        end,
        trainClear=function()
            if not layout.vehicleDraftClean() then return end
            local index=selectedIndex(gui.vehicles); local vehicle=index and M.vehicles[index]
            if not vehicle then return say("Select a vehicle first.") end
            vehicle.trainRide=""
            if vehicle.trainMode=="ride" then vehicle.trainMode="still" end
            gui.showVehicle(true)
            record(); say("Vehicle "..index.." ride cleared.")
        end,
    },preview=gui.previewVehicleField,browse=function(model,onPick,customModel)
        P.browseVehicles(model,function(item,draft) onPick(item.model,item.customModel,draft) end,customModel)
    end,objectives=function()
        local rows={}; for i,objective in ipairs(M.objectives) do rows[i]=describe(objective) end
        return rows
    end})
    gui.vehiclePanel=vehiclePanel
    layout.registerFormScrollPane(tVehicles,vehiclePanel.pane,vehiclePanel)
    function layout.vehicleDraftClean()
        if vehiclePanel.vehicle and vehiclePanel.dirty then
            say("Apply changes or cancel them before continuing."); return false
        end
        return true
    end
    local previousPageGuard,previousRowGuard=layout.beforeSelectPage,layout.beforeSelectRows
    layout.beforeSelectPage=function(from,to)
        if previousPageGuard and not previousPageGuard(from,to) then return false end
        return from~=tVehicles or to==from or layout.vehicleDraftClean()
    end
    layout.beforeSelectRows=function(page,rows)
        if previousRowGuard and not previousRowGuard(page,rows) then return false end
        if page~=tVehicles or not vehiclePanel.dirty then return true end
        local old=layout.rowSelection(tVehicles)
        if #rows==1 and #old==1 and rows[1]==old[1] then return true end
        return layout.vehicleDraftClean()
    end
    gui.applyVehicle=vehicleControl(button(tVehicles,"Apply changes",10,433,201,function()
        local vehicle = selectedVehicle()
        if not vehicle then return editor.editSelected("vehicles",layout.rowSelection(tVehicles)) end
        local changes,reason=vehiclePanel.read()
        if not changes then return say(reason) end
        local valid,err=editor.checkVehicleEdits(layout.rowSelection(tVehicles),changes)
        if not valid then return say(err) end
        vehicle.customModel=changes.customModel
        for key,value in pairs(changes) do vehicle[key]=value end
        vehiclePanel.dirty=false
        refresh(); gui.showVehicle(true); say("Vehicle changes applied.")
    end))
    vehicleControl(button(tVehicles,"Cancel",220,433,156,function() gui.showVehicle(true); rebuildPreview() end))
    local currentVehicle
    function gui.showVehicle(force)
        local vehicle = selectedVehicle()
        for _,control in ipairs(vehicleControls) do guiSetEnabled(control,vehicle~=nil) end
        editor.bulkButton(tVehicles,gui.applyVehicle)
        if not force and currentVehicle==vehicle and vehiclePanel.dirty then return end
        currentVehicle = vehicle
        guiSetEnabled(vehiclePanel.pane,vehicle~=nil)
        vehiclePanel.load(vehicle)
    end
    layout.alignFormTop(tVehicles,25)
    gui.vehicles = layout.createRightList(tVehicles,{draft=function(id)
        if vehiclePanel.dirty and vehiclePanel.vehicle==M.vehicles[id] then
            local row=vehiclePanel.draft
            return {[2]=stageText(row),[3]=row.name,[4]=row.customModel or tostring(row.model)}
        end
    end})
    gui.showVehicle(true)
    button(tVehicles,"Browse vehicles",10,42,130,function()
        if not layout.vehicleDraftClean() then return end
        P.browseNewVehicle(M,function(item,draft,palette)
            layout.clearSearch(tVehicles)
            setTool("vehicle",{row=draft or {model=item.model,customModel=item.customModel},palette=palette})
        end)
    end)
    local vehicleSearch = guiCreateEdit(148,42,232,26,"",false,tVehicles)
    layout.styleInput(vehicleSearch,tVehicles,"Search vehicles")
    layout.registerSearch(tVehicles,vehicleSearch)
    local lastVehicleQuery=""
    function gui.filterVehicles(reset)
        if reset and not layout.vehicleDraftClean() then
            if fieldText(vehicleSearch)~=lastVehicleQuery then guiSetText(vehicleSearch,lastVehicleQuery) end
            return
        end
        lastVehicleQuery=fieldText(vehicleSearch)
        local query = fieldText(vehicleSearch):lower()
        local ids
        if query ~= "" then
            ids = {}
            for id,vehicle in ipairs(M.vehicles) do
                local value = table.concat({id,vehicle.name or "Vehicle",vehicle.customModel or "",vehicle.model,getVehicleNameFromModel(vehicle.model) or ""}," "):lower()
                if value:find(query,1,true) then ids[#ids+1]=id end
            end
        end
        layout.filterRows(tVehicles,ids,reset)
    end
    addEventHandler("onClientGUIChanged",vehicleSearch,function() gui.filterVehicles(true) end,false)

    buildPickups(tPickups)

    local objectiveGroups,lastObjectiveGroup = {}
    for _,entry in ipairs(objectiveCategories) do
        local items = {}
        for _,row in ipairs(D.types) do
            if entry.types[row[1]] then items[#items+1] = {label=row[2],value=row[1]} end
        end
        objectiveGroups[#objectiveGroups+1] = {name=entry.name,section=entry.section,caption=entry.shortName,items=items}
    end
    button(tObjectives,"Add objective...",10,13,376,function()
        if layout.blocked() or dyomCameraBusy() then return end
        DyomPicker.open{title="Add objective",groups=objectiveGroups,group=lastObjectiveGroup,
            descriptions=W.objectiveDescriptions,onPick=function(kind,_,groupName)
            lastObjectiveGroup = groupName
            addObjective(kind)
        end}
    end)
    local actions = 74
    editButtons[tObjectives] = button(tObjectives,"Edit",10,actions,56,function() editRow("objectives",selectedIndex(gui.objectives)) end)
    button(tObjectives,"Delete",74,actions,56,function() removeSelected("objectives") end)
    button(tObjectives,"Up",138,actions,56,function() moveObjective(-1) end)
    button(tObjectives,"Down",202,actions,56,function() moveObjective(1) end)
    button(tObjectives,"Camera",266,actions,56,function() setCutsceneCamera(selectedIndex(gui.objectives)) end)
    button(tObjectives,"Preview",330,actions,56,previewCutscene)
    button(tObjectives,"Clone",10,actions+32,62,function() cloneSelected("objectives") end)
    button(tObjectives,"Assign elements",77,actions+32,117,function() editor.assignElements(selectedIndex(gui.objectives)) end)
    button(tObjectives,"Play from selected objective",202,actions+32,184,function()
        local index = selectedIndex(gui.objectives)
        if not index then return say("Select an objective first.") end
        testMission(index)
    end)
    button(tObjectives,"Place waypoints",10,42,184,function()
        local index = selectedIndex(gui.objectives)
        local row = index and M.objectives[index]
        if row and row.type=="vehicleRoute" and row.routeAction=="drive" then
            local car = M.vehicles[row.target]
            if not car or not D.canDriveRoute(car.model) then return say("Select a supported road vehicle in the objective.") end
            return beginWaypoints(row,"drivePath",car)
        end
        if row and row.type == "race" then return recordRaceCourse(row) end
        if row and row.type == "playerRoute" then
            if row.path and row.path ~= "" and not D.waypoints(row.path) then return say("This route has invalid waypoint data.") end
            return beginWaypoints(row,"path","player")
        end
        if not row or row.type ~= "actorTask" or (row.task ~= "patrol" and row.task ~= "move") then
            return say("Select a Drive route, Player route, Race (records the course) or a Sequence with patrol or move.")
        end
        if row.path and row.path ~= "" and not D.waypoints(row.path) then
            return say("This Sequence has invalid waypoint data.")
        end
        beginWaypoints(row,"path",M.peds[row.target])
    end)
    button(tObjectives,"Go to objective",202,42,184,function()
        goToRow(layout.objectives,selectedIndex(gui.objectives))
    end)

    layout.alignFormTop(tObjectives,10)
    gui.objectives = layout.createRightList(tObjectives)

    gui.loadout = guiCreateGridList(407,304,370,158,false,tPlayer)
    guiGridListAddColumn(gui.loadout,"Player information",0.4)
    guiGridListAddColumn(gui.loadout,"Value",0.5)
    guiGridListSetSortingEnabled(gui.loadout,false)
    layout.registerList(tPlayer,gui.loadout,{{"Player information",157},{"",183}},
        {x=407,y=304,w=370,h=158,rowHeight=21,noScrollbar=true})
    local function updateLoadout()
        guiGridListClear(gui.loadout)
        if gui.playerPanel.summary(function(key,v) addRow(gui.loadout,key,v) end) then return end
        addRow(gui.loadout,"Skin",M.player.customModel or M.player.skin or 0)
        addRow(gui.loadout,"Health",M.player.health or 100)
        addRow(gui.loadout,"Armour",M.player.armour or 0)
        addRow(gui.loadout,"Weapon",M.player.customWeapon or weaponName(fieldNum(gui.pWeapon,0)) or "Unarmed")
        addRow(gui.loadout,"Ammunition",fieldNum(gui.pAmmo,0))
        local selected = D.initialEquipped({weapon=fieldNum(gui.pWeapon,0),ammo=fieldNum(gui.pAmmo,100),
            weapons=M.player.weapons or "",equippedWeapon=M.player.equippedWeapon})
        addRow(gui.loadout,"Equipped",D.equippedVariant(M.player,selected) or weaponName(selected) or ("Item "..selected))
        for _,entry in ipairs(D.equipmentWeapons(M.player.weapons or "") or {}) do
            addRow(gui.loadout,D.equippedVariant(M.player,entry[1]) or weaponName(entry[1]) or tostring(entry[1]),entry[2])
        end
    end
    gui.updateLoadout = updateLoadout
    layout.onTabSelected(tPlayer,updateLoadout)
    local bottom = 392
    gui.statsPaper = guiCreateGridList(410,33,363,429,false,tMission)
    guiGridListAddColumn(gui.statsPaper,"Mission statistics",0.9)
    guiGridListSetSortingEnabled(gui.statsPaper,false)
    layout.registerStats(gui.statsPaper)
    layout.onTabSelected(tMission,refreshStats)
    button(tMission,"Play mission",10,bottom,181,testMission)
    button(tMission,"Save mission (Ctrl+S)",199,bottom,181,saveMission)
    button(tMission,"Saved missions",10,bottom+34,181,openMissions)
    button(tMission,"Close editor",199,bottom+34,181,function() executeCommandHandler("dyom") end)
    refresh()
    layout.setVisible(false)
end

function layout.blocked()
    return (DyomHome and DyomHome.reviewing()) or (DyomCoop and DyomCoop.skinsOpen()) or invitePrompt ~= nil or P.isOpen() or DyomPicker.isOpen() or (DyomAnimationBrowser and DyomAnimationBrowser.isOpen()) or PackageEditor.isOpen() or editor.entityMove ~= nil or dyomVehicleWorkshopOpen() or dyomInspectorOpen()
        or (isElement(listGui.window) and guiGetVisible(listGui.window))
end


function editor.resetHistory(recovered)
    syncMeta()
    undo,redo,last={},{},toJSON(M,true)
    DyomDrafts.baseline(last)
    if recovered then DyomDrafts.saved=nil end
end

function editor.snapshot()
    if not isElement(gui.window) then return end
    syncMeta()
    return toJSON(M,true)
end

function editor.guard(action,confirmed)
    if not editor.panelsReady() then return false end
    if not isElement(gui.window) then return true end
    if DyomDesign and DyomDesign.active() then
        if action~="close" then
            say("You are designing together. Close the editor first to open another mission.")
            return false
        end
        if DyomDesign.guest() then return true end      -- the mission belongs to the host
    end
    local data=editor.snapshot()
    if not confirmed and not DyomDrafts.confirm(data,action) then
        say("Unsaved changes. Repeat within 8 seconds to continue, or save with Ctrl+S.")
        return false
    end
    if data~=DyomDrafts.saved and not DyomDrafts.write(data) then
        say("Local draft failed. Save the mission before continuing.")
        return false
    end
    return true
end

function editor.autosave()
    if not editor.active or editor.testing or editor.entityMove or not isElement(gui.window) or dyomInspectorOpen() then return end
    if DyomDesign and DyomDesign.guest() then return end
    local data=editor.snapshot()
    if data~=DyomDrafts.saved and not DyomDrafts.write(data) then say("Could not save local draft.") end
end
setTimer(editor.autosave,30000,0)

local function startNewMission(recovered)
    editor.tool,editor.placement,editor.placementAnchor,editor.entityMove = nil,nil,nil,nil
    clearPlacementPreview()
    clipboard=nil
    PackageEditor.setMission()
    triggerServerEvent("dyom:newMissionPackage",resourceRoot)
    M = recovered or newMission()
    if not editor.active then executeCommandHandler("dyom") end
    layout.resetRightLists()
    applyMissionToGui()
    editor.resetHistory(recovered)
end

addCommandHandler("dyomdraft",function(_,arg)
    if not DyomHome.loggedIn() or DyomHome.legacyOpen() or DyomReplay.playing then return end
    if editor.testing or layout.blocked() or dyomCameraBusy() or editor.tool then return say("Finish the current tool or mission first.") end
    if not editor.panelsReady() then return end
    local rows=DyomDrafts.list()
    if #rows==0 then return say("No local drafts available.") end
    local row=rows[tonumber(arg)]
    if not row then
        say("Use /dyomdraft 1 to restore the newest draft as a copy.")
        for i=1,math.min(5,#rows) do say(i.."  "..rows[i].mission.name.."  (#"..rows[i].seq..")") end
        return
    end
    if not editor.guard("draft"..row.seq) then return end
    row.mission.packageFolder=nil
    startNewMission(row.mission)
    say("Draft restored as a copy. Choose a new name before saving. External files are separate.")
end)

local function buildList()
    local W, H = 440, 281
    listGui.window = guiCreateWindow((sw - W) / 2, (sh - H) / 2, W, H, "Saved missions", false)
    DyomLayout.styleWindow(listGui.window)
    local w = listGui.window
    guiCreateLabel(10,32,55,22,"Search",false,w)
    local search = guiCreateEdit(65,28,365,25,"",false,w)
    listGui.grid = guiCreateGridList(10, 59, 420, 173, false, w)
    guiGridListSetSortingEnabled(listGui.grid,false)
    guiGridListAddColumn(listGui.grid, "Name", 0.5)
    guiGridListAddColumn(listGui.grid, "Author", 0.3)
    guiGridListAddColumn(listGui.grid, "Obj.", 0.15)

    local function current()
        local i = selectedIndex(listGui.grid)
        return i and missionRows[i]
    end
    local function closeList()
        guiSetVisible(listGui.window, false)
        restoreEditorCursor()
    end
    listGui.close = closeList

    button(w, "Play", 10, 242, 63, function()
        local m = current(); if not m then return end
        closeList()
        triggerServerEvent("dyom:playSaved", resourceRoot, m.key)
    end)
    button(w, "Edit", 144, 242, 61, function()
        local m = current(); if not m then return end
        if not editor.guard("load"..m.key) then return end
        triggerServerEvent("dyom:load", resourceRoot, m.key)
        closeList()
    end)
    local pending,confirm
    confirm = button(w,"Delete",210,242,87,function()
        local m = current()
        if not m then return end
        if pending ~= m.key then
            pending = m.key
            guiSetText(confirm,"Confirm delete")
            return
        end
        pending = nil
        guiSetText(confirm,"Delete")
        triggerServerEvent("dyom:delete",resourceRoot,m.key)
    end)
    addEventHandler("onClientGUIClick",listGui.grid,function()
        pending = nil
        guiSetText(confirm,"Delete")
    end,false)
    function listGui.filter(previous)
        local query = guiGetText(search):lower()
        pending = nil
        guiSetText(confirm,"Delete")
        guiGridListClear(listGui.grid)
        missionRows = {}
        local selected
        for _,m in ipairs(listGui.all or {}) do
            local text = (m.name or "").." "..(m.author or "")
            if text:lower():find(query,1,true) then
                table.insert(missionRows,m)
                addRow(listGui.grid,m.name,m.author,m.count)
                if previous and previous.key == m.key then selected = #missionRows end
            end
        end
        if selected then guiGridListSetSelectedItem(listGui.grid,selected-1,1) end
    end
    addEventHandler("onClientGUIChanged",search,function() listGui.filter(current()) end,false)
    button(w, "New", 78, 242, 61, function()
        if not editor.guard("new") then return end
        closeList()
        startNewMission()
    end)
    button(w,"Refresh",302,242,62,function()
        pending = nil
        guiSetText(confirm,"Delete")
        triggerServerEvent("dyom:requestList",resourceRoot,true)
    end)
    button(w, "Close", 369, 242, 61, closeList)
    guiSetVisible(w, false)
end

addEventHandler("onClientGUIClick", resourceRoot, function(btn)
    if invitePrompt or P.isOpen() or DyomPicker.isOpen() or PackageEditor.isOpen() or layout.rowMenuOpen() or (btn ~= "left" and btn ~= "right") or dyomInspectorOpen() then return end
    if isElement(listGui.window) and guiGetVisible(listGui.window)
        and getElementParent(source) ~= listGui.window then return end
    local fn = btn == "right" and reverseClicks[source] or (btn == "left" and clicks[source])
    if fn and btn == "right" then dyomEditorClick() end
    if fn then fn() end
end)

-------------------------------------------------------------------------------
-- Server events
-------------------------------------------------------------------------------
addEvent("dyom:list", true)
addEventHandler("dyom:list", resourceRoot, function(list)
    if layout.classic and editor.active and not editor.testing and DyomClassicMenu then
        -- the classic menu shows saved missions as its "Dyom Files" page
        return DyomClassicMenu.showFiles(list)
    end
    if not listGui.window then buildList() end
    local oldMission = missionRows[selectedIndex(listGui.grid) or 0]
    listGui.all = list
    listGui.filter(oldMission)
    guiSetVisible(listGui.window, true)
    guiBringToFront(listGui.window)
    showCursor(true)
end)

addEvent("dyom:invitePrompt",true)
addEventHandler("dyom:invitePrompt",resourceRoot,function(id,hostName,missionName,timeoutMs,design)
    if DyomReplay.playing then DyomReplay.stop() end
    local receivedAt = getTickCount()
    closeInvitePrompt()
    if DyomHome.offerCoop(id,hostName,missionName,timeoutMs,design) then return end
    local width,height = 400,158
    local window = guiCreateWindow((sw-width)/2,(sh-height)/2,width,height,design and "Design together" or "Zaproszenie do misji co-op",false)
    invitePrompt = {id=id,window=window,restoreCursor=isCursorShowing()}
    guiWindowSetMovable(window,false)
    DyomLayout.styleWindow(window)
    guiSetProperty(window,"AlwaysOnTop","True")

    local text = ("%s zaprosił cię do misji pod nazwą „%s”."):format(hostName:gsub("#%x%x%x%x%x%x",""),missionName)
    if design then text=hostName:gsub("#%x%x%x%x%x%x","").." zaprasza do wspólnej edycji misji." end
    local label = guiCreateLabel(16,28,width-32,54,text,false,window)
    guiLabelSetHorizontalAlign(label,"center",true)
    guiLabelSetVerticalAlign(label,"center")

    local countdown = guiCreateLabel(16,82,width-32,20,"",false,window)
    guiLabelSetHorizontalAlign(countdown,"center")
    local function updateCountdown()
        local elapsed = (getTickCount()-receivedAt) % 4294967296
        local secondsLeft = math.max(0,math.ceil((timeoutMs-elapsed)/1000))
        guiSetText(countdown,("Czas na odpowiedź: %d s"):format(secondsLeft))
    end
    updateCountdown()
    invitePrompt.countdownTimer = setTimer(updateCountdown,200,0)

    local accept = guiCreateButton(16,114,178,28,"Zaakceptuj",false,window)
    local decline = guiCreateButton(206,114,178,28,"Odrzuć",false,window)
    addEventHandler("onClientGUIClick",accept,function(button)
        if button~="left" then return end
        if design and editor.active and (not DyomEditorApi.shared.free() or not editor.guard("join design")) then return end
        triggerServerEvent("dyom:answerInvite",resourceRoot,id,true)
    end,false)
    addEventHandler("onClientGUIClick",decline,function(button)
        if button == "left" then triggerServerEvent("dyom:answerInvite",resourceRoot,id,false) end
    end,false)

    guiBringToFront(window)
    setCursor(true)
end)

addEvent("dyom:closeInvitePrompt",true)
addEventHandler("dyom:closeInvitePrompt",resourceRoot,function(id)
    DyomHome.closeOffer(id)
    if invitePrompt and invitePrompt.id == id then closeInvitePrompt() end
end)

addEvent("dyom:missionPackageSaved",true)
addEventHandler("dyom:missionPackageSaved",resourceRoot,function(key,folder,request)
    if key and request and not DyomDrafts.acknowledge(request) then return end
    -- Deleting the current mission also sends this event with a false key.
    if key then dyomPlayEffect("missionSaved") end
    PackageEditor.setMission(key,folder)
end)

addEvent("dyom:missionData", true)
addEventHandler("dyom:missionData", resourceRoot, function(m,key)
    PackageEditor.setMission(key,m.packageFolder)
    m.peds,m.vehicles,m.pickups,m.objectives = m.peds or {},m.vehicles or {},m.pickups or {},m.objectives or {}
    editor.tool,editor.placement,editor.entityMove = nil,nil,nil
    P.close()
    dyomCloseInspector()
    M = m
    clipboard = nil
    layout.resetRightLists()
    if not gui.window then buildGui() end
    applyMissionToGui()
    editor.resetHistory()
    if not editor.active then executeCommandHandler("dyom") end
    say("Loaded '" .. tostring(m.name) .. "'.")
end)

function editor.loadModels()
    if not editor.active or editor.testing then return end
    DyomMissionModels.prepareEditor(M,function()
        if not editor.active or editor.testing then return end
        updatePlayerPortrait()
        rebuildPreview()
    end)
end
addEventHandler("dyom:visualsChanged",resourceRoot,function(reason)
    if reason then return end
    if gui.vehiclePanel then gui.vehiclePanel.refreshTrunk() end
    if gui.refreshPickupChoices then gui.refreshPickupChoices() end
    if gui.pWeapon then
        local pl=M.player
        combos[gui.pWeapon],gui.weaponVariants=DyomWeaponVariants.menu(gui.pWeapon,pl.weapon or 0,pl.customWeapon,0)
    end
    if gui.actorPanel then
        local panel=gui.actorPanel
        panel.refreshWeapons(panel.value("weapon"),panel.customWeapon)
    end
    editor.loadModels()
end)

addEvent("dyom:started",true)
addEventHandler("dyom:started",resourceRoot,function()
    editor.testing = true
    PackageEditor.close()
    P.close(false)
    if editor.entityMove then editor.tool,editor.entityMove = nil,nil end
    dyomCloseInspector()
    if isElement(gui.window) then layout.setVisible(false) end
    if isElement(listGui.window) then guiSetVisible(listGui.window,false) end
    showCursor(false)
    clearPreview()
end)

addEvent("dyom:ended", true)
addEventHandler("dyom:ended", resourceRoot, function()
    editor.testing = false
    editor.loadModels()
    if editor.active then
        layout.setVisible(true)
        showCursor(true)
        refresh()
        editor.previewEnvironment()
    end
end,true,"low") -- Run after the mission HUD restores the original environment.

-------------------------------------------------------------------------------
-- Commands / keys
-------------------------------------------------------------------------------
addCommandHandler("dyompreviews", function()
    local routes = 0
    for _ in pairs(waypointRoutes) do routes = routes+1 end
    local synced,tracked,enabled,live = 0,0,false,false
    if dyomCarrecPreviewStats then synced,tracked,enabled,live = dyomCarrecPreviewStats() end
    outputChatBox(("[DYOM] editor active=%s testing=%s cameraBusy=%s cutscene=%s interior=%s"):format(
        tostring(editor.active),tostring(editor.testing),tostring(dyomCameraBusy()),
        tostring(dyomCutsceneActive),tostring(getElementInterior(localPlayer))),120,220,255)
    outputChatBox(("[DYOM] actor/vehicle waypoint routes=%d, carrec previews=%d, mission vehicles=%d, enabled=%s, live vehicle=%s, guides=%s"):format(
        routes,synced,tracked,tostring(enabled),tostring(live),tostring(showWaypointGuides)),120,220,255)
    if editor.active and not editor.testing then rebuildPreview(); outputChatBox("[DYOM] previews rebuilt.",120,220,255) end
end)

function editor.toggle(confirmed)
    if not DyomHome.loggedIn() or DyomHome.reviewing() or DyomHome.legacyOpen() or DyomReplay.playing then return end
    if PackageEditor.isOpen() then return PackageEditor.close() end
    if P.isOpen() then return P.close() end
    if dyomVehicleWorkshopOpen() then return end
    if editor.entityMove then return finishEntityMove() end
    if editor.testing then return say("Use /exitmission to return to the editor.") end
    if dyomCameraBusy() then return say("Finish or cancel the camera session first (Enter / Backspace).") end
    if editor.active and dyomInspectorOpen() then return say("Finish editing the current details first.") end
    if not gui.window then
        buildGui()
        editor.resetHistory()
        if #DyomDrafts.list()>0 then say("Local drafts available. Type /dyomdraft to list them.") end
    end
    if editor.active and not editor.guard("close",confirmed) then return end
    if not editor.active then DyomHome.leave() end
    if editor.active and DyomTools then DyomTools.reset() end
    editor.active = not editor.active
    if editor.active and editor.private then triggerServerEvent("dyom:world",resourceRoot,true) end
    triggerServerEvent("dyom:editor", resourceRoot, editor.active)
    if editor.active then
        editor.testing = false
        editor.syncMissionModes()
        editor.previewEnvironment()
        layout.setVisible(true)
        showCursor(true)
        rebuildPreview()
        editor.loadModels()
        dyomPlayEffect("openEditor")
        say("Editor ON. " .. keys.menuKey:upper() .. " toggles the menu. " .. DyomEditorApi.toolsKey():upper() .. " opens Developer Tools.")
    else
        dyomCloseInspector()
        editor.tool,editor.placement = nil,nil
        layout.setVisible(false)
        showCursor(isElement(listGui.window) and guiGetVisible(listGui.window) or false)
        clearPreview()
        DyomMissionModels.release()
        DyomSnow.preview(nil)
        DyomEnvironment.restore()
        say("Editor OFF.")
    end
end
addCommandHandler("dyom", function() editor.toggle() end)

local function toggleEditorWithKey()
    if editor.testing or DyomHome.submenuOpen() or isMTAWindowActive() or guiGetInputEnabled()
        or layout.blocked() or dyomCutsceneActive or dyomCameraBusy()
        or dyomObjectEditorBusy() or dyomCarrecBusy()
        or getKeyState("lctrl") or getKeyState("rctrl") or getKeyState("lalt") or getKeyState("ralt") then return end
    editor.toggle()
end

bindKey("f7","down",toggleEditorWithKey)

addCommandHandler("missions", function()
    if DyomHome.inMenu() then return DyomHome.showLibrary("missions") end
    if not DyomHome.loggedIn() or DyomHome.legacyOpen() or DyomReplay.playing then return end
    if P.isOpen() or dyomVehicleWorkshopOpen() or editor.entityMove then return end
    if not editor.panelsReady() then return end
    triggerServerEvent("dyom:requestList", resourceRoot)
end)

addCommandHandler("exitmission", function()
    triggerServerEvent("dyom:stop", resourceRoot)
end)

addEventHandler("onClientKey",root,function(key,down)
    if key ~= "s" or not down or isMTAWindowActive() or getKeyState("ralt") then return end
    if (getKeyState("lctrl") or getKeyState("rctrl")) and saveMission() then cancelEvent() end
end)

local function finishPlacement()
    editor.tool,editor.placement,editor.placementAnchor = nil,nil,nil
    editor.patrolRow,editor.patrolField = nil,nil
    clearPlacementPreview()
    showEditor()
end

local function toggleEditorMenu()
    if DyomHome.reviewing() or DyomHome.legacyOpen() then return end
    if DyomTools and DyomTools.isOpen() then DyomTools.close(false) end
    if P.isOpen() or DyomPicker.isOpen() or isMTAWindowActive() or guiGetInputEnabled() then return end
    if not editor.active or editor.testing or dyomVehicleWorkshopOpen() or (dyomCameraBusy() and not dyomFreeCamActive()) then return end
    if editor.entityMove then return finishEntityMove() end
    if dyomInspectorOpen() then dyomCloseInspector(); return end
    if isElement(listGui.window) and guiGetVisible(listGui.window) then return end
    local show = not guiGetVisible(gui.window)
    if show and editor.tool == "patrolWaypoints" then
        return finishWaypoints()
    end
    if show and mousePlacement[editor.tool] then
        return finishPlacement()
    end
    layout.setVisible(show)
    showCursor(show)
end

local reservedMenuKeys = {
    escape=true, f7=true, f8=true, f11=true, enter=true, num_enter=true, tab=true,
    backspace=true, space=true, x=true, delete=true, ["2"]=true,
    b=true, v=true, z=true, y=true, home=true, ["end"]=true, f=true, g=true, r=true, w=true, a=true, s=true, d=true, e=true, q=true, c=true,
    arrow_u=true, arrow_d=true, arrow_l=true, arrow_r=true, pgup=true, pgdn=true,
    ["["]=true, ["]"]=true, ["-"]=true, ["="]=true, num_sub=true, num_add=true,
    lctrl=true, rctrl=true, lalt=true, ralt=true, lshift=true, rshift=true,
}

-- All six actions share the same conflict checks and private settings file.
do
    local actions={
        menuKey=toggleEditorMenu,
        toolsKey=function() if DyomTools then DyomTools.toggle() end end,
        homeKey=function() if DyomHome then DyomHome.returnToMenu() end end,
        testKey=function() if editor.active and not editor.testing then testMission() end end,
        exitKey=function() if editor.testing then executeCommandHandler("exitmission") end end,
        passKey=function(key) DyomFailsafe.press(key) end
    }
    -- MTA sends "F1" etc. to callbacks, while preferences use lowercase.
    local function allowed(key)
        return type(key)=="string" and key~="" and not reservedMenuKeys[key] and not key:match("^mouse")
    end
    local function handler(action)
        return function(key)
            if isMTAWindowActive() or isChatBoxInputActive() or guiGetInputEnabled()
                or (dyomInputUses and dyomInputUses(key:lower())) then return end
            action(key)
        end
    end
    local callbacks={}
    for id,action in pairs(actions) do callbacks[id]=handler(action) end

    -- Restore as a set so two bindings can exchange their factory defaults.
    local function restore()
        local saved,used={},{}
        -- the player's own keys first: a shortcut added later must not take one of them
        local own={}
        for id in pairs(keys) do own[id]=getPreference(id) end
        local taken={}
        for id,key in pairs(own) do
            if key then taken[key:lower()]=true else own[id]=nil end
        end
        for id,default in pairs(keys) do
            local key=(own[id] or default):lower()
            if not own[id] and id=="passKey" and taken[key] then
                for _,other in ipairs({"f5","f10","insert","j","k","l"}) do if not taken[other] then key=other; break end end
            end
            -- Migrate an old shortcut on 2 without dropping the other bindings.
            if (key~="2" and not allowed(key)) or used[key] then return false end
            saved[id],used[key]=key,id
        end
        local displaced=used["2"]
        if displaced then
            local replacement=keys[displaced]
            while used[replacement] do replacement=keys[used[replacement]] end
            saved[displaced]=replacement
        end
        local bound={}
        for id,key in pairs(saved) do
            if bindKey(key,"down",callbacks[id])==false then
                for other,old in pairs(bound) do unbindKey(old,"down",callbacks[other]) end
                return false
            end
            bound[id]=key
        end
        if displaced then savePreference(displaced,saved[displaced]) end
        keys=saved
        return true
    end
    if not restore() then
        for id,key in pairs(keys) do bindKey(key,"down",callbacks[id]) end
    end

    function editor.setShortcut(id,key)
        if type(key)=="string" then key=key:lower() end
        if not callbacks[id] or not allowed(key) then return false end
        if key~=keys[id] then
            for _,used in pairs(keys) do if key==used then return false end end
            if not bindKey(key,"down",callbacks[id]) then return false end
            unbindKey(keys[id],"down",callbacks[id])
            keys[id]=key
        end
        return true,savePreference(id,key)
    end
end
addCommandHandler("dyomexitkey",function(_,key)
    local ok,saved=editor.setShortcut("exitKey",key)
    if not ok then return say("Usage: /dyomexitkey <key>. Choose an unused key.") end
    say("Mission exit key: "..keys.exitKey:upper()..(saved and "" or " (not saved)"))
end)
bindKey("2","down",function()
    if DyomTools then DyomTools.toggleFly() end
end)

bindKey("backspace","down",function()
    if not editor.active or editor.testing or dyomCameraBusy() or editor.tool ~= "patrolWaypoints"
        or guiGetVisible(gui.window) or not editor.patrolRow then return end
    local row = editor.patrolRow
    local key = editor.patrolField
    local points = D.waypoints(row[key] or "")
    if not points or #points == 0 then return end
    table.remove(points)
    local entries = {}
    for _, point in ipairs(points) do entries[#entries+1] = ("%.2f,%.2f,%.2f"):format(unpack(point)) end
    row[key] = table.concat(entries,";")
    refresh()
end)
local function toggleEditorCursor()
    if layout.classic and DyomClassicMenu and editor.active and not editor.testing and DyomClassicMenu.isOpen() then
        return DyomClassicMenu.toggleMouse()
    end
    if not editor.active or editor.testing or dyomCameraBusy() or dyomInspectorOpen()
        or not isElement(gui.window) or not guiGetVisible(gui.window)
        or (isElement(listGui.window) and guiGetVisible(listGui.window)) then return end
    local cursor = not isCursorShowing()
    showCursor(cursor)
    say(cursor and "Cursor enabled. Press 1 to move." or "Movement enabled. Press 1 to use the editor cursor.")
end

-- MTA exposes GTA bindings by control name. Check on press so changes in
-- Settings and custom DYOM shortcuts take precedence without a restart.
do
    local controls = {
        "fire","next_weapon","previous_weapon","forwards","backwards","left","right",
        "zoom_in","zoom_out","enter_exit","change_camera","jump","sprint","look_behind",
        "crouch","action","walk","vehicle_fire","vehicle_secondary_fire","vehicle_left",
        "vehicle_right","steer_forward","steer_back","accelerate","brake_reverse",
        "radio_next","radio_previous","radio_user_track_skip","horn","sub_mission",
        "handbrake","vehicle_look_left","vehicle_look_right","vehicle_look_behind",
        "vehicle_mouse_look","special_control_left","special_control_right",
        "special_control_down","special_control_up","aim_weapon","conversation_yes",
        "conversation_no","group_control_forwards","group_control_back",
    }
    local function tryCursorShortcut(key)
        if not editor.active or editor.testing or isMTAWindowActive()
            or isChatBoxInputActive() or guiGetInputEnabled() then return end
        for _,used in pairs(keys) do if used==key then return end end
        if next(getCommandsBoundToKey(key)) then return end
        for _,fn in pairs(getFunctionsBoundToKey(key)) do
            if fn~=tryCursorShortcut then return end
        end
        for _,control in ipairs(controls) do
            local bound = getBoundKeys(control)
            if bound and bound[key] then return end
        end
        toggleEditorCursor()
    end
    bindKey("1","down",tryCursorShortcut)
end

-- open the settings of something in the world: beside the author, under the crosshair or under the mouse
local function openElement(group,index)
    local page = groupPages[group]
    if not guiGetVisible(gui.window) then showEditor() end
    if not editor.panelsReady() or layout.selectPage(page)==false then return end
    layout.clearSearch(page)
    if layout.selectRows(page,{index},index,true)==false then return end
    editRow(group,index)
end
addEventHandler("onClientKey",root,function(key,down)
    if key ~= "e" or not down then return end
    -- at a doorway E goes through it
    local found = nearbyElement() or DyomWorldPick and not (dyomAtDoorway and dyomAtDoorway()) and DyomWorldPick.aimed()
    if not found then return end
    cancelEvent()
    openElement(found.group,found.index)
end,true,"high")
-- what client/editor_pick.lua needs to point at things
DyomPickHost = {
    ready=function()
        return editor.active and not editor.testing and not editor.tool and not dyomCameraBusy() and not layout.blocked()
            and not guiGetInputEnabled() and not (DyomTools and DyomTools.cleanView and DyomTools.cleanView())
    end,
    menu=function()
        if not isElement(gui.window) or not guiGetVisible(gui.window) then return not nearbyElement() and "closed" or nil end
        return (not layout.classic or DyomClassicMenu.isOpen()) and "open" or nil
    end,
    listMenu=layout.rowMenuOpen,
    covers=function(x,y)
        if layout.classic then return DyomClassicMenu.underMouse() end
        return layout.covers(x,y,0,0)
    end,
    visit=function(visit)
        for _,group in ipairs({"peds","vehicles","pickups"}) do
            for index,element in pairs(previewElements[group]) do visit(group,index,element) end
        end
        DyomObjectsEditor.visitPreviews(visit)
    end,
    name=function(group,index) return W.labels[group].." "..W.targetLabel(group,index,missionRowsByGroup()[group][index] or {}) end,
    open=openElement,
    add=function(group,index)
        local page = groupPages[group]
        if not editor.panelsReady() or layout.selectPage(page)==false then return end
        layout.clearSearch(page)
        local ids,had = {},false
        for _,id in ipairs(layout.rowSelection(page)) do
            if id==index then had=true else ids[#ids+1]=id end
        end
        if not had then ids[#ids+1]=index end
        layout.selectRows(page,ids,ids[#ids],true)
    end,
}

local focusedEditorField
bindKey("delete","down",function()
    if not editor.active or editor.testing or layout.classic or isElement(focusedEditorField) or not isElement(gui.window)
        or editor.entityMove or dyomCameraBusy() or layout.blocked() or isMTAWindowActive() or guiGetInputEnabled() then return end
    if guiGetVisible(gui.window) then
        if layout.rowMenuOpen() then return end
        local page = layout.selectedPage()
        local group = rowGroups[page]
        if group then removeRows(group,affectedRows(page,layout.hoveredRow())) end
    else
        local nearby = nearbyElement()
        if nearby then removeRows(nearby.group,{nearby.index}) end
    end
end)

addEventHandler("onClientGUIFocus",resourceRoot,function()
    local kind = getElementType(source)
    if kind == "gui-edit" or kind == "gui-memo" then focusedEditorField = source end
end)
addEventHandler("onClientGUIBlur",resourceRoot,function()
    if source == focusedEditorField then focusedEditorField = nil end
end)

addEventHandler("onClientKey",root,function(key,down)
    if not down or not editor.active or editor.testing or not isElement(gui.window) or not guiGetVisible(gui.window)
        or layout.blocked() or dyomCameraBusy() or isMTAWindowActive() or not isCursorShowing() then return end
    if layout.classic then return end
    local page = layout.selectedPage()
    local group,hover = rowGroups[page],layout.hoveredRow()
    if key == "escape" then
        if layout.rowMenuOpen() then layout.closeRowMenu(); cancelEvent()
        elseif not isElement(focusedEditorField) and #layout.rowSelection(page)>0 then
            layout.selectRows(page,{})
            cancelEvent()
        end
        return
    end
    if isElement(focusedEditorField) or guiGetInputEnabled() or getKeyState("ralt") then return end
    if getKeyState("lctrl") or getKeyState("rctrl") then
        if (key == "z" or key == "y") and not layout.rowMenuOpen() then
            history(key == "z")
            cancelEvent()
        elseif key == "v" and group and not layout.rowMenuOpen() then
            local anchor = layout.pasteAnchor()
            if anchor then pasteRows(group,anchor); cancelEvent() end
        elseif hover and not layout.rowMenuOpen() then
            if key == "c" or key == "x" then copyRows(group,affectedRows(page,hover),key=="x")
            elseif key == "a" then
                layout.selectAllVisible(page,hover)
            else return end
            cancelEvent()
        end
    elseif hover and not layout.rowMenuOpen()
        and (key=="home" or key=="end" or key=="arrow_u" or key=="arrow_d") then
        if layout.moveRowSelection(key) then dyomEditorClick(); cancelEvent() end
    end
end,true,"high")
addEventHandler("onClientKey",root,function(key,down)
    if not down or not editor.active or editor.testing or not mousePlacement[editor.tool]
        or guiGetVisible(gui.window) or dyomCameraBusy() or isCursorShowing() or isMTAWindowActive() then return end
    if editor.entityMove and editor.entityMove.releaseKey then return end
    local action = layout.classic and DyomClassicPlacement.key(key)
    if action then
        cancelEvent()
        if action == "confirm" and isElement(placementVehicle) then
            placeObject()
            local move = editor.entityMove
            if move then
                if move.releaseKey then move.releaseKey = key end
            elseif editor.tool and editor.tool ~= "patrolWaypoints" and not (getKeyState("lshift") or getKeyState("rshift")) then
                finishPlacement()       -- one at a time, and back to the menu
            end
        elseif action == "cancel" then
            if editor.entityMove then editor.entityMove.releaseKey = key
            elseif editor.tool == "patrolWaypoints" then finishWaypoints()
            else finishPlacement() end
        end
        return
    end
    if key == "mouse2" then
        if editor.entityMove then
            editor.entityMove.releaseKey="mouse2"
            cancelEvent()
            return
        end
        if editor.tool=="patrolWaypoints" then
            finishWaypoints()
            cancelEvent()
            return
        end
        finishPlacement()
        cancelEvent()
    elseif key == "mouse1" then
        if isElement(placementVehicle) then placeObject(); cancelEvent() end
    elseif not groundPlacement(editor.tool)
        and (key == "mouse_wheel_up" or key == "mouse_wheel_down") and isElement(placementVehicle) then
        placementRotation = (placementRotation + (key == "mouse_wheel_up" and 5 or -5)) % 360
        setElementRotation(placementVehicle,0,0,placementRotation,"default",getElementType(placementVehicle) == "ped")
        cancelEvent()
    end
end)

local previousInput = guiGetInputMode()
guiSetInputMode("no_binds_when_editing")

addEventHandler("onClientResourceStop", resourceRoot, function()
    DyomView.stop()
    editor.autosave()
    closeInvitePrompt()
    clearPlacementPreview()
    guiSetInputMode(previousInput)
    if editor.active or (isElement(listGui.window) and guiGetVisible(listGui.window)) then showCursor(false) end
end)

addEventHandler("onClientResourceStart",resourceRoot,function()
    DyomSounds.start(getPreference,savePreference)
    DyomView.start(getPreference,savePreference,say)
end)

-- "modern" (the editor window, default) or "classic" (the keyboard menu of the original DYOM, client/classic_menu.lua)
local function setInterfaceStyle(style)
    if style=="classic" and not DyomClassicMenu then return false end
    layout.setClassic(style=="classic")
    if DyomClassicMenu then DyomClassicMenu.reset() end
    return true
end

-- Bridge for the classic DYOM menu (client/classic_menu.lua)
-------------------------------------------------------------------------------
local function ready()
    return editor.panelsReady()
end
local function selectRow(group,index)
    local page = groupPages[group]
    if not page then return end
    if index then layout.clearSearch(page) end
    layout.selectRows(page,index and {index} or {},index,true)
end
local function selectedRow(group)
    local page = groupPages[group]
    local ids = page and layout.rowSelection(page) or {}
    local index = ids[#ids]
    if index and missionRowsByGroup()[group][index] then return index end
end

DyomEditorApi = {
    reviewOverlay = function(open)
        if not editor.active or editor.testing then return end
        layout.setVisible(not open)
        if not open then showCursor(true) end
    end,
    returnHome = function(confirmed)
        if DyomHome.legacyOpen() then DyomHome.closeLegacy() end
        if DyomEditorApi.listOpen() then listGui.close() end
        if not editor.active then return end
        if confirmed then editor.toggle(true) else toggleEditorWithKey() end
    end,
    resetAccount = function()
        if isElement(listGui.window) then guiSetVisible(listGui.window,false) end
        if gui.window then
            PackageEditor.setMission()
            M,clipboard=newMission(),nil
            layout.resetRightLists()
            applyMissionToGui()
            editor.resetHistory()
        end
    end,
    refreshDimension = function()
        if editor.active and not editor.testing then
            rebuildPreview()
            DyomObjectsEditor.refreshPreviews()
        end
    end,
    openPage = function(id)
        if not editor.active then executeCommandHandler("dyom") end
        if not editor.active then return end
        if layout.classic then DyomClassicMenu.openPage(id)
        elseif layout[id] then layout.selectPage(layout[id]) end
    end,
    mission = function() return M end,
    rows = function(group) return missionRowsByGroup()[group] or {} end,
    active = function() return editor.active end,
    testing = function() return editor.testing end,
    placing = function() return editor.tool ~= nil or editor.entityMove ~= nil end,
    promptOpen = function() return invitePrompt ~= nil end,
    listOpen = function() return isElement(listGui.window) and guiGetVisible(listGui.window) end,
    say = say,
    describe = describe,
    categories = objectiveCategories,
    weaponName = weaponName,
    menuKey = function() return keys.menuKey end,
    previewElement = function(group,index)
        if group == "objects" then return nil end
        local element = previewElements[group] and previewElements[group][index]
        if group == "peds" and not isElement(element) then element = previewActors[index] end
        return isElement(element) and element or nil
    end,
    page = function(key)
        local page = layout[key]
        if page and layout.selectedPage() ~= page then layout.selectPage(page) end
    end,
    selected = selectedRow,
    select = selectRow,
    -- mission settings and the player: changes go to M and back into the editor controls
    setMission = function(changes,player)
        if not ready() or not editor.free("settings") then return end
        syncMeta()
        for key,value in pairs(changes or {}) do M[key] = value end
        for key,value in pairs(player or {}) do M.player[key] = value end
        if player and player.weapon then M.player.customWeapon=player.customWeapon or nil end
        if M.player.equippedWeapon ~= nil then M.player.equippedWeapon = D.initialEquipped(M.player) end
        applyMissionToGui()
    end,
    -- file links of the edited mission (client/mission_links.lua): reads them, or replaces them
    links = function(list)
        if list then M.links=list; record() end
        return M.links or {}
    end,
    setSkin = function(skin,customModel)
        if not validPlayerSkins[skin] or not editor.free("player") then return end
        M.player.skin,M.player.customModel = skin,customModel
        gui.playerPanel.load()
        refresh()
    end,
    cycleEquipped = function(direction) updatePlayerPortrait(direction) end,
    playerOptions = function()
        if not editor.free("player") then return end
        syncMeta()
        local fields = {}
        for _,field in ipairs(D.player) do
            if M.player.skin==0 or (field.key~="clothes" and field.key~="fat" and field.key~="muscle") then
                fields[#fields+1] = field
            end
        end
        dyomOpenInspector("Player options",fields,M.player,function(values)
            for key,value in pairs(values) do M.player[key] = value end
            guiSetText(gui.minute,tostring(M.player.minute or 0))
            gui.playerPanel.load()
            refresh()
        end)
    end,
    equipment = function()
        if not editor.free("player") then return end
        syncMeta()
        dyomOpenEquipment(M.player,function(values)
            M.player.armour,M.player.weapons = values.armour,values.weapons
            M.player.equipmentVariants=values.equipmentVariants
            if M.player.equippedWeapon~=nil then M.player.equippedWeapon=D.initialEquipped(M.player) end
            gui.syncArmour(values.armour)
            refresh()
        end)
    end,
    missionAudio = function()
        if not editor.free("settings") then return end
        local draft = {music=M.music or "",musicVolume=M.musicVolume or 60,
            musicMuteFrom=M.musicMuteFrom or 0,musicMuteTo=M.musicMuteTo or 0}
        dyomOpenInspector("Mission audio",{
            {key="music",label="Audio source",default="",length=400,filePicker=true},
            {key="musicVolume",label="Volume (%)",default=60,min=0,max=100},
            {key="musicMuteFrom",label="Mute the music from objective (0 = never)",default=0,min=0,max=100},
            {key="musicMuteTo",label="Resume the music at objective (0 = stay muted)",default=0,min=0,max=100},
        },draft,function(values)
            local url,reason = D.musicUrl(values.music)
            if not url then return false,reason end
            if values.musicMuteTo > 0 and values.musicMuteTo <= values.musicMuteFrom then
                return false,"\"Resume at\" has to be higher than \"Mute from\"."
            end
            DyomMusic.stop()
            M.music,M.musicVolume = url,values.musicVolume
            M.musicMuteFrom,M.musicMuteTo = values.musicMuteFrom,values.musicMuteTo
            record()
        end,nil,function() DyomMusic.stop() end,{label="Preview music",run=function(values)
            local url,reason = D.musicUrl(values.music)
            if not url then return false,reason end
            DyomMusic.preview(url,values.musicVolume)
            return true
        end})
    end,
    -- placing
    setTool = function(id) if ready() then syncMeta(); setTool(id) end end,
    placeActor = function(draft)
        if not ready() then return end
        if #M.peds >= 100 then return say("Actor limit reached.") end
        selectRow("peds",nil)
        if draft.spawn == nil then draft.spawn = defaultSpawn(draft) end
        gui.actorPanel.load(draft)
        gui.actorPanel.actor = nil
        actorSkin = draft.model or actorSkin
        if gui.readActor() then setTool("actor") end
    end,
    placeVehicle = function(row,palette)
        if not ready() then return end
        if #M.vehicles >= 50 then return say("Vehicle limit reached.") end
        setTool("vehicle",{row=row,palette=palette})
    end,
    pickupChoices = function() return gui.pickupChoices or {} end,
    placePickup = function(choice,ammo,spawn)
        if #M.pickups >= 20 then return say("Pick-up limit reached.") end
        gui.setPickupDraft(choice,ammo,spawn)
        setTool("pickup")
    end,
    -- rows
    assignElements = editor.assignElements,
    drivePosition = editor.drivePosition,
    carSequence = editor.vehicleSequence,
    edit = function(group,index)
        if not index then return say("Select a row first.") end
        selectRow(group,index)
        if group == "objectives" then return editObjective(index) end
        if group == "objects" then return DyomObjectsEditor.edit(index) end
        editEntity(group,index,W.labels[group])
    end,
    remove = function(group,index)
        if not index then return say("Select a row first.") end
        return removeRows(group,{index})
    end,
    clone = function(group,index)
        if not index then return say("Select a row first.") end
        selectRow(group,index)
        duplicateRows(group,{index},"Cloned")
    end,
    move = function(group,index)
        if not index then return say("Select a row first.") end
        selectRow(group,index)
        moveRow(group,index)
    end,
    goTo = function(group,index)
        if not index then return say("Select a row first.") end
        goToRow(groupPages[group],index)
    end,
    editSelected = editor.editSelected,
    setStage = function(group,index,key,value)
        if not index then return false,"Select a row first." end
        return setStage(group,{index},key,value)
    end,
    actionQueue = function(index)
        if not editor.free("peds") then return end
        local actor = M.peds[index]
        if not actor then return say("Select an actor first.") end
        openActionQueue(index,actor)
    end,
    -- the player's sequence (Player tab): every step plays at an objective chosen for it
    -- players 2 to 4 at the start of the mission (client/editor_coop.lua)
    coopPlayers = function()
        if not editor.free("player") then return end
        syncMeta()
        if not M.start then return say("Set the starting point of player 1 first.") end
        local start = M.start
        DyomCoopEditor.open({title="Co-op players at the start",text=M.player.coopPlayers,skin=M.player.skin,customModel=M.player.customModel,
            base={x=start.x,y=start.y,z=start.z,rot=start.rot,interior=start.int},
            note="Player 1 is the host. A skin chosen here is worn unless another one is picked in the lobby.",
            placeDefault="beside player 1",skinDefault="chosen in the lobby",
            change=function(text) M.player.coopPlayers = text; refresh() end,
            done=function() end,cancel=nil,
            hide=function() layout.setVisible(false); showCursor(false) end,
            show=function() if editor.active and not editor.testing then showEditor() end end})
    end,
    playerSequence = function(selection)
        if not editor.free("player") then return end
        syncMeta()
        local p = M.player
        if #M.objectives == 0 and #(p.actions or {}) == 0 then
            return say("Add an objective first: each step of the player's sequence plays at an objective.")
        end
        p.actions = p.actions or {}
        local queue = p.actions
        local function reopen(selected) DyomEditorApi.playerSequence(selected) end
        dyomOpenActorActions(0,queue,function(selected,kind)
            local position = selected or #queue+1
            -- a new step plays at the objective placed last
            local step = selected and queue[selected] or {kind=kind,objective=math.max(1,#M.objectives)}
            dyomOpenInspector(("Player – Step %d"):format(position),D.playerActionFields[step.kind],step,function(values)
                if step.kind=="animation" and (values.block=="" or values.anim=="") then
                    return false,"Select an animation block and name."
                end
                if (values.objective or 0)<1 or values.objective>#M.objectives then
                    return false,("Choose an objective from 1 to %d."):format(#M.objectives)
                end
                for key,value in pairs(values) do step[key] = value end
                queue[position] = step
                refresh()
                return true,nil,function() reopen(position) end
            end,nil,function() reopen(selected) end,nil,nil,nil,{skin=function() return DyomMissionModels.id("actors",p.skin or 0,p.customModel) end,
                animation={ped=function() return previewPlayer end,restore=function(ped) dyomPreviewActorAnimation(ped,{}) end}})
        end,function(selected)
            if dyomCameraBusy() then return end
            dyomCloseInspector()
            beginWaypoints(queue[selected],"path","player",function() reopen(selected) end)
        end,refresh,function() dyomCloseInspector() end,selection,
            {title="Player – Sequence",menuTitle="Player",kinds=D.playerActionKinds})
    end,
    actorPatrol = function(index)
        if not editor.free("peds") then return end
        local actor = M.peds[index]
        if not actor then return say("Select an actor first.") end
        if actor.behaviour ~= "PATROL" then return say("Set Behaviour to Patrol first.") end
        beginWaypoints(actor,"patrolPath",actor)
    end,
    actorGlue = function(index)
        if not editor.free("peds") then return end
        selectRow("peds",index)
        gui.actorOptions.glue()
    end,
    -- objectives
    addObjective = function(kind,afterSelected)
        if not ready() or not editor.free("objectives") then return end
        syncMeta()
        if not afterSelected then selectRow("objectives",#M.objectives > 0 and #M.objectives or nil) end
        addObjective(kind)
    end,
    moveObjective = function(index,direction)
        selectRow("objectives",index)
        moveObjective(direction)
    end,
    cutsceneCamera = function(index)
        if not index then return say("Select an objective first.") end
        if not editor.free("objectives") then return end
        setCutsceneCamera(index)
    end,
    previewCutscene = function(index)
        selectRow("objectives",index)
        previewCutscene()
    end,
    objectiveWaypoints = function(index)
        if not editor.free("objectives") then return end
        local row = index and M.objectives[index]
        if row and row.type=="vehicleRoute" and row.routeAction=="drive" then
            local car = M.vehicles[row.target]
            if not car or not D.canDriveRoute(car.model) then return say("Select a supported road vehicle in the objective.") end
            return beginWaypoints(row,"drivePath",car)
        end
        if row and row.type == "race" then return recordRaceCourse(row) end
        if row and row.type == "playerRoute" then
            if row.path and row.path ~= "" and not D.waypoints(row.path) then return say("This route has invalid waypoint data.") end
            return beginWaypoints(row,"path","player")
        end
        if not row or row.type ~= "actorTask" or (row.task ~= "patrol" and row.task ~= "move") then
            return say("Select a Drive route, Player route, Race (records the course) or a Sequence with patrol or move.")
        end
        if row.path and row.path ~= "" and not D.waypoints(row.path) then return say("This Sequence has invalid waypoint data.") end
        beginWaypoints(row,"path",M.peds[row.target])
    end,
    -- mission
    test = function(startAt) testMission(startAt) end,
    save = function() return saveMission() end,
    missions = function() if ready() then triggerServerEvent("dyom:requestList",resourceRoot) end end,
    loadMission = function(key)
        if not editor.guard("load"..key) then return false end
        return triggerServerEvent("dyom:load",resourceRoot,key)
    end,
    playSaved = function(key) triggerServerEvent("dyom:playSaved",resourceRoot,key) end,
    deleteMission = function(key) triggerServerEvent("dyom:delete",resourceRoot,key) end,
    newFromLibrary = function()
        if not ready() or not editor.guard("new") then return false end
        startNewMission()
        return true
    end,
    newMission = function() if ready() and editor.guard("new",true) then startNewMission() end end,
    publish = function()
        if not ready() then return end
        triggerServerEvent("dyom:exportMissionPackage",resourceRoot)
    end,
    missionFiles = function()
        PackageEditor.open(function()
            syncMeta()
            return M
        end)
    end,
    closeEditor = function() executeCommandHandler("dyom") end,
    undo = function() history(true) end,
    redo = function() history(false) end,
    shortcut = function(id) return keys[id] end,
    setShortcut = editor.setShortcut,
    toolsKey = function() return keys.toolsKey end,
    setToolsKey = function(key) return editor.setShortcut("toolsKey",key) end,
    -- editor preferences
    view = DyomView,
    guides = function(value)
        if value ~= nil then
            showWaypointGuides = value and true or false
            for _,route in pairs(waypointRoutes) do
                for _,marker in ipairs(route.markers) do
                    if isElement(marker) then setMarkerColor(marker,70,200,255,showWaypointGuides and 140 or 0) end
                end
            end
            if isElement(gui.waypointGuides) then
                guiCheckBoxSetSelected(gui.waypointGuides,showWaypointGuides)
            end
        end
        return showWaypointGuides
    end,
    -- a world of one's own instead of the one shared with the other designers
    privateWorld = function(value)
        if value ~= nil then
            editor.private = value and true or false
            savePreference("privateWorld",tostring(editor.private))
            if isElement(gui.privateWorld) then guiCheckBoxSetSelected(gui.privateWorld,editor.private) end
            triggerServerEvent("dyom:world",resourceRoot,editor.private)
        end
        return editor.private == true
    end,
    setMenuKey = function(key) return editor.setShortcut("menuKey",key) end,
    textScale = function(percent)
        if not percent then return textPercent((DyomTextScale or 1)*100) end
        local value = textPercent(percent)
        DyomTextScale = value/100
        return value,savePreference("textSize",tostring(value))
    end,
    style = function() return layout.classic and "classic" or "modern" end,
    setStyle = function(style)
        if not setInterfaceStyle(style) then return false end
        return true,savePreference("style",style)
    end,
}

-- what client/design.lua needs of the editor
DyomEditorApi.shared = {
    syncMeta = function() if isElement(gui.window) then syncMeta() end end,
    snapshot = editor.snapshot,
    newMission = function() startNewMission() end,
    resetHistory = editor.restartHistory,
    loadModels = function() editor.loadModels() end,
    menuOpen = function() return isElement(gui.window) and guiGetVisible(gui.window) end,
    -- the mission has new rows (meta: also new settings; renumbered: in more than one list)
    redraw = function(meta,renumbered)
        if renumbered then clipboard = nil end
        if meta then applyMissionToGui() else refresh() end
    end,
    -- the category whose page is open
    section = function()
        if layout.classic then return DyomClassicMenu and DyomClassicMenu.section() end
        local page = layout.selectedPage()
        return rowGroups[page] or (page == layout.player or page == layout.settings) and "mission" or nil
    end,
    pages = function(section)
        if section == "mission" then return {[layout.player]=true,[layout.settings]=true} end
        return section and {[groupPages[section]]=true} or nil
    end,
    fieldsOpen = function()
        local page = layout.selectedPage()
        return not layout.classic and guiGetVisible(gui.window)
            and (page == layout.mission or page == layout.player or page == layout.settings)
    end,
}
do
    local function windows()
        return editor.entityMove ~= nil or dyomInspectorOpen() or dyomObjectEditorBusy() or dyomCameraBusy() or dyomCarrecBusy()
            or dyomVehicleWorkshopOpen() or P.isOpen() or DyomPicker.isOpen() or PackageEditor.isOpen()
            or (DyomAnimationBrowser and DyomAnimationBrowser.isOpen()) or false
    end
    local function dirty()
        return gui.actorPanel and gui.actorPanel.actor and gui.actorPanel.dirty
            or gui.vehiclePanel and gui.vehiclePanel.vehicle and gui.vehiclePanel.dirty
            or gui.pickupForm and gui.pickupForm.dirty or DyomObjectsEditor.dirty() or false
    end
    -- something is being placed, moved or filled in
    DyomEditorApi.shared.busy = function() return editor.tool ~= nil or windows() or dirty() or guiGetInputEnabled() end
    -- other rows can be put into the mission without disturbing anything
    DyomEditorApi.shared.free = function()
        return editor.active and not editor.testing and not windows() and not dirty() and not layout.rowMenuOpen() and not guiGetInputEnabled()
    end
    DyomEditorApi.shared.close = function()
        if PackageEditor.isOpen() then PackageEditor.close() end
        if P.isOpen() then P.close() end
        if dyomInspectorOpen() then dyomCloseInspector() end
        if dyomFreeCamActive() then dyomFreeCamFinish(false) end
        if dyomCarrecBusy() then dyomStopVehicleRecord(true) end
        if editor.tool or editor.entityMove then
            editor.tool,editor.placement,editor.placementAnchor,editor.entityMove = nil,nil,nil,nil
            editor.patrolRow,editor.patrolField,editor.onWaypointsDone = nil,nil,nil
            clearPlacementPreview()
            layout.setVisible(true)
            showCursor(true)
        end
    end
    editor.private = getPreference("privateWorld") == "true"
end

do
    local style = getPreference("style")
    if style == "classic" then setInterfaceStyle("classic") end
end
