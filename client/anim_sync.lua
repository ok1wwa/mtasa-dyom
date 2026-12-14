-- Animations for late viewers: the server stores every animation it puts on an actor or player ("dyom:anim",
-- server_ped_sync.lua). MTA only shows an animation to the games that have the ped in view when it starts, so a
-- partner who arrives later, or a player who rejoins, would see the actor standing still. When a ped comes into
-- view here, its stored animation is played, for the time it has left.

local offset          -- server tick - this game's tick

addEvent("dyom:clock", true)
addEventHandler("dyom:clock", resourceRoot, function(serverTick)
    if type(serverTick) == "number" then offset = serverTick - getTickCount() end
end)
addEventHandler("onClientResourceStart", resourceRoot, function()
    triggerServerEvent("dyom:clockAsk", resourceRoot)
end)

local function replay(ped)
    local a = getElementData(ped, "dyom:anim")
    if type(a) ~= "table" or not a.b or not a.a or isPedDead(ped) then return end
    local elapsed = offset and math.max(0, getTickCount() + offset - (a.s or 0)) or 0
    local time = a.t or -1
    if not a.l and time > 0 then
        if elapsed >= time then
            -- over: only a pose that holds its last frame is still visible
            if not a.f then return end
            setPedAnimation(ped, a.b, a.a, -1, false, false, a.i, true)
            setPedAnimationProgress(ped, a.a, 1)
            return
        end
        time = time - elapsed
    end
    setPedAnimation(ped, a.b, a.a, time, a.l, a.u, a.i, a.f)
end

addEventHandler("onClientElementStreamIn", root, function()
    local kind = getElementType(source)
    if (kind == "ped" or kind == "player") and source ~= localPlayer and getElementData(source, "dyom:anim") then
        replay(source)
    end
end)

-- Check once after a queued animation starts. The host can still be releasing
-- movement controls when the server clip arrives. Never restart a later step.
addEventHandler("onClientElementDataChange",resourceRoot,function(key)
    if key ~= "dyom:actionStep" then return end
    local ped = source
    local step = getElementData(ped,key)
    if not step or step.kind ~= "animation" or not isElementStreamedIn(ped) then return end
    local clip = getElementData(ped,"dyom:anim")
    if not clip or not clip.n then return end
    setTimer(function()
        if not isElement(ped) or not isElementStreamedIn(ped) or isPedDead(ped) or isPedInVehicle(ped) then return end
        local current = getElementData(ped,key)
        local a = getElementData(ped,"dyom:anim")
        if not current or current.kind ~= "animation" or not a or a.n ~= clip.n then return end
        local block,anim = getPedAnimation(ped)
        if not (block and anim and block:lower()==a.b:lower() and anim:lower()==a.a:lower()) then replay(ped) end
    end,50,1)
end)

-- A looping clip that went missing on a copy (an animation packet that came before the actor was in view, or a
-- local reset) is put back; one-shots are never restarted here (the stream-in replay knows how far they are).
setTimer(function()
    for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do
        local a = getElementData(ped, "dyom:anim")
        if type(a) == "table" and a.l and a.b and not isElementSyncer(ped) and not isPedDead(ped) and not isPedInVehicle(ped) then
            local block, anim = getPedAnimation(ped)
            if not (block and anim and block:lower() == a.b:lower() and anim:lower() == a.a:lower()) then replay(ped) end
        end
    end
end, 1000, 0)
