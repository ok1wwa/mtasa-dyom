-- Legacy DYOM: the player walks, runs or sprints along a route by itself (objective type "legacyWalk").
local walk
local lastDuckTap
local BLOCKED = {"left", "right", "backwards", "jump", "fire", "aim_weapon", "crouch", "enter_exit"}

local function setBlocked(blocked)
    for _, control in ipairs(BLOCKED) do toggleControl(control, not blocked) end
end

-- crouch is a toggle: tap it until the wanted state is reached (one tap per few frames)
local function duck(wanted)
    if isPedDucked(localPlayer) == wanted then
        setPedControlState(localPlayer, "crouch", false)
        return
    end
    local now = getTickCount()
    if now - (lastDuckTap or 0) > 250 then
        lastDuckTap = now
        setPedControlState(localPlayer, "crouch", true)
        setTimer(function() setPedControlState(localPlayer, "crouch", false) end, 60, 1)
    end
end

local function finish(report)
    if not walk then return end
    local id = walk.id
    if walk.gait == 4 and isPedDucked(localPlayer) then lastDuckTap = 0; duck(false) end
    walk = nil
    setPedControlState(localPlayer,"forwards", false)
    setPedControlState(localPlayer,"walk", false)
    setPedControlState(localPlayer,"sprint", false)
    setBlocked(false)
    if report then triggerServerEvent("dyom:legacyWalkDone", resourceRoot, id) end
end

addEvent("dyom:legacyWalk", true)
addEventHandler("dyom:legacyWalk", resourceRoot, function(points, gait, id, timeout, cinematic)
    if type(points) ~= "table" or #points == 0 then return end
    finish(false)
    walk = {points = points, index = 1, gait = gait, id = id, deadline = getTickCount() + (timeout or 30000),
        lastMove = getTickCount(), lx = 0, ly = 0, cinematic = cinematic}
    setBlocked(true)
    if gait == 4 then toggleControl("crouch", true) end   -- the script taps crouch itself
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
    setPedControlState(localPlayer,"forwards", true)
    setPedControlState(localPlayer,"walk", walk.gait == 1)
    setPedControlState(localPlayer,"sprint", walk.gait == 3)
    if walk.gait == 4 then duck(true) end   -- crouched walk (DYOM -10)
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

-- the walk ends with its objective; the end of a mission (passed, failed, /exitmission) or death always releases the
-- player. Without this the player kept walking forward with turning disabled after leaving a mission mid-walk.
addEvent("dyom:objective", true)
addEvent("dyom:ended", true)
addEvent("dyom:banner", true)
addEventHandler("dyom:objective", resourceRoot, function()
    -- a walk filmed by cutscenes goes on through the cutscenes that follow and ends when play resumes
    if walk and walk.cinematic then
        local current = walk
        setTimer(function()
            if walk == current and not dyomCutsceneActive then finish(false) end
        end, 250, 1)
        return
    end
    finish(false)
end)
addEventHandler("onClientPlayerWasted", localPlayer, function() finish(false) end)
local function release()
    finish(false)
    -- safety net: nothing a mission pressed or disabled may outlive it
    for _, control in ipairs({"forwards", "backwards", "left", "right", "walk", "sprint"}) do
        setPedControlState(localPlayer, control, false)
    end
    if not dyomCutsceneActive then
        for _, control in ipairs(BLOCKED) do toggleControl(control, true) end
        for _, control in ipairs({"forwards", "backwards", "sprint", "walk"}) do toggleControl(control, true) end
    end
end
addEventHandler("dyom:ended", resourceRoot, release)
addEventHandler("dyom:banner", resourceRoot, release)


-- Legacy actors deal reduced damage ("dyom:damageScale", set by the server from server_legacy.lua). Damage to a
-- player is decided in that player's own game, so this works for every co-op player.
addEventHandler("onClientPlayerDamage", localPlayer, function(attacker, weapon, bodypart, loss)
    if DyomTools and DyomTools.invulnerable() then return end
    if dyomMissionDamageBlocked and dyomMissionDamageBlocked() then return end
    if DyomCombat and DyomCombat.damageRejected(source,attacker,weapon) then return end
    if not isElement(attacker) or not loss or loss <= 0 then return end
    if getElementType(attacker) == "vehicle" then attacker = getVehicleController(attacker) end
    if not isElement(attacker) or getElementType(attacker) ~= "ped" then return end
    local group=getElementData(attacker,"dyom:group")
    if group=="friend" or group=="follow" then return end
    local scale = tonumber(getElementData(attacker, "dyom:damageScale"))
    if getElementData(attacker, "dyom:police") then return end
    -- the actor's melee difficulty and damage percentage
    local melee = weapon and weapon <= 15 and weapon ~= 9 and DyomMeleeHard and DyomMeleeHard.playerScale(attacker) or 1
    if melee == 1 and (not scale or scale >= 1) then return end
    scale = math.min(1, scale or 1) * melee
    local rest = loss * math.max(0, scale)
    local armour = getPedArmor(localPlayer)
    local absorbed = math.min(armour, rest)
    if armour > 0 then
        armour, rest = armour - absorbed, rest - absorbed
    end
    local health = getElementHealth(localPlayer) - rest
    if DyomCombat and DyomCombat.metrics and DyomCombat.recordScaled then
        DyomCombat.recordScaled(attacker,weapon,loss,scale,absorbed,rest,health<=0.5)
    end
    if health > 0.5 then
        cancelEvent()
        setPedArmor(localPlayer, armour)
        setElementHealth(localPlayer, health)
    elseif scale > 1 then
        -- more than GTA's own blow takes: that one finishes it, so the kill counts as the attacker's
        setPedArmor(localPlayer, 0)
        setElementHealth(localPlayer, 1)
    end
end)
