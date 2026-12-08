-- Player route objective (client): the player is walked along waypoints (walk / run / sprint / crouch).
-- The controls are locked (optional) while the route runs; the server completes the objective on arrival.

addEvent("dyom:playerRoute", true)
addEvent("dyom:objective", true)
addEvent("dyom:started", true)
addEvent("dyom:ended", true)

local route          -- {points=, index=, speed=, lock=}
local lastDuckTap = 0

local function findRotation(x1, y1, x2, y2)
    local t = -math.deg(math.atan2(x2 - x1, y2 - y1))
    return t < 0 and t + 360 or t
end

local function stop()
    if not route then return end
    local wasLocked, wasCrouch = route.lock, route.speed == "crouch"
    route = nil
    for _, control in ipairs({ "forwards", "walk", "sprint" }) do setPedControlState(localPlayer, control, false) end
    if wasCrouch and isPedDucked(localPlayer) then
        setPedControlState(localPlayer, "crouch", true)
        setTimer(function() setPedControlState(localPlayer, "crouch", false) end, 80, 1)
    end
    if wasLocked and not dyomCutsceneActive then toggleAllControls(true, true, false) end
end

addEventHandler("dyom:playerRoute", resourceRoot, function(data)
    stop()
    if type(data) ~= "table" or type(data.points) ~= "table" or #data.points == 0 then return end
    route = { points = data.points, index = 1, speed = data.speed or "walk", lock = data.lock ~= false }
    if route.lock then toggleAllControls(false, true, false) end
end)

-- the next objective (or the end of the mission) always releases the player
addEventHandler("dyom:objective", resourceRoot, function() stop() end)
addEventHandler("dyom:started", resourceRoot, stop)
addEventHandler("dyom:ended", resourceRoot, stop)
addEventHandler("onClientPlayerWasted", localPlayer, stop)
addEventHandler("onClientResourceStop", resourceRoot, stop)

addEventHandler("onClientPreRender", root, function()
    if not route then return end
    if isPedDead(localPlayer) or isPedInVehicle(localPlayer) then return stop() end
    local x, y, z = getElementPosition(localPlayer)
    local points = route.points
    local point = points[route.index]
    while point and getDistanceBetweenPoints2D(x, y, point[1], point[2]) <= 1.1 and math.abs(z - (point[3] or z)) <= 2.5 do
        route.index = route.index + 1
        point = points[route.index]
    end
    if not point then
        -- arrived: stand still, the server moves on
        for _, control in ipairs({ "forwards", "walk", "sprint" }) do setPedControlState(localPlayer, control, false) end
        return
    end
    local speed = route.speed
    setPedRotation(localPlayer, findRotation(x, y, point[1], point[2]))
    local now = getTickCount()
    if (speed == "crouch") ~= isPedDucked(localPlayer) and now - lastDuckTap > 500 then
        lastDuckTap = now
        setPedControlState(localPlayer, "crouch", true)
        setTimer(function() setPedControlState(localPlayer, "crouch", false) end, 80, 1)
    end
    setPedControlState(localPlayer, "walk", speed == "walk" or speed == "crouch")
    setPedControlState(localPlayer, "sprint", speed == "sprint")
    setPedControlState(localPlayer, "forwards", true)
end)
