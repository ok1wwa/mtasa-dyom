-- Animations for late viewers: the server stores every animation it puts on an actor or player ("dyom:anim",
-- server_ped_sync.lua). MTA only shows an animation to the games that have the ped in view when it starts, so a
-- partner who arrives later, or a player who rejoins, would see the actor standing still. When a ped comes into
-- view here, its stored animation is played, for the time it has left.

local offset          -- server tick - this game's tick

addEvent("dyom:clock", true)
addEventHandler("dyom:clock", resourceRoot, function(serverTick)
    if type(serverTick) == "number" then offset = serverTick - getTickCount() end
end)

local function replay(ped)
    local a = getElementData(ped, "dyom:anim")
    if type(a) ~= "table" or not a.b or not a.a or isPedDead(ped) then return end
    local elapsed = offset and math.max(0, getTickCount() + offset - (a.s or 0)) or 0
    local time = a.t or -1
    if time > 0 then
        if elapsed >= time then
            -- over: only a pose that holds its last frame is still visible
            if a.l or not a.f then return end
            setPedAnimation(ped, a.b, a.a, -1, false, false, a.i, true)
            setPedAnimationProgress(ped, a.a, 1)
            return
        end
        time = time - elapsed
    end
    setPedAnimation(ped, a.b, a.a, time, a.l, a.u, a.i, a.f)
end

-- Editor peds are client-side only. Remember their loop for stream-in and
-- reuse the same missing-clip repair as mission actors without syncing data.
function dyomPreviewActorAnimation(ped,actor)
    if not isElement(ped) then return end
    if not actor.block or actor.block=="" or not actor.anim or actor.anim==""
        or (actor.actions and #actor.actions>0) or (actor.vehicle or 0)>0 then
        if getElementData(ped,"dyom:anim") then
            setElementData(ped,"dyom:anim",false,false)
            setPedAnimation(ped)
        end
        return
    end
    local clip={b=actor.block,a=actor.anim,t=-1,l=true,u=false,i=false,f=true,preview=true}
    setElementData(ped,"dyom:anim",clip,false)
    if isElementStreamedIn(ped) then replay(ped) end
end

-- A body that comes back into view (after an interior, for example) is rebuilt by MTA standing up, and falls a second
-- time. It is out of sight until it lies on the ground again. MTA versions from 2027 pose it themselves.
local HIDE_MS = 2200
local hidden = setmetatable({}, {__mode = "k"})
local function hideBody(ped)
    if not isPedDead(ped) and getElementHealth(ped) > 0 then return end
    local old = hidden[ped]
    if old and isTimer(old.timer) then killTimer(old.timer) end
    local alpha = old and old.alpha or getElementAlpha(ped)
    setElementAlpha(ped, 0)
    hidden[ped] = {alpha = alpha, timer = setTimer(function()
        hidden[ped] = nil
        if isElement(ped) then setElementAlpha(ped, alpha) end
    end, HIDE_MS, 1)}
end

addEventHandler("onClientElementStreamIn", root, function()
    local kind = getElementType(source)
    if kind == "ped" and getElementDimension(source) ~= 0 then hideBody(source) end
    if (kind == "ped" or kind == "player") and source ~= localPlayer and getElementData(source, "dyom:anim") then
        replay(source)
    end
end)

-- A local skin swap can rebuild a ped after the native animation packet.
-- Verify the same clip after streaming settles, including for the syncer.
local function repair(ped,a)
    local block,anim=getPedAnimation(ped)
    if not (block and anim and block:lower()==a.b:lower() and anim:lower()==a.a:lower()) then replay(ped) end
end

local function checkClip(ped,queued)
    if not isElementStreamedIn(ped) then return end
    local clip=getElementData(ped,"dyom:anim")
    if type(clip)~="table" or not clip.n then return end
    setTimer(function()
        if not isElement(ped) or not isElementStreamedIn(ped) or isPedDead(ped) or isPedInVehicle(ped) then return end
        local a=getElementData(ped,"dyom:anim")
        if type(a)~="table" or a.n~=clip.n or not a.b or not a.a then return end
        if queued then
            local step=getElementData(ped,"dyom:actionStep")
            if not step or step.kind~="animation" then return end
        elseif not getElementData(ped,"dyom:missionModel") then return end
        repair(ped,a)
    end,50,1)
end

addEventHandler("onClientElementDataChange",resourceRoot,function(key)
    if key=="dyom:anim" then
        -- a clip of the mission's own animation files: the server cannot start it, every game does it itself
        local a=getElementData(source,key)
        if type(a)=="table" and DyomIfp and DyomIfp.custom(a.b) then
            if isElementStreamedIn(source) or source==localPlayer then replay(source) end
            return
        end
    end
    if key=="dyom:actionStep" then
        local step=getElementData(source,key)
        if step and step.kind=="animation" then checkClip(source,true) end
    elseif key=="dyom:anim" and getElementType(source)=="ped" and getElementData(source,"dyom:missionModel") then
        checkClip(source,false)
    end
end)

addEventHandler("onClientElementModelChange",resourceRoot,function()
    if getElementType(source)=="ped" and getElementData(source,"dyom:missionModel") then
        checkClip(source,false)
    end
end)

-- A looping clip that went missing on a copy (an animation packet that came before the actor was in view, or a
-- local reset) is put back; one-shots are never restarted here (the stream-in replay knows how far they are).
setTimer(function()
    for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do
        local a = getElementData(ped, "dyom:anim")
        if type(a)=="table" and a.l and a.b and a.a and not isPedDead(ped) and not isPedInVehicle(ped)
            and (a.preview or not isElementSyncer(ped) or getElementData(ped,"dyom:missionModel")) then
            repair(ped,a)
        end
    end
end, 1000, 0)
