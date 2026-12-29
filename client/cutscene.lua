-- Cutscenes (client)
--   * Plays the "Cutscene" objective: static, linear, follow, first/third person shots.
--   * Free camera used by the editor to set the camera frames of a cutscene.
-- Public helpers (used by editor.lua):
--   dyomStartCutscene(objective, actor, {preview=true, onFinish=fn})
--   dyomStopCutscene()
--   dyomStartFreeCam(title, frame, onDone)   -- onDone({x,y,z,lookX,lookY,lookZ}) or onDone(nil) when cancelled
--   dyomCameraBusy()

local sw, sh = guiGetScreenSize()
local cut, free
local barsAmount = 0
local engaged = false
local savedHud = {}
local mouseDelay = 0
dyomCutsceneActive = false
dyomGameRate = 1        -- the speed of the game while a slow motion shot plays (vehicle AI scales its steps with it)
local normalSpeed       -- the game speed to go back to

-- Slow motion: the game runs slower, the camera and the shot's length keep real time.
local function slowDown(rate)
    if rate == dyomGameRate then return end
    if rate ~= 1 then normalSpeed = normalSpeed or getGameSpeed() end
    setGameSpeed((normalSpeed or 1) * rate)
    if rate == 1 then normalSpeed = nil end
    dyomGameRate = rate
end

local HUD = { "ammo", "armour", "clock", "health", "money", "weapon", "wanted",
              "vehicle_name", "area_name", "radar", "breath" }

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function lerp(a, b, t) return a + (b - a) * t end

-------------------------------------------------------------------------------
-- Player lock-down while the camera is scripted
-------------------------------------------------------------------------------
local function engage()
    if engaged then return end
    engaged = true
    if DyomView and DyomView.beforeHudSnapshot then DyomView.beforeHudSnapshot() end
    savedHud = {}
    for _, component in ipairs(HUD) do
        savedHud[component] = isPlayerHudComponentVisible(component)
        setPlayerHudComponentVisible(component, false)
    end
    toggleAllControls(false, true, false)
end

local function disengage()
    if not engaged then return end
    engaged = false
    for component, visible in pairs(savedHud) do setPlayerHudComponentVisible(component, visible) end
    savedHud = {}
    toggleAllControls(true, true, false)
end

-- The player cannot be hurt while a cutscene or the free camera is active.
addEventHandler("onClientPlayerDamage", localPlayer, function()
    if engaged then cancelEvent() end
end)

-------------------------------------------------------------------------------
-- Shots
-------------------------------------------------------------------------------
local function facing(element)
    local _, _, rz = getElementRotation(element)
    local r = math.rad(rz)
    return -math.sin(r), math.cos(r)
end

local function chest(element)
    if not isElement(element) then return nil end
    local kind = getElementType(element)
    if (kind == "ped" or kind == "player") and isElementStreamedIn(element) then
        local x, y, z = getPedBonePosition(element, 3)
        if x then return x, y, z end
    end
    local x, y, z = getElementPosition(element)
    return x, y, z + 0.8
end

-- Exponential smoothing for tracked camera positions and look points.
local function smooth(c, key, x, y, z, rate, dt)
    local s = c[key]
    if not s then
        s = { x, y, z }
        c[key] = s
    else
        local a = 1 - math.exp(-rate * dt)
        s[1], s[2], s[3] = lerp(s[1], x, a), lerp(s[2], y, a), lerp(s[3], z, a)
    end
    return s[1], s[2], s[3]
end

local function computeShot(c, dt, now)
    local o, mode = c.o, c.o.mode
    local t = clamp((now - c.t0) / (o.seconds * 1000), 0, 1)

    if mode == "static" then
        return o.cx, o.cy, o.cz, o.lx, o.ly, o.lz
    elseif mode == "linear" then
        local moves = #c.frames-1
        local progress = t*moves
        local i = math.min(math.floor(progress)+1,moves)
        if c.preview then c.segment=i end
        local a,b = c.frames[i],c.frames[i+1]
        local k = progress-(i-1)
        if o.smooth ~= false then k = k*k*(3-2*k) end
        return lerp(a[1],b[1],k),lerp(a[2],b[2],k),lerp(a[3],b[3],k),
               lerp(a[4],b[4],k),lerp(a[5],b[5],k),lerp(a[6],b[6],k),lerp(a[7],b[7],k)
    end

    local subject = mode:find("player") and c.lead or c.actor

    if mode == "follow actor" or mode == "follow player" then
        local x, y, z = chest(subject)
        if x then c.last = { x, y, z } end
        local l = c.last or { o.lx, o.ly, o.lz }
        local lx, ly, lz = smooth(c, "lookS", l[1], l[2], l[3], 12, dt)
        return o.cx, o.cy, o.cz, lx, ly, lz
    end

    -- first / third person: needs a live subject, otherwise hold the last view
    if not isElement(subject) then
        local p = c.pos or { o.cx, o.cy, o.cz }
        local l = c.look or { o.lx, o.ly, o.lz }
        return p[1], p[2], p[3], l[1], l[2], l[3]
    end

    local vehicle = getPedOccupiedVehicle(subject)
    local ref = vehicle or subject
    local fx, fy = facing(ref)
    local px, py, pz, lx, ly, lz

    if mode:find("first person") then
        local hx, hy, hz, size
        if isElementStreamedIn(subject) then hx, hy, hz, size = DyomView.head(subject) end
        if not hx then
            hx, hy, hz = getElementPosition(subject)
            hz = hz + 0.7
        end
        -- Keep the usual framing at the default head size. Unlike gameplay
        -- the subject stays fully visible, so allow room for the whole head.
        local scale = (size or 0.18)/0.18
        px, py, pz = hx + fx * 0.22*scale, hy + fy * 0.22*scale, hz + 0.05*scale
        lx, ly, lz = px + fx * 12, py + fy * 12, pz
    else
        local bx, by, bz = getElementPosition(ref)
        local distance, height = vehicle and 7.5 or 4.2, vehicle and 2.6 or 1.6
        px, py, pz = bx - fx * distance, by - fy * distance, bz + height
        lx, ly, lz = bx + fx * 2, by + fy * 2, bz + (vehicle and 0.8 or 1.0)
    end

    px, py, pz = smooth(c, "posS", px, py, pz, 10, dt)
    lx, ly, lz = smooth(c, "lookS", lx, ly, lz, 12, dt)
    c.pos, c.look = { px, py, pz }, { lx, ly, lz }
    return px, py, pz, lx, ly, lz
end

-- Sample the same tracked pose as playback, with the editor's preview peds.
function dyomCameraSubjectPose(o,actor,player)
    local subject = o.mode:find("player") and player or actor
    if not isElement(subject) then return end
    return computeShot({o=o,actor=actor,lead=player,t0=0},0,0)
end

-- Project a short wireframe frustum from the camera pickup, including pitch.
function dyomDrawCameraCone(x,y,z,lx,ly,lz,fov)
    local fx,fy,fz = lx-x,ly-y,lz-z
    local length = math.sqrt(fx*fx+fy*fy+fz*fz)
    if length<0.01 then return end
    fx,fy,fz = fx/length,fy/length,fz/length
    local flat = math.sqrt(fx*fx+fy*fy)
    local rx,ry = 1,0
    if flat>0.0001 then rx,ry = fy/flat,-fx/flat end
    local ux,uy,uz = ry*fz,-rx*fz,flat
    local depth = 4
    local width = depth*math.tan(math.rad(fov or 70)/2)
    local height = width*sh/sw
    local cx,cy,cz = x+fx*depth,y+fy*depth,z+fz*depth
    local color = tocolor(205,146,255,190)
    dxDrawLine3D(x,y,z,cx,cy,cz,tocolor(235,202,255,160),1)
    local ax,ay,az
    for i=0,4 do
        local u = (i==1 or i==2) and width or -width
        local v = (i==2 or i==3) and height or -height
        local bx,by,bz = cx+rx*u+ux*v,cy+ry*u+uy*v,cz+uz*v
        if ax then
            dxDrawLine3D(ax,ay,az,bx,by,bz,color,1.5)
            dxDrawLine3D(x,y,z,bx,by,bz,color,1)
        end
        ax,ay,az = bx,by,bz
    end
end

-------------------------------------------------------------------------------
-- Starting / stopping a cutscene
-------------------------------------------------------------------------------
local FADE_IN_MS = 600

function dyomStartCutscene(o, actor, opts)
    if free or type(o) ~= "table" then return false end
    opts = opts or {}
    local hold
    if cut then
        if opts.preview then return false end
        if o.sequence and cut.o.sequence == o.sequence and cut.lead == opts.lead then
            hold = cut.hold
        end
        -- The new mission shot owns the camera. Do not reopen the editor.
        cut.onFinish=nil
        dyomStopCutscene()
    end
    cut = { o = o, actor = actor, lead = opts.lead or localPlayer, t0 = getTickCount(), preview = opts.preview, onFinish = opts.onFinish }
    if not opts.preview and o.sequence then
        cut.canSkip = opts.lead == localPlayer
        cut.hold = o.holdElapsed and {at=cut.t0-o.holdElapsed} or hold
    end
    if not opts.preview and o.elapsed then cut.t0 = cut.t0 - o.elapsed end
    if o.mode == "linear" then
        local frames = DyomOptions.cameraPoints(o.cameraPath) or {}
        table.insert(frames,1,{o.cx,o.cy,o.cz,o.lx,o.ly,o.lz,o.fov or 70})
        frames[#frames+1] = {o.ex,o.ey,o.ez,o.elx,o.ely,o.elz,DyomOptions.cameraEndFov(o)}
        cut.frames = frames
    end
    if o.fade then cut.fadeMs = FADE_IN_MS end
    dyomCutsceneActive = true
    engage()
    if opts.preview and type(o.sound) == "string" and o.sound ~= "" then
        local c = cut
        c.waitingAudio = DyomOptions.audioFileId(o.sound) ~= nil
        local function resume()
            if cut == c and c.waitingAudio then
                c.waitingAudio = false
                c.t0 = getTickCount()
            end
        end
        local function failed(reason)
            if cut ~= c then return end
            resume()
            outputChatBox("[Audio] Cutscene preview: " .. tostring(reason),255,170,90)
        end
        local handle,reason = DyomAudio.open({url=o.sound,volume=o.soundVolume or 50,
            loop=o.soundLoop == true,preview=true,onReady=resume,onFail=failed})
        c.audio = handle
        if not handle then failed(reason) end
    end
    -- The player was moved to the camera (server.lua parkHostAtCamera): the screen stays black, with the camera on
    -- the first frame, until the ground there has loaded (at most 3 s), then the cutscene and its time start.
    if o.loadFirst and not opts.preview then
        local c = cut
        c.waitingLoad = true
        local begun = getTickCount()
        local function solid(x,y,z)
            if not x or (math.abs(x)+math.abs(y or 0)) < 1 then return false end
            return processLineOfSight(x,y,z+2,x,y,z-30,true,false,false,true,false,false,false,false) and true or false
        end
        local timer
        timer = setTimer(function()
            if cut ~= c then
                if isTimer(timer) then killTimer(timer) end
                return
            end
            local age = getTickCount()-begun
            local ready = age >= 3000
            if not ready and age >= 500 then
                local x,y,z
                if isElement(c.actor) then x,y,z = getElementPosition(c.actor) end
                local actorReady = not isElement(c.actor) or isElementStreamedIn(c.actor)
                ready = actorReady and (solid(x,y,z) or solid(o.lx,o.ly,o.lz) or solid(o.cx,o.cy,o.cz))
            end
            if ready then
                if isTimer(timer) then killTimer(timer) end
                c.waitingLoad = false
                c.t0 = getTickCount()
                triggerServerEvent("dyom:cutsceneReady",resourceRoot,o.objective,o.ticket)
            end
        end,100,0)
        c.loadTimer=timer
    end
    return true
end

function dyomStopCutscene()
    local c = cut
    if not c then return end
    cut = nil
    if c.loadTimer and isTimer(c.loadTimer) then killTimer(c.loadTimer) end
    DyomAudio.stop(c.audio)
    dyomCutsceneActive = false
    slowDown(1)
    if not free then
        setCameraTarget(localPlayer)
        disengage()
    end
    if c.onFinish then c.onFinish() end
end

function dyomShotReady(objective)
    return cut and not cut.preview and cut.o.objective == objective and cut.frameSet
end

function dyomCameraBusy()
    if DyomTrains and DyomTrains.recording and DyomTrains.recording() then return true end
    if DyomReplay and DyomReplay.playing then return true end
    return cut ~= nil or free ~= nil
end

function dyomFreeCamActive()
    return free ~= nil
end

local function dialogueLayout()
    local text = DyomText.clean(DyomMissionAssets.translate(cut.o.text, cut.o.translations))
    if not text or text == "" then return end
    cut.dialogue = DyomText.captionLayout(text, cut.dialogue, sw * 0.7, sh * 0.42, 1.35*1.5)
    return cut.dialogue
end

-- Keep dialogue and the mission title above the skip prompt, even without bars.
local function bottomInset()
    return math.max(sh * 0.11 * barsAmount,cut and cut.skipInset or 0)
end

function dyomCutsceneTitleInset()
    local inset = bottomInset()
    if not cut then return inset end
    if cut.waitingLoad then return nil end
    local box = dialogueLayout()
    if box then inset = inset + 18 + box.h end
    return inset
end

addEvent("dyom:cutscene", true)
addEventHandler("dyom:cutscene", resourceRoot, function(o, actor, lead)
    dyomStartCutscene(o, actor, {lead=lead})
end)

-- Keep the camera and any held key until the next shot replaces this one.
addEventHandler("dyom:objective", resourceRoot, function(_,_,index)
    if not cut or cut.preview then return end
    if cut.o.lastShot and index == cut.o.objective+1 and index <= cut.o.lastShot then return end
    dyomStopCutscene()
end)
for _, name in ipairs({ "dyom:ended", "dyom:banner" }) do
    addEventHandler(name, resourceRoot, function()
        if cut and not cut.preview then dyomStopCutscene() end
    end)
end

-- A client-side matrix may survive even after the last shot was cleared by the banner.
addEventHandler("dyom:ended",resourceRoot,function()
    if not dyomCameraBusy() and not getCameraTarget() then setCameraTarget(localPlayer) end
end,true,"low")

-------------------------------------------------------------------------------
-- Free camera (frame positioning)
-------------------------------------------------------------------------------
local function updateFree(dt)
    local f = free
    if isCursorShowing() or isMTAWindowActive() then return end
    local speed = 12
    if getKeyState("lshift") then speed = speed * 4 elseif getKeyState("lalt") then speed = speed * 0.25 end

    local cp, sp = math.cos(f.pitch), math.sin(f.pitch)
    local cy, sy = math.cos(f.yaw), math.sin(f.yaw)
    local fx, fy, fz = sy * cp, cy * cp, sp      -- forward
    local rx, ry = cy, -sy                       -- right
    local mx, my, mz = 0, 0, 0
    if getKeyState("w") then mx, my, mz = mx + fx, my + fy, mz + fz end
    if getKeyState("s") then mx, my, mz = mx - fx, my - fy, mz - fz end
    if getKeyState("d") then mx, my = mx + rx, my + ry end
    if getKeyState("a") then mx, my = mx - rx, my - ry end
    if getKeyState("space") then mz = mz + 1 end
    if getKeyState("lctrl") then mz = mz - 1 end

    f.x, f.y, f.z = f.x + mx * speed * dt, f.y + my * speed * dt, f.z + mz * speed * dt
    f.dir = { fx, fy, fz }
    setCameraMatrix(f.x, f.y, f.z, f.x + fx * 20, f.y + fy * 20, f.z + fz * 20, 0, f.fov)
end

function dyomStartFreeCam(title, frame, onDone, fov, session)
    if cut or free then return false end
    local x, y, z, lx, ly, lz
    if frame then x, y, z, lx, ly, lz = unpack(frame) else x, y, z, lx, ly, lz = getCameraMatrix() end
    local dx, dy, dz = lx - x, ly - y, lz - z
    local length = math.sqrt(dx*dx+dy*dy+dz*dz)
    free = {
        title = title, x = x, y = y, z = z,
        yaw = math.atan2(dx, dy), pitch = math.atan2(dz, math.sqrt(dx * dx + dy * dy)),
        dir = length>0 and {dx/length,dy/length,dz/length} or {0,1,0},
        onDone = onDone, wasFrozen = isElementFrozen(localPlayer),
        fov = clamp(tonumber(fov) or 70,20,120), session = session,
    }
    mouseDelay = 5
    engage()
    setElementFrozen(localPlayer, true)
    return true
end

-- Collect the entire take before touching the mission or the inspector draft.
function dyomCaptureCamera(row,moves,finish)
    local D = DyomOptions
    local points = D.cameraPoints(row.cameraPath) or {}
    local linear = row.mode=="linear"
    local total = linear and (moves or #points+1)+1 or 1
    local single = linear and (row.cameraPoint or 0)>0 and row.cameraPoint
    if single and (total~=#points+2 or single>total or not D.framed(row,false) or not D.framed(row,true)) then
        return finish(false)
    end
    local first,last
    if D.framed(row,false) then first = {row.cx,row.cy,row.cz,row.lx,row.ly,row.lz,row.fov,row.cameraInterior} end
    if D.framed(row,true) then last = {row.ex,row.ey,row.ez,row.elx,row.ely,row.elz,D.cameraEndFov(row),row.endCameraInterior} end

    local function capture(index,previous)
        local initial,fov
        if index==1 then
            initial,fov = first,row.fov
        elseif index==total then
            initial = last
            fov = (row.endFov or 0)>0 and row.endFov or first[7]
        else
            initial = points[index-1]
            fov = (initial or previous)[7]
        end
        local title = linear and ("Point %d / %d"):format(index,total) or "Camera frame"
        local started = dyomStartFreeCam(title,initial or previous,function(frame)
            if not frame then return finish(false) end
            frame[7],frame[8] = frame.fov,getElementInterior(localPlayer)
            if index==1 then first=frame
            elseif index==total then last=frame
            else points[index-1]=frame end
            if not single and index<total then return capture(index+1,frame) end

            if linear and (not single or (single>1 and single<total)) then
                local encoded = {}
                for i=1,total-2 do encoded[i] = table.concat(points[i],",") end
                local path = table.concat(encoded,";")
                if not D.cameraPoints(path) then
                    outputChatBox("Invalid camera point. Keep the shot inside the map.",255,170,90)
                    return finish(false)
                end
                row.cameraPath = path
            end
            if linear and (not single or single==total) then
                row.ex,row.ey,row.ez,row.elx,row.ely,row.elz,row.endFov,row.endCameraInterior = unpack(last)
                if not single and row.endFov==first[7] then row.endFov = 0 end
            end
            if not single or single==1 then
                -- A single-point zoom must not also move a previously linked end FOV.
                if single and (row.endFov or 0)==0 and first[7]~=last[7] then row.endFov=last[7] end
                row.cx,row.cy,row.cz,row.lx,row.ly,row.lz,row.fov,row.cameraInterior = unpack(first)
            end
            finish(true)
        end,fov)
        if not started then finish(false) end
    end
    capture(single or 1)
end

local function endFree(frame)
    local f = free
    if not f then return end
    free = nil
    setElementFrozen(localPlayer, f.wasFrozen)
    setCameraTarget(localPlayer)
    if not cut then disengage() end
    if f.onDone then f.onDone(frame) end
end

-- Lets a free camera session end itself: save = true confirms the current frame, false cancels.
function dyomFreeCamFinish(save)
    if not free then return end
    if save then
        local f = free
        local d = f.dir
        local function r(v) return math.floor(v * 1000 + 0.5) / 1000 end
        endFree({ r(f.x), r(f.y), r(f.z), r(f.x + d[1] * 20), r(f.y + d[2] * 20), r(f.z + d[3] * 20), fov=f.fov })
    else
        endFree(nil)
    end
end

addEventHandler("dyom:started",resourceRoot,function()
    if free then endFree(nil) end
    if cut then dyomStopCutscene() end
end,true,"high")

addEventHandler("onClientKey",root,function(key,down)
    if not free then return end
    local session = free.session
    if key=="enter" or key=="num_enter" then
        -- End the session only after release. Restoring GTA controls while
        -- Enter is held can also activate enter_exit beside a vehicle.
        if isCursorShowing() or isMTAWindowActive() then
            free.confirmKey=nil
            return
        end
        cancelEvent()
        if down then
            free.confirmKey=free.confirmKey or key
        elseif free.confirmKey==key then
            free.confirmKey=nil
            if session and session.onKey and session.onKey(key,free) then return end
            dyomFreeCamFinish(true)
        end
        return
    end
    if not down or isCursorShowing() or isMTAWindowActive() then return end
    if session and session.onKey and session.onKey(key,free) then cancelEvent(); return end
    if session then return end
    if key ~= "mouse_wheel_up" and key ~= "mouse_wheel_down" then return end
    free.fov = clamp(free.fov + (key == "mouse_wheel_up" and -5 or 5),20,120)
    cancelEvent()
end)

local function cancelCamera()
    if free and free.session then return end
    if free and not isCursorShowing() and not isMTAWindowActive() then endFree(nil)
    elseif cut and cut.preview then dyomStopCutscene() end
end

bindKey("backspace", "down", cancelCamera)

local TAP_MS, REWIND_MS = 250, 200
local function skipBlocked()
    return isMTAWindowActive() or isChatBoxInputActive() or guiGetInputEnabled() or isCursorShowing()
end

local function requestSkip(action)
    if action == "tap" or action == "sequence" then cut.skipRequested = true end
    triggerServerEvent("dyom:skipCutscene",resourceRoot,action,cut.o.sequence,cut.o.ticket)
end

local function cancelHold()
    if not cut or not cut.hold or cut.hold.released or cut.hold.sent then return end
    cut.hold.released = getTickCount()
    if cut.canSkip then requestSkip("cancel") end
end
addEventHandler("onClientMinimize",root,function()
    if cut and cut.canSkip then cancelHold() end
end)

-- Partners only draw the host's progress. No input or per-frame network updates.
addEvent("dyom:cutsceneHold",true)
addEventHandler("dyom:cutsceneHold",resourceRoot,function(sequence,active)
    if not cut or cut.canSkip or cut.preview or cut.o.sequence ~= sequence then return end
    if active then cut.hold = {at=getTickCount()} else cancelHold() end
end)

bindKey("space","down",function()
    if not cut or isMTAWindowActive() then return end
    if cut.preview then return dyomStopCutscene() end
    if not cut.canSkip or cut.skipRequested or skipBlocked() or (cut.hold and not cut.hold.released) then return end
    if cut.o.objective == cut.o.lastShot then return requestSkip("tap") end
    cut.hold = {at=getTickCount(),ticket=cut.o.ticket}
    requestSkip("hold")
end)

local function updateHold(released)
    local hold = cut and cut.hold
    if not hold or not cut.canSkip or hold.sent or hold.released then return end
    if skipBlocked() or (not released and not getKeyState("space")) then return cancelHold() end
    local elapsed = (getTickCount()-hold.at)%4294967296
    if elapsed >= DyomOptions.cutsceneSkipMs then
        hold.sent = true
        requestSkip("sequence")
    elseif released then
        if elapsed < TAP_MS and hold.ticket == cut.o.ticket then
            cut.hold = nil
            requestSkip("tap")
        else
            cancelHold()
        end
    end
end
bindKey("space","up",function() updateHold(true) end)
bindKey("mouse2","down",function()
    if not free or isCursorShowing() or isMTAWindowActive() then return end
    if free.session then
        if free.session.onRightClick then free.session.onRightClick(free) end
        return
    end
    -- Reopen the inspector only after the mouse button has been released.
    free.cancelOnRelease = true
end)
bindKey("mouse2","up",function()
    if free and free.cancelOnRelease then
        free.cancelOnRelease = nil
        cancelCamera()
    end
end)

bindKey("mouse1","down",function()
    if not free or isCursorShowing() or isMTAWindowActive() then return end
    if free.session then
        if free.session.onClick then free.session.onClick(free) end
        return
    end
    if DyomTools and DyomTools.cameraTeleport(free) then return end
    triggerServerEvent("dyom:freecamTeleport",resourceRoot,free.x,free.y,free.z,getElementInterior(localPlayer))
end)

-- Mouse look: same approach as MTA's freecam resource (cursor hidden, deltas from screen centre).
addEventHandler("onClientCursorMove", root, function(_, _, aX, aY)
    if not free then return end
    if isCursorShowing() or isMTAWindowActive() then mouseDelay = 5; return end
    if mouseDelay > 0 then mouseDelay = mouseDelay - 1; return end
    aX, aY = aX - sw / 2, aY - sh / 2
    free.yaw = free.yaw + aX * 0.0018
    free.pitch = clamp(free.pitch - aY * 0.0018, -1.5, 1.5)
end)

-------------------------------------------------------------------------------
-- Per-frame update and drawing
-------------------------------------------------------------------------------
addEventHandler("onClientPreRender", root, function(msec)
    local dt = (msec or 16) / 1000
    if cut then
        if cut.waitingAudio and (getTickCount()-cut.t0)%4294967296>=25000 then
            cut.waitingAudio=false
            cut.t0=getTickCount()
            DyomAudio.stop(cut.audio)
            cut.audio=nil
            outputChatBox("[Audio] Preview download timed out. Continuing without sound.",255,170,90)
        end
        local now = (cut.waitingAudio or cut.waitingLoad) and cut.t0 or getTickCount()
        local x, y, z, lx, ly, lz, fov = computeShot(cut, dt, now)
        local roll = 0
        local strength = tonumber(cut.o.shake) or 0
        if strength > 0 then
            local age = (now - cut.t0) / 1000
            local length = tonumber(cut.o.shakeSeconds) or 0
            local fade = 1
            if length > 0 then
                if age >= length then strength = 0 else fade = math.min(1, (length - age) / 0.4) end
            end
            -- layered sines give a smooth, non-repeating wobble; strength 1 = subtle, 10 = violent
            local amp = strength * 0.012 * fade
            local a = age * 17
            local ox = (math.sin(a * 1.3) + math.sin(a * 2.9 + 1.7) * 0.6) * amp
            local oy = (math.sin(a * 1.7 + 0.5) + math.sin(a * 3.3 + 2.1) * 0.6) * amp
            local oz = (math.sin(a * 2.1 + 1.1) + math.sin(a * 3.7 + 0.3) * 0.6) * amp
            x, y, z = x + ox, y + oy, z + oz
            lx, ly, lz = lx - ox * 0.5, ly - oy * 0.5, lz + oz * 1.5
            roll = math.sin(a * 1.9 + 0.8) * strength * 0.25 * fade
        end
        setCameraMatrix(x, y, z, lx, ly, lz, roll, fov or cut.o.fov or 70)
        cut.frameSet = not cut.waitingLoad and not cut.waitingAudio
        if cut.frameSet then slowDown(tonumber(cut.o.slow) or cut.o.slowMotion and DyomOptions.slowRates[cut.o.slowMotion] or 1) end
        if cut.preview and now - cut.t0 >= cut.o.seconds * 1000 + 400 then dyomStopCutscene() end
    elseif free then
        updateFree(dt)
        if free and free.session and free.session.onFrame then free.session.onFrame(free,dt) end
    end
    local wanted = cut and cut.o.bars ~= false
    barsAmount = clamp(barsAmount + (wanted and 1 or -1) * dt * 2.5, 0, 1)
end)

local function outlined(text, x1, y1, x2, y2, color, scale, font, ax, ay)
    DyomText.draw(text, x1, y1, x2, y2, color, scale, font, ax, ay)
end

local function drawSkip()
    updateHold(false)
    local hold = cut.hold
    if not hold then return end
    local now = getTickCount()
    local age = ((hold.released or now)-hold.at)%4294967296
    -- Keep taps invisible without extending the hold.
    if age < TAP_MS then
        if hold.released then cut.hold = nil end
        return
    end
    local progress = math.min(1,age/DyomOptions.cutsceneSkipMs)
    local opacity = math.min(1,(age-TAP_MS)/120)
    if hold.released then
        local rewind = math.max(0,1-(now-hold.released)%4294967296/REWIND_MS)
        progress,opacity = progress*rewind,opacity*rewind
        if rewind == 0 then cut.hold = nil end
    end
    if opacity <= 0 or (DyomTools and DyomTools.cleanView()) then return end
    local scale = clamp(math.min(sw/1100,sh/800),0.8,1.7)
    local label,font = "Skip cutscene","default-bold"
    local width = dxGetTextWidth(label,scale*(DyomTextScale or 1),font)
    local gap,r,margin = 8*scale,22*scale,6*scale
    local left = (sw-width-gap-2*r)/2
    local x,y = left+width+gap+r,sh-margin-r
    local grey = tocolor(130,130,130,220*opacity)
    local gold = tocolor(255,199,46,255*opacity)
    local black = tocolor(12,12,12,255*opacity)
    local white = tocolor(255,255,255,255*opacity)
    outlined(label,left,y-r,left+width,y+r,white,scale,font,"left","center")
    dxDrawCircle(x,y,r,0,360,grey,grey,64)
    -- Clockwise from nine o'clock. Split the arc at the 360° boundary.
    if progress > 0 then dxDrawCircle(x,y,r,180,math.min(360,180+360*progress),gold,gold,64) end
    if progress > 0.5 then dxDrawCircle(x,y,r,0,360*progress-180,gold,gold,64) end
    dxDrawCircle(x,y,r-3*scale,0,360,black,black,64)
    local d = 8*scale
    dxDrawPrimitive("trianglelist",false,{x-d,y-d,white},{x,y,white},{x-d,y+d,white},
        {x,y-d,white},{x+d,y,white},{x,y+d,white})
    return margin+2*r
end

addEventHandler("onClientRender", root, function()
    local white = tocolor(255, 255, 255, 255)

    if barsAmount > 0 then
        local h = sh * 0.11 * barsAmount
        dxDrawRectangle(0, 0, sw, h, tocolor(0, 0, 0, 255), false)
        dxDrawRectangle(0, sh - h, sw, h, tocolor(0, 0, 0, 255), false)
    end

    if cut then
        -- Native fadeCamera also fades GTA audio. Keep the overlay local to this shot
        -- so skipping, replacing or cancelling it immediately clears the screen.
        if cut.waitingLoad or cut.fadeMs then
            local elapsed = cut.waitingAudio and 0 or (getTickCount() - cut.t0) % 4294967296
            if cut.waitingLoad or elapsed < cut.fadeMs then
                local alpha = cut.waitingLoad and 255 or math.floor(255 * (1 - elapsed / cut.fadeMs))
                dxDrawRectangle(0, 0, sw, sh, tocolor(0, 0, 0, alpha), false)
            else
                cut.fadeMs = nil
            end
        end
        if cut.o.sequence and not cut.preview then cut.skipInset = drawSkip() end
        local box = dialogueLayout()
        if box then
            local bottom = sh - bottomInset() - 18
            outlined(box.body, sw * 0.15, bottom - box.h, sw * 0.85, bottom, white,
                box.scale, box.font, "center", "bottom")
        end
        if cut.preview then
            local hint = "CUTSCENE PREVIEW"
            if cut.waitingAudio then
                hint = "LOADING AUDIO"
            elseif cut.segment then
                hint = ("%s  |  Points %d to %d"):format(hint,cut.segment,cut.segment+1)
            end
            outlined(hint.."  |  Backspace stops", 0, 24, sw, 50, tocolor(255, 215, 80, 255),
                1.1, "default-bold", "center", "top")
        end
    end

    if free and free.session then
        local session = free.session
        outlined(tostring(free.title), 0, 24, sw, 60, tocolor(255, 215, 80, 255), 1.4, "default-bold", "center", "top")
        dxDrawText("+", sw / 2 - 20, sh / 2 - 20, sw / 2 + 20, sh / 2 + 20, white, 1.4, "default-bold", "center", "center")
        if session.onRender then session.onRender(free) end
        if session.hint then outlined(session.hint, 0, sh - 100, sw, sh - 24, white, 1.05, "default-bold", "center", "bottom") end
    elseif free then
        if DyomTools and DyomTools.cleanView() then return end
        outlined("FREE CAMERA  -  " .. tostring(free.title), 0, 24, sw, 60, tocolor(255, 215, 80, 255),
            1.4, "default-bold", "center", "top")
        dxDrawText("+", sw / 2 - 20, sh / 2 - 20, sw / 2 + 20, sh / 2 + 20, white, 1.4, "default-bold",
            "center", "center")
        outlined(("FOV: %g°  |  Mouse wheel: adjust%s\n"):format(free.fov,
            DyomTools and DyomTools.inCamera() and "  |  H: HUD" or "")
            .. "Mouse: look   |   W A S D: move   |   Space / Ctrl: up / down   |   Shift: fast   |   Alt: slow\n"
            .. dyomEditorMenuKey():upper() .. ": editor   |   Left click: teleport   |   Enter: confirm   |   Right click / Backspace: exit", 0, sh - 80, sw, sh - 24, white, 1.05,
            "default-bold", "center", "bottom")
    end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    slowDown(1)
    if cut then
        cut.onFinish=nil
        dyomStopCutscene()
    end
    if free then
        free = nil
        setCameraTarget(localPlayer)
        setElementFrozen(localPlayer, false)
    end
    disengage()
end)
