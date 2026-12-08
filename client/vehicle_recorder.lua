-- Client-side interactive vehicle route recorder (carrec), 3D editor previews,
-- and automatic editor.lua / DyomLayout integration (zero edits to editor.lua).
--
-- Public API:
--   dyomStartVehicleRecord(vehicleSpec, opts, onDone)
--   dyomStopVehicleRecord(cancel)
--   dyomCarrecBusy()
--   dyomGetTrackedVehicle(index)
--   dyomClearCarrecPreviews()
--   dyomAddCarrecPreview(key, recString, interior, label, loop)
--   dyomRemoveCarrecPreview(key)

local C = DyomCarrec
local D = DyomOptions
local L = DyomLayout
local sw, sh = guiGetScreenSize()

local session = nil          -- active recording session
local previews = {}          -- [key] = { points, duration, frameCount, interior, label, loop }
local trackedVehicles = {}   -- [i] = { element = previewVeh, row = M.vehicles[i] }
local vehiclesGrid = nil
local lastPreviewElement = nil

local function say(text)
    outputChatBox("[Route Recorder] " .. text, 120, 220, 255)
end

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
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

-------------------------------------------------------------------------------
-- 3D Preview management
-------------------------------------------------------------------------------
function dyomClearCarrecPreviews()
    previews = {}
end

-- Editor-owned previews: rebuilt straight from the mission rows, independent of
-- which preview vehicles are alive or tracked.
local synced = {}
local syncedEnabled = false

local function buildCarrecPreview(recString,interior,label,loop)
    local decoded = C.decode(recString)
    if not decoded or not decoded.frames or #decoded.frames == 0 then return nil end
    local frames = decoded.frames
    local step = math.max(1,math.floor(#frames/140))
    local pts = {}
    for i = 1,#frames,step do
        local f = frames[i]
        pts[#pts+1] = {f[2],f[3],f[4]}
    end
    local last = frames[#frames]
    local tail = pts[#pts]
    if tail[1] ~= last[2] or tail[2] ~= last[3] or tail[3] ~= last[4] then
        pts[#pts+1] = {last[2],last[3],last[4]}
    end
    return {points=pts,duration=decoded.duration/1000,frameCount=#frames,interior=interior,
        label=label or "Route",loop=loop == true}
end

function dyomSyncCarrecPreviews(m,enabled)
    synced = {}
    syncedEnabled = enabled == true and type(m) == "table"
    if not syncedEnabled then return 0 end
    local count = 0
    for i,v in ipairs(m.vehicles or {}) do
        if type(v) == "table" and v.routeRec and v.routeRec ~= "" then
            local entry = buildCarrecPreview(v.routeRec,v.interior,"Vehicle "..i,v.routeLoop)
            if entry then synced[v] = entry; count = count+1 end
        end
    end
    for i,o in ipairs(m.objectives or {}) do
        if type(o) == "table" and o.type == "vehicleRoute" and o.routeAction ~= "stop"
            and o.routeRec and o.routeRec ~= "" then
            local car = m.vehicles and m.vehicles[o.target]
            local entry = buildCarrecPreview(o.routeRec,car and car.interior,
                ("Obj %d · Veh %s"):format(i,tostring(o.target or 0)),o.routeLoop)
            if entry then synced[o] = entry; count = count+1 end
        end
    end
    return count
end

function dyomCarrecPreviewStats()
    local a,b = 0,0
    for _ in pairs(synced) do a = a+1 end
    for _ in pairs(previews) do b = b+1 end
    return a,b,syncedEnabled,isElement(lastPreviewElement)
end

function dyomRemoveCarrecPreview(key)
    if key ~= nil then previews[key] = nil end
end

function dyomAddCarrecPreview(key, recString, interior, label, loop)
    if key == nil then return end
    local decoded = C.decode(recString)
    if not decoded then
        previews[key] = nil
        return
    end
    local frames = decoded.frames
    local step = math.max(1, math.floor(#frames / 140))
    local pts = {}
    for i = 1, #frames, step do
        local f = frames[i]
        pts[#pts + 1] = { f[2], f[3], f[4] }
    end
    local last = frames[#frames]
    if pts[#pts][1] ~= last[2] or pts[#pts][2] ~= last[3] or pts[#pts][3] ~= last[4] then
        pts[#pts + 1] = { last[2], last[3], last[4] }
    end
    previews[key] = {
        points = pts,
        duration = decoded.duration / 1000,
        frameCount = #frames,
        interior = interior,
        label = label or "Route",
        loop = loop == true,
    }
end

function dyomGetTrackedVehicleEntry(index)
    return trackedVehicles[index]
end

function dyomGetTrackedVehicle(index)
    local entry = trackedVehicles[index]
    return entry and entry.row or nil
end

-- Track live M.vehicles[i] references automatically via editor.lua's rebuildPreview()
if D and type(D.applyVehiclePaint) == "function" then
    local origApplyPaint = D.applyVehiclePaint
    D.applyVehiclePaint = function(vehicle, data)
        origApplyPaint(vehicle, data)
        if isElement(vehicle) and type(data) == "table" then
            if #trackedVehicles > 0 and not isElement(trackedVehicles[1].element) then
                trackedVehicles = {}
                previews = {}
            end
            local idx = #trackedVehicles + 1
            trackedVehicles[idx] = { element = vehicle, row = data }
            lastPreviewElement = vehicle
            if data.routeRec and data.routeRec ~= "" then
                dyomAddCarrecPreview(data, data.routeRec, data.interior, "Vehicle " .. idx, data.routeLoop)
            end
        end
    end
end

-- Also populate objective route previews whenever D.checkMission runs on the client
C._onMissionValidated = function(m)
    if type(m) ~= "table" then return end
    for i, v in ipairs(m.vehicles or {}) do
        if type(v) == "table" and v.routeRec and v.routeRec ~= "" then
            dyomAddCarrecPreview(v, v.routeRec, v.interior, "Vehicle " .. i, v.routeLoop)
        end
    end
    for i, o in ipairs(m.objectives or {}) do
        if type(o) == "table" and o.type == "vehicleRoute" and o.routeAction ~= "stop"
            and o.routeRec and o.routeRec ~= "" then
            local car = m.vehicles and m.vehicles[o.target]
            dyomAddCarrecPreview(o, o.routeRec, car and car.interior,
                ("Obj %d · Veh %s"):format(i, tostring(o.target or 0)), o.routeLoop)
        end
    end
end

-- Clean up tracked list if preview vehicles are destroyed (closing editor or starting test)
addEventHandler("onClientElementDestroy", resourceRoot, function()
    if source == lastPreviewElement then
        lastPreviewElement = nil
        local anyAlive = false
        for _, entry in ipairs(trackedVehicles) do
            if entry.element ~= source and isElement(entry.element) then
                anyAlive = true
                lastPreviewElement = entry.element
                break
            end
        end
        if not anyAlive then
            trackedVehicles = {}
            previews = {}
        end
    end
end)

-------------------------------------------------------------------------------
-- Recording session lifecycle
-------------------------------------------------------------------------------
local function captureFrame(vehicle, elapsedMs)
    local x, y, z = getElementPosition(vehicle)
    local rx, ry, rz = getElementRotation(vehicle)
    local vx, vy, vz = getElementVelocity(vehicle)
    local left = getPedAnalogControlState(localPlayer, "vehicle_left") or 0
    local right = getPedAnalogControlState(localPlayer, "vehicle_right") or 0
    local steer = clamp(right - left, -1, 1)

    local flags = 0
    if getPedControlState(localPlayer, "accelerate") then flags = flags + C.FLAG_ACCEL end
    if getPedControlState(localPlayer, "brake_reverse") then flags = flags + C.FLAG_BRAKE end
    if getPedControlState(localPlayer, "handbrake") then flags = flags + C.FLAG_HANDBRAKE end
    if getPedControlState(localPlayer, "horn") then flags = flags + C.FLAG_HORN end
    if getVehicleType(vehicle) == "Plane" and getVehicleLandingGearDown(vehicle) == false then
        flags = flags + C.FLAG_GEAR_UP
    end

    return { elapsedMs, x, y, z, rx, ry, rz, vx, vy, vz, steer, flags }
end

local function finishSession(resultString, notifyServer)
    local s = session
    if not s then return end
    session = nil

    toggleControl("enter_exit", true)
    if notifyServer then
        triggerServerEvent("dyom:recEnd", resourceRoot)
    end
    if s.onDone then
        s.onDone(resultString)
    end
end

local ghost -- {vehicle, frames, duration, start, loop, spec, onDone, label}

function dyomCarrecBusy()
    return session ~= nil or ghost ~= nil
end

function dyomCarrecGhostActive()
    return ghost ~= nil
end

function dyomStopCarrecGhost()
    local g = ghost
    if not g then return end
    ghost = nil
    if isElement(g.vehicle) then destroyElement(g.vehicle) end
    setCameraTarget(localPlayer)
    if g.onDone then g.onDone() end
end

-- Replays a recorded route with a translucent ghost vehicle and a chase camera.
-- spec: {model, interior, upgrades, ...}; opts: {loop, label, onDone}
function dyomPlayCarrecGhost(spec, recString, opts)
    opts = opts or {}
    if ghost then dyomStopCarrecGhost() end
    if session then return false, "Finish the recording first." end
    local decoded = C.decode(recString)
    if not decoded or not decoded.frames or #decoded.frames < 2 then
        return false, "No recorded route to preview."
    end
    local f1 = decoded.frames[1]
    local vehicle = createVehicle(spec.model or 411, f1[2], f1[3], f1[4], f1[5], f1[6], f1[7])
    if not isElement(vehicle) then return false, "Could not create the preview vehicle." end
    setElementInterior(vehicle, (spec.interior and spec.interior >= 0) and spec.interior or getElementInterior(localPlayer))
    setElementDimension(vehicle, getElementDimension(localPlayer))
    setElementCollisionsEnabled(vehicle, false)
    setElementFrozen(vehicle, true)
    setElementAlpha(vehicle, 150)
    pcall(function() if D and D.applyVehicleParts then D.applyVehicleParts(vehicle, spec) end end)
    setCameraInterior(getElementInterior(vehicle))
    ghost = {vehicle = vehicle, frames = decoded.frames, duration = decoded.duration,
        start = getTickCount(), loop = opts.loop == true, onDone = opts.onDone, label = opts.label or "Route"}
    say("Previewing " .. ghost.label .. ". [Enter] / [Backspace] / [" .. dyomEditorMenuKey():upper() .. "] to stop.")
    return true
end

addEventHandler("onClientKey", root, function(key, down)
    if not ghost or not down then return end
    if key == "enter" or key == "num_enter" or key == "backspace" or key == "escape"
        or key == dyomEditorMenuKey() then
        cancelEvent()
        dyomStopCarrecGhost()
    end
end, true, "high")

addEventHandler("onClientPreRender", root, function()
    local g = ghost
    if not g then return end
    if not isElement(g.vehicle) then ghost = nil; if g.onDone then g.onDone() end return end
    local frames = g.frames
    local total = math.max(1, g.duration)
    local t = getTickCount() - g.start
    if t >= total then
        if g.loop then g.start = getTickCount(); t = 0 else return dyomStopCarrecGhost() end
    end
    local i = 1
    while i < #frames - 1 and frames[i + 1][1] <= t do i = i + 1 end
    local a, b = frames[i], frames[i + 1]
    local span = math.max(1, b[1] - a[1])
    local k = math.max(0, math.min(1, (t - a[1]) / span))
    local x, y, z = C.lerp(a[2], b[2], k), C.lerp(a[3], b[3], k), C.lerp(a[4], b[4], k)
    local rx, ry, rz = C.lerpAngle(a[5], b[5], k), C.lerpAngle(a[6], b[6], k), C.lerpAngle(a[7], b[7], k)
    setElementPosition(g.vehicle, x, y, z)
    setElementRotation(g.vehicle, rx, ry, rz)
    local heading = math.rad(rz)
    local cx, cy = x + math.sin(heading) * 9, y - math.cos(heading) * 9
    setCameraMatrix(cx, cy, z + 4, x, y, z + 0.8)
end)

addEventHandler("onClientRender", root, function()
    if not ghost then return end
    local t = math.min(getTickCount() - ghost.start, ghost.duration)
    outlined(("PREVIEW — %s  %04.1fs / %04.1fs"):format(ghost.label, t / 1000, ghost.duration / 1000),
        0, 24, sw, 58, tocolor(120, 230, 255, 255), 1.4, "default-bold", "center", "top")
    outlined("[Enter] / [Backspace] / [" .. dyomEditorMenuKey():upper() .. "] Stop",
        0, sh - 66, sw, sh - 22, tocolor(255, 255, 255, 255), 1.1, "default-bold", "center", "bottom")
end)

function dyomStopVehicleRecord(cancel)
    if not session then return end
    finishSession(nil, cancel ~= false)
end

function dyomStartVehicleRecord(vehicleSpec, opts, onDone)
    if session or (dyomCameraBusy and dyomCameraBusy()) then return false end
    if type(vehicleSpec) ~= "table" or not C.canRecordModel(vehicleSpec.model) then
        say("This vehicle model does not support route recording.")
        return false
    end
    opts = opts or {}
    session = {
        state = "pending", -- "pending" -> "ready" -> "recording" -> "paused"
        vehicle = nil,
        spec = vehicleSpec,
        label = opts.label or "Vehicle route",
        loop = opts.loop == true,
        onDone = onDone,
        frames = {},
        elapsedMs = 0,
        lastSampleTick = 0,
        lastFrameTick = 0,
        lastIdleSaved = 0,
    }
    toggleControl("enter_exit", false)
    triggerServerEvent("dyom:recStart", resourceRoot, vehicleSpec)
    return true
end

addEvent("dyom:recReady", true)
addEventHandler("dyom:recReady", resourceRoot, function(vehicle)
    if not session then return end
    session.vehicle = vehicle
    session.state = "ready"
    session.frames = {}
    session.elapsedMs = 0
    say("Ready to record " .. session.label .. ". Press [R] to start driving, [Enter] to save, [" .. dyomEditorMenuKey():upper() .. "] to cancel.")
end)

addEvent("dyom:recAborted", true)
addEventHandler("dyom:recAborted", resourceRoot, function(reason)
    if not session then return end
    if reason and reason ~= "" then say(reason) end
    finishSession(nil, false)
end)

addEventHandler("dyom:started", resourceRoot, function()
    previews = {}
    if ghost then dyomStopCarrecGhost() end
    if session then finishSession(nil, true) end
end, true, "high")

addEventHandler("onClientResourceStop", resourceRoot, function()
    if session then
        toggleControl("enter_exit", true)
        session = nil
    end
end)

-- Wrap dyomCameraBusy after cutscene.lua loads so editor.lua automatically pauses
-- placement tools, tags, and the menu shortcut during route recording.
addEventHandler("onClientResourceStart", resourceRoot, function()
    if type(dyomCameraBusy) == "function" then
        local origCameraBusy = dyomCameraBusy
        dyomCameraBusy = function()
            return origCameraBusy() or dyomCarrecBusy()
        end
    end
end)

local function toggleRecording()
    local s = session
    if not s or not isElement(s.vehicle) then return end
    local now = getTickCount()
    if s.state == "ready" then
        s.state = "recording"
        s.frames = { captureFrame(s.vehicle, 0) }
        s.elapsedMs = 0
        s.lastFrameTick = now
        s.lastSampleTick = now
        s.lastIdleSaved = now
        say("Recording started. Drive your route, then press [Enter] to save.")
    elseif s.state == "recording" then
        local dt = now - s.lastFrameTick
        s.elapsedMs = s.elapsedMs + dt
        if #s.frames < C.MAX_FRAMES then
            s.frames[#s.frames + 1] = captureFrame(s.vehicle, s.elapsedMs)
        end
        s.state = "paused"
        say("Recording paused. Press [R] to resume or [Enter] to save.")
    elseif s.state == "paused" then
        s.state = "recording"
        s.lastFrameTick = now
        s.lastSampleTick = now
        say("Recording resumed.")
    end
end

local function saveRecording()
    local s = session
    if not s or s.state == "pending" then return end
    if s.state == "recording" and isElement(s.vehicle) then
        local now = getTickCount()
        s.elapsedMs = s.elapsedMs + (now - s.lastFrameTick)
        if #s.frames < C.MAX_FRAMES then
            s.frames[#s.frames + 1] = captureFrame(s.vehicle, s.elapsedMs)
        end
    end
    if #s.frames < 2 or s.elapsedMs < 200 then
        say("Drive for a moment first (press [R] to start recording) or press [" .. dyomEditorMenuKey():upper() .. "] to cancel.")
        return
    end
    local encoded, err = C.encode(s.frames)
    if not encoded then
        say(err or "Could not encode route.")
        return
    end
    say(("Saved route: %.1fs (%d frames)."):format(s.elapsedMs / 1000, #s.frames))
    finishSession(encoded, true)
end

local function resetRecording()
    local s = session
    if not s or s.state == "pending" then return end
    s.state = "ready"
    s.frames = {}
    s.elapsedMs = 0
    triggerServerEvent("dyom:recReset", resourceRoot)
    say("Recording cleared and vehicle reset to start. Press [R] to record again.")
end

addEventHandler("onClientKey", root, function(key, down)
    if not session or not down or isMTAWindowActive() or guiGetInputEnabled() then return end
    if key == "r" then
        cancelEvent()
        toggleRecording()
    elseif key == "enter" or key == "num_enter" then
        cancelEvent()
        saveRecording()
    elseif key == "backspace" then
        cancelEvent()
        resetRecording()
    elseif key == dyomEditorMenuKey() then
        cancelEvent()
        say("Recording cancelled.")
        finishSession(nil, true)
    end
end)

-- 10 Hz frame sampling during active recording
addEventHandler("onClientPreRender", root, function()
    local s = session
    if not s or s.state ~= "recording" then return end
    if not isElement(s.vehicle) or getPedOccupiedVehicle(localPlayer) ~= s.vehicle then
        finishSession(nil, true)
        return
    end

    local now = getTickCount()
    local dt = now - s.lastFrameTick
    s.lastFrameTick = now
    s.elapsedMs = s.elapsedMs + dt

    if s.elapsedMs >= C.MAX_DURATION_MS or #s.frames >= C.MAX_FRAMES then
        say("Maximum route length reached — saving automatically.")
        saveRecording()
        return
    end

    if now - s.lastSampleTick >= C.SAMPLE_MS then
        local frame = captureFrame(s.vehicle, s.elapsedMs)
        local prev = s.frames[#s.frames]
        local speedSq = frame[8] * frame[8] + frame[9] * frame[9] + frame[10] * frame[10]
        local sameInputs = prev and math.abs(frame[11] - prev[11]) < 0.05 and frame[12] == prev[12]
        local movedSq = prev and ((frame[2] - prev[2]) ^ 2 + (frame[3] - prev[3]) ^ 2 + (frame[4] - prev[4]) ^ 2) or 99
        if speedSq > 0.000004 or movedSq > 0.01 or not sameInputs or (now - s.lastIdleSaved >= 500) then
            s.frames[#s.frames + 1] = frame
            s.lastIdleSaved = now
        end
        s.lastSampleTick = now
    end
end)

-------------------------------------------------------------------------------
-- Automatic DyomLayout hook: replace "Place route waypoints" on Vehicles tab
-------------------------------------------------------------------------------
if L then
    local origRegisterList = L.registerList
    if type(origRegisterList) == "function" then
        L.registerList = function(page, grid, ...)
            if page == L.vehicles then vehiclesGrid = grid end
            return origRegisterList(page, grid, ...)
        end
    end

    local origStyleButton = L.styleButton
    if type(origStyleButton) == "function" then
        L.styleButton = function(element, parent, label, x, y, w, h)
            if parent == L.vehicles and label == "Place route waypoints" then
                -- Hide legacy waypoint button and install carrec "Record vehicle route" + "Clear route"
                guiSetVisible(element, false)
                local scale = L.scale or 1

                local recBtn = guiCreateButton(x * scale, y * scale, w * scale, h * scale,
                    "Record vehicle route", false, parent)
                origStyleButton(recBtn, parent, "Record vehicle route", x, y, w, h)

                addEventHandler("onClientGUIClick", recBtn, function(btn, state)
                    if btn ~= "left" or (state and state ~= "up") then return end
                    if L.blocked and L.blocked() then return end
                    local rowIdx = vehiclesGrid and guiGridListGetSelectedItem(vehiclesGrid)
                    local idx = (rowIdx and rowIdx >= 0) and (rowIdx + 1) or nil
                    local vehicle = idx and dyomGetTrackedVehicle(idx)
                    if not vehicle then return say("Select a vehicle first.") end
                    if not C.canRecordModel(vehicle.model) then
                        return say("This vehicle model does not support route recording.")
                    end
                    L.setVisible(false)
                    showCursor(false)
                    dyomStartVehicleRecord(vehicle, {
                        label = "Vehicle " .. idx,
                        loop = vehicle.routeLoop,
                    }, function(encoded)
                        if encoded then
                            vehicle.routeRec = encoded
                            vehicle.drivePath = C.summaryWaypoints(encoded)
                            dyomAddCarrecPreview(vehicle, encoded, vehicle.interior,
                                "Vehicle " .. idx, vehicle.routeLoop)
                        end
                        L.setVisible(true)
                        showCursor(true)
                    end)
                end, false)

                local clearW = w
                local clearX = x + w + 8
                local clearBtn = guiCreateButton(clearX * scale, y * scale, clearW * scale, h * scale,
                    "Clear route", false, parent)
                origStyleButton(clearBtn, parent, "Clear route", clearX, y, clearW, h)

                addEventHandler("onClientGUIClick", clearBtn, function(btn, state)
                    if btn ~= "left" or (state and state ~= "up") then return end
                    if L.blocked and L.blocked() then return end
                    local rowIdx = vehiclesGrid and guiGridListGetSelectedItem(vehiclesGrid)
                    local idx = (rowIdx and rowIdx >= 0) and (rowIdx + 1) or nil
                    local vehicle = idx and dyomGetTrackedVehicle(idx)
                    if not vehicle then return say("Select a vehicle first.") end
                    vehicle.routeRec = ""
                    vehicle.drivePath = ""
                    dyomRemoveCarrecPreview(vehicle)
                    say("Vehicle " .. idx .. " route cleared.")
                end, false)

                -- translucent route replay (see client/carrec_ghost.lua)
                local ghostBtn = guiCreateButton(x * scale, (y + 32) * scale, (w * 2 + 8) * scale, h * scale,
                    "Ghost preview: Off", false, parent)
                origStyleButton(ghostBtn, parent, "Ghost preview: Off", x, y + 32, w * 2 + 8, h)
                if dyomGhostRegisterButton then dyomGhostRegisterButton(ghostBtn) end
                addEventHandler("onClientGUIClick", ghostBtn, function(btn, state)
                    if btn ~= "left" or (state and state ~= "up") then return end
                    if dyomGhostToggle then dyomGhostToggle() end
                end, false)
                return
            end
            return origStyleButton(element, parent, label, x, y, w, h)
        end
    end
end

-------------------------------------------------------------------------------
-- Recording HUD + Editor 3D carrec previews
-------------------------------------------------------------------------------
local function drawSegment(a, b, color, width)
    dxDrawLine3D(a[1], a[2], a[3] + 0.35, b[1], b[2], b[3] + 0.35, color, width or 3.5)
end

addEventHandler("onClientRender", root, function()
    local s = session
    if s then
        if #s.frames >= 2 then
            local ribbon = tocolor(255, 85, 85, 220)
            local step = math.max(1, math.floor(#s.frames / 250))
            local prev = s.frames[1]
            for i = 1 + step, #s.frames, step do
                local cur = s.frames[i]
                dxDrawLine3D(prev[2], prev[3], prev[4] + 0.3, cur[2], cur[3], cur[4] + 0.3, ribbon, 4)
                prev = cur
            end
            local last = s.frames[#s.frames]
            if prev ~= last then
                dxDrawLine3D(prev[2], prev[3], prev[4] + 0.3, last[2], last[3], last[4] + 0.3, ribbon, 4)
            end
        end

        if s.loop and s.spec then
            local sx, sy = getScreenFromWorldPosition(s.spec.x, s.spec.y, s.spec.z + 1.5)
            if sx then
                outlined("LOOP START", sx - 60, sy - 10, sx + 60, sy + 10, tocolor(110, 255, 140, 255),
                    1.0, "default-bold", "center", "center")
            end
        end

        local statusText, statusColor
        if s.state == "pending" then
            statusText = "PREPARING RECORDING VEHICLE..."
            statusColor = tocolor(255, 220, 120, 255)
        elseif s.state == "ready" then
            statusText = ("ROUTE RECORDER READY — %s"):format(s.label)
            statusColor = tocolor(120, 230, 255, 255)
        elseif s.state == "recording" then
            local blink = (math.floor(getTickCount() / 400) % 2 == 0) and "● " or "○ "
            statusText = ("%sREC  %05.1fs  (%d / %d frames) — %s"):format(
                blink, s.elapsedMs / 1000, #s.frames, C.MAX_FRAMES, s.label
            )
            statusColor = tocolor(255, 75, 75, 255)
        else
            statusText = ("PAUSED  %05.1fs  (%d frames) — %s"):format(
                s.elapsedMs / 1000, #s.frames, s.label
            )
            statusColor = tocolor(255, 210, 80, 255)
        end

        outlined(statusText, 0, 24, sw, 58, statusColor, 1.4, "default-bold", "center", "top")

        local extra = ""
        if s.loop and isElement(s.vehicle) and s.spec then
            local vx, vy, vz = getElementPosition(s.vehicle)
            local d = getDistanceBetweenPoints3D(vx, vy, vz, s.spec.x, s.spec.y, s.spec.z)
            extra = (" | Distance to loop start: %.1fm"):format(d)
        end
        outlined(
            "[R] Start / Pause   |   [Enter] Save & Finish   |   [Backspace] Reset to Start   |   [" .. dyomEditorMenuKey():upper() .. "] Cancel" .. extra,
            0, sh - 66, sw, sh - 22, tocolor(255, 255, 255, 255), 1.1, "default-bold", "center", "bottom"
        )
        return
    end

    -- Draw 3D carrec previews in editor mode whenever preview vehicles are live
    if not syncedEnabled and (not lastPreviewElement or not isElement(lastPreviewElement)) then return end
    if dyomCutsceneActive or (dyomCameraBusy and dyomCameraBusy()) then return end
    if next(previews) == nil and next(synced) == nil then return end

    local px, py, pz = getElementPosition(localPlayer)
    local interior = getElementInterior(localPlayer)
    local lineColor = tocolor(65, 235, 195, 225)
    local loopColor = tocolor(255, 215, 95, 195)

    local drawn = {}
    for key, p in pairs(synced) do drawn[#drawn+1] = p end
    for key, p in pairs(previews) do if not synced[key] then drawn[#drawn+1] = p end end
    for _, p in ipairs(drawn) do
        local routeInt = (p.interior and p.interior >= 0) and p.interior or interior
        if routeInt == interior and #p.points >= 2 then
            local pts = p.points
            for i = 1, #pts - 1 do
                drawSegment(pts[i], pts[i + 1], lineColor, 4)
            end
            if p.loop then
                drawSegment(pts[#pts], pts[1], loopColor, 3)
            end

            local startPt = pts[1]
            if getDistanceBetweenPoints3D(px, py, pz, startPt[1], startPt[2], startPt[3]) <= 150 then
                local sx, sy = getScreenFromWorldPosition(startPt[1], startPt[2], startPt[3] + 1.1)
                if sx then
                    dxDrawText(
                        ("%s · REC %.1fs%s"):format(p.label, p.duration, p.loop and " (Loop)" or ""),
                        sx - 95, sy - 10, sx + 95, sy + 10, tocolor(65, 245, 200, 255),
                        1, "default-bold", "center", "center"
                    )
                end
            end

            local endPt = pts[#pts]
            if not p.loop and getDistanceBetweenPoints3D(px, py, pz, endPt[1], endPt[2], endPt[3]) <= 150 then
                local sx, sy = getScreenFromWorldPosition(endPt[1], endPt[2], endPt[3] + 1.1)
                if sx then
                    dxDrawText(
                        ("%s · END"):format(p.label),
                        sx - 70, sy - 10, sx + 70, sy + 10, tocolor(255, 210, 90, 255),
                        1, "default-bold", "center", "center"
                    )
                end
            end
        end
    end
end)
