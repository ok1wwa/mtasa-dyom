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

    local frame = { elapsedMs, x, y, z, rx, ry, rz, vx, vy, vz, steer, flags }
    if session.aircraft == C.HYDRA then
        frame[13] = getVehicleAdjustableProperty(vehicle) or 0
    elseif session.rhino then
        frame[13], frame[14] = getVehicleTurretPosition(vehicle)
    end
    return frame
end

local function stopPreview(s)
    if s.preview then
        dyomPreviewTake(nil)
        s.preview = false
    end
end

local function finishSession(resultString, notifyServer)
    local s = session
    if not s then return end
    stopPreview(s)
    if s.vehicle and s.spec.customModel then DyomMissionModels.unbindVehicle(s.vehicle) end
    session = nil

    toggleControl("enter_exit", s.enterExitEnabled)
    if notifyServer then
        triggerServerEvent("dyom:recEnd", resourceRoot)
    end
    if s.onDone then
        s.onDone(resultString)
    end
end

-- Use the take clock even if the ghost handler runs before frame capture.
function dyomCarrecRecordingClock(now)
    local s = session
    if not s or s.preview or s.finishKey then return end
    local elapsed = s.elapsedMs
    if s.state == "recording" then
        elapsed = elapsed + now - s.lastFrameTick
    elseif s.state ~= "paused" then
        return
    end
    return s.owner, elapsed * 100 / (tonumber(s.scale) or 100)
end

function dyomCarrecBusy()
    return session ~= nil
end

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
        enterExitEnabled = isControlEnabled("enter_exit"),
        state = "pending", -- "pending" -> "ready" -> "recording" -> "paused"
        vehicle = nil,
        spec = vehicleSpec,
        owner = opts.owner or vehicleSpec,
        scale = opts.scale or vehicleSpec.routeScale,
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
    if session.spec.customModel then DyomMissionModels.carrecVehicle(vehicle,session.spec) end
    session.rhino = tonumber(session.spec.model) == C.RHINO
    local model = tonumber(session.spec.model)
    session.aircraft = C.isArmedAircraft(model) and model or nil
    session.events, session.rockets = {}, {}
    session.shotCount = 0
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
    if session then finishSession(nil, true) end
end, true, "high")

addEventHandler("onClientResourceStop", resourceRoot, function()
    if session then
        toggleControl("enter_exit", session.enterExitEnabled)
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
        s.elapsedMs = math.min(C.MAX_DURATION_MS, s.elapsedMs + dt)
        if #s.frames < C.MAX_FRAMES then
            s.frames[#s.frames + 1] = captureFrame(s.vehicle, s.elapsedMs)
        end
        s.rockets = {}
        s.state = "paused"
        say("Recording paused. Press [R] to resume or [Enter] to save.")
    elseif s.state == "paused" then
        stopPreview(s)
        s.state = "recording"
        s.lastFrameTick = now
        s.lastSampleTick = now
        say("Recording resumed.")
    end
end

local function saveRecording(key)
    local s = session
    if not s or s.state == "pending" then return end
    if s.state == "recording" and isElement(s.vehicle) then
        local now = getTickCount()
        s.elapsedMs = math.min(C.MAX_DURATION_MS, s.elapsedMs + (now - s.lastFrameTick))
        s.lastFrameTick = now
        if #s.frames < C.MAX_FRAMES then
            s.frames[#s.frames + 1] = captureFrame(s.vehicle, s.elapsedMs)
        end
    end
    if #s.frames < 2 or s.elapsedMs < 200 then
        say("Drive for a moment first (press [R] to start recording) or press [" .. dyomEditorMenuKey():upper() .. "] to cancel.")
        return
    end
    local encoded, err = C.encode(s.frames,s.aircraft,s.events)
    if not encoded then
        say(err or "Could not encode route.")
        return
    end
    say(("Saved route: %.1fs (%d frames)."):format(s.elapsedMs / 1000, #s.frames))
    -- Keep the final sample at key-down, but do not re-enable enter_exit
    -- or reopen the editor until the confirmation key has been released.
    if key then
        s.finishKey,s.result,s.state=key,encoded,"paused"
    else
        finishSession(encoded,true)
    end
end

local function resetRecording()
    local s = session
    if not s or s.state == "pending" then return end
    stopPreview(s)
    s.state = "ready"
    s.events, s.rockets = {}, {}
    s.shotCount, s.lastShot, s.lastBullet = 0, nil, nil
    s.frames = {}
    s.elapsedMs = 0
    triggerServerEvent("dyom:recReset", resourceRoot)
    say("Recording cleared and vehicle reset to start. Press [R] to record again.")
end

addEventHandler("onClientKey", root, function(key, down)
    if not session or not down or isMTAWindowActive() or guiGetInputEnabled() then return end
    if session.finishKey then
        if key=="enter" or key=="num_enter" then cancelEvent() end
        return
    end
    if key == "r" then
        cancelEvent()
        toggleRecording()
    elseif key == "g" and (session.state == "recording" or session.state == "paused") then
        cancelEvent()
        local s = session
        if s.preview then return stopPreview(s) end
        if s.state == "recording" then toggleRecording() end
        local raw,err = C.encode(s.frames,s.aircraft,s.events)
        local decoded = raw and C.decode(raw)
        if not decoded then return say(err or "Record a longer route first.") end
        s.preview = dyomPreviewTake(s.spec,decoded,s.loop,s.owner,s.scale)
    elseif key == "enter" or key == "num_enter" then
        cancelEvent()
        saveRecording(key)
    elseif key == "backspace" then
        cancelEvent()
        resetRecording()
    elseif key == dyomEditorMenuKey() then
        cancelEvent()
        say("Recording cancelled.")
        finishSession(nil, true)
    end
end)

local function activeFlight(s)
    return s and s.aircraft and s.state=="recording" and getPedOccupiedVehicle(localPlayer)==s.vehicle
end

local function flightTime(s)
    return math.min(C.MAX_DURATION_MS,s.elapsedMs+getTickCount()-s.lastFrameTick)
end

addEventHandler("onClientProjectileCreation",root,function(creator)
    local s=session
    if not activeFlight(s) or s.aircraft==C.SEA_SPARROW or (creator~=localPlayer and creator~=s.vehicle) then return end
    local weapon=getProjectileType(source)
    if weapon~=19 and weapon~=20 then return end
    local x,y,z=getElementPosition(source)
    s.rockets[source]={launch=flightTime(s),sx=x,sy=y,sz=z,x=x,y=y,z=z}
end)

local function rocketImpact(s,x,y,z,kind)
    if kind~=2 and kind~=3 then return end
    local best,dist=nil,120^2
    for projectile,r in pairs(s.rockets) do
        if isElement(projectile) then r.x,r.y,r.z=getElementPosition(projectile) end
        local d=(x-r.x)^2+(y-r.y)^2+(z-r.z)^2
        if d<dist then best,dist=projectile,d end
    end
    if not best then return end
    local r=s.rockets[best]
    s.rockets[best]=nil
    r.time,r.kind,r.x,r.y,r.z=flightTime(s),kind,x,y,z
    s.events[#s.events+1]=r
    s.shotCount=#s.events
end

local function gunShot(s,t,x,y,z,estimated)
    -- Replace a fallback ray if the native hit arrives on the next frame.
    if s.lastShot and t-s.lastShot < C.gunInterval[s.aircraft]*0.75 then
        local prev=s.lastBullet
        if prev and prev.estimated and not estimated then
            prev.x,prev.y,prev.z,prev.estimated=x,y,z,false
        end
        return
    end
    s.lastBullet={time=t,kind=0,x=x,y=y,z=z,estimated=estimated}
    s.events[#s.events+1]=s.lastBullet
    s.lastShot,s.shotCount=t,#s.events
end

-- Prefer native hits, including auto-aim. The control sample also covers
-- firing into empty space and clients without the vehicle hit event.
addEventHandler("onClientVehicleWeaponHit",root,function(weapon,_,x,y,z)
    local s=session
    if activeFlight(s) and source==s.vehicle and C.gunInterval[s.aircraft] and (weapon==31 or weapon==38) then
        gunShot(s,flightTime(s),x,y,z)
    end
end)

local function sampleFlight(s)
    for projectile,r in pairs(s.rockets) do
        if s.elapsedMs-r.launch>15000 then s.rockets[projectile]=nil
        elseif isElement(projectile) then r.x,r.y,r.z=getElementPosition(projectile) end
    end
    local interval=C.gunInterval[s.aircraft]
    if not interval or (s.lastShot and s.elapsedMs-s.lastShot<interval)
        or not getPedControlState(localPlayer,"vehicle_secondary_fire") then return end
    local m=getElementMatrix(s.vehicle)
    local x,y,z=C.gunOrigin(s.vehicle)
    local tx,ty,tz=x+200*m[2][1],y+200*m[2][2],z+200*m[2][3]
    local hit,hx,hy,hz=processLineOfSight(x,y,z,tx,ty,tz,true,true,true,true,true,false,false,false,s.vehicle)
    gunShot(s,s.elapsedMs,hit and hx or tx,hit and hy or ty,hit and hz or tz,true)
end

-- GTA resolves the Rhino cannon immediately. Record the confirmed explosion
-- (including auto-aim and collisions), not a held button during reload.
addEventHandler("onClientExplosion", root, function(x, y, z, kind)
    local s = session
    if activeFlight(s) and (source==localPlayer or source==s.vehicle) then
        return rocketImpact(s,x,y,z,kind)
    end
    if not s or not s.rhino or s.state ~= "recording" or kind ~= C.TANK_EXPLOSION then return end
    if C.playingShot or (source ~= localPlayer and source ~= s.vehicle)
        or getPedOccupiedVehicle(localPlayer) ~= s.vehicle then return end
    local now = getTickCount()
    local t = s.elapsedMs + now - s.lastFrameTick
    if #s.frames >= C.MAX_FRAMES or t > C.MAX_DURATION_MS then return end
    if s.lastShot and t - s.lastShot < C.MIN_SHOT_MS then return end
    local frame = captureFrame(s.vehicle, t)
    if (frame[2]-x)^2 + (frame[3]-y)^2 + (frame[4]-z)^2 > 100^2 then return end
    s.lastShot = t
    frame[15], frame[16], frame[17] = x, y, z
    s.frames[#s.frames+1] = frame
    s.shotCount = s.shotCount + 1
    s.lastSampleTick, s.lastIdleSaved = now, now
end)

-- 10 Hz frame sampling during active recording
addEventHandler("onClientPreRender", root, function()
    local s = session
    if not s then return end
    if s.finishKey then
        if not getKeyState(s.finishKey) then finishSession(s.result,true) end
        return
    end
    if s.state ~= "recording" then return end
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

    if s.aircraft then sampleFlight(s) end
    if now - s.lastSampleTick >= C.SAMPLE_MS then
        local frame = captureFrame(s.vehicle, s.elapsedMs)
        local prev = s.frames[#s.frames]
        local speedSq = frame[8] * frame[8] + frame[9] * frame[9] + frame[10] * frame[10]
        local sameInputs = prev and math.abs(frame[11] - prev[11]) < 0.05 and frame[12] == prev[12]
        if s.aircraft == C.HYDRA and sameInputs then sameInputs = frame[13]==prev[13] end
        if s.rhino and sameInputs then
            sameInputs = math.abs(frame[13]-prev[13]) < 0.001 and math.abs(frame[14]-prev[14]) < 0.001
        end
        local movedSq = prev and ((frame[2] - prev[2]) ^ 2 + (frame[3] - prev[3]) ^ 2 + (frame[4] - prev[4]) ^ 2) or 99
        if speedSq > 0.000004 or movedSq > 0.01 or not sameInputs or (now - s.lastIdleSaved >= 500) then
            s.frames[#s.frames + 1] = frame
            s.lastIdleSaved = now
        end
        s.lastSampleTick = now
    end
end)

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

        if s.preview then statusText = "GHOST PREVIEW  |  " .. statusText end
        if s.rhino or s.aircraft then statusText = statusText .. ("  |  Shots: %d"):format(s.shotCount) end
        outlined(statusText, 0, 24, sw, 58, statusColor, 1.4, "default-bold", "center", "top")

        local extra = ""
        if s.loop and isElement(s.vehicle) and s.spec then
            local vx, vy, vz = getElementPosition(s.vehicle)
            local d = getDistanceBetweenPoints3D(vx, vy, vz, s.spec.x, s.spec.y, s.spec.z)
            extra = (" | Distance to loop start: %.1fm"):format(d)
        end
        outlined(
            "[R] Start / Pause   |   [G] Ghost Preview   |   [Enter] Save & Finish   |   [Backspace] Reset to Start   |   [" .. dyomEditorMenuKey():upper() .. "] Cancel" .. extra,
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
