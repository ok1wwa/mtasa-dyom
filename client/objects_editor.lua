-- Client-side MTA Map-Editor-style Object Placement & Management
-- Self-integrates cleanly into Mission Editor (Paper Dossier & Default MTA GUI):
--   * Adds "Objects" tab on main editor tab bar with catalog, search, model ID, spawn/hide, breakable
--   * Full 3D MTA Map Editor placement/manipulation mode (Free-Fly camera, surface raycast,
--     arrow-key nudge, 3-axis rotation, scaling, ground snap, XYZ gizmo, live HUD)
--   * Adds "Objects" category under Objectives tab (Photograph, Shoot, Destroy, Touch object)
--   * Automatic live sync with editor.lua's M table (Undo/Redo, Save, Test, Load all work seamlessly)

local O = DyomObjects
local D = DyomOptions
local L = DyomLayout
local sw, sh = guiGetScreenSize()

local liveMission = nil
local objects = {}           -- live array of placed object specs
local openObjectInspector
local routeEdit   -- {idx=, row=, hadPoints=} while route points are being placed
local lastEncoded = ""       -- tracks undo/redo/load changes on M.player.mapObjects
local previewObjs = {}       -- [i] = { el = object, blip = blip }
local editorOpen = false
local missionTesting = false

-- UI handles
local objectsPage = nil
local placedGrid = nil
local catalogGrid = nil
local resetCatalogScroll
local catalogRows = {}
local searchEdit, catCombo, modelEdit, spawnEdit, hideEdit, brkCheck
local brkLabel = nil
local objectivesIntegrated = false

-- Objectives tab integration handles
local objCatCombo, objTypeCombo, objTextEdit, objLimitEdit, objListGrid
local origAddObjBtn, customAddObjBtn
local OBJ_CATEGORY_INDEX = nil
local OBJ_TYPES_LIST = {
    { "photoObject",   "Photograph object" },
    { "shootObject",   "Shoot object" },
    { "destroyObject", "Destroy object" },
    { "touchObject",   "Touch object" },
}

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
    for _, entry in ipairs(previewObjs) do
        if isElement(entry.el) then destroyElement(entry.el) end
        if isElement(entry.blip) then destroyElement(entry.blip) end
    end
    previewObjs = {}
end

local function rebuildObjectPreviews()
    clearObjectPreviews()
    if not editorOpen or missionTesting or (dyomCarrecBusy and dyomCarrecBusy()) then return end
    local dim = getElementDimension(localPlayer)
    local fallbackInt = (liveMission and liveMission.start and liveMission.start.int) or getElementInterior(localPlayer)

    for i, obj in ipairs(objects) do
        -- Skip object currently being grabbed/moved in Map Editor mode
        if not (mapEd and mapEd.editIndex == i) then
            local intId = (obj.interior and obj.interior >= 0) and obj.interior or fallbackInt
            local el = createObject(obj.model, obj.x, obj.y, obj.z, obj.rx, obj.ry, obj.rz)
            if el then
                setElementInterior(el, intId)
                setElementDimension(el, dim)
                setObjectScale(el, obj.scale or 1.0)
                setElementFrozen(el, true)
                setElementCollisionsEnabled(el, false)
                setElementDoubleSided(el, obj.doublesided == true)
            end
            local blip = createBlip(obj.x, obj.y, obj.z, 0, 2, 255, 165, 60, 255, 2, 65535)
            if blip then
                setElementInterior(blip, intId)
                setElementDimension(blip, dim)
            end
            previewObjs[i] = { el = el, blip = blip }
        end
    end
end

local function fillPlacedList(keepSel)
    if not isElement(placedGrid) then return end
    local prevSel = keepSel or (guiGridListGetSelectedItem(placedGrid) + 1)
    guiGridListClear(placedGrid)
    for i, obj in ipairs(objects) do
        local row = guiGridListAddRow(placedGrid)
        local stageStr = (obj.hide and obj.hide > 0) and (("%d-%d"):format(obj.spawn or 0, obj.hide)) or tostring(obj.spawn or 0)
        local brkTag = obj.camera and " [CAM]" or (obj.effect and " [FX]" or (obj.breakable and " [BRK]" or ""))
        guiGridListSetItemText(placedGrid, row, 1, tostring(i), false, true)
        guiGridListSetItemText(placedGrid, row, 2, stageStr, false, false)
        guiGridListSetItemText(placedGrid, row, 3, ("%s [%d]%s"):format(obj.name or "Object", obj.model, brkTag), false, false)
    end
    if prevSel and objects[prevSel] then
        guiGridListSetSelectedItem(placedGrid, prevSel - 1, 1)
    end
end

local function writeObjectsToMission()
    if type(liveMission) ~= "table" then return end
    liveMission.player = liveMission.player or {}
    local enc = O.encode(objects) or ""
    liveMission.player.mapObjects = enc
    lastEncoded = enc
end

local function syncFromMission(m)
    if type(m) ~= "table" then return end
    liveMission = m
    local raw = type(m.player) == "table" and m.player.mapObjects or ""
    if raw ~= lastEncoded then
        lastEncoded = raw
        objects = O.decode(raw) or {}
        fillPlacedList()
        rebuildObjectPreviews()
    end
end

local function describeObjectObjective(o)
    local t = o.type
    local d = D.names[t] or t
    if t == "photoObject" then
        d = "Photograph Object ID " .. tostring(o.target or 1)
    elseif t == "shootObject" then
        local hits = tonumber(o.hits) or 1
        d = ("Shoot Object ID %s (%d %s)"):format(tostring(o.target or 1), hits, hits == 1 and "hit" or "hits")
    elseif t == "destroyObject" then
        d = "Destroy Object ID " .. tostring(o.target or 1)
    elseif t == "touchObject" then
        d = "Touch Object ID " .. tostring(o.target or 1)
    end
    if (o.timeLimit or 0) > 0 then d = d .. " [limit " .. o.timeLimit .. "s]" end
    return d
end

local function patchObjectivesGridDisplay()
    if not isElement(objListGrid) or not liveMission or type(liveMission.objectives) ~= "table" then return end
    local rowCount = guiGridListGetRowCount(objListGrid)
    for i = 1, math.min(rowCount, #liveMission.objectives) do
        local o = liveMission.objectives[i]
        if o and O.OBJECTIVE_TYPES[o.type] then
            guiGridListSetItemText(objListGrid, i - 1, 2, "Objects", false, false)
            guiGridListSetItemText(objListGrid, i - 1, 3, describeObjectObjective(o), false, false)
        end
    end
end

-- Capture live reference to editor.lua's M table on every refresh()/record()
local origToJSON = toJSON
toJSON = function(val, compact, pretty)
    if type(val) == "table" and type(val.peds) == "table"
        and type(val.vehicles) == "table" and type(val.objectives) == "table"
        and type(val.player) == "table" then
        syncFromMission(val)
        setTimer(patchObjectivesGridDisplay, 0, 1)
    end
    return origToJSON(val, compact, pretty)
end

-- Also intercept client->server save/test to ensure mapObjects is always attached
local origTriggerServer = triggerServerEvent
triggerServerEvent = function(ev, target, arg1, ...)
    if (ev == "dyom:save" or ev == "dyom:test") and type(arg1) == "table" and type(arg1.player) == "table" then
        liveMission = arg1
        writeObjectsToMission()
    elseif ev == "dyom:editor" then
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

for _, ev in ipairs({ "dyom:missionData", "dyom:started", "dyom:ended", "dyom:objective" }) do
    addEvent(ev, true)
end

addEventHandler("dyom:missionData", resourceRoot, function(m)
    if type(m) == "table" then
        liveMission = m
        local raw = type(m.player) == "table" and m.player.mapObjects or ""
        lastEncoded = raw
        objects = O.decode(raw) or {}
        fillPlacedList()
        setTimer(function()
            rebuildObjectPreviews()
            patchObjectivesGridDisplay()
        end, 50, 1)
    end
end, true, "low")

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

local function snapObjectToGround(el, x, y, z)
    local _, _, minZ = getElementBoundingBox(el)
    local _, _, sz = getObjectScale(el)
    local bottomOffset = (minZ and minZ < 0) and (-minZ * (sz or 1)) or 0
    local hit, hx, hy, hz = processLineOfSight(x, y, z + 3.0, x, y, z - 60.0,
        true, true, false, true, false, false, false, false, el)
    if hit then
        return hx, hy, hz + bottomOffset
    end
    local gz = getGroundPosition(x, y, z + 2.0)
    if gz and gz ~= 0 then
        return x, y, gz + bottomOffset
    end
    return x, y, z
end

local function updateGhostTransform(s)
    if not s or not isElement(s.ghost) then return end
    setElementPosition(s.ghost, s.obj.x, s.obj.y, s.obj.z)
    setElementRotation(s.ghost, s.obj.rx, s.obj.ry, s.obj.rz)
    setObjectScale(s.ghost, s.obj.scale)
    setElementDoubleSided(s.ghost, s.obj.doublesided == true)
end

local function finishMapEditor(saveChanges)
    local s = mapEd
    if not s then return end
    mapEd = nil

    if isElement(s.ghost) then destroyElement(s.ghost) end
    setElementFrozen(localPlayer, s.wasFrozen)
    setCameraTarget(localPlayer)
    setMapEdHudHidden(false)

    if saveChanges and s.editIndex and objects[s.editIndex] then
        objects[s.editIndex] = O.normalize(s.obj) or objects[s.editIndex]
        writeObjectsToMission()
        say(("Updated Object ID %d (%s)."):format(s.editIndex, s.obj.name))
    end

    fillPlacedList(s.editIndex or #objects)
    rebuildObjectPreviews()
    if editorOpen and L then
        L.setVisible(true)
        showCursor(true)
    end
end

function dyomCancelObjectEditor()
    finishMapEditor(false)
end

local function startMapEditor(spec, editIndex)
    if mapEd or (dyomCameraBusy and dyomCameraBusy()) or (dyomCarrecBusy and dyomCarrecBusy()) then
        return say("Finish the current camera or route tool first.")
    end
    local obj = O.normalize(spec)
    if not obj then return say("Invalid object model ID (321–19999).") end

    local dim = getElementDimension(localPlayer)
    local intId = editIndex and obj.interior or getElementInterior(localPlayer)
    obj.interior = intId

    local cx, cy, cz, lx, ly, lz = getCameraMatrix()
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
    setElementDoubleSided(ghost, obj.doublesided == true)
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
        cursorFollow = not editIndex, -- surface follow on by default for new placements
        wasFrozen = isElementFrozen(localPlayer),
        placedCount = 0,
    }

    if L then L.setVisible(false) end
    showCursor(false)
    if editIndex then rebuildObjectPreviews() end
    setMapEdHudHidden(true)
    setElementFrozen(localPlayer, true)

    say(editIndex
        and ("Editing Object ID %d (%s). Arrows/PgUp/PgDn move, Wheel rotates, Enter/LMB saves, %s cancels."):format(editIndex, obj.name, dyomEditorMenuKey():upper())
        or ("Map Editor placement (%s). Aim + LMB/Enter to place, [G] toggle surface follow, [F] snap ground, [%s] return."):format(obj.name, dyomEditorMenuKey():upper()))
end

local function placeCurrentObject()
    local s = mapEd
    if not s then return end
    if s.editIndex then
        finishMapEditor(true)
        return
    end
    if #objects >= O.MAX_OBJECTS then
        return say("Object limit reached (80).")
    end
    local copy = O.normalize(s.obj)
    if not copy then return end
    objects[#objects + 1] = copy
    s.placedCount = s.placedCount + 1
    writeObjectsToMission()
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
    if not s or not down or isCursorShowing() or isMTAWindowActive() or guiGetInputEnabled() then return end

    local fine = getKeyState("lalt") or getKeyState("ralt")
    local fast = getKeyState("lshift") or getKeyState("rshift")
    local ctrl = getKeyState("lctrl") or getKeyState("rctrl")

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
        placeCurrentObject()
    elseif key == "mouse2" or key == dyomEditorMenuKey() or key == "backspace" then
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
    if getKeyState("space") or getKeyState("e") then mz = mz + 1 end
    if getKeyState("q") or getKeyState("c") then mz = mz - 1 end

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
                local _, _, minZ = getElementBoundingBox(s.ghost)
                local _, _, sz = getObjectScale(s.ghost)
                local bottom = (minZ and minZ < 0) and (-minZ * (sz or 1)) or 0
                s.obj.x, s.obj.y, s.obj.z = hx, hy, hz + bottom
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
            .. "Shift: Fast  |  Alt: Fine  |  [ / ]: Scale  |  [G] Surface Follow  |  [F] Snap Ground  |  [R] Reset Rot  |  [B] Breakable\n"
            .. "[LMB / Enter] " .. (s.editIndex and "Save Position" or "Place Object") .. "   |   [RMB / " .. dyomEditorMenuKey():upper() .. " / Backspace] Return to Editor"
        outlined(hint, 0, sh - 78, sw, sh - 18, tocolor(255, 255, 255, 255), 1.0, "default-bold", "center", "bottom")
        return
    end

    -- 3D labels for placed objects while in normal editor mode
    if editorOpen and not missionTesting and not (dyomCameraBusy and dyomCameraBusy()) and not (dyomCarrecBusy and dyomCarrecBusy()) then
        local px, py, pz = getElementPosition(localPlayer)
        local interior = getElementInterior(localPlayer)
        for i, obj in ipairs(objects) do
            local oint = (obj.interior and obj.interior >= 0) and obj.interior or interior
            if oint == interior and getDistanceBetweenPoints3D(px, py, pz, obj.x, obj.y, obj.z) <= 100 then
                local drawMove = obj.move
                if routeEdit and routeEdit.idx == i then
                    -- live preview while placing: read the points straight from the waypoint tool
                    local live = {}
                    for _, p in ipairs(DyomOptions.waypoints(routeEdit.row.path or "") or {}) do live[#live + 1] = { p[1], p[2], p[3] - 1 } end
                    local zoff = (routeEdit.hadPoints and obj.move and obj.move.zOffset)
                        or (live[1] and (obj.z - live[1][3])) or 0
                    drawMove = { points = live, zOffset = zoff, mode = obj.move and obj.move.mode or "loop" }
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
                local sx, sy = getScreenFromWorldPosition(obj.x, obj.y, obj.z + 1.2)
                if sx then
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
-- Spinning model preview on the left side of the screen for the selected catalogue model.
local modelPreview = { model = nil, el = nil }
local previewTimer

local function destroyModelPreview()
    if isElement(modelPreview.el) then destroyElement(modelPreview.el) end
    modelPreview.el = nil
end

local function setPreviewModel(model)
    model = tonumber(model)
    if not model or model % 1 ~= 0 or model < 321 or model > 19999 then model = nil end
    if model == modelPreview.model then return end
    modelPreview.model = model
    destroyModelPreview()
end

local function previewTabVisible()
    return editorOpen and not missionTesting and not mapEd and L and isElement(L.window) and guiGetVisible(L.window)
        and isElement(objectsPage) and L.selectedPage and L.selectedPage() == objectsPage
end

addEventHandler("onClientRender", root, function()
    if not modelPreview.model or not previewTabVisible() then
        destroyModelPreview()
        return
    end
    if not isElement(modelPreview.el) then
        local el = createObject(modelPreview.model, 0, 0, 0)
        if not el then
            modelPreview.model = nil
            return
        end
        setElementCollisionsEnabled(el, false)
        setElementFrozen(el, true)
        modelPreview.el = el
    end
    local el = modelPreview.el
    setElementInterior(el, getElementInterior(localPlayer))
    setElementDimension(el, getElementDimension(localPlayer))
    local cx, cy, cz, lx, ly, lz, _, fov = getCameraMatrix()
    local fx, fy, fz = lx - cx, ly - cy, lz - cz
    local length = math.sqrt(fx * fx + fy * fy + fz * fz)
    if length < 0.001 then return end
    fx, fy, fz = fx / length, fy / length, fz / length
    local rx, ry = fy, -fx
    local rl = math.sqrt(rx * rx + ry * ry)
    if rl < 0.001 then return end
    rx, ry = rx / rl, ry / rl
    local ux, uy, uz = ry * fz, -rx * fz, rx * fy - ry * fx
    local radius = math.max(0.3, math.min(60, getElementRadius(el) or 1))
    local _, _, minZ, _, _, maxZ = getElementBoundingBox(el)
    local centerZ = (minZ and maxZ) and (minZ + maxZ) / 2 or 0
    local half = math.tan(math.rad((fov or 70) / 2))
    local distance = radius * 2 / (0.32 * 2 * half)
    local sw, sh = guiGetScreenSize()
    local sideways = -(0.62 * half * distance * (sw / sh))
    local x = cx + fx * distance + rx * sideways
    local y = cy + fy * distance + ry * sideways
    local z = cz + fz * distance + uz * 0.05 * distance - centerZ
    setElementPosition(el, x, y, z)
    setElementRotation(el, 0, 0, (getTickCount() * 0.06) % 360)
    local sx, sy = getScreenFromWorldPosition(x, y, z + centerZ - radius * 1.25)
    if sx then
        dxDrawText(("Model %d"):format(modelPreview.model), sx - 80, sy, sx + 80, sy + 20,
            tocolor(255, 255, 255, 230), 1, "default-bold", "center", "top")
    end
end)

-- Original DYOM objects, resolved from their model names the first time they are needed.
local originalItems
local function getOriginalItems()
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

local function fillCatalog()
    if not isElement(catalogGrid) then return end
    guiGridListClear(catalogGrid)
    if resetCatalogScroll then resetCatalogScroll() end
    catalogRows = {}
    local catIdx = guiComboBoxGetSelected(catCombo)
    local selectedCat = O.CATEGORIES[(catIdx and catIdx >= 0) and (catIdx + 1) or 1] or O.CATEGORY_ORIGINAL
    local query = (guiGetText(searchEdit) or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")

    local source = (selectedCat == O.CATEGORY_ORIGINAL) and getOriginalItems() or O.CATALOG
    for _, item in ipairs(source) do
        local catOk = (selectedCat == O.CATEGORY_ORIGINAL) or (selectedCat == O.CATEGORY_ALL) or (item.cat == selectedCat)
        local queryOk = (query == "")
            or item.name:lower():find(query, 1, true)
            or tostring(item.model):find(query, 1, true)
        if catOk and queryOk then
            local row = guiGridListAddRow(catalogGrid)
            guiGridListSetItemText(catalogGrid, row, 1, tostring(item.model), false, true)
            guiGridListSetItemText(catalogGrid, row, 2, item.name .. (item.breakable and " [BRK]" or ""), false, false)
            catalogRows[#catalogRows + 1] = item
        end
    end
end

local function buildObjectsTab()
    if not L or not isElement(L.window) or isElement(objectsPage) then return end
    local sc = L.scale or 1
    objectsPage = L.objects
    L.onTabSelected(objectsPage,fillPlacedList)

    local fieldHeight = 23
    local function fieldLabel(text,x,y,w)
        return L.createFieldLabel(objectsPage,text,x,y,w,fieldHeight)
    end
    local function btn(text, x, y, w, h, fn)
        local el = guiCreateButton(x * sc, y * sc, w * sc, (h or 26) * sc, text, false, objectsPage)
        L.styleButton(el,objectsPage,text,x,y,w,h or 26)
        addEventHandler("onClientGUIClick", el, function(b, st)
            if b == "left" and (not st or st == "up") then fn() end
        end, false)
        return el
    end

    -- Left column (compact: y = 6..328, cleanly ABOVE Test/Save/Missions/Close editor at y >= 380)
    fieldLabel("Category", 10, 5, 66)
    catCombo = guiCreateComboBox(78 * sc, 8 * sc, 308 * sc, 145 * sc, "", false, objectsPage)
    for _, cName in ipairs(O.CATEGORIES) do guiComboBoxAddItem(catCombo, cName) end
    guiComboBoxSetSelected(catCombo, 0)
    addEventHandler("onClientGUIComboBoxAccepted", catCombo, fillCatalog, false)

    fieldLabel("Search", 10, 33, 66)
    searchEdit = guiCreateEdit(78 * sc, 33 * sc, 190 * sc, fieldHeight * sc, "", false, objectsPage)
    addEventHandler("onClientGUIChanged", searchEdit, fillCatalog, false)

    fieldLabel("Model", 274, 33, 42)
    modelEdit = guiCreateEdit(318 * sc, 33 * sc, 68 * sc, fieldHeight * sc, "1225", false, objectsPage)
    guiEditSetMaxLength(modelEdit, 6)
    addEventHandler("onClientGUIChanged", modelEdit, function()
        if isTimer(previewTimer) then killTimer(previewTimer) end
        previewTimer = setTimer(function() setPreviewModel(guiGetText(modelEdit)) end, 300, 1)
    end, false)

    -- Compact catalog list (h=112) so nothing pushes into the bottom mission buttons
    catalogGrid = guiCreateGridList(10 * sc, 62 * sc, 376 * sc, 112 * sc, false, objectsPage)
    guiGridListSetSortingEnabled(catalogGrid, false)
    guiGridListAddColumn(catalogGrid, "Model", 0.22)
    guiGridListAddColumn(catalogGrid, "Object Name", 0.72)
    local function selectCatalogRow(row)
        local item = catalogRows[row + 1]
        if item then
            guiSetText(modelEdit, tostring(item.model))
            setPreviewModel(item.model)
            guiCheckBoxSetSelected(brkCheck, item.breakable == true)
        end
    end
    addEventHandler("onClientGUIClick", catalogGrid, function(button,state)
        if button ~= "left" or (state and state ~= "up") or (L.blocked and L.blocked()) then return end
        selectCatalogRow(guiGridListGetSelectedItem(catalogGrid))
    end, false)
    resetCatalogScroll = L.registerList(objectsPage,catalogGrid,{{"Model ID",80},{"Object Name",265}},false,{
        x=10,y=62,w=376,h=112,rowHeight=16,select=selectCatalogRow,
    })

    fieldLabel("Spawn ID", 10, 181, 60)
    spawnEdit = guiCreateEdit(72 * sc, 181 * sc, 48 * sc, fieldHeight * sc, "0", false, objectsPage)
    fieldLabel("Hide ID", 130, 181, 50)
    hideEdit = guiCreateEdit(182 * sc, 181 * sc, 48 * sc, fieldHeight * sc, "0", false, objectsPage)
    brkCheck = guiCreateCheckBox(244 * sc, 181 * sc, 18 * sc, fieldHeight * sc, "", true, false, objectsPage)
    brkLabel = fieldLabel("Breakable", 266, 181, 110)

    btn("Place object (Map Editor)", 10, 214, 184, 28, function()
        local model = tonumber(guiGetText(modelEdit))
        if not model or model < 321 or model > 19999 then
            return say("Enter a valid GTA object Model ID (321–19999).")
        end
        local sp = clamp(math.floor(tonumber(guiGetText(spawnEdit)) or 0), 0, 100)
        local hd = clamp(math.floor(tonumber(guiGetText(hideEdit)) or 0), 0, 100)
        if hd > 0 and hd < sp then
            return say("Hide objective ID must be 0 or >= Spawn objective ID.")
        end
        local spec = O.defaultObject(model, 0, 0, 0, 0, 0, 0, getElementInterior(localPlayer))
        local picked = catalogRows[guiGridListGetSelectedItem(catalogGrid) + 1]
        if picked and picked.model == model and picked.cat == O.CATEGORY_ORIGINAL then
            spec.name = (picked.name:gsub("^%d+%.%s*", ""))
        end
        spec.spawn = sp
        spec.hide = hd
        spec.breakable = guiCheckBoxGetSelected(brkCheck)
        spec.bar = spec.breakable
        startMapEditor(spec, nil)
    end)

    btn("Move / Rotate in 3D", 202, 214, 184, 28, function()
        local idx = guiGridListGetSelectedItem(placedGrid) + 1
        local obj = objects[idx]
        if not obj then return say("Select a placed object first.") end
        local clone = O.normalize(obj)
        startMapEditor(clone, idx)
    end)

    btn("Place security camera", 202, 280, 184, 26, function()
        local sp = clamp(math.floor(tonumber(guiGetText(spawnEdit)) or 0), 0, 100)
        local hd = clamp(math.floor(tonumber(guiGetText(hideEdit)) or 0), 0, 100)
        if hd > 0 and hd < sp then return say("Hide objective ID must be 0 or >= Spawn objective ID.") end
        local spec = O.defaultObject(O.CAMERA_MODEL, 0, 0, 0, 0, 0, 0, getElementInterior(localPlayer))
        spec.name,spec.spawn,spec.hide = "Security Camera",sp,hd
        spec.breakable,spec.bar,spec.collisions = false,false,false
        spec.camera = O.defaultCamera()
        startMapEditor(spec, nil)
    end)

    btn("Place effect", 10, 312, 184, 26, function()
        local sp = clamp(math.floor(tonumber(guiGetText(spawnEdit)) or 0), 0, 100)
        local hd = clamp(math.floor(tonumber(guiGetText(hideEdit)) or 0), 0, 100)
        if hd > 0 and hd < sp then return say("Hide objective ID must be 0 or >= Spawn objective ID.") end
        local spec = O.defaultObject(O.EFFECT_MODEL, 0, 0, 0, 0, 0, 0, getElementInterior(localPlayer))
        spec.name,spec.spawn,spec.hide = "Effect",sp,hd
        spec.breakable,spec.bar,spec.collisions = false,false,false
        spec.effect = O.defaultEffect()
        startMapEditor(spec, nil)
    end)

    local MOVE_PREFIX = "mv_"
    local function routeToPath(points)
        local entries = {}
        for _, p in ipairs(points or {}) do entries[#entries + 1] = ("%.2f,%.2f,%.2f"):format(p[1], p[2], p[3] + 1) end
        return table.concat(entries, ";")
    end
    openObjectInspector = function(idx)
        local obj = objects[idx]
        if not obj then return end
        local fields = {}
        for _, field in ipairs(O.inspectorFields) do fields[#fields + 1] = field end
        for _, field in ipairs(O.MOVE_FIELDS) do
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
        for _, p in ipairs(move.points or {}) do points[#points + 1] = { p[1], p[2], p[3] } end
        local orig = O.normalize(obj)
        local previewEntry = previewObjs[idx]
        local function applyResult(result)
            local mv = { points = points }
            for k, v in pairs(result) do
                if k:sub(1, #MOVE_PREFIX) == MOVE_PREFIX then mv[k:sub(#MOVE_PREFIX + 1)] = v else obj[k] = v end
            end
            obj.move = mv
            objects[idx] = O.normalize(obj) or obj
            obj = objects[idx]
            writeObjectsToMission()
            fillPlacedList(idx)
            rebuildObjectPreviews()
        end
        dyomOpenInspector(("Object ID %d"):format(idx), fields, draft,
            function(result)
                if result.hide > 0 and result.hide < result.spawn then
                    return false, "Hide objective ID must be 0 or >= Spawn ID."
                end
                applyResult(result)
            end,
            nil,
            function()
                objects[idx] = orig
                rebuildObjectPreviews()
            end,
            {
                label = "Place route points",
                run = function(result)
                    if result.hide > 0 and result.hide < result.spawn then
                        return false, "Hide objective ID must be 0 or >= Spawn ID."
                    end
                    applyResult(result)
                    local current = objects[idx]
                    local hadPoints = #points > 0
                    local row = { path = routeToPath(points) }
                    return true, nil, function()
                        if not dyomBeginWaypoints then return end
                        routeEdit = { idx = idx, row = row, hadPoints = hadPoints }
                        dyomBeginWaypoints(row, "path", { interior = current.interior }, function()
                            routeEdit = nil
                            local placed = DyomOptions.waypoints(row.path or "") or {}
                            local newPoints = {}
                            for _, p in ipairs(placed) do newPoints[#newPoints + 1] = { p[1], p[2], p[3] - 1 } end
                            local target = objects[idx]
                            if target then
                                local mv = target.move
                                if not mv then
                                    mv = { points = {} }
                                    for _, field in ipairs(O.MOVE_FIELDS) do mv[field.key] = field.default end
                                end
                                if not hadPoints and #newPoints > 0 then
                                    mv.zOffset = math.max(-100, math.min(100, target.z - newPoints[1][3]))
                                end
                                mv.points = newPoints
                                target.move = mv
                                objects[idx] = O.normalize(target) or target
                                writeObjectsToMission()
                                fillPlacedList(idx)
                                rebuildObjectPreviews()
                            end
                            openObjectInspector(idx)
                        end)
                    end
                end,
            },
            function(key, val)
                if previewEntry and isElement(previewEntry.el) then
                    local rx, ry, rz = getElementRotation(previewEntry.el)
                    if key == "rx" then setElementRotation(previewEntry.el, val, ry, rz)
                    elseif key == "ry" then setElementRotation(previewEntry.el, rx, val, rz)
                    elseif key == "rz" then setElementRotation(previewEntry.el, rx, ry, val)
                    elseif key == "scale" then setObjectScale(previewEntry.el, val) end
                end
            end
        )
    end

    btn("Edit selected", 10, 248, 120, 26, function()
        local idx = guiGridListGetSelectedItem(placedGrid) + 1
        local obj = objects[idx]
        if not obj then return say("Select a placed object first.") end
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
            local before = O.normalize(obj)
            dyomOpenInspector(("Effect ID %d"):format(idx), fields, draft,
                function(result)
                    if result.hide > 0 and result.hide < result.spawn then
                        return false, "Hide objective ID must be 0 or >= Spawn ID."
                    end
                    for key, value in pairs(result) do
                        if key:sub(1, 3) == "fx_" then obj.effect[key:sub(4)] = value else obj[key] = value end
                    end
                    objects[idx] = O.normalize(obj) or obj
                    writeObjectsToMission()
                    fillPlacedList(idx)
                    rebuildObjectPreviews()
                end,
                nil,
                function()
                    objects[idx] = before
                    rebuildObjectPreviews()
                end)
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
            local before = O.normalize(obj)
            dyomOpenInspector(("Security camera ID %d"):format(idx), fields, draft,
                function(result)
                    if result.hide > 0 and result.hide < result.spawn then
                        return false, "Hide objective ID must be 0 or >= Spawn ID."
                    end
                    for key, value in pairs(result) do
                        if key:sub(1, 4) == "cam_" then obj.camera[key:sub(5)] = value else obj[key] = value end
                    end
                    objects[idx] = O.normalize(obj) or obj
                    writeObjectsToMission()
                    fillPlacedList(idx)
                    rebuildObjectPreviews()
                end,
                nil,
                function()
                    objects[idx] = before
                    rebuildObjectPreviews()
                end)
            return
        end
        openObjectInspector(idx)
    end)

    btn("Duplicate", 138, 248, 120, 26, function()
        local idx = guiGridListGetSelectedItem(placedGrid) + 1
        local obj = objects[idx]
        if not obj then return say("Select a placed object first.") end
        if #objects >= O.MAX_OBJECTS then return say("Object limit reached (80).") end
        local copy = O.normalize(obj)
        objects[#objects + 1] = copy
        writeObjectsToMission()
        fillPlacedList(#objects)
        startMapEditor(O.normalize(copy), #objects)
    end)

    btn("Go to object", 266, 248, 120, 26, function()
        local idx = guiGridListGetSelectedItem(placedGrid) + 1
        local obj = objects[idx]
        if not obj then return say("Select a placed object first.") end
        triggerServerEvent("dyom:objectiveTeleport", resourceRoot, obj.x, obj.y, obj.z + 1.2, obj.interior or 0)
    end)

    btn("Delete selected", 10, 280, 184, 26, function()
        local idx = guiGridListGetSelectedItem(placedGrid) + 1
        if not objects[idx] then return say("Select a placed object first.") end
        table.remove(objects, idx)
        if liveMission and type(liveMission.objectives) == "table" then
            for _, o in ipairs(liveMission.objectives) do
                if O.OBJECTIVE_TYPES[o.type] and o.target then
                    if o.target > idx then o.target = o.target - 1
                    elseif o.target == idx then o.target = math.max(1, math.min(idx, #objects)) end
                end
            end
        end
        writeObjectsToMission()
        fillPlacedList(math.min(idx, #objects))
        rebuildObjectPreviews()
        patchObjectivesGridDisplay()
        say("Deleted Object ID " .. idx .. ".")
    end)

    L.alignFormTop(objectsPage,5,catalogGrid)
    placedGrid = L.createRightList(objectsPage)

    fillCatalog()
    fillPlacedList()
end

-------------------------------------------------------------------------------
-- Integrate "Objects" category into the existing Objectives tab
-------------------------------------------------------------------------------
local function integrateObjectivesTab(addBtnX, addBtnY, addBtnW, addBtnH)
    if objectivesIntegrated or not L or not isElement(L.objectives) then return end
    local sc = L.scale or 1

    local combos, edits = {}, {}
    for _, child in ipairs(getElementChildren(L.objectives)) do
        local kind = getElementType(child)
        if kind == "gui-combobox" then
            combos[#combos + 1] = child
        elseif kind == "gui-edit" then
            edits[#edits + 1] = child
        elseif kind == "gui-gridlist" then
            objListGrid = child
        elseif kind == "gui-button" and guiGetText(child) == "Add objective" then
            origAddObjBtn = child
        end
    end

    -- Identify category combo (leftmost) & type combo (to its right)
    table.sort(combos, function(a, b)
        local ax = guiGetPosition(a, false)
        local bx = guiGetPosition(b, false)
        return ax < bx
    end)
    objCatCombo = combos[1]
    objTypeCombo = combos[2]

    -- Identify text edit (top) and timeLimit edit (second)
    table.sort(edits, function(a, b)
        local _, ay = guiGetPosition(a, false)
        local _, by = guiGetPosition(b, false)
        return ay < by
    end)
    objTextEdit = edits[1]
    objLimitEdit = edits[2]

    if not (isElement(objCatCombo) and isElement(objTypeCombo) and isElement(origAddObjBtn)) then return end

    -- Expand category dropdown height slightly so all 5 categories are visible without scroll
    local cw = guiGetSize(objCatCombo, false)
    guiSetSize(objCatCombo, cw, 260 * sc, false)
    OBJ_CATEGORY_INDEX = guiComboBoxAddItem(objCatCombo, "Optional: Objects")

    objectivesIntegrated = true
    -- Create swap-in "Add objective" button for when "Objects" category is active
    local bx, by = guiGetPosition(origAddObjBtn, false)
    local bw, bh = guiGetSize(origAddObjBtn, false)
    customAddObjBtn = guiCreateButton(bx, by, bw, bh, "Add objective", false, L.objectives)
    if addBtnX and L.styleButton then
        L.styleButton(customAddObjBtn, L.objectives, "Add objective", addBtnX, addBtnY, addBtnW, addBtnH)
    else
        guiSetAlpha(customAddObjBtn, L.isNative() and 1 or 0)
    end
    L.setFormPosition(L.objectives,customAddObjBtn,bx/sc,by/sc-L.formInset(L.objectives))
    guiSetVisible(customAddObjBtn, false)

    local function syncAddButton()
        local isObjCat = (guiComboBoxGetSelected(objCatCombo) == OBJ_CATEGORY_INDEX)
        guiSetVisible(origAddObjBtn, not isObjCat)
        guiSetVisible(customAddObjBtn, isObjCat)
        if isObjCat then
            guiComboBoxClear(objTypeCombo)
            for _, item in ipairs(OBJ_TYPES_LIST) do
                guiComboBoxAddItem(objTypeCombo, item[2])
            end
            guiComboBoxSetSelected(objTypeCombo, 0)
        end
    end

    addEventHandler("onClientGUIComboBoxAccepted", objCatCombo, syncAddButton, false)

    addEventHandler("onClientGUIClick", customAddObjBtn, function(btn, state)
        if btn ~= "left" or (state and state ~= "up") then return end
        if not liveMission then
            return say("Open or place a player start first so the mission initializes.")
        end
        if #objects == 0 then
            return say("Place at least one object in the Objects tab first.")
        end
        if #liveMission.objectives >= 100 then
            return say("Objective limit reached (100).")
        end
        local typeIdx = guiComboBoxGetSelected(objTypeCombo) + 1
        local picked = OBJ_TYPES_LIST[typeIdx]
        if not picked then return end
        local kind = picked[1]

        -- Pick a sensible default target (prefer a breakable object for destroyObject)
        local defaultTarget = 1
        if kind == "destroyObject" then
            local foundBrk = nil
            for i, obj in ipairs(objects) do
                if obj.breakable then foundBrk = i; break end
            end
            if not foundBrk then
                return say("Destroy object requires a placed object with the Breakable flag enabled.")
            end
            defaultTarget = foundBrk
        end

        local text = isElement(objTextEdit) and (guiGetText(objTextEdit):gsub("[\r\n]", "")) or ""
        local limit = isElement(objLimitEdit) and (tonumber(guiGetText(objLimitEdit)) or 0) or 0

        local newObj = {
            type = kind,
            text = text,
            timeLimit = math.max(0, math.floor(limit)),
            target = defaultTarget,
            markerColor = "default",
        }
        if kind == "photoObject" then newObj.maximum = 35
        elseif kind == "shootObject" then newObj.hits = 1
        elseif kind == "touchObject" then newObj.radius = 2.0 end

        -- Insert after currently selected objective (or at end)
        local sel = isElement(objListGrid) and (guiGridListGetSelectedItem(objListGrid) + 1) or 0
        local insertIdx = (sel > 0 and sel <= #liveMission.objectives) and (sel + 1) or (#liveMission.objectives + 1)

        -- Shift stage numbers for elements spawning/hiding at or after insertIdx
        for _, grp in ipairs({ liveMission.peds, liveMission.vehicles, liveMission.pickups, objects }) do
            for _, row in ipairs(grp or {}) do
                for _, k in ipairs({ "spawn", "hide", "survive" }) do
                    if row[k] and row[k] >= insertIdx and row[k] < 100 then
                        row[k] = row[k] + 1
                    end
                end
            end
        end

        table.insert(liveMission.objectives, insertIdx, newObj)
        writeObjectsToMission()

        -- Update objectives gridlist immediately
        if isElement(objListGrid) then
            guiGridListClear(objListGrid)
            for i, o in ipairs(liveMission.objectives) do
                local r = guiGridListAddRow(objListGrid)
                guiGridListSetItemText(objListGrid, r, 1, tostring(i), false, false)
                local catName = O.OBJECTIVE_TYPES[o.type] and "Objects" or "Mission"
                local desc = O.OBJECTIVE_TYPES[o.type] and describeObjectObjective(o) or (D.names[o.type] or o.type)
                guiGridListSetItemText(objListGrid, r, 2, catName, false, false)
                guiGridListSetItemText(objListGrid, r, 3, desc, false, false)
                guiGridListSetItemText(objListGrid, r, 4, o.text or "", false, false)
            end
            guiGridListSetSelectedItem(objListGrid, insertIdx - 1, 1)
        end

        -- Open inspector right away so the author can pick Object ID, hits/radius/range, text
        dyomOpenInspector(D.names[kind] or kind, D.inspector(kind), newObj, function(result)
            local targetObj = objects[result.target]
            if not targetObj then
                return false, ("Object ID %s does not exist."):format(tostring(result.target))
            end
            if kind == "destroyObject" and not targetObj.breakable then
                return false, ("Object ID %d must have the Breakable flag enabled."):format(result.target)
            end
            for k, v in pairs(result) do newObj[k] = v end
            patchObjectivesGridDisplay()
            if isElement(objListGrid) then
                guiGridListSetItemText(objListGrid, insertIdx - 1, 4, newObj.text or "", false, false)
            end
        end)
    end, false)
end

-- Hook L.styleButton before editor.lua loads so we catch lazy buildGui() on first /dyom or load
if L and type(L.styleButton) == "function" then
    local origStyleBtn = L.styleButton
    L.styleButton = function(element, parent, label, x, y, w, h)
        local res = origStyleBtn(element, parent, label, x, y, w, h)
        if not objectivesIntegrated and parent == L.objectives and label == "Add objective" then
            setTimer(function() integrateObjectivesTab(x, y, w, h) end, 0, 1)
        end
        return res
    end
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    buildObjectsTab()
    -- Also check in case buildGui() already ran
    setTimer(integrateObjectivesTab, 250, 1)
end, true, "low")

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
    if not editorOpen or missionTesting or not dyomCameraDrawCone then return end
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
