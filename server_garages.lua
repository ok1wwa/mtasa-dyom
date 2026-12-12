-- Garage doors like in single player: a door opens when a player comes close and closes again once
-- everyone has left. Pay 'n' Spray works too: drive in and stop, the door closes, the car comes out
-- repaired and resprayed and the wanted level is cleared. Garage doors are part of the world, so this
-- runs for everyone (in and out of missions).
--
-- The police impounds (1, 26, 29) stay shut, as in the game. A door MTA cannot open (garage 32, the
-- Royal Casino Pay 'n' Spray) is removed by the players' games instead (client/garages.lua).

DyomGarages = {}

local IMPOUND = {[1]=true,[26]=true,[29]=true}
local SPRAY = {[8]=true,[11]=true,[12]=true,[19]=true,[24]=true,[27]=true,[32]=true,[36]=true,[40]=true,[41]=true,[47]=true}
local NEAR_MS = 4000          -- a door stays open this long after the last report of a player close by
local SPRAY_MS = 2500
local SPRAY_PRICE = 100

local near = {}               -- [garage] = {[player] = expire tick}
local spraying = {}           -- [garage] = true while the door is shut for a respray
local stuck = {[32]=true}     -- [garage] = true: MTA cannot open this door (32: known, others found on the way)
local sprayed = {}            -- [vehicle] = tick of the last respray

local function validGarage(id)
    return type(id) == "number" and id >= 0 and id <= 49 and id % 1 == 0
end

addEvent("dyom:garagesNear", true)
addEventHandler("dyom:garagesNear", resourceRoot, function(list)
    if source ~= resourceRoot or not client or type(list) ~= "table" or #list > 8 then return end
    local now = getTickCount()
    for _, id in ipairs(list) do
        if validGarage(id) and not IMPOUND[id] and not stuck[id] then
            near[id] = near[id] or {}
            near[id][client] = now + NEAR_MS
            if not spraying[id] and not isGarageOpen(id) then
                if not setGarageOpen(id, true) then
                    stuck[id] = true
                    triggerClientEvent(root, "dyom:garageStuck", resourceRoot, id)
                end
            end
        end
    end
end)

-- close the doors nobody is near any more
setTimer(function()
    local now = getTickCount()
    for id, players in pairs(near) do
        local anyone = false
        for player, expire in pairs(players) do
            if not isElement(player) or expire < now then players[player] = nil else anyone = true end
        end
        if not anyone then
            near[id] = nil
            if not spraying[id] and isGarageOpen(id) then setGarageOpen(id, false) end
        end
    end
end, 1000, 0)

-- a player who joins later learns which doors are removed
addEvent("dyom:garagesReady", true)
addEventHandler("dyom:garagesReady", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    for id in pairs(stuck) do triggerClientEvent(client, "dyom:garageStuck", resourceRoot, id) end
end)

local function clearWanted(player)
    if DyomWanted and DyomWanted.payNSpray and DyomWanted.payNSpray(player) then return end
    setPlayerWantedLevel(player, 0)
end

-- the driver's game reports the car standing inside a Pay 'n' Spray
addEvent("dyom:payNSpray", true)
addEventHandler("dyom:payNSpray", resourceRoot, function(id)
    if source ~= resourceRoot or not client or not validGarage(id) or not SPRAY[id] or spraying[id] then return end
    local player = client
    local vehicle = getPedOccupiedVehicle(player)
    if not vehicle or getVehicleOccupant(vehicle, 0) ~= player then return end
    local now = getTickCount()
    if sprayed[vehicle] and now - sprayed[vehicle] < 15000 then return end
    sprayed[vehicle] = now
    spraying[id] = true
    if not stuck[id] then setGarageOpen(id, false) end
    setTimer(function()
        spraying[id] = nil
        if not stuck[id] then setGarageOpen(id, true) end
        if not isElement(player) or not isElement(vehicle) or getPedOccupiedVehicle(player) ~= vehicle then return end
        fixVehicle(vehicle)
        setVehicleColor(vehicle, math.random(0, 126), math.random(0, 126), math.random(0, 126), math.random(0, 126))
        clearWanted(player)
        local paid = getPlayerMoney(player) >= SPRAY_PRICE
        if paid then takePlayerMoney(player, SPRAY_PRICE) end
        outputChatBox(paid and ("Pay 'n' Spray: $%d. New paint, repaired, no more cops."):format(SPRAY_PRICE)
            or "Pay 'n' Spray: on the house this time. New paint, repaired, no more cops.", player, 120, 220, 255)
    end, SPRAY_MS, 1)
end)

addEventHandler("onElementDestroy", root, function()
    if sprayed[source] then sprayed[source] = nil end
end)

addEventHandler("onResourceStop", resourceRoot, function()
    for id in pairs(near) do if not IMPOUND[id] then setGarageOpen(id, false) end end
end)
