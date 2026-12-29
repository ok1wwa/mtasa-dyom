-- Lowrider challenge objective (modules/lowrider.lua, client/lowrider.lua): every player gets a copy of the
-- mission's car, with hydraulics, on their own spot, and plays the song's moves for a score of their own.
-- Won when enough of them beat the set score and the rival: 1 of 1, 1 of 2, 2 of 3, 3 of 4 players.
-- The rival stands opposite the host and plays the same song. How well is rolled here, so everyone sees the same.
DyomObjectiveKinds = DyomObjectiveKinds or {}
DyomLowriderServer = {}
local G = DyomLowriderServer
local L = DyomLowrider
local D = DyomOptions
G.LEAD_MS = 5000        -- countdown
G.LOAD_MS = 40000       -- a song that has not begun by then counts as finished with what there is
G.RESULT_MS = 4500
local games = setmetatable({}, {__mode = "k"})      -- mission -> game

local function clearCar(vehicle)
    for _, ped in pairs(getVehicleOccupants(vehicle) or {}) do removePedFromVehicle(ped) end
end

local function prepare(vehicle, spot, model)
    setElementVelocity(vehicle, 0, 0, 0)
    setElementAngularVelocity(vehicle, 0, 0, 0)
    setElementPosition(vehicle, spot[1], spot[2], spot[3])
    setElementRotation(vehicle, 0, 0, spot[4])
    setElementFrozen(vehicle, false)
    fixVehicle(vehicle)
    setVehicleEngineState(vehicle, true)
    local fitted = false
    for _, id in ipairs(getVehicleUpgrades(vehicle) or {}) do if id == L.HYDRAULICS then fitted = true end end
    if not fitted then addVehicleUpgrade(vehicle, L.HYDRAULICS) end
end

-- the same car again: model, colours, paintjob, tuning, plate
local function copyOf(s, o, car, row, spot)
    local copy = DyomCore.trackVehicle(s, createVehicle(getElementModel(car), spot[1], spot[2], spot[3], 0, 0, spot[4]),
        getElementInterior(car))
    if not copy then return nil end
    if row.customModel then DyomData.set(copy, "dyom:missionModel", {s.dim, row.customModel, row.model}) end
    D.applyVehicleParts(copy, row)
    setVehiclePaintjob(copy, getVehiclePaintjob(car) or 3)
    setVehicleColor(copy, getVehicleColor(car, true))
    for _, id in ipairs(getVehicleUpgrades(car) or {}) do addVehicleUpgrade(copy, id) end
    setVehiclePlateText(copy, getVehiclePlateText(car) or "")
    return copy
end

-- the rival's car, opposite the host, with somebody of its gang at the wheel
local function makeRival(s, o, car, row, base)
    local spot = L.spot(o, 0, base)
    local model = L.CARS[o.rivalCar]
    local own
    if model then
        own = DyomCore.trackVehicle(s, createVehicle(model, spot[1], spot[2], spot[3], 0, 0, spot[4]), getElementInterior(car))
    else own = copyOf(s, o, car, row, spot) end
    if not own then return nil end
    local gang = L.RIVALS[o.rivalGang] or L.RIVALS.ballas
    local ped = DyomCore.trackVehicle(s, createPed(gang[math.random(#gang)], spot[1], spot[2], spot[3] + 1), getElementInterior(car))
    if not ped then destroyElement(own); return nil end
    local color = ({ballas = {96, 24, 130}, vagos = {214, 176, 32}, aztecas = {40, 170, 190}, grove = {34, 110, 44}})[o.rivalGang]
    if color then setVehicleColor(own, color[1], color[2], color[3], color[1], color[2], color[3]) end
    prepare(own, spot)
    setVehicleDamageProof(own, true)
    warpPedIntoVehicle(ped, own, 0)
    return own, ped, spot
end

local function standings(game)
    local rows = {}
    for _, entry in ipairs(game.entries) do
        if not entry.left then
            rows[#rows + 1] = {name = entry.name, score = entry.score, done = entry.done or nil, won = entry.done and L.won(entry.score, game.target, game.rival) or nil}
        end
    end
    return rows
end

function G.result(game)
    local players, won = 0, 0
    for _, entry in ipairs(game.entries) do
        if not entry.left then
            players = players + 1
            if L.won(entry.score, game.target, game.rival) then won = won + 1 end
        end
    end
    local needed = L.winnersNeeded(players)
    return players > 0 and won >= needed, won, needed, players
end

local function share(s, game)
    triggerClientEvent(DyomCore.audience(s), "dyom:lowriderScores", resourceRoot, game.ticket, standings(game))
end

-- everybody through: the result stays up for a moment, then the cars of the guests go
local function finish(s, o, game)
    if game.over then return end
    game.over = true
    local passed, won, needed, players = G.result(game)
    triggerClientEvent(DyomCore.audience(s), "dyom:lowriderResult", resourceRoot, game.ticket, passed, won, needed, players, standings(game), game.rival)
    DyomCore.after(s, G.RESULT_MS, function()
        if not DyomCore.isCurrent(s, o) then return end
        games[s] = nil
        for _, entry in ipairs(game.entries) do
            if isElement(entry.car) then
                if entry.copy then clearCar(entry.car) else setElementFrozen(entry.car, game.frozen) end
            end
        end
        if passed then DyomCore.advance(s.player)
        else
            local goal = math.max(game.target, game.rival or 0)
            DyomCore.fail(s, players == 1 and (goal > game.target and ("Your rival made %d %%."):format(goal) or ("You needed %d %%."):format(goal))
                or ("%d of %d players had to reach %d %%."):format(needed, players, goal))
        end
    end)
end

DyomObjectiveKinds.lowrider = function(s, o, p)
    local car, row = s.vehs[o.target], s.m.vehicles[o.target]
    if not isElement(car) or isVehicleBlown(car) or not row then return DyomCore.fail(s, "The lowrider is gone.") end
    local moves = L.decode(o.chart) or {}
    if #moves == 0 then return DyomCore.fail(s, "The lowrider challenge has no moves.") end
    DyomCore.stopVehicleRoute(s, car, true)
    local x, y, z = getElementPosition(car)
    local _, _, rot = getElementRotation(car)
    local base = {x, y, z + 0.3, rot}
    local players = DyomCore.activePlayers(s)
    table.sort(players, function(a, b) return (s.playerNumbers[a] or 99) < (s.playerNumbers[b] or 99) end)
    local tickets = (G.tickets or 0) + 1
    G.tickets = tickets
    local driver = getVehicleOccupant(car, 0)
    if driver and driver ~= players[1] then removePedFromVehicle(driver) end
    local game = {ticket = tickets, target = o.lowScore or 60, entries = {}, last = moves[#moves][1],
        frozen = isElementFrozen(car)}
    for i, player in ipairs(players) do
        local spot = L.spot(o, i, base)
        local own = i == 1 and car or copyOf(s, o, car, row, spot)
        if not own then return DyomCore.fail(s, "Could not create a car for every player.") end
        prepare(own, spot)
        -- the host may be at the wheel already (and may have to stay in the car)
        local seated = getVehicleOccupant(own, 0) == player
        if not seated then
            if isPedInVehicle(player) then removePedFromVehicle(player) end
            setElementInterior(player, getElementInterior(own))
        end
        if not seated and not DyomCore.warpPlayer(s, player, own, 0) then return DyomCore.fail(s, "Cannot enter the lowrider.") end
        game.entries[i] = {player = player, name = getPlayerName(player), car = own, copy = i > 1, score = 0}
    end
    games[s] = game
    local rivalCar, rivalPed, rivalSpot, performance
    if o.rival ~= false then
        rivalCar, rivalPed, rivalSpot = makeRival(s, o, car, row, base)
        if rivalCar then performance, game.rival = L.performance(#moves, o.rivalSkill or 55) end
    end
    local song = DyomPackages.source(s.package, o.song)
    for _, entry in ipairs(game.entries) do
        triggerClientEvent(entry.player, "dyom:lowrider", resourceRoot, {ticket = game.ticket, chart = o.chart, song = song,
            volume = o.songVolume or 80, difficulty = o.lowDifficulty or "normal", target = game.target, lead = G.LEAD_MS, car = entry.car,
            rival = performance, rivalCar = rivalCar, rivalPed = rivalPed, rivalSpot = rivalSpot})
    end
    share(s, game)
    local deadline = getTickCount() + G.LEAD_MS + G.LOAD_MS + game.last + 3000
    DyomCore.monitor(s, o, function()
        if game.over then return false end
        local waiting = false
        for _, entry in ipairs(game.entries) do
            if not isElement(entry.player) or not DyomCore.active(s, entry.player) then entry.left = true end
            if not entry.left then
                if not entry.done then waiting = true end
                -- pushed off the spot by a big hop, or out of the car: back in
                if isElement(entry.car) and getPedOccupiedVehicle(entry.player) ~= entry.car then
                    DyomCore.warpPlayer(s, entry.player, entry.car, 0)
                end
            end
        end
        if not waiting or getTickCount() > deadline then finish(s, o, game) end
        return false        -- the objective ends in finish()
    end, 500)
end

addEvent("dyom:lowriderScore", true)
DyomGame.on("dyom:lowriderScore", resourceRoot, function(ticket, score, done)
    if source ~= resourceRoot or not client or type(score) ~= "number" or score ~= score then return end
    for s, game in pairs(games) do
        if game.ticket == ticket and not game.over then
            for _, entry in ipairs(game.entries) do
                if entry.player == client and not entry.done then
                    entry.score = math.max(0, math.min(100, math.floor(score)))
                    entry.done = done == true
                    share(s, game)
                end
            end
        end
    end
end)
