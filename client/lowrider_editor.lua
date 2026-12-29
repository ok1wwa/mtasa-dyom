-- Editor side of the lowrider challenge: makes the moves from the song (it is played once at double speed and
-- listened to), records them while the author plays along, tests them, and places every player's car.
DyomLowriderEditor = {}
local E = DyomLowriderEditor
local L = DyomLowrider
local A = DyomAudio
local sw, sh = guiGetScreenSize()
local session       -- {kind = "listen" | "record", ...}
local LISTEN_SPEED = 2
local MAX_SONG = 900        -- seconds
local WINDOW = 2048

local function since(tick) return (getTickCount() - tick) % 4294967296 end

function E.active() return session ~= nil end

local function close(result, reason)
    local current = session
    if not current then return end
    session = nil
    A.stop(current.song)
    current.onDone(result, reason)
end

local function begin(kind, draft, onDone)
    session = {kind = kind, onDone = onDone, difficulty = draft.lowDifficulty, samples = {}, moves = {}, opened = getTickCount()}
    local current = session
    local handle, reason = A.open({url = draft.song, volume = kind == "listen" and 25 or draft.songVolume or 80, preview = true, loop = false,
        onFail = function(why) if session == current then close(nil, "The song could not be played: " .. tostring(why)) end end})
    if session ~= current then return end
    if not handle then return close(nil, reason or "The song could not be played.") end
    session.song = handle
end

-- average loudness of a range of the sound's spectrum (a list from 0 up, 0 to half the song's sample rate)
local function loudness(spectrum, from, to)
    local sum = 0
    for i = from, to do sum = sum + math.sqrt(math.max(0, spectrum[i] or 0)) end
    return sum / (to - from + 1)
end

-- the ranges are twice as high as in the song, because it plays at double speed
function E.sample(spectrum)
    return loudness(spectrum, 3, 14), loudness(spectrum, 28, 190), loudness(spectrum, 440, 860)
end

local function finishListening()
    local moves, tempo = L.generate(session.samples, session.difficulty)
    if #moves == 0 then return close(nil, "No beat was found in this song. Record the moves instead.") end
    close(L.encode(moves), ("%d moves made%s. Test them, or record your own."):format(#moves, tempo and (", %d beats a minute"):format(tempo + 0.5) or ""))
end

local function finishRecording()
    local moves = L.tidy(session.moves)
    if #moves == 0 then return close(nil, "No moves recorded.") end
    close(L.encode(moves), ("%d moves recorded."):format(#moves))
end

addEventHandler("onClientPreRender", root, function()
    if not session or not session.song then return end
    local sound = not session.song.stopped and session.song.sound
    if not isElement(sound) then
        -- played to its end
        if session.length then return session.kind == "listen" and finishListening() or session.kind == "record" and finishRecording() end
        if since(session.opened) > 60000 then close(nil, "The song did not load.") end
        return
    end
    local length = getSoundLength(sound) or 0
    if length <= 0 then
        if since(session.opened) > 60000 then close(nil, "The song did not load.") end
        return
    end
    if not session.length then
        session.length = length
        if length > MAX_SONG then return close(nil, "The song is longer than 15 minutes.") end
        setSoundPosition(sound, 0)
        if session.kind == "listen" then setSoundSpeed(sound, LISTEN_SPEED) end
        session.frame = getTickCount()
        return
    end
    local elapsed = since(session.frame)
    session.frame = getTickCount()
    session.time = DyomLowriderGame.follow(session.time, (getSoundPosition(sound) or 0) * 1000,
        elapsed * (session.kind == "listen" and LISTEN_SPEED or 1))
    if session.kind == "listen" then
        local samples = session.samples
        local last = samples[#samples]
        if not last or session.time - last[1] >= 20 then
            local spectrum = getSoundFFTData(sound, WINDOW)
            if spectrum then
                samples[#samples + 1] = {session.time, E.sample(spectrum)}
            elseif session.time > 4000 and #samples == 0 then
                return close(nil, "This song cannot be read. Record the moves instead.")
            end
        end
    end
end)

addEventHandler("onClientKey", root, function(key, down)
    if not session or isChatBoxInputActive() or isMTAWindowActive() then return end
    if key == "backspace" then
        cancelEvent()
        if down then close(nil) end
    elseif session.kind == "record" and (key == "enter" or key == "num_enter") then
        cancelEvent()
        if down then finishRecording() end
    elseif session.kind == "record" and DyomLowriderGame.KEYS[key] then
        cancelEvent()
        if down and session.time and #session.moves < L.MAX_MOVES then
            session.moves[#session.moves + 1] = {session.time, DyomLowriderGame.KEYS[key]}
            session.tapped = getTickCount()
        end
    end
end, true, "high+95")

addEventHandler("onClientRender", root, function()
    if not session then return end
    local scale = sh / 720
    local width, height = 560 * scale, 92 * scale
    local x, y = (sw - width) / 2, sh * 0.74
    dxDrawRectangle(x, y, width, height, tocolor(0, 0, 0, 175))
    local title = not session.length and "Loading the song..."
        or session.kind == "listen" and "Listening to the song at double speed..."
        or ("Play the moves: arrow keys or W A S D   (%d)"):format(#session.moves)
    dxDrawText(title, x, y + 8 * scale, x + width, y + 32 * scale, tocolor(255, 255, 255, 255), 1.25 * scale, "default-bold", "center", "top")
    dxDrawText(session.kind == "listen" and "Backspace: cancel" or "Enter: finish and keep the moves   |   Backspace: cancel",
        x, y + height - 26 * scale, x + width, y + height, tocolor(200, 200, 200, 255), 1 * scale, "default", "center", "top")
    local share = session.length and math.min(1, (session.time or 0) / 1000 / session.length) or 0
    dxDrawRectangle(x + 20 * scale, y + 42 * scale, width - 40 * scale, 10 * scale, tocolor(70, 70, 70, 255))
    dxDrawRectangle(x + 20 * scale, y + 42 * scale, (width - 40 * scale) * share, 10 * scale, tocolor(240, 200, 60, 255))
    if session.kind == "record" then
        for i = #session.moves, math.max(1, #session.moves - 7), -1 do
            local color = DyomLowriderGame.COLORS[session.moves[i][2]]
            DyomLowriderGame.drawArrow(sw / 2 - (#session.moves - i) * 50 * scale, y - 34 * scale, 20 * scale, session.moves[i][2],
                tocolor(color[1], color[2], color[3], 255 - (#session.moves - i) * 28))
        end
    end
end)

-- The buttons of the objective's window. tools: reopen(keep), changed(), createVehicle(model,row), hide(), show()
function E.actions(draft, vehicles, tools)
    local function say(text) outputChatBox("[Lowrider] " .. text, 240, 200, 90) end
    local function ready(values, song, moves)
        if session or DyomLowriderGame.active() or dyomCameraBusy() then return "Finish the current tool first." end
        for key, value in pairs(values) do draft[key] = value end
        if song and (draft.song or "") == "" then return "Choose a song first." end
        if song and DyomOptions.youtubeId(draft.song) then
            return "A YouTube link cannot be used here. Use an audio file or a direct link."
        end
        if moves and #(L.decode(draft.chart) or {}) == 0 then return "Create the moves first." end
    end
    local function back()
        tools.show()
        tools.reopen()
    end
    local function tool(kind)
        return function(values)
            local reason = ready(values, true)
            if reason then return false, reason end
            return true, nil, function()
                tools.hide()
                begin(kind, draft, function(chart, message)
                    if chart then draft.chart = chart; tools.changed() end
                    if message then say(message) end
                    back()
                end)
            end
        end
    end
    local function test(values)
        local reason = ready(values, true, true)
        if reason then return false, reason end
        return true, nil, function()
            tools.hide()
            DyomLowriderGame.start({test = true, chart = draft.chart, song = draft.song, volume = draft.songVolume,
                difficulty = draft.lowDifficulty, target = draft.lowScore,
                rival = draft.rival ~= false and L.performance(#(L.decode(draft.chart) or {}), draft.rivalSkill or 55) or nil, lead = 3000, onDone = function(percent)
                    say(("Test finished: %d %%."):format(percent))
                    back()
                end})
        end
    end
    local function place(player)
        local key = "spot" .. player
        return function(values)
            local reason = ready(values)
            if reason then return false, reason end
            local car = vehicles[draft.target]
            if not car then return false, "Choose the vehicle first." end
            return true, nil, function()
                tools.hide()
                local spot = L.spot(draft, player, {car.x, car.y, car.z, car.rot or 0})
                local started = DyomGlueEditor.startGround(player == 0 and "Rival's car" or ("Player %d's car"):format(player), nil,
                    {x = draft[key .. "x"], y = draft[key .. "y"], z = draft[key .. "z"], rz = draft[key .. "rot"]}, function(result)
                        if result then
                            draft[key .. "x"], draft[key .. "y"], draft[key .. "z"], draft[key .. "rot"] = result.x, result.y, result.z, result.rz % 360
                            tools.changed()
                        end
                        back()
                    end, {vehicle = function()
                        local other = player == 0 and L.CARS[draft.rivalCar]
                        if other then return tools.createVehicle(other) end
                        return tools.createVehicle(car.model, car)
                    end, height = 0.9, look = spot,
                        hint = player == 0 and "Click on the ground to choose where the rival's car stands"
                            or ("Click on the ground to choose where player %d's car stands"):format(player)})
                if not started then say("The car could not be placed."); back() end
            end
        end
    end
    local count = #(L.decode(draft.chart) or {})
    local more = {{label = "Record the moves by playing along", run = tool("record")},
        {label = count > 0 and ("Test (%d moves)"):format(count) or "Test (no moves yet)", run = test}}
    for i = 1, L.PLAYERS do
        local set = (draft["spot" .. i .. "x"] or 0) ~= 0 or (draft["spot" .. i .. "y"] or 0) ~= 0
        more[#more + 1] = {label = ("Player %d's car: %s"):format(i, set and "placed" or i == 1 and "where it stands" or "beside player " .. (i - 1)), run = place(i)}
    end
    local rivalSet = (draft.spot0x or 0) ~= 0 or (draft.spot0y or 0) ~= 0
    more[#more + 1] = {label = "Rival's car: " .. (rivalSet and "placed" or "opposite player 1"), run = place(0)}
    more[#more + 1] = {label = "Clear all car spots", run = function(values)
        local reason = ready(values)
        if reason then return false, reason end
        for i = 0, L.PLAYERS do for _, axis in ipairs({"x", "y", "z", "rot"}) do draft["spot" .. i .. axis] = 0 end end
        tools.changed()
        return true, nil, function() tools.reopen() end
    end}
    return {label = count > 0 and "Make new moves from the song" or "Make the moves from the song", run = tool("listen"), more = more,
        menu = "Moves and car spots"}
end

-- the editor closes or a mission starts: nothing keeps playing
addEvent("dyom:started", true)
addEventHandler("dyom:started", resourceRoot, function()
    if session then A.stop(session.song); session = nil end
end)
