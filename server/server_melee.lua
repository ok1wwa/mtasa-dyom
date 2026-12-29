-- Hard melee difficulty: checks an actor's shoves and blocks and shows them to every co-op player
-- (client/melee_hard.lua plays them).
DyomMelee = {SHOVE_MS = 6000, REACH = 4}
local shovedAt = setmetatable({}, {__mode = "k"})    -- [victim] = tick of the last shove
local pusherAt = setmetatable({}, {__mode = "k"})
local blockedAt = setmetatable({}, {__mode = "k"})

local function missionOf(ped, player)
    for _, s in pairs(DyomCore.running) do
        for _, actor in pairs(s.peds or {}) do
            if actor == ped then return (s.player == player or DyomCore.active(s, player)) and s or nil end
        end
    end
end

local function hard(ped)
    if not isElement(ped) or getElementType(ped) ~= "ped" or isPedDead(ped) then return false end
    local ai = getElementData(ped, "dyom:ai")
    return type(ai) == "table" and ai.meleeHard == true
end

addEvent("dyom:meleeShove", true)
DyomGame.on("dyom:meleeShove", resourceRoot, function(ped, victim)
    if source ~= resourceRoot or not client or not hard(ped) or getElementSyncer(ped) ~= client then return end
    if not isElement(victim) or victim == ped or isPedDead(victim) or getPedOccupiedVehicle(victim) then return end
    local kind = getElementType(victim)
    if kind ~= "player" and kind ~= "ped" then return end
    local s = missionOf(ped, client)
    if not s or kind == "player" and not DyomCore.active(s, victim) then return end
    if getElementDimension(victim) ~= getElementDimension(ped) or getElementInterior(victim) ~= getElementInterior(ped) then return end
    local x, y, z = getElementPosition(ped)
    local vx, vy, vz = getElementPosition(victim)
    if getDistanceBetweenPoints3D(x, y, z, vx, vy, vz) > DyomMelee.REACH then return end
    local now = getTickCount()
    if now - (shovedAt[victim] or -1e9) < DyomMelee.SHOVE_MS or now - (pusherAt[ped] or -1e9) < DyomMelee.SHOVE_MS then return end
    shovedAt[victim], pusherAt[ped] = now, now
    triggerClientEvent(DyomCore.audience(s), "dyom:meleeShove", resourceRoot, ped, victim)
end)

addEvent("dyom:meleeBlock", true)
DyomGame.on("dyom:meleeBlock", resourceRoot, function(ped)
    if source ~= resourceRoot or not client or not hard(ped) then return end
    local s = missionOf(ped, client)
    if not s then return end
    local now = getTickCount()
    if now - (blockedAt[ped] or -1e9) < 250 then return end
    blockedAt[ped] = now
    triggerClientEvent(DyomCore.audience(s), "dyom:meleeBlock", resourceRoot, ped)
end)
