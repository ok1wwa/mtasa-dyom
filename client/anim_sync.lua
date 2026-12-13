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
