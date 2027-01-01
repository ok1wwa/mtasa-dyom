-- Client-side MTA Map-Editor-style Object Placement & Management
-- Self-integrates cleanly into Mission Editor (Paper Dossier & Default MTA GUI):
--   * Adds "Objects" tab on main editor tab bar with catalog, search, model ID, spawn/hide, breakable
--   * Full 3D MTA Map Editor placement/manipulation mode (Free-Fly camera, surface raycast,
--     arrow-key nudge, 3-axis rotation, scaling, ground snap, XYZ gizmo, live HUD)
--   * Adds "Objects" category under Objectives tab (Photograph, Shoot, Destroy, Touch object)
--   * Automatic live sync with editor.lua's M table (Undo/Redo, Save, Test, Load all work seamlessly)

local O = DyomObjects
local P = DyomAssetPreview
local L = DyomLayout
local sw, sh = guiGetScreenSize()

local liveMission = nil
local objects = {}           -- live array of placed object specs
local openObjectInspector, editSelected, moveAttached
local getOriginalItems
local itemPanel
DyomObjectsEditor = {}
local E = DyomObjectsEditor
local routeDraft
local lastEncoded = ""       -- tracks undo/redo/load changes on M.player.mapObjects
local previewObjs = {}       -- [i] = { el = object, blip = blip }
local previewVehicles = {}
local editorOpen = false
local missionTesting = false

-- UI handles
local objectsPage = nil
local placedGrid = nil
-- MTA Map Editor interactive session state
local mapEd = nil

local function say(text)
    outputChatBox("[Object Editor] " .. text, 120, 220, 255)
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function round(v, dec)
    local p = 10 ^ (dec or 2)
    return math.floor(v * p + 0.5) / p
end

local function outlined(text, x1, y1, x2, y2, color, scale, font, ax, ay)
    scale = scale * (DyomTextScale or 1)
    local black = tocolor(0, 0, 0, 255)
    for ox = -1, 1 do
        for oy = -1, 1 do
            if ox ~= 0 or oy ~= 0 then
                dxDrawText(text, x1 + ox, y1 + oy, x2 + ox, y2 + oy, black, scale, font, ax, ay, false, true)
            end
        end
    end
    dxDrawText(text, x1, y1, x2, y2, color, scale, font, ax, ay, false, true)
end

function dyomObjectEditorBusy()
    return mapEd ~= nil
end

-------------------------------------------------------------------------------
-- Preview management (3D objects + map blips in editor mode)
-------------------------------------------------------------------------------
local function clearObjectPreviews()
    for _, entry in pairs(previewObjs) do
        if isElement(entry.arrow) then destroyElement(entry.arrow) end
        if isElement(entry.el) then destroyElement(entry.el) end
        if isElement(entry.blip) then destroyElement(entry.blip) end
    end
    previewObjs = {}
end

local function previewsAllowed()
    return editorOpen and not missionTesting and not (DyomReplay and DyomReplay.playing)
end

local function previewCollisions(el,obj)
    setElementCollisionsEnabled(el,obj.collisions~=false and not (obj.camera or obj.sound or obj.effect))
end

-- The server uses offsets on the vehicle. Stored world coordinates are
-- only the fallback when the object has no vehicle to follow.
local function previewAttachment(entry,obj)
    if not entry or not isElement(entry.el) then return end
    local el,car=entry.el,previewVehicles[obj.car]
    if entry.attached and entry.attached~=car then
        if isElement(entry.attached) then detachElements(el,entry.attached) end
        entry.attached=nil
        setElementPosition(el,obj.x,obj.y,obj.z)
        setElementRotation(el,obj.rx,obj.ry,obj.rz)
        setElementInterior(el,obj.interior)
    end
    if isElement(car) then
        if entry.attached==car then
            setElementAttachedOffsets(el,obj.ax,obj.ay,obj.az,obj.arx,obj.ary,obj.arz)
        elseif attachElements(el,car,obj.ax,obj.ay,obj.az,obj.arx,obj.ary,obj.arz) then
            entry.attached=car
            setElementInterior(el,getElementInterior(car))
        end
    end
    if isElement(entry.blip) then setElementInterior(entry.blip,getElementInterior(el)) end
end

function E.syncVehicles(elements)
    previewVehicles=elements
    for i,entry in pairs(previewObjs) do
        local obj=itemPanel and itemPanel.draftRow(i) or objects[i]
        if obj and (entry.attached or (obj.car or 0)>0) then previewAttachment(entry,obj) end
    end
end

function E.anchor(id)
    local entry=previewObjs[id]
    if entry and isElement(entry.attached) and isElement(entry.el) then
        local x,y,z=getElementPosition(entry.el)
        return {x=x,y=y,z=z,interior=getElementInterior(entry.el)}
    end
    return objects[id]
end

local blipLimit = math.huge
local function previewBlip(obj,el,interior,dimension)
    local blip = createBlip(obj.x, obj.y, obj.z, 0, 2, 255, 165, 60, 255, 2, 65535)
    if blip then
        setElementInterior(blip, interior)
        setElementDimension(blip, dimension)
        if el then attachElements(blip,el) end
    end
    return blip
end

-- The map takes a limited number of blips (client/editor.lua): only the first objects get one.
function E.limitBlips(count)
    if count == blipLimit then return end
    blipLimit = count
    for i,entry in pairs(previewObjs) do
        if i > count then
            if isElement(entry.blip) then destroyElement(entry.blip) end
            entry.blip = nil
        elseif not entry.blip and isElement(entry.el) then
            entry.blip = previewBlip(objects[i],entry.el,getElementInterior(entry.el),getElementDimension(entry.el))
        end
    end
end

local function rebuildObjectPreviews()
    clearObjectPreviews()
    if not previewsAllowed() or (dyomCarrecBusy and dyomCarrecBusy()) then return end
    local dim = getElementDimension(localPlayer)
    local fallbackInt = (liveMission and liveMission.start and liveMission.start.int) or getElementInterior(localPlayer)

    for i, saved in ipairs(objects) do
        -- Skip object currently being grabbed/moved in Map Editor mode
        if not (mapEd and mapEd.editIndex == i) then
            local obj=itemPanel and itemPanel.draftRow(i) or saved
            local intId = (obj.interior and obj.interior >= 0) and obj.interior or fallbackInt
            local el = createObject(obj.model, obj.x, obj.y, obj.z, obj.rx, obj.ry, obj.rz)
            if not el and saved.model~=obj.model then
                el=createObject(saved.model,obj.x,obj.y,obj.z,obj.rx,obj.ry,obj.rz)
            end
            if el then
                setElementInterior(el, intId)
                setElementDimension(el, dim)
                setObjectScale(el, obj.scale or 1.0)
                setElementFrozen(el, true)
                previewCollisions(el,obj)
                setElementDoubleSided(el, obj.doublesided ~= false)
            end
            local blip = i <= blipLimit and previewBlip(obj,el,intId,dim) or nil
            local arrow=obj.arrow and DyomEditorWorkflow.previewArrow("objects",el,obj)
            previewObjs[i] = { el = el, blip = blip, arrow = arrow }
            if (obj.car or 0)>0 then previewAttachment(previewObjs[i],obj) end
        end
    end
end

local function objectColumns(obj)
    local stageStr = (obj.hide and obj.hide > 0) and (("%d-%d"):format(obj.spawn or 0, obj.hide)) or tostring(obj.spawn or 0)
    local brkTag = obj.camera and " [CAM]" or (obj.sound and " [SND]" or obj.effect and " [FX]" or (obj.breakable and " [BRK]" or ""))
    return {[2]=stageStr,[3]=("%s [%d]%s"):format(obj.name or "Object", obj.model, brkTag)}
end

local function fillPlacedList(keepSel)
    if not isElement(placedGrid) then return end
    guiGridListClear(placedGrid)
    for i, obj in ipairs(objects) do
        local row = guiGridListAddRow(placedGrid)
        local columns=objectColumns(obj)
        guiGridListSetItemText(placedGrid, row, 1, tostring(i), false, true)
        guiGridListSetItemText(placedGrid, row, 2, columns[2], false, false)
        guiGridListSetItemText(placedGrid, row, 3, columns[3], false, false)
    end
    if itemPanel then itemPanel.filter(false) end
    if keepSel and objects[keepSel] then L.selectRows(objectsPage,{keepSel},keepSel,true)
    else L.restoreRows(objectsPage) end
end

-- An ID in range can still belong to a vehicle, or to nothing.
function E.modelExists(model)
    local test = createObject(model,0,0,-1000)
    if test then destroyElement(test) end
    return test and true or false
end

-- the catalogue's name, or GTA's own
function E.modelName(model)
    local known = O.CATALOG_BY_MODEL[model]
    return known and known.name or engineGetModelNameFromID and engineGetModelNameFromID(model) or nil
end

function E.modelBreaks(model)
    local known = O.CATALOG_BY_MODEL[model]
    return known and known.breakable == true or false
end

-- Validate and serialize a candidate before publishing any change to the
-- live array, the saved mission field or the undo stack.
local function saveObject(index,raw)
    if type(liveMission) ~= "table" then return false,"No mission is open." end
    local obj = O.normalize(raw)
    if not obj then return false,"Check the object model and position." end
    local saved=objects[index]
    if saved and saved.model~=obj.model then
        -- An in-range ID can still refer to a vehicle or a missing model.
        if not E.modelExists(obj.model) then return false,"Choose a model that can be placed as an object." end
    end
    if obj.car > 0 then
        local car=liveMission.vehicles[obj.car]
        if not O.inStage(car,obj.spawn) then return false,"The vehicle must be available when the object appears." end
        obj.interior=car.interior and car.interior>=0 and car.interior or (liveMission.start and liveMission.start.int) or 0
    end
    if raw.move and raw.move.points and #raw.move.points > 0
        and (not obj.move or #obj.move.points ~= #raw.move.points) then
        return false,"Check the route points and detach the object before giving it a route."
    end
    local draft = {unpack(objects)}
    draft[index] = obj
    local enc,err = O.encode(draft)
    if not enc then return false,err end
    if saved then
        -- Keep the selected row alive so Apply preserves the panel scroll.
        -- Also remove optional fields discarded by normalization (e.g. move).
        for key in pairs(saved) do saved[key]=nil end
        for key,value in pairs(obj) do saved[key]=value end
    else
        objects[index]=obj
    end
    liveMission.player.mapObjects = enc
    lastEncoded = enc
    if E.recordMission then E.recordMission() end
    return true
end

E.refreshPreviews = rebuildObjectPreviews

function E.rows() return objects end
function E.dirty() return itemPanel and itemPanel.dirty or false end

function E.visitPreviews(visit)
    for index,entry in pairs(previewObjs) do visit("objects",index,entry.el) end
end

function E.sync(m)
    liveMission = m
    local raw = m.player.mapObjects or ""
    if raw ~= lastEncoded then
        lastEncoded = raw
        objects = O.decode(raw) or {}
        fillPlacedList()
        rebuildObjectPreviews()
    end
end

function E.commit(m,encoded)
    liveMission = m
    m.player.mapObjects = encoded
    lastEncoded = encoded
    fillPlacedList()
    rebuildObjectPreviews()
end

function E.edit(index)
    if editSelected then editSelected(index) end
end

function E.selectionChanged()
    if itemPanel then itemPanel.show() end
end

local origTriggerServer = triggerServerEvent
triggerServerEvent = function(ev, target, arg1, ...)
    if ev == "dyom:editor" then
        editorOpen = (arg1 == true)
        if not editorOpen then
            if mapEd then dyomCancelObjectEditor() end
            clearObjectPreviews()
        else
            setTimer(rebuildObjectPreviews, 50, 1)
        end
    end
    return origTriggerServer(ev, target, arg1, ...)
end

for _, ev in ipairs({ "dyom:started", "dyom:ended", "dyom:objective" }) do
    addEvent(ev, true)
end

addEventHandler("dyom:started", resourceRoot, function()
    missionTesting = true
    if mapEd then dyomCancelObjectEditor() end
    clearObjectPreviews()
end, true, "high")

addEventHandler("dyom:objective", resourceRoot, function()
    missionTesting = true
    clearObjectPreviews()
end, true, "high")

addEventHandler("dyom:ended", resourceRoot, function()
    missionTesting = false
    if editorOpen then
        setTimer(rebuildObjectPreviews, 80, 1)
    end
end, true, "low")

-------------------------------------------------------------------------------
-- MTA Map-Editor-Style 3D Placement & Manipulation Mode
-------------------------------------------------------------------------------
local savedHud = {}
local HUD_HIDE = { "ammo", "armour", "clock", "health", "money", "weapon", "wanted", "radar" }

local function setMapEdHudHidden(hidden)
    if hidden then
        if DyomView and DyomView.beforeHudSnapshot then DyomView.beforeHudSnapshot() end
        savedHud = {}
        for _, comp in ipairs(HUD_HIDE) do
            savedHud[comp] = isPlayerHudComponentVisible(comp)
            setPlayerHudComponentVisible(comp, false)
        end
        toggleAllControls(false, true, false)
    else
        for comp, vis in pairs(savedHud) do
            setPlayerHudComponentVisible(comp, vis)
        end
        savedHud = {}
        toggleAllControls(true, true, false)
    end
end

-- Project the scaled local bounding box onto world Z. A tilted object
-- may rest on a side, and its origin need not be inside the box.
local function bottomOffset(el)
    local x0,y0,z0,x1,y1,z1 = getElementBoundingBox(el)
    if not z0 then return 0 end
    local sx,sy,sz = getObjectScale(el)
    local m = getElementMatrix(el)
    if not m then return -z0*(sz or 1) end
    local function low(axis,a,b,scale)
        local z = m[axis][3]
        return math.min(z*a,z*b)*(scale or 1)
    end
    return -(low(1,x0,x1,sx)+low(2,y0,y1,sy)+low(3,z0,z1,sz))
end

local function snapObjectToGround(el, x, y, z)
    local offset = bottomOffset(el)
    local hit, hx, hy, hz = processLineOfSight(x, y, z + 3.0, x, y, z - 60.0,
        true, true, false, true, false, false, false, false, el)
    if hit then
        return hx, hy, hz + offset
    end
    local gz = getGroundPosition(x, y, z + 2.0)
    if gz and gz ~= 0 then
        return x, y, gz + offset
    end
    return x, y, z
end

local function updateGhostTransform(s)
    if not s or not isElement(s.ghost) then return end
    setElementPosition(s.ghost, s.obj.x, s.obj.y, s.obj.z)
    setElementRotation(s.ghost, s.obj.rx, s.obj.ry, s.obj.rz)
    setObjectScale(s.ghost, s.obj.scale)
    setElementDoubleSided(s.ghost, s.obj.doublesided ~= false)
end

local function finishMapEditor(saveChanges)
    local s = mapEd
    if not s then return end
    if saveChanges and s.editIndex then
        local ok,err = saveObject(s.editIndex,s.obj)
        if not ok then
            s.confirmKey = nil
            return say(err)
        end
    end
    mapEd = nil

    if isElement(s.ghost) then destroyElement(s.ghost) end
    setElementFrozen(localPlayer, s.wasFrozen)
    setCameraTarget(localPlayer)
    setMapEdHudHidden(false)

    if saveChanges and s.editIndex and objects[s.editIndex] then
        say(("Updated Object ID %d (%s)."):format(s.editIndex, s.obj.name))
    end

    fillPlacedList(s.editIndex or #objects)
    rebuildObjectPreviews()
    if editorOpen and L then
        L.setVisible(true)
        showCursor(true)
        if s.editIndex then
            local w,h = guiGetScreenSize()
            setCursorPosition(math.floor(w/2), math.floor(h/2))
        end
    end
end

function dyomCancelObjectEditor()
    finishMapEditor(false)
end

local function startMapEditor(spec, editIndex, camera)
    if mapEd or (dyomCameraBusy and dyomCameraBusy()) or (dyomCarrecBusy and dyomCarrecBusy()) then
        return say("Finish the current camera or route tool first.")
    end
    if DyomDesign and not DyomDesign.ready("objects") then return end
    local obj = O.normalize(spec)
    if not obj then return say("Invalid object model ID (321–19999).") end

    local dim = getElementDimension(localPlayer)
    local intId = editIndex and obj.interior or getElementInterior(localPlayer)
    obj.interior = intId

    local cx, cy, cz, lx, ly, lz = unpack(camera or {getCameraMatrix()})
    local dx, dy, dz = lx - cx, ly - cy, lz - cz
    local yaw = math.atan2(dx, dy)
    local pitch = math.atan2(dz, math.sqrt(dx * dx + dy * dy))

    if not editIndex then
        -- Spawn initial ghost 6m in front of camera, snapped to surface
        local fx, fy, fz = math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)
        local hit, hx, hy, hz = processLineOfSight(cx, cy, cz, cx + fx * 40, cy + fy * 40, cz + fz * 40,
            true, true, false, true, false, false, false, false, localPlayer)
        if hit then
            obj.x, obj.y, obj.z = hx, hy, hz
        else
            obj.x, obj.y, obj.z = cx + fx * 6, cy + fy * 6, cz + fz * 6
        end
    else
        -- Position free camera smoothly overlooking the object being moved
        cx, cy, cz = obj.x - math.sin(yaw) * 7, obj.y - math.cos(yaw) * 7, obj.z + 3.5
        dx, dy, dz = obj.x - cx, obj.y - cy, obj.z - cz
        yaw = math.atan2(dx, dy)
        pitch = math.atan2(dz, math.sqrt(dx * dx + dy * dy))
    end

    local ghost = createObject(obj.model, obj.x, obj.y, obj.z, obj.rx, obj.ry, obj.rz)
    if not ghost then return say("Could not preview object model " .. tostring(obj.model) .. ".") end
    setElementInterior(ghost, intId)
    setElementDimension(ghost, dim)
    setObjectScale(ghost, obj.scale)
    setElementCollisionsEnabled(ghost, false)
    setElementFrozen(ghost, true)
    setElementDoubleSided(ghost, obj.doublesided ~= false)
    setElementAlpha(ghost, 215)

    if not editIndex then
        obj.x, obj.y, obj.z = snapObjectToGround(ghost, obj.x, obj.y, obj.z)
        setElementPosition(ghost, obj.x, obj.y, obj.z)
    end

    mapEd = {
        obj = obj,
        editIndex = editIndex,
        ghost = ghost,
        camX = cx, camY = cy, camZ = cz,
        yaw = yaw, pitch = pitch,
        mouseDelay = 5,
        cursorFollow = not editIndex and not L.classic, -- surface follow on by default for new placements
        classic = L.classic == true,  -- the keys of client/classic_placement.lua: Q / E rotate, Space confirms, F goes back
        wasFrozen = isElementFrozen(localPlayer),
        placedCount = 0,
    }

    if L then L.setVisible(false) end
    showCursor(false)
    if editIndex then rebuildObjectPreviews() end
    setMapEdHudHidden(true)
    setElementFrozen(localPlayer, true)

    if mapEd.classic then return end
    say(editIndex
        and ("Editing Object ID %d (%s). Arrows/PgUp/PgDn move, Wheel rotates, Enter/LMB saves, %s cancels."):format(editIndex, obj.name, dyomEditorMenuKey():upper())
        or ("Map Editor placement (%s). Aim + LMB/Enter to place, [G] toggle surface follow, [F] snap ground, [%s] return."):format(obj.name, dyomEditorMenuKey():upper()))
end

function E.move(index)
    local obj = objects[index]
    if not obj then return say("Select a placed object first.") end
    if obj.car > 0 then return moveAttached(index,obj) end
    startMapEditor(obj,index)
end

-- Used by the classic DYOM menu (client/classic_menu.lua).
-- kind: "object" (needs model), "camera", "effect" or "sound"; spawn / hide are objective numbers.
function E.placeNew(kind, model, spawn, hide, breakable, name, camera)
    hide = clamp(math.floor(tonumber(hide) or 0), 0, 100)
    if spawn == nil then
        -- by default at the objective placed last (client/editor.lua)
        spawn = DyomEditorDefaultSpawn and DyomEditorDefaultSpawn() or 0
        if hide > 0 and hide < spawn then spawn = 0 end
    end
    spawn = clamp(math.floor(tonumber(spawn) or 0), 0, 100)
    if hide > 0 and hide < spawn then return say("Hide objective ID must be 0 or >= Spawn objective ID.") end
    local interior = getElementInterior(localPlayer)
    local spec
    if kind == "camera" then
        spec = O.defaultObject(O.CAMERA_MODEL, 0, 0, 0, 0, 0, 0, interior)
        spec.name,spec.camera = "Security Camera",O.defaultCamera()
    elseif kind == "effect" then
        spec = O.defaultObject(O.EFFECT_MODEL, 0, 0, 0, 0, 0, 0, interior)
        spec.name,spec.effect = "Effect",O.defaultEffect()
    elseif kind == "sound" then
        spec = O.defaultObject(O.SOUND_MODEL, 0, 0, 0, 0, 0, 0, interior)
        spec.name,spec.sound = "Sound",O.defaultSound()
    else
        model = tonumber(model)
        if not model or model < 321 or model > 19999 then
            return say("Enter a valid GTA object Model ID (321–19999).")
        end
        spec = O.defaultObject(model, 0, 0, 0, 0, 0, 0, interior)
        if name and name ~= "" then spec.name = name end
        spec.breakable = breakable == true
        spec.bar = spec.breakable
    end
    if kind ~= "object" then spec.breakable,spec.bar,spec.collisions = false,false,false end
    spec.spawn,spec.hide = spawn,hide
    startMapEditor(spec, nil, camera)
end

-- catalogue rows ({model=,name=,cat=,breakable=}) of category number `index` (1 = original DYOM objects)
function E.catalogue(index)
    local category = O.CATEGORIES[index] or O.CATEGORY_ORIGINAL
    if category == O.CATEGORY_ORIGINAL then return getOriginalItems() end
    local rows = {}
    for _, item in ipairs(O.CATALOG) do
        if category == O.CATEGORY_ALL or item.cat == category then rows[#rows + 1] = item end
    end
    return rows
end

local function placeCurrentObject()
    local s = mapEd
    if not s then return end
    if s.editIndex then
        finishMapEditor(true)
        return
    end
    if #objects >= O.MAX_OBJECTS then
        return say("Object limit reached (100).")
    end
    local ok,err = saveObject(#objects+1,s.obj)
    if not ok then return say(err) end
    local copy = objects[#objects]
    s.placedCount = s.placedCount + 1
    fillPlacedList(#objects)
    rebuildObjectPreviews()
    say(("Placed Object ID %d (%s) at %.1f, %.1f, %.1f."):format(#objects, copy.name, copy.x, copy.y, copy.z))
end

-- Hook dyomCameraBusy so editor.lua ignores clicks/the menu key while Map Editor mode is active
addEventHandler("onClientResourceStart", resourceRoot, function()
    if type(dyomCameraBusy) == "function" then
        local origBusy = dyomCameraBusy
        dyomCameraBusy = function()
            return origBusy() or dyomObjectEditorBusy()
        end
    end
end, true, "low")

-- Mouse look in Map Editor Free Camera
addEventHandler("onClientCursorMove", root, function(_, _, aX, aY)
    local s = mapEd
    if not s then return end
    if isCursorShowing() or isMTAWindowActive() then s.mouseDelay = 5; return end
    if s.mouseDelay > 0 then s.mouseDelay = s.mouseDelay - 1; return end
    aX, aY = aX - sw / 2, aY - sh / 2
    s.yaw = s.yaw + aX * 0.0020
    s.pitch = clamp(s.pitch - aY * 0.0020, -1.48, 1.48)
end)

-- Discrete keys in Map Editor mode
addEventHandler("onClientKey", root, function(key, down)
    local s = mapEd
    if not s or s.confirmKey or not down or isCursorShowing() or isMTAWindowActive() or guiGetInputEnabled() then return end

    local fine = getKeyState("lalt") or getKeyState("ralt")
    local fast = getKeyState("lshift") or getKeyState("rshift")
    local ctrl = getKeyState("lctrl") or getKeyState("rctrl")

    if s.classic then
        if key == "space" then
            cancelEvent()
            -- (not the press that chose the menu item)
            if not s.ready then return end
            if s.editIndex then s.confirmKey = key
            else
                local placed = s.placedCount
                placeCurrentObject()
                if s.placedCount > placed and not fast then finishMapEditor(false) end
            end
            return
        elseif key == "f" then
            cancelEvent()
            return finishMapEditor(false)
        elseif key == "q" or key == "e" then
            return cancelEvent()
        elseif key == "t" then key = "f" end       -- snap to the ground
    end
    if key == "mouse_wheel_up" or key == "mouse_wheel_down" then
        cancelEvent()
        local dir = (key == "mouse_wheel_up") and 1 or -1
        local step = fine and 1 or (fast and 15 or 5)
        if ctrl then
            s.obj.rx = (s.obj.rx + dir * step) % 360
        else
            s.obj.rz = (s.obj.rz + dir * step) % 360
        end
        updateGhostTransform(s)
    elseif key == "mouse1" or key == "enter" or key == "num_enter" then
        cancelEvent()
        -- Keep the GUI hidden through key/button release so Move cannot fire again.
        if s.editIndex then s.confirmKey = key else placeCurrentObject() end
    elseif key == "mouse2" or key:lower() == dyomEditorMenuKey() or key == "backspace" then
        cancelEvent()
        finishMapEditor(false)
    elseif key == "g" then
        cancelEvent()
        s.cursorFollow = not s.cursorFollow
        say("Surface crosshair follow: " .. (s.cursorFollow and "ON" or "OFF (precise arrow-key mode)"))
    elseif key == "f" then
        cancelEvent()
        s.obj.x, s.obj.y, s.obj.z = snapObjectToGround(s.ghost, s.obj.x, s.obj.y, s.obj.z)
        updateGhostTransform(s)
    elseif key == "r" then
        cancelEvent()
        s.obj.rx, s.obj.ry, s.obj.rz = 0, 0, 0
        updateGhostTransform(s)
    elseif key == "b" then
        cancelEvent()
        if not O.isTarget(s.obj) then return say("Only physical objects can be breakable.") end
        s.obj.breakable = not s.obj.breakable
        s.obj.bar = s.obj.breakable
        say("Breakable flag: " .. (s.obj.breakable and "ENABLED" or "OFF"))
    elseif key == "[" or key == "-" or key == "num_sub" then
        cancelEvent()
        s.obj.scale = round(clamp(s.obj.scale - (fine and 0.05 or 0.1), 0.1, 5.0), 2)
        updateGhostTransform(s)
    elseif key == "]" or key == "=" or key == "num_add" then
        cancelEvent()
        s.obj.scale = round(clamp(s.obj.scale + (fine and 0.05 or 0.1), 0.1, 5.0), 2)
        updateGhostTransform(s)
    end
end)

-- Per-frame Free Camera flight + Arrow-key nudge/rotation + Surface raycast follow
addEventHandler("onClientPreRender", root, function(ms)
    local s = mapEd
    if not s or isCursorShowing() or isMTAWindowActive() then return end
    if s.confirmKey then
        if not getKeyState(s.confirmKey) then finishMapEditor(true) end
        return
    end
    local dt = clamp((ms or 16) / 1000, 0, 0.06)

    local fine = getKeyState("lalt") or getKeyState("ralt")
    local fast = getKeyState("lshift") or getKeyState("rshift")
    local ctrl = getKeyState("lctrl") or getKeyState("rctrl")

    -- 1. Free-fly camera movement (WASD + Space/E up, Q/C down)
    local camSpeed = 16 * (fast and 3.5 or (fine and 0.25 or 1.0))
    local cp, sp = math.cos(s.pitch), math.sin(s.pitch)
    local cy, sy = math.cos(s.yaw), math.sin(s.yaw)
    local fx, fy, fz = sy * cp, cy * cp, sp
    local rx, ry = cy, -sy

    local mx, my, mz = 0, 0, 0
    if getKeyState("w") then mx, my, mz = mx + fx, my + fy, mz + fz end
    if getKeyState("s") then mx, my, mz = mx - fx, my - fy, mz - fz end
    if getKeyState("d") then mx, my = mx + rx, my + ry end
    if getKeyState("a") then mx, my = mx - rx, my - ry end
    if s.classic then
        if not getKeyState("space") then s.ready = true end
        local turn = (fast and 180 or (fine and 15 or 90)) * dt
        if getKeyState("e") then s.obj.rz = (s.obj.rz + turn) % 360 end
        if getKeyState("q") then s.obj.rz = (s.obj.rz - turn) % 360 end
    else
        if getKeyState("space") or getKeyState("e") then mz = mz + 1 end
        if getKeyState("q") or getKeyState("c") then mz = mz - 1 end
    end

    s.camX = clamp(s.camX + mx * camSpeed * dt, -7950, 7950)
    s.camY = clamp(s.camY + my * camSpeed * dt, -7950, 7950)
    s.camZ = clamp(s.camZ + mz * camSpeed * dt, -950, 7950)
    setCameraMatrix(s.camX, s.camY, s.camZ, s.camX + fx * 20, s.camY + fy * 20, s.camZ + fz * 20)

    -- 2. Object positioning: Arrow keys / PgUp / PgDn OR crosshair surface raycast
    local anyArrow = getKeyState("arrow_u") or getKeyState("arrow_d")
        or getKeyState("arrow_l") or getKeyState("arrow_r")
        or getKeyState("pgup") or getKeyState("pgdn")

    if anyArrow then
        if s.cursorFollow then s.cursorFollow = false end
        if ctrl then
            -- Ctrl + Arrows = Pitch (RX) & Roll (RY)
            local rotSpeed = (fast and 120 or (fine and 18 or 60)) * dt
            if getKeyState("arrow_u") then s.obj.rx = (s.obj.rx + rotSpeed) % 360 end
            if getKeyState("arrow_d") then s.obj.rx = (s.obj.rx - rotSpeed) % 360 end
            if getKeyState("arrow_r") then s.obj.ry = (s.obj.ry + rotSpeed) % 360 end
            if getKeyState("arrow_l") then s.obj.ry = (s.obj.ry - rotSpeed) % 360 end
        else
            -- Horizontal camera-aligned movement + vertical PgUp/PgDn
            local moveSpeed = (fast and 12 or (fine and 0.6 or 3.5)) * dt
            local hx, hy = sy, cy -- flat forward
            if getKeyState("arrow_u") then s.obj.x, s.obj.y = s.obj.x + hx * moveSpeed, s.obj.y + hy * moveSpeed end
            if getKeyState("arrow_d") then s.obj.x, s.obj.y = s.obj.x - hx * moveSpeed, s.obj.y - hy * moveSpeed end
            if getKeyState("arrow_r") then s.obj.x, s.obj.y = s.obj.x + rx * moveSpeed, s.obj.y + ry * moveSpeed end
            if getKeyState("arrow_l") then s.obj.x, s.obj.y = s.obj.x - rx * moveSpeed, s.obj.y - ry * moveSpeed end
            if getKeyState("pgup")    then s.obj.z = s.obj.z + moveSpeed end
            if getKeyState("pgdn")    then s.obj.z = s.obj.z - moveSpeed end
        end
    elseif s.cursorFollow then
        local tx, ty, tz = getWorldFromScreenPosition(sw / 2, sh / 2, 120)
        if tx then
            local hit, hx, hy, hz = processLineOfSight(s.camX, s.camY, s.camZ, tx, ty, tz,
                true, true, false, true, false, false, false, false, s.ghost)
            if hit then
                s.obj.x, s.obj.y, s.obj.z = hx, hy, hz + bottomOffset(s.ghost)
            end
        end
    end

    updateGhostTransform(s)
end)

-- Map Editor HUD, 3D Axis Gizmo, Object Editor tags, and Paper Dossier "Objects" tab drawing
addEventHandler("onClientRender", root, function()
    local s = mapEd
    if s and isElement(s.ghost) then
        local ox, oy, oz = s.obj.x, s.obj.y, s.obj.z
        local axisLen = math.max(1.2, (s.obj.scale or 1) * 1.4)
        -- MTA Map Editor style RGB XYZ Axis Gizmo
        dxDrawLine3D(ox, oy, oz, ox + axisLen, oy, oz, tocolor(255, 65, 65, 240), 3)
        dxDrawLine3D(ox, oy, oz, ox, oy + axisLen, oz, tocolor(75, 245, 95, 240), 3)
        dxDrawLine3D(ox, oy, oz, ox, oy, oz + axisLen, tocolor(75, 165, 255, 240), 3)

        -- Crosshair when surface follow is active
        if s.cursorFollow then
            dxDrawText("+", sw / 2 - 15, sh / 2 - 15, sw / 2 + 15, sh / 2 + 15,
                tocolor(255, 235, 110, 230), 1.4, "default-bold", "center", "center")
        end

        -- Top telemetry bar
        local modeTitle = s.editIndex
            and ("MAP EDITOR — MOVING OBJECT ID %d (%s | Model %d)"):format(s.editIndex, s.obj.name, s.obj.model)
            or ("MAP EDITOR — PLACING %s (Model %d)%s"):format(s.obj.name, s.obj.model,
                s.placedCount > 0 and (" · Placed: " .. s.placedCount) or "")
        outlined(modeTitle, 0, 20, sw, 48, tocolor(255, 215, 85, 255), 1.25, "default-bold", "center", "top")

        local telemetry = ("Pos: %.2f, %.2f, %.2f  |  Rot: %.1f°, %.1f°, %.1f°  |  Scale: %.2f  |  Breakable: %s  |  Follow: %s"):format(
            s.obj.x, s.obj.y, s.obj.z, s.obj.rx, s.obj.ry, s.obj.rz, s.obj.scale,
            s.obj.breakable and "YES" or "NO", s.cursorFollow and "SURFACE" or "ARROWS"
        )
        outlined(telemetry, 0, 48, sw, 74, tocolor(170, 240, 255, 255), 1.0, "default-bold", "center", "top")

        -- Bottom controls legend
        local hint = "WASD + Mouse: Fly (Space/E up, Q/C down)  |  Arrows / PgUp-PgDn: Move  |  Wheel: Rotate Z  |  Ctrl+Arrows/Wheel: Pitch & Roll\n"
            .. "Shift: Fast  |  Alt: Fine  |  [ / ]: Scale  |  [G] Surface Follow  |  [F] Snap Ground  |  [R] Reset Rot" .. (O.isTarget(s.obj) and "  |  [B] Breakable" or "") .. "\n"
            .. "[LMB / Enter] " .. (s.editIndex and "Save Position" or "Place Object") .. "   |   [RMB / " .. dyomEditorMenuKey():upper() .. " / Backspace] Return to Editor"
        if s.classic then
            hint = "Arrows: move   |   Q / E: rotate   |   Page Up / Down: height   |   Shift: fast   |   Alt: exact\n"
                .. "WASD + Mouse: camera   |   T: onto the ground   |   Ctrl + Arrows: tilt   |   [ / ]: size   |   G: follow the crosshair   |   R: straighten\n"
                .. "SPACE: " .. (s.editIndex and "confirm" or "place   |   Shift + SPACE: place another") .. "   |   F: back"
        end
        outlined(hint, 0, sh - 78, sw, sh - 18, tocolor(255, 255, 255, 255), 1.0, "default-bold", "center", "bottom")
        return
    end

    -- 3D labels for placed objects while in normal editor mode
    if DyomTools and (DyomTools.cleanView() or not DyomTools.labels()) then return end
    if editorOpen and not missionTesting and not (dyomCameraBusy and dyomCameraBusy()) and not (dyomCarrecBusy and dyomCarrecBusy()) then
        local px, py, pz = getElementPosition(localPlayer)
        local interior = getElementInterior(localPlayer)
        for i, obj in ipairs(objects) do
            local anchor=E.anchor(i)
            local oint = (anchor.interior and anchor.interior >= 0) and anchor.interior or interior
            if oint == interior and getDistanceBetweenPoints3D(px, py, pz, anchor.x, anchor.y, anchor.z) <= 100 then
                local drawMove = obj.move
                if routeDraft and routeDraft.object==obj and itemPanel.dirty then
                    local fields=itemPanel.fields
                    drawMove={points=routeDraft.points,zOffset=tonumber(guiGetText(fields.zOffset.control)) or 0,
                        mode=fields.mode.values[guiComboBoxGetSelected(fields.mode.control)+1]}
                end
                if drawMove then
                    local px0, py0, pz0 = obj.x, obj.y, obj.z
                    local last = { obj.x, obj.y, obj.z }
                    for n, p in ipairs(drawMove.points) do
                        local zz = p[3] + drawMove.zOffset
                        dxDrawLine3D(last[1], last[2], last[3], p[1], p[2], zz, tocolor(90, 220, 255, 220), 3)
                        local wx, wy = getScreenFromWorldPosition(p[1], p[2], zz + 0.4)
                        if wx then dxDrawText(tostring(n), wx - 10, wy - 8, wx + 10, wy + 8, tocolor(90, 220, 255, 255), 1.0, "default-bold", "center", "center") end
                        last = { p[1], p[2], zz }
                    end
                    if drawMove.mode == "loop" and #drawMove.points > 0 then
                        dxDrawLine3D(last[1], last[2], last[3], px0, py0, pz0, tocolor(255, 210, 90, 160), 2)
                    end
                end
                local sx, sy = getScreenFromWorldPosition(anchor.x, anchor.y, anchor.z + 1.2)
                if sx and not L.covers(sx,sy,85,12) then
                    local label = ("Object ID %d%s"):format(i, obj.breakable and " [BRK]" or "")
                    dxDrawText(label, sx - 70, sy - 10, sx + 70, sy + 10, tocolor(255, 185, 75, 255),
                        1.0, "default-bold", "center", "center")
                end
            end
        end
    end


end)

-------------------------------------------------------------------------------
-- Build the "Objects" Tab UI & Objectives Tab "Objects" Category on start
-------------------------------------------------------------------------------
-- Original DYOM objects, resolved from their model names the first time they are needed.
local originalItems
function getOriginalItems()
    if originalItems then return originalItems end
    originalItems = {}
    local unresolved = 0
    for number, name in ipairs(O.ORIGINAL_NAMES) do
        local model = engineGetModelIDFromName(name) or engineGetModelIDFromName(name:lower())
        if model and model >= 321 and model <= 19999 then
            originalItems[#originalItems + 1] = { model = model, name = ("%d. %s"):format(number, name:lower()),
                cat = O.CATEGORY_ORIGINAL, breakable = false, hp = 100 }
        else
            unresolved = unresolved + 1
        end
    end
    if unresolved > 0 then
        outputChatBox(("[Objects] %d of %d original DYOM objects could not be matched to a model and are hidden."):format(
            unresolved, #O.ORIGINAL_NAMES), 255, 200, 90)
    end
    return originalItems
end

local function browseObjects()
    local items={{label="Security camera",value="camera"},{label="Effect",value="effect"},
        {label="Sound",value="sound"},{label="Custom model ID",value="custom"}}
    local categories={}
    for i,name in ipairs(O.CATEGORIES) do categories[i]={label=name,value=i} end
    DyomPicker.open{title="Browse objects",groups={{name="Model categories",items=categories},
        {name="Special and custom",items=items}},onPick=function(choice)
        if type(choice)=="number" then
            -- Restoring the camera target takes a frame after leaving the sky stage.
            local camera = {getCameraMatrix()}
            P.browse("Object catalogue","object",E.catalogue(choice),nil,function(item)
                E.placeNew("object",item.model,nil,0,item.breakable,(item.name:gsub("^%d+%.%s*","")),camera)
            end)
        elseif choice=="custom" then
            dyomOpenInspector("Custom object",{{key="model",label="Model ID",default=1225,min=321,max=19999}}, {},
                function(v) return true,nil,function() E.placeNew("object",v.model) end end)
        else E.placeNew(choice) end
    end}
end

local function buildObjectsTab()
    if not L or not isElement(L.window) or isElement(objectsPage) then return end
    objectsPage = L.objects
    L.onTabSelected(objectsPage,fillPlacedList)

    local catalogue={title="Object catalogue",kind="object",rows=function() return O.CATALOG end}
    local MOVE_PREFIX = "mv_"
    local attachment={"car","ax","ay","az","arx","ary","arz"}
    local panelFields,routeKeys,attached={},{},{}
    for _,key in ipairs(attachment) do attached[key]=true end
    for _,field in ipairs(O.inspectorFields) do panelFields[#panelFields+1]=field end
    for _,field in ipairs(O.MOVE_FIELDS) do
        local copy={}
        for k,v in pairs(field) do copy[k]=v end
        copy.section="move"
        copy.label=field.label:gsub("^Route: ",""):gsub("^%l",string.upper)
        panelFields[#panelFields+1]=copy
        routeKeys[#routeKeys+1]=field.key
    end
    for _,key in ipairs(attachment) do routeKeys[#routeKeys+1]=key end

    -- The camera edits world coordinates. Mission points are relative to the height offset.
    local function runTool(idx,obj,mv,car,done)
        L.setVisible(false)
        showCursor(false)
        local function finish(result)
            L.setVisible(true)
            showCursor(true)
            done(result)
        end
        local started
        if car then
            started=DyomGlueEditor.start(("Object ID %d - position on the vehicle"):format(idx),car,0,
                {x=obj.ax,y=obj.ay,z=obj.az,rx=obj.arx,ry=obj.ary,rz=obj.arz},
                {model=obj.model,scale=obj.scale},finish)
        else
            local absolute={}
            for i,p in ipairs(mv.points) do
                absolute[i]={p[1],p[2],p[3]+mv.zOffset,p[4],p[5],p[6]}
            end
            started=DyomObjectRoute.start(obj,absolute,mv,function(points)
                if points then
                    for _,p in ipairs(points) do p[3]=p[3]-mv.zOffset end
                end
                finish(points)
            end)
        end
        if not started then
            say("Finish the current camera or route tool first.")
            finish(nil)
        end
    end
    local function placeOnCar(obj,p)
        obj.ax,obj.ay,obj.az=p.x,p.y,p.z
        obj.arx,obj.ary,obj.arz=p.rx%360,p.ry%360,p.rz%360
        if p.wx then
            obj.x,obj.y,obj.z=p.wx,p.wy,p.wz
            obj.rx,obj.ry,obj.rz=(p.wrx or 0)%360,(p.wry or 0)%360,(p.wrz or 0)%360
        end
    end
    -- Moving the preview's world coordinates alone has no effect once the
    -- server attaches the object. Edit its vehicle-relative offsets instead.
    moveAttached = function(idx,row)
        local car=liveMission.vehicles[row.car]
        if not car then return say("Choose a valid vehicle or detach the object first.") end
        local obj,before=O.normalize(row),lastEncoded
        runTool(idx,obj,nil,car,function(value)
            if not value or objects[idx]~=row or before~=lastEncoded then return end
            placeOnCar(obj,value)
            local ok,err=saveObject(idx,obj)
            if not ok then return say(err) end
            fillPlacedList(idx)
            rebuildObjectPreviews()
        end)
    end
    openObjectInspector = function(idx,unsaved)
        local obj = unsaved or O.normalize(objects[idx])
        if not obj then return end
        local fields = {}
        for _, field in ipairs(O.inspectorFields) do
            if L.classic or not attached[field.key] then fields[#fields+1]=field end
        end
        for _, field in ipairs(L.classic and O.MOVE_FIELDS or {}) do
            local copy = {}
            for k, v in pairs(field) do copy[k] = v end
            copy.key = MOVE_PREFIX .. field.key
            fields[#fields + 1] = copy
        end
        local draft = {}
        for k, v in pairs(obj) do if type(v) ~= "table" then draft[k] = v end end
        local move = obj.move or {}
        for _, field in ipairs(O.MOVE_FIELDS) do
            local value = move[field.key]
            if value == nil then value = field.default end
            draft[MOVE_PREFIX .. field.key] = value
        end
        local points = {}
        for _, p in ipairs(move.points or {}) do points[#points + 1] = { p[1], p[2], p[3], p[4], p[5], p[6] } end
        local previewEntry = previewObjs[idx]
        local function readResult(result)
            local mv = { points = points }
            for _,field in ipairs(O.MOVE_FIELDS) do mv[field.key]=draft[MOVE_PREFIX..field.key] end
            for k, v in pairs(result) do
                if k:sub(1, #MOVE_PREFIX) == MOVE_PREFIX then mv[k:sub(#MOVE_PREFIX + 1)] = v else obj[k] = v end
            end
            if L.classic then
                if obj.car>0 then
                    if #points>0 or mv.spin~=0 then return false,"Clear the route before attaching to a vehicle." end
                    local car = liveMission.vehicles[obj.car]
                    if not car then return false,"Choose a valid vehicle ID first." end
                    if not O.inStage(car,obj.spawn) then return false,"The vehicle must be available when the object appears." end
                end
                obj.move = mv
            end
            return true
        end
        local function commit()
            local ok,err = saveObject(idx,obj)
            if not ok then return false,err end
            fillPlacedList(idx)
            rebuildObjectPreviews()
            return true
        end
        local function classicTool(result,vehicle)
            if result.hide>0 and result.hide<result.spawn then return false,"Check the spawn and hide objectives." end
            local car=vehicle and liveMission.vehicles[result.car]
            if vehicle and not car then return false,"Choose a valid vehicle ID first." end
            if not vehicle and result.car>0 then return false,"Detach the object first." end
            local ok,err=readResult(result)
            if not ok then return false,err end
            return true,nil,function()
                runTool(idx,obj,obj.move,car,function(value)
                    if value then
                        if vehicle then placeOnCar(obj,value) else obj.move.points=value end
                        local saved,reason=commit()
                        if saved then return openObjectInspector(idx) end
                        say(reason)
                    end
                    -- Discarding the camera operation restores the unfinished
                    -- form, leaving the mission and undo history untouched.
                    openObjectInspector(idx,obj)
                end)
            end
        end
        dyomOpenInspector(("Object ID %d"):format(idx), fields, draft,
            function(result)
                if result.hide > 0 and result.hide < result.spawn then
                    return false, "Hide at must be 0 or at least the Spawn at objective number."
                end
                local ok,err=readResult(result)
                if not ok then return false,err end
                return commit()
            end,
            nil,
            rebuildObjectPreviews,
            L.classic and {
                label="Free camera: edit route",run=function(result) return classicTool(result,false) end,
                second={label="Free camera: place on vehicle",run=function(result) return classicTool(result,true) end},
            } or nil,
            function(key, val)
                if previewEntry and isElement(previewEntry.el) then
                    local rx, ry, rz = getElementRotation(previewEntry.el)
                    if key == "rx" then setElementRotation(previewEntry.el, val, ry, rz)
                    elseif key == "ry" then setElementRotation(previewEntry.el, rx, val, rz)
                    elseif key == "rz" then setElementRotation(previewEntry.el, rx, ry, val)
                    elseif key == "scale" then setObjectScale(previewEntry.el, val) end
                end
            end,
            nil,{catalogue=catalogue}
        )
    end

    editSelected = function(idx)
        local obj = O.normalize(objects[idx])
        if not obj then return say("Select a placed object first.") end
        if obj.sound then
            -- sound object: position, stage and the sound settings (shown as snd_* fields)
            local fields = {}
            for _, key in ipairs({"spawn","hide","name","x","y","z"}) do
                for _, field in ipairs(O.inspectorFields) do if field.key == key then fields[#fields + 1] = field end end
            end
            for _, field in ipairs(O.SOUND_FIELDS) do
                local copy = {}
                for k, v in pairs(field) do copy[k] = v end
                copy.key = "snd_" .. field.key
                fields[#fields + 1] = copy
            end
            local draft = {spawn = obj.spawn, hide = obj.hide, name = obj.name, x = obj.x, y = obj.y, z = obj.z}
            for key, value in pairs(obj.sound) do draft["snd_" .. key] = value end
            dyomOpenInspector(("Sound ID %d"):format(idx), fields, draft,
                function(result)
                    if result.hide > 0 and result.hide < result.spawn then
                        return false, "Hide at must be 0 or at least the Spawn at objective number."
                    end
                    local url, reason = DyomOptions.musicUrl(result.snd_url)
                    if not url then return false, reason end
                    DyomMusic.stop()
                    for key, value in pairs(result) do
                        if key:sub(1, 4) == "snd_" then obj.sound[key:sub(5)] = value else obj[key] = value end
                    end
                    obj.sound.url = url
                    local ok,err=saveObject(idx,obj)
                    if not ok then return false,err end
                    fillPlacedList(idx)
                    rebuildObjectPreviews()
                end,
                nil,
                function()
                    DyomMusic.stop()
                    rebuildObjectPreviews()
                end,
                {label = "Preview sound", run = function(result)
                    local url, reason = DyomOptions.musicUrl(result.snd_url)
                    if not url then return false, reason end
                    DyomMusic.preview(url, result.snd_volume)
                    return true
                end})
            return
        end
        if obj.effect then
            -- effect object: position, stage and the effect settings (shown as fx_* fields)
            local fields = {}
            for _, key in ipairs({"spawn","hide","name","x","y","z"}) do
                for _, field in ipairs(O.inspectorFields) do if field.key == key then fields[#fields + 1] = field end end
            end
            for _, field in ipairs(O.EFFECT_FIELDS) do
                local copy = {}
                for k, v in pairs(field) do copy[k] = v end
                copy.key = "fx_" .. field.key
                fields[#fields + 1] = copy
            end
            local draft = {spawn = obj.spawn, hide = obj.hide, name = obj.name, x = obj.x, y = obj.y, z = obj.z}
            for key, value in pairs(obj.effect) do draft["fx_" .. key] = value end
            dyomOpenInspector(("Effect ID %d"):format(idx), fields, draft,
                function(result)
                    if result.hide > 0 and result.hide < result.spawn then
                        return false, "Hide at must be 0 or at least the Spawn at objective number."
                    end
                    for key, value in pairs(result) do
                        if key:sub(1, 3) == "fx_" then obj.effect[key:sub(4)] = value else obj[key] = value end
                    end
                    local ok,err=saveObject(idx,obj)
                    if not ok then return false,err end
                    fillPlacedList(idx)
                    rebuildObjectPreviews()
                end,
                nil,
                rebuildObjectPreviews)
            return
        end
        if obj.camera then
            -- security camera: its own property list (camera values are shown as cam_* fields)
            local fields = {}
            for _, key in ipairs({"spawn","hide","name","x","y","z","rz"}) do
                for _, field in ipairs(O.inspectorFields) do if field.key == key then fields[#fields + 1] = field end end
            end
            for _, field in ipairs(O.CAMERA_FIELDS) do
                local copy = {}
                for k, v in pairs(field) do copy[k] = v end
                copy.key = "cam_" .. field.key
                fields[#fields + 1] = copy
            end
            local draft = {spawn = obj.spawn, hide = obj.hide, name = obj.name, x = obj.x, y = obj.y, z = obj.z, rz = obj.rz}
            for key, value in pairs(obj.camera) do draft["cam_" .. key] = value end
            dyomOpenInspector(("Security camera ID %d"):format(idx), fields, draft,
                function(result)
                    if result.hide > 0 and result.hide < result.spawn then
                        return false, "Hide at must be 0 or at least the Spawn at objective number."
                    end
                    for key, value in pairs(result) do
                        if key:sub(1, 4) == "cam_" then obj.camera[key:sub(5)] = value else obj[key] = value end
                    end
                    local ok,err=saveObject(idx,obj)
                    if not ok then return false,err end
                    fillPlacedList(idx)
                    rebuildObjectPreviews()
                end,
                nil,
                rebuildObjectPreviews)
            return
        end
        openObjectInspector(idx)
    end
    local function candidateFor(id,changes)
        local candidate={}
        for k,v in pairs(objects[id]) do candidate[k]=v end
        for k,v in pairs(changes) do candidate[k]=v end
        local mv={points=routeDraft.points}
        for _,field in ipairs(O.MOVE_FIELDS) do
            mv[field.key]=candidate[field.key]
            candidate[field.key]=nil
        end
        if candidate.car>0 then
            if #mv.points>0 or mv.spin~=0 then return nil,"Clear the route before attaching to a vehicle." end
            local car=liveMission and liveMission.vehicles and liveMission.vehicles[candidate.car]
            if not car then
                return nil,"Select an available vehicle first."
            end
            if not O.inStage(car,candidate.spawn) then return nil,"The vehicle must be available when the object appears." end
            if routeDraft.placement and routeDraft.car==candidate.car then
                local p=routeDraft.placement
                candidate.x,candidate.y,candidate.z=p.x,p.y,p.z
                candidate.rx,candidate.ry,candidate.rz=p.rx,p.ry,p.rz
            end
        end
        candidate.move=mv
        return candidate
    end
    -- Route points and the world transform returned by freecam have no
    -- corresponding field. Offsets and spin are compared by the form itself.
    local function externalChange(draft)
        local saved=draft.object
        local points=saved.move and saved.move.points or {}
        if #points~=#draft.points then return true end
        for i,p in ipairs(points) do
            for axis=1,6 do
                if draft.points[i][axis]~=p[axis] then return true end
            end
        end
        if draft.placement and draft.car==itemPanel.draft.car then
            for _,key in ipairs({"x","y","z","rx","ry","rz"}) do
                if draft.placement[key]~=saved[key] then return true end
            end
        end
        return false
    end
    local function updateRoute(draft)
        itemPanel.externalDirty=externalChange(draft)
        itemPanel.dirty=itemPanel.differs()
        previewAttachment(previewObjs[draft.id],itemPanel.draft)
    end
    local function editRoute(vehicle)
        local draft=routeDraft
        if not draft or objects[draft.id]~=draft.object or L.blocked() then return end
        local changes,err=itemPanel.read()
        if not changes then return say(err) end
        local obj,reason=candidateFor(draft.id,changes)
        if not obj then return say(reason) end
        if vehicle and obj.car==0 then return say("Select a vehicle under Attach to vehicle first.") end
        if not vehicle and obj.car>0 then return say("Detach the object first.") end
        runTool(draft.id,obj,obj.move,vehicle and liveMission.vehicles[obj.car],function(value)
            if not value or routeDraft~=draft or objects[draft.id]~=draft.object then return end
            if vehicle then
                placeOnCar(obj,value)
                draft.placement,draft.car=obj,obj.car
                for i=2,#attachment do
                    local key=attachment[i]
                    itemPanel.draft[key]=obj[key]
                    guiSetText(itemPanel.fields[key].control,tostring(obj[key]))
                end
            else
                draft.points=value
            end
            updateRoute(draft)
        end)
    end
    local actions={
        draw=function() editRoute(false) end,
        attach=function() editRoute(true) end,
        clear=function()
            if not routeDraft or L.blocked() then return end
            routeDraft.points={}
            itemPanel.draft.spin=0
            guiSetText(itemPanel.fields.spin.control,"0")
            updateRoute(routeDraft)
        end,
        detach=function()
            if not routeDraft or L.blocked() then return end
            routeDraft.placement=nil
            itemPanel.draft.car=0
            guiComboBoxSetSelected(itemPanel.fields.car.control,0)
            for i=2,#attachment do
                local key=attachment[i]
                itemPanel.draft[key]=0
                guiSetText(itemPanel.fields[key].control,"0")
            end
            updateRoute(routeDraft)
        end,
    }
    placedGrid = L.createRightList(objectsPage,{draft=function(id)
        local draft=itemPanel and itemPanel.draftRow(id)
        if draft then return objectColumns(draft) end
    end})
    itemPanel = DyomItemPanel.create(objectsPage,{
        title="objects",catalogue=catalogue,fields=panelFields,actions=actions,labels={name="Object name",model="Model ID",car="Attach to vehicle"},
        vehicleNames=function()
            local names={}
            for id,vehicle in ipairs(liveMission and liveMission.vehicles or {}) do
                local model=getVehicleNameFromModel(vehicle.model) or tostring(vehicle.model)
                local name=vehicle.name
                if name and name~="" and name~="Vehicle" and name~=model then
                    model=name.." ("..model..")"
                end
                names[id]=model
            end
            return names
        end,
        groups={{name="General",keys={"name","model","spawn","hide","scale","frozen","collisions","doublesided"}},
            {name="Damage",keys={"breakable","hp","bar"}},
            {name="Marker",keys={"arrow","arrowSize","arrowColor"}},
            {name="Route",keys=routeKeys,actionBreak="car",actions={"Edit route (freecam)","Clear route","Place on vehicle (freecam)","Detach"},
                callbacks={"draw","clear","attach","detach"}}},
        special={"model","scale","frozen","collisions","doublesided","breakable","hp","bar","arrow","arrowSize","arrowColor"},
        say=say,rows=E.rows,add=browseObjects,details=editSelected,move=E.move,remove=E.remove,
        objectives=function()
            local names={}
            for i,o in ipairs(liveMission and liveMission.objectives or {}) do
                names[i]=DyomOptions.names[o.type] or o.type
            end
            return names
        end,
        caption=function(obj)
            return (obj.name or "").." "..obj.model.." "..(obj.camera and "camera" or obj.effect and "effect" or obj.sound and "sound" or "")
        end,
        preview=function(key,value,draft)
            local id=L.rowSelection(objectsPage)[1]
            local entry=previewObjs[id]
            if not entry or not isElement(entry.el) or objects[id]~=itemPanel.vehicle then return end
            if key:match("^arrow") then entry.arrow=DyomEditorWorkflow.previewArrow("objects",entry.el,draft,entry.arrow)
            elseif key=="scale" then setObjectScale(entry.el,value)
            elseif key=="model" then setElementModel(entry.el,value)
            elseif attached[key] then
                if key=="car" and routeDraft then itemPanel.externalDirty=externalChange(routeDraft) end
                previewAttachment(entry,draft)
            elseif key=="collisions" then previewCollisions(entry.el,draft)
            elseif key=="doublesided" then setElementDoubleSided(entry.el,value) end
        end,
        onLoad=function(id,item,form)
            local enabled=item and not (item.camera or item.sound or item.effect)
            guiSetEnabled(form.fields.model.browse,enabled==true)
            routeDraft=enabled and {id=id,object=item,points=item.move and item.move.points or {}} or nil
            local route=form.groups[#form.groups]
            for _,key in ipairs(routeKeys) do guiSetEnabled(form.fields[key].control,enabled==true) end
            for _,action in ipairs(route.actions) do guiSetEnabled(action.button,enabled==true) end
            local entry=previewObjs[id]
            if item and entry and isElement(entry.el) then
                entry.arrow=DyomEditorWorkflow.previewArrow("objects",entry.el,item,entry.arrow)
                if getElementModel(entry.el)~=item.model then setElementModel(entry.el,item.model) end
                setObjectScale(entry.el,item.scale or 1)
                previewCollisions(entry.el,item)
                setElementDoubleSided(entry.el,item.doublesided ~= false)
                previewAttachment(entry,item)
            end
        end,
        apply=function(id,changes)
            local candidate,err
            if routeDraft then
                candidate,err=candidateFor(id,changes)
                if not candidate then return false,err end
            else
                candidate=O.normalize(objects[id])
                -- Special objects use their own Details form for every other property.
                candidate.name,candidate.spawn,candidate.hide=changes.name,changes.spawn,changes.hide
            end
            local ok,reason=saveObject(id,candidate)
            if not ok then return false,reason end
            fillPlacedList()
            rebuildObjectPreviews()
            return true
        end,
    })
    fillPlacedList()
end

addEventHandler("onClientResourceStart",resourceRoot,buildObjectsTab,true,"low")

addEventHandler("onClientResourceStop", resourceRoot, function()
    if mapEd then
        setElementFrozen(localPlayer, mapEd.wasFrozen)
        setCameraTarget(localPlayer)
        setMapEdHudHidden(false)
        if isElement(mapEd.ghost) then destroyElement(mapEd.ghost) end
        mapEd = nil
    end
    clearObjectPreviews()
end)

-- Security camera cones in the editor (placed cameras and the one being placed)
addEventHandler("onClientRender", root, function()
    if not previewsAllowed() or not dyomCameraDrawCone then return end
    local px, py, pz = getElementPosition(localPlayer)
    local function draw(obj)
        if not obj or not obj.camera then return end
        if getDistanceBetweenPoints3D(px, py, pz, obj.x, obj.y, obj.z) > 200 then return end
        local def = {x = obj.x, y = obj.y, z = obj.z, rot = obj.rz, range = obj.camera.range, coneAngle = obj.camera.coneAngle,
            pitch = obj.camera.pitch, sweepAngle = obj.camera.sweepAngle, sweepSeconds = obj.camera.sweepSeconds}
        dyomCameraDrawCone(def, DyomCameras.yaw(def, getTickCount() / 1000), tocolor(255, 200, 60, 190), 2)
    end
    for i, obj in ipairs(objects) do
        if not (mapEd and mapEd.editIndex == i) then draw(obj) end
    end
    if mapEd then draw(mapEd.obj) end
end)
