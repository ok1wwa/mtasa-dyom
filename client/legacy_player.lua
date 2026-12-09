-- Legacy DYOM: the player walks, runs or sprints along a route by itself (objective type "legacyWalk").
local walk
local BLOCKED = {"left", "right", "backwards", "jump", "fire", "aim_weapon", "crouch", "enter_exit"}

local function setBlocked(blocked)
    for _, control in ipairs(BLOCKED) do toggleControl(control, not blocked) end
end

local function finish(report)
    if not walk then return end
    local id = walk.id
    walk = nil
    setPedControlState("forwards", false)
    setPedControlState("walk", false)
    setPedControlState("sprint", false)
    setBlocked(false)
    if report then triggerServerEvent("dyom:legacyWalkDone", resourceRoot, id) end
end

addEvent("dyom:legacyWalk", true)
addEventHandler("dyom:legacyWalk", resourceRoot, function(points, gait, id, timeout)
    if type(points) ~= "table" or #points == 0 then return end
    finish(false)
    walk = {points = points, index = 1, gait = gait, id = id, deadline = getTickCount() + (timeout or 30000),
        lastMove = getTickCount(), lx = 0, ly = 0}
    setBlocked(true)
end)

addEventHandler("onClientPreRender", root, function()
    if not walk then return end
    if isPedDead(localPlayer) or isPedInVehicle(localPlayer) or getTickCount() > walk.deadline then
        return finish(false)
    end
    local point = walk.points[walk.index]
    local x, y = getElementPosition(localPlayer)
    local dx, dy = point[1] - x, point[2] - y
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance <= 1.3 then
        walk.index = walk.index + 1
        if not walk.points[walk.index] then return finish(true) end
        return
    end
    setPedRotation(localPlayer, -math.deg(math.atan2(dx, dy)) % 360)
    setPedControlState("forwards", true)
    setPedControlState("walk", walk.gait == 1)
    setPedControlState("sprint", walk.gait == 3)
    -- stuck on something for a while: skip to the next point
    local moved = (x - walk.lx) ^ 2 + (y - walk.ly) ^ 2
    if moved > 0.0025 then walk.lastMove, walk.lx, walk.ly = getTickCount(), x, y
    elseif getTickCount() - walk.lastMove > 3500 then
        walk.index = walk.index + 1
        walk.lastMove = getTickCount()
        if not walk.points[walk.index] then return finish(true) end
    end
end)

addEventHandler("onClientResourceStop", resourceRoot, function() if walk then finish(false) end end)
