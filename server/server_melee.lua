-- Hard melee difficulty: checks an actor's shoves, special moves and blocks and shows them to every co-op player
-- (client/melee_hard.lua plays them).
DyomMelee = {SHOVE_MS = 6000, REACH = 4}
local shovedAt = setmetatable({}, {__mode = "k"})    -- [victim] = tick of the last shove
local pusherAt = setmetatable({}, {__mode = "k"})
local specialAt = setmetatable({}, {__mode = "k"})
DyomMelee.SPECIAL_MS = 1200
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

-- the mission the two are in, when this actor can reach the victim now
local function within(ped, victim, player)
    if not hard(ped) or getElementSyncer(ped) ~= player then return nil end
    if not isElement(victim) or victim == ped or isPedDead(victim) or getPedOccupiedVehicle(victim) then return nil end
    local kind = getElementType(victim)
    if kind ~= "player" and kind ~= "ped" then return nil end
    local s = missionOf(ped, player)
    if not s or kind == "player" and not DyomCore.active(s, victim) then return nil end
    if getElementDimension(victim) ~= getElementDimension(ped) or getElementInterior(victim) ~= getElementInterior(ped) then return nil end
    local x, y, z = getElementPosition(ped)
    local vx, vy, vz = getElementPosition(victim)
    return getDistanceBetweenPoints3D(x, y, z, vx, vy, vz) <= DyomMelee.REACH and s or nil
end

addEvent("dyom:meleeShove", true)
DyomGame.on("dyom:meleeShove", resourceRoot, function(ped, victim)
    if source ~= resourceRoot or not client then return end
    local s = within(ped, victim, client)
    if not s then return end
    local now = getTickCount()
    if now - (shovedAt[victim] or -1e9) < DyomMelee.SHOVE_MS or now - (pusherAt[ped] or -1e9) < DyomMelee.SHOVE_MS then return end
    shovedAt[victim], pusherAt[ped] = now, now
    triggerClientEvent(DyomCore.audience(s), "dyom:meleeShove", resourceRoot, ped, victim)
end)

addEvent("dyom:meleeSpecial", true)
DyomGame.on("dyom:meleeSpecial", resourceRoot, function(ped, victim, pick)
    if source ~= resourceRoot or not client or type(pick) ~= "number" then return end
    local s = within(ped, victim, client)
    if not s then return end
    local now = getTickCount()
    if now - (specialAt[ped] or -1e9) < DyomMelee.SPECIAL_MS then return end
    specialAt[ped] = now
    triggerClientEvent(DyomCore.audience(s), "dyom:meleeSpecial", resourceRoot, ped, victim, getPedFightingStyle(ped), pick)
end)

addEvent("dyom:meleeBlock", true)
DyomGame.on("dyom:meleeBlock", resourceRoot, function(ped)
    if source ~= resourceRoot or not client or not hard(ped) then return end
    local s = missionOf(ped, client)
    if not s then return end
    local now = getTickCount()
    if now - (blockedAt[ped] or -1e9) < 900 then return end
    blockedAt[ped] = now
    triggerClientEvent(DyomCore.audience(s), "dyom:meleeBlock", resourceRoot, ped)
end)
