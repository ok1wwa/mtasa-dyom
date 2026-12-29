-- Lowrider challenge on the player's screen (modules/lowrider.lua, server/server_lowrider.lua): the song, the moves
-- coming to the ring, the keys and the score. Every player plays their own copy, so nobody waits for the
-- others' connection; only the score goes to the server. The editor's Test button runs the same thing.
DyomLowriderGame = {}
local G = DyomLowriderGame
local L = DyomLowrider
local A = DyomAudio
local sw, sh = guiGetScreenSize()
local game, table_, result
local APPROACH_MS = 2200        -- how long a move is on its way to the ring
local HOP_MS = 230
local KEYS = {arrow_u = "U", arrow_d = "D", arrow_l = "L", arrow_r = "R", w = "U", s = "D", a = "L", d = "R",
    num_8 = "U", num_2 = "D", num_4 = "L", num_6 = "R"}
G.KEYS = KEYS
local HOP = {U = "special_control_up", D = "special_control_down", L = "special_control_left", R = "special_control_right"}
-- the car stays on its spot: everything that drives, shoots or leaves is off
local BLOCKED = {"accelerate", "brake_reverse", "vehicle_left", "vehicle_right", "steer_forward", "steer_back", "handbrake",
    "enter_exit", "vehicle_fire", "vehicle_secondary_fire", "horn"}
local COLORS = {U = {90, 200, 255}, D = {255, 120, 120}, L = {120, 235, 130}, R = {255, 205, 80}}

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
        lead = spec.lead or 3000, test = spec.test, onDone = spec.onDone, hops = {}, opened = getTickCount(), sent = 0, blocked = false}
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

local function press(direction)
    if not game.playing or game.over then return end
    local outcome = L.press(game.run, game.time, direction)
    if outcome == "perfect" then flash("PERFECT", {120, 235, 130})
    elseif outcome == "good" then flash("GOOD", {255, 215, 90})
    else flash("MISS", {240, 90, 80}) end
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
    if L.pass(game.run, game.time) then flash("MISS", {240, 90, 80}) end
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
local function shadowText(text, x, y, right, bottom, color, scale, alignX, alignY, font)
    font = font or "pricedown"
    dxDrawText(text, x + 2, y + 2, right + 2, bottom + 2, tocolor(0, 0, 0, 210), scale, font, alignX, alignY)
    dxDrawText(text, x, y, right, bottom, color, scale, font, alignX, alignY)
end

-- an arrow made of three triangles, so it needs no picture and no special font
local TURN = {U = {0, -1}, D = {0, 1}, L = {-1, 0}, R = {1, 0}}
local function drawArrow(x, y, size, direction, color)
    local fx, fy = TURN[direction][1], TURN[direction][2]
    local rx, ry = -fy, fx
    local function at(forward, side) return {x + (fx * forward + rx * side) * size, y + (fy * forward + ry * side) * size, color} end
    dxDrawPrimitive("trianglelist", false, at(1, 0), at(0, -0.9), at(0, 0.9),
        at(0, -0.38), at(-0.9, -0.38), at(-0.9, 0.38), at(0, -0.38), at(-0.9, 0.38), at(0, 0.38))
end
G.drawArrow = drawArrow
G.COLORS = COLORS

local function drawTable(scale)
    if not table_ or #table_ < 2 then return end
    local right, y = sw - 30 * scale, sh * 0.3
    for _, row in ipairs(table_) do
        local color = row.won and tocolor(120, 235, 130, 255) or row.done and tocolor(240, 90, 80, 255) or tocolor(230, 230, 230, 255)
        shadowText(("%s  %d%%"):format((row.name:gsub("#%x%x%x%x%x%x", "")), row.score), 0, y, right, y + 26 * scale, color, 1.3 * scale, "right", "top", "default-bold")
        y = y + 26 * scale
    end
end

addEventHandler("onClientRender", root, function()
    if not game then return end
    local scale = sh / 720
    local width, height = math.min(sw * 0.56, 760 * scale), 74 * scale
    local left, top = (sw - width) / 2, sh * 0.76
    local ring = left + 62 * scale
    local middle = top + height / 2
    dxDrawRectangle(left, top, width, height, tocolor(0, 0, 0, 150))
    dxDrawRectangle(left, top, width, 2, tocolor(255, 255, 255, 60))
    dxDrawRectangle(left, top + height - 2, width, 2, tocolor(255, 255, 255, 60))
    local pulse = game.flash and since(game.flash.at) < 180 and game.flash.color or {235, 235, 235}
    dxDrawCircle(ring, middle, 31 * scale, 0, 360, tocolor(pulse[1], pulse[2], pulse[3], 70), tocolor(pulse[1], pulse[2], pulse[3], 40), 32)
    dxDrawRectangle(ring - 1, top + 6, 2, height - 12, tocolor(255, 255, 255, 120))

    local run = game.run
    if game.playing then
        local span = width - (ring - left) - 26 * scale
        for i = math.max(1, run.next - 3), #run.moves do
            local move = run.moves[i]
            local ahead = (move[1] - game.time) / APPROACH_MS
            if ahead > 1 then break end
            local hit = run.results[i]
            if not hit or hit == "miss" then
                local x = ring + ahead * span
                if x > left + 14 * scale then
                    local color = COLORS[move[2]]
                    drawArrow(x, middle, 22 * scale, move[2], hit and tocolor(120, 120, 120, 130) or tocolor(color[1], color[2], color[3], 255))
                end
            end
        end
    else
        local text = "Loading the song..."
        if game.countdown then
            local second = math.ceil((game.lead - since(game.countdown)) / 1000)
            text = second > 3 and "Hit the arrows in the ring: arrow keys or W A S D" or tostring(math.max(1, second))
        end
        shadowText(text, left + 100 * scale, top, left + width, top + height, tocolor(255, 255, 255, 255), 1.4 * scale, "center", "center", "default-bold")
    end
    if game.flash and since(game.flash.at) < 600 then
        local c = game.flash.color
        shadowText(game.flash.text, left, top - 50 * scale, left + width, top - 8 * scale,
            tocolor(c[1], c[2], c[3], math.floor(255 * (1 - since(game.flash.at) / 600))), 1.4 * scale, "center", "bottom")
    end
    local percent = L.percent(run)
    local passed = game.target and percent >= game.target
    shadowText(("SCORE %d%%"):format(percent) .. (game.target and ("  /  %d%%"):format(game.target) or ""), left, top + height + 4 * scale, left + width,
        top + height + 40 * scale, passed and tocolor(120, 235, 130, 255) or tocolor(240, 200, 60, 255), 1 * scale, "left", "top")
    if run.combo > 2 then
        shadowText(("x%d"):format(run.combo), left, top + height + 4 * scale, left + width, top + height + 40 * scale, tocolor(230, 230, 230, 255), 1 * scale, "right", "top")
    end
    drawTable(scale)
    if result then
        local color = result.passed and tocolor(120, 235, 130, 255) or tocolor(240, 90, 80, 255)
        shadowText(result.passed and "CHALLENGE WON" or "CHALLENGE LOST", 0, 0, sw, sh * 0.62, color, 2.4 * scale, "center", "center")
        if result.players > 1 then
            shadowText(("%d of %d players beat the score, %d needed"):format(result.won, result.players, result.needed), 0, 0, sw, sh * 0.74,
                tocolor(235, 235, 235, 255), 1.4 * scale, "center", "center", "default-bold")
        end
    elseif game.over and not game.test then
        shadowText("Waiting for the other players...", left, top, left + width, top + height, tocolor(235, 235, 235, 255), 1.3 * scale, "center", "center", "default-bold")
    end
end)

addEventHandler("dyom:lowrider", resourceRoot, function(spec)
    if type(spec) == "table" then G.start(spec) end
end)
addEventHandler("dyom:lowriderScores", resourceRoot, function(ticket, rows)
    if game and game.ticket == ticket then table_ = rows end
end)
addEventHandler("dyom:lowriderResult", resourceRoot, function(ticket, passed, won, needed, players, rows)
    if not game or game.ticket ~= ticket then return end
    table_, result = rows, {passed = passed, won = won, needed = needed, players = players}
    if game.song and not passed then A.setVolume(game.song, 15) end
end)
for _, name in ipairs({"dyom:objective", "dyom:ended", "dyom:banner", "dyom:started"}) do
    addEventHandler(name, resourceRoot, function() if game and not game.test then G.stop() end end)
end
addEventHandler("onClientResourceStop", resourceRoot, G.stop)
