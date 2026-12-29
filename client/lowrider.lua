-- Lowrider challenge on the player's screen (modules/lowrider.lua, server/server_lowrider.lua): the song, the moves
-- coming to the ring, the keys and the score. Every player plays their own copy, so nobody waits for the
-- others' connection; only the score goes to the server. The editor's Test button runs the same thing.
DyomLowriderGame = {}
local G = DyomLowriderGame
local L = DyomLowrider
local A = DyomAudio
local sw, sh = guiGetScreenSize()
local game, table_, result
local GREEN, GOLD, CREAM, RED = {124, 178, 108}, {242, 173, 24}, {248, 238, 214}, {214, 84, 70}
local APPROACH_MS = 2200        -- how long a move is on its way to the ring
local HOP_MS = 230
local KEYS = {arrow_u = "U", arrow_d = "D", arrow_l = "L", arrow_r = "R", w = "U", s = "D", a = "L", d = "R",
    num_8 = "U", num_2 = "D", num_4 = "L", num_6 = "R"}
G.KEYS = KEYS
local HOP = {U = "special_control_up", D = "special_control_down", L = "special_control_left", R = "special_control_right"}
-- the car stays on its spot: everything that drives, shoots or leaves is off
local BLOCKED = {"accelerate", "brake_reverse", "vehicle_left", "vehicle_right", "steer_forward", "steer_back", "handbrake",
    "enter_exit", "vehicle_fire", "vehicle_secondary_fire", "horn"}

for _, name in ipairs({"dyom:lowrider", "dyom:lowriderScores", "dyom:lowriderResult", "dyom:objective", "dyom:ended", "dyom:banner", "dyom:started"}) do
    addEvent(name, true)
end

local function since(tick) return (getTickCount() - tick) % 4294967296 end

local function block(on)
    if not game or game.test or game.blocked == on then return end
    game.blocked = on
    for _, control in ipairs(BLOCKED) do toggleControl(control, not on) end
end

local function releaseHops()
    if not game or game.test then return end
    for direction, control in pairs(HOP) do
        if game.hops[direction] then setPedControlState(localPlayer, control, false) end
    end
    game.hops = {}
end

function G.active() return game ~= nil end

function G.stop()
    if not game then return end
    releaseHops()
    block(false)
    A.stop(game.song)
    if not game.test and DyomMusic and DyomMusic.hold then DyomMusic.hold(false) end
    local done = game.onDone
    local run = game.run
    game, table_, result = nil, nil, nil
    if done then done(L.percent(run), run) end
end

-- spec: chart, song, volume, difficulty, target, lead (ms), car, ticket; test and onDone(percent) in the editor
function G.start(spec)
    G.stop()
    game = {run = L.newRun(spec.chart, spec.difficulty), target = spec.target, ticket = spec.ticket, car = spec.car,
        lead = spec.lead or 3000, test = spec.test, onDone = spec.onDone, hops = {},
        rival = type(spec.rival) == "string" and #spec.rival > 0 and spec.rival or nil, rivalNext = 1, rivalHops = {},
        rivalCar = spec.rivalCar, rivalPed = spec.rivalPed, rivalSpot = spec.rivalSpot, opened = getTickCount(), sent = 0, blocked = false}
    game.last = game.run.moves[#game.run.moves] and game.run.moves[#game.run.moves][1] or 0
    result = nil
    if not game.test then
        block(true)
        if DyomMusic and DyomMusic.hold then DyomMusic.hold(true) end
    end
    local current = game
    local function failed(reason)
        if game ~= current then return end
        -- the moves still come, in silence, so the mission can go on
        current.silent = true
        outputChatBox("[Lowrider] The song could not be played (" .. tostring(reason) .. ").", 255, 170, 90)
    end
    local handle, reason = A.open({url = spec.song, volume = spec.volume or 80, loop = false, preview = spec.test, onFail = failed})
    if handle then game.song = handle elseif not game.silent then failed(reason) end
    return true
end

-- where the song is, in ms: its own position, smoothed (it only changes in steps)
function G.follow(clock, position, elapsed)
    if not clock then return position end
    clock = clock + elapsed
    local off = position - clock
    if math.abs(off) > 90 then return position end
    return clock + off * 0.08
end

local function songSound()
    local sound = game.song and not game.song.stopped and game.song.sound
    return isElement(sound) and sound or nil
end

local function advanceClock()
    local sound = songSound()
    if not game.countdown then
        if sound then setSoundPaused(sound, true) end
        if (sound and (getSoundLength(sound) or 0) > 0) or game.silent then game.countdown = getTickCount()
        elseif since(game.opened) > 25000 then
            A.stop(game.song)
            game.silent = true
            outputChatBox("[Lowrider] The song did not load in time.", 255, 170, 90)
        end
        return
    end
    if not game.playing then
        local left = game.lead - since(game.countdown)
        local second = math.ceil(left / 1000)
        if second ~= game.beeped and second <= 3 then
            game.beeped = second
            playSoundFrontEnd(second > 0 and 44 or 45)
        end
        if left > 0 then return end
        game.playing, game.frame, game.time = getTickCount(), getTickCount(), 0
        if sound then
            if (getSoundPosition(sound) or 0) > 0.02 then setSoundPosition(sound, 0) end
            setSoundPaused(sound, false)
        end
        return
    end
    local elapsed = since(game.frame)
    game.frame = getTickCount()
    if sound then game.time = G.follow(game.time, (getSoundPosition(sound) or 0) * 1000, elapsed)
    else game.time = game.time + elapsed end
end

local function flash(text, color) game.flash = {text = text, color = color, at = getTickCount()} end

-- The rival plays the same moves. MTA only gives players hydraulics keys that surely work, so its car also gets a
-- push: up, and round the side that rises.
local function shake(car, direction, strength)
    if not isElement(car) or not isElementStreamedIn(car) then return end
    local matrix = getElementMatrix(car)
    if not matrix then return end
    local axis = (direction == "U" or direction == "D") and matrix[1] or matrix[2]
    local turn = (direction == "U" or direction == "L") and 0.018 or -0.018
    setElementVelocity(car, 0, 0, 0.05 * strength)
    setElementAngularVelocity(car, axis[1] * turn * strength, axis[2] * turn * strength, axis[3] * turn * strength)
end

local function playRival()
    if not game.rival then return end
    while game.rivalNext <= #game.run.moves do
        local move = game.run.moves[game.rivalNext]
        local letter = game.rival:sub(game.rivalNext, game.rivalNext)
        -- a good hit is a little late, a perfect one is on the beat
        if game.time < move[1] + (letter == "G" and 90 or 0) then break end
        game.rivalNext = game.rivalNext + 1
        game.rivalScore = L.rivalScore(game.rival, game.rivalNext - 1)
        if letter ~= "M" and not game.test and isElement(game.rivalCar) then
            shake(game.rivalCar, move[2], letter == "P" and 1 or 0.75)
            if isElement(game.rivalPed) then
                for control in pairs(game.rivalHops) do setPedControlState(game.rivalPed, control, false) end
                game.rivalHops = {[HOP[move[2]]] = getTickCount()}
                setPedControlState(game.rivalPed, HOP[move[2]], true)
            end
        end
    end
    for control, at in pairs(game.rivalHops) do
        if since(at) > HOP_MS then
            game.rivalHops[control] = nil
            if isElement(game.rivalPed) then setPedControlState(game.rivalPed, control, false) end
        end
    end
    local car, spot = game.rivalCar, game.rivalSpot
    if isElement(car) and spot and isElementStreamedIn(car) then
        local _, _, vz = getElementVelocity(car)
        setElementVelocity(car, 0, 0, vz)
        local x, y, z = getElementPosition(car)
        if math.abs(x - spot[1]) + math.abs(y - spot[2]) > 0.6 then setElementPosition(car, spot[1], spot[2], z, false) end
    end
end

local function press(direction)
    if not game.playing or game.over then return end
    local outcome, index = L.press(game.run, game.time, direction)
    if outcome == "perfect" then flash("perfect!", GREEN)
    elseif outcome == "good" then flash("good!", GOLD)
    else flash("miss!", RED) end
    if outcome ~= "wrong" and index then game.hit = {direction = game.run.moves[index][2], at = getTickCount()} end
    if not game.test then
        releaseHops()
        if outcome ~= "wrong" then
            game.hops[direction] = getTickCount()
            setPedControlState(localPlayer, HOP[direction], true)
        end
    end
end

addEventHandler("onClientKey", root, function(key, down)
    if not game or not KEYS[key] then return end
    if isChatBoxInputActive() or isMTAWindowActive() then return end
    cancelEvent()
    if down then press(KEYS[key]) end
end, true, "high+90")

addEventHandler("onClientPreRender", root, function()
    if not game then return end
    advanceClock()
    if not game.playing then return end
    if L.pass(game.run, game.time) then flash("miss!", RED) end
    playRival()
    for direction, at in pairs(game.hops) do
        if since(at) > HOP_MS then
            game.hops[direction] = nil
            setPedControlState(localPlayer, HOP[direction], false)
        end
    end
    -- hops push the car around a little: it keeps its place
    if not game.test and isElement(game.car) and getPedOccupiedVehicle(localPlayer) == game.car then
        local _, _, vz = getElementVelocity(game.car)
        setElementVelocity(game.car, 0, 0, vz)
    end
    local finished = L.finished(game.run)
    local percent = L.percent(game.run)
    if not game.test and not game.over and (finished or percent ~= game.reported and since(game.sent) > 1000) then
        game.reported, game.sent = percent, getTickCount()
        triggerServerEvent("dyom:lowriderScore", resourceRoot, game.ticket, percent, finished)
    end
    if finished and not game.over then game.over = getTickCount() end
    if game.test and game.over and since(game.over) > 2500 then G.stop() end
end)

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local function rgb(color, alpha) return tocolor(color[1], color[2], color[3], alpha or 255) end

-- the letters of the game's title with a thick black edge
local function outlined(text, x, y, right, bottom, color, scale, alignX, alignY, alpha, edge, font)
    alpha, edge, font = alpha or 255, edge or 2, font or "pricedown"
    local black = tocolor(0, 0, 0, alpha)
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                dxDrawText(text, x + dx * edge, y + dy * edge, right + dx * edge, bottom + dy * edge, black, scale, font, alignX, alignY)
            end
        end
    end
    dxDrawText(text, x, y, right, bottom, rgb(color, alpha), scale, font, alignX, alignY)
end

-- White shapes with a black edge, coloured when they are drawn (the edge stays black). Arrows are one picture, turned.
local ART = {
    arrow = '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 100 100"><path d="M50 9 L90 50 H68 V90 H32 V50 H10 Z" '
        .. 'fill="#ffffff" stroke="#000000" stroke-width="7" stroke-linejoin="round"/></svg>',
    ring = '<svg xmlns="http://www.w3.org/2000/svg" width="160" height="160" viewBox="0 0 100 100"><circle cx="50" cy="50" r="44" fill="none" '
        .. 'stroke="#000000" stroke-width="8"/><circle cx="50" cy="50" r="44" fill="none" stroke="#ffffff" stroke-width="4.5"/></svg>',
}
local pictures = {}
local function picture(name)
    if pictures[name] == nil then
        local size = name == "ring" and 160 or 128
        pictures[name] = svgCreate and svgCreate(size, size, ART[name]) or false
    end
    return isElement(pictures[name]) and pictures[name] or nil
end
local TURN = {U = 0, R = 90, D = 180, L = 270}
local function drawArrow(x, y, size, direction, color)
    local image = picture("arrow")
    if image then dxDrawImage(x - size, y - size, size * 2, size * 2, image, TURN[direction], 0, 0, color) end
end
G.drawArrow = drawArrow
G.COLORS = {U = CREAM, D = CREAM, L = CREAM, R = CREAM}

-- a dark band whose ends fade out
local function band(x, y, width, height, alpha)
    local fade = width * 0.16
    local dark, clear = tocolor(0, 0, 0, alpha), tocolor(0, 0, 0, 0)
    dxDrawPrimitive("trianglestrip", false, {x, y, clear}, {x, y + height, clear}, {x + fade, y, dark}, {x + fade, y + height, dark},
        {x + width - fade, y, dark}, {x + width - fade, y + height, dark}, {x + width, y, clear}, {x + width, y + height, clear})
end

local function drawTable(scale)
    if not table_ or #table_ < 2 then return end
    local right, y = sw - 30 * scale, sh * 0.3
    for _, row in ipairs(table_) do
        local color = row.won and GREEN or row.done and RED or CREAM
        outlined(("%s  %d%%"):format((row.name:gsub("#%x%x%x%x%x%x", "")), row.score), 0, y, right, y + 26 * scale, color, 1.35 * scale,
            "right", "top", 255, 1, "default-bold")
        y = y + 27 * scale
    end
end

addEventHandler("onClientRender", root, function()
    if not game then return end
    local scale = sh / 720
    local width, height = math.min(sw * 0.62, 640 * scale), 56 * scale
    local left, top = (sw - width) / 2, sh * 0.79
    local ring, middle = left + width * 0.145, top + height / 2
    local run = game.run
    band(left - width * 0.05, top, width * 1.1, height, 135)

    local arrow = 23 * scale
    if game.playing then
        local span = left + width - ring
        for i = math.max(1, run.next - 3), #run.moves do
            local move = run.moves[i]
            local ahead = (move[1] - game.time) / APPROACH_MS
            if ahead > 1 then break end
            local hit = run.results[i]
            if not hit or hit == "miss" then
                local x = ring + ahead * span
                -- they fade in at the right end and out behind the ring
                local alpha = math.max(0, math.min(1, (1 - ahead) * 6, 1 + ahead * 7))
                if alpha > 0 then drawArrow(x, middle, arrow, move[2], rgb(hit and {150, 140, 130} or CREAM, 255 * alpha)) end
            end
        end
    end
    local pulse = game.hit and since(game.hit.at)
    if pulse and pulse < 320 then
        drawArrow(ring, middle, arrow * (1 + 0.25 * (1 - pulse / 320)), game.hit.direction, rgb(GREEN, 255 * (1 - (pulse / 320) ^ 3)))
    end
    local image, size = picture("ring"), 30 * scale
    if image then dxDrawImage(ring - size, middle - size, size * 2, size * 2, image, 0, 0, 0, rgb(CREAM)) end

    if not game.playing then
        local text, big = "loading the song...", false
        if game.countdown then
            local second = math.ceil((game.lead - since(game.countdown)) / 1000)
            big = second <= 3
            text = big and tostring(math.max(1, second)) or "hit the arrows in the ring:  arrow keys or W A S D"
        end
        if big then outlined(text, 0, 0, sw, sh * 0.85, GOLD, 3.2 * scale, "center", "center", 255, 3 * scale)
        else outlined(text, left, top, left + width, top + height, CREAM, 1.35 * scale, "center", "center", 255, 1, "default-bold") end
    end
    local shown = game.flash and since(game.flash.at)
    if shown and shown < 650 then
        outlined(game.flash.text, left, top - 62 * scale, left + width, top - 6 * scale, game.flash.color, (1.75 + 0.35 * math.max(0, 1 - shown / 120)) * scale,
            "center", "bottom", 255 * math.min(1, (650 - shown) / 200), 2.2 * scale)
    end

    -- score, bar with the goal (white) and the rival (red), goal
    local percent = L.percent(run)
    local row = top + height + 8 * scale
    local rowHeight = 28 * scale
    local barLeft, barRight = left + width * 0.215, left + width * 0.79
    local barTop, barHeight = row + 7 * scale, 14 * scale
    local barWidth, edge = barRight - barLeft, math.max(2, 2.5 * scale)
    outlined(("score %d%%"):format(percent), left - width * 0.05, row, barLeft - 10 * scale, row + rowHeight, GOLD, 0.92 * scale, "right", "center", 255, 1.6 * scale)
    dxDrawRectangle(barLeft - edge, barTop - edge, barWidth + 2 * edge, barHeight + 2 * edge, tocolor(0, 0, 0, 255))
    dxDrawRectangle(barLeft, barTop, barWidth, barHeight, tocolor(58, 58, 58, 255))
    dxDrawRectangle(barLeft, barTop, barWidth * percent / 100, barHeight, rgb(GOLD))
    local function mark(value, color)
        local x = barLeft + barWidth * math.min(100, value) / 100
        dxDrawRectangle(x - 4 * scale, barTop - 5 * scale, 8 * scale, barHeight + 10 * scale, tocolor(0, 0, 0, 255))
        dxDrawRectangle(x - 2 * scale, barTop - 3 * scale, 4 * scale, barHeight + 6 * scale, rgb(color))
    end
    if game.target then
        mark(game.target, CREAM)
        outlined(("goal %d%%"):format(game.target), barRight + 10 * scale, row, left + width * 1.1, row + rowHeight, percent >= game.target and GREEN or CREAM,
            0.92 * scale, "left", "center", 255, 1.6 * scale)
    end
    if game.rival then
        local score = game.rivalScore or 0
        mark(score, RED)
        outlined(("rival %d%%"):format(score), barLeft, row + rowHeight, barRight, row + rowHeight * 1.9, RED, 0.8 * scale, "center", "center", 255, 1.4 * scale)
    end
    if run.combo > 2 then
        outlined(("x%d"):format(run.combo), left, top - 40 * scale, left + width, top - 6 * scale, CREAM, 1 * scale, "right", "bottom", 255, 1.6 * scale)
    end
    drawTable(scale)
    if result then
        outlined(result.passed and "you win!" or "you lose!", 0, 0, sw, sh * 0.62, result.passed and GREEN or RED, 3 * scale, "center", "center", 255, 3 * scale)
        local line
        if result.players > 1 then line = ("%d of %d players won, %d needed"):format(result.won, result.players, result.needed)
        elseif result.rival then line = ("You %d%%   Rival %d%%"):format(percent, result.rival) end
        if line then outlined(line, 0, 0, sw, sh * 0.76, CREAM, 1.5 * scale, "center", "center", 255, 1, "default-bold") end
    elseif game.over and not game.test then
        outlined("waiting for the other players...", left, top, left + width, top + height, CREAM, 1.35 * scale, "center", "center", 255, 1, "default-bold")
    end
end)

addEventHandler("dyom:lowrider", resourceRoot, function(spec)
    if type(spec) == "table" then G.start(spec) end
end)
addEventHandler("dyom:lowriderScores", resourceRoot, function(ticket, rows)
    if game and game.ticket == ticket then table_ = rows end
end)
addEventHandler("dyom:lowriderResult", resourceRoot, function(ticket, passed, won, needed, players, rows, rival)
    if not game or game.ticket ~= ticket then return end
    table_, result = rows, {passed = passed, won = won, needed = needed, players = players, rival = rival}
    if game.song and not passed then A.setVolume(game.song, 15) end
end)
for _, name in ipairs({"dyom:objective", "dyom:ended", "dyom:banner", "dyom:started"}) do
    addEventHandler(name, resourceRoot, function() if game and not game.test then G.stop() end end)
end
addEventHandler("onClientResourceStop", resourceRoot, G.stop)
