-- Run from the repository root with Lua 5.1: the lowrider challenge - the moves and their format, moves made from
-- a song, scoring, win rules, car spots, the mission check, and the whole objective on the server for a group.
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
unpack = unpack or table.unpack
root, resourceRoot, localPlayer = {}, {}, {kind = "player"}
function getVehicleType(model) return model == 481 and "BMX" or "Automobile" end
function addEvent() end
dofile("modules/options.lua")
dofile("modules/lowrider.lua")
local D, L = DyomOptions, DyomLowrider

-- format
assert(#L.decode("") == 0 and L.decode("100U,100D") == nil and L.decode("100X") == nil and L.decode("5U;9D") == nil)
local moves = L.decode("1000U,2000D,3000L,4000R")
assert(#moves == 4 and moves[3][1] == 3000 and moves[3][2] == "L")
assert(L.encode(moves) == "1000U,2000D,3000L,4000R")
local tidied = L.tidy({{3000, "U"}, {100, "L"}, {1000.4, "D"}, {1050, "R"}})
assert(L.encode(tidied) == "1000D,3000U", "sorted, nothing at once, nothing right at the start")
local many = {}
for i = 1, 900 do many[i] = {i * 1000, "U"} end
local encoded = L.encode(L.tidy(many))
assert(#L.decode(encoded) == L.MAX_MOVES)
local chartField
for _, field in ipairs(D.objective("lowrider")) do if field.key == "chart" then chartField = field end end
assert(chartField.hidden and #L.encode((function() local t = {} for i = 1, 600 do t[i] = {900000 + i * 1000, "U"} end return t end)()) <= chartField.length)

-- a song with a drum on every beat (100 a minute, first at 730 ms), sampled unevenly, over a noisy background
local function song(bpm, offset, seconds, seed)
    local period, samples, random = 60000 / bpm, {}, seed or 7
    local function noise() random = (random * 16807) % 2147483647; return random / 2147483647 end
    local ms = 0
    while ms < seconds * 1000 do
        local beat = (ms - offset) % period
        local hit = ms >= offset and math.exp(-beat / 60) or 0
        samples[#samples + 1] = {ms, 0.1 + hit * 0.5 + noise() * 0.05, 0.1 + noise() * 0.05, 0.1 + noise() * 0.05}
        ms = ms + 28 + noise() * 10
    end
    return samples
end
for _, bpm in ipairs({80, 100, 128}) do
    local made, tempo = L.generate(song(bpm, 730, 90), "normal")
    assert(tempo and math.abs(tempo - bpm) < 0.5, "the tempo is found: " .. tostring(tempo))
    assert(#made > 60, #made)
    local period, sum = 60000 / bpm, 0
    for i, move in ipairs(made) do
        local off = (move[1] - 730 + period / 2) % period - period / 2
        assert(math.abs(off) < 45, ("on the beat: %.0f ms off at %.0f (%d a minute)"):format(off, move[1], bpm))
        assert(i == 1 or move[1] - made[i - 1][1] >= 330)
        assert(i < 3 or not (move[2] == made[i - 1][2] and move[2] == made[i - 2][2]), "never three the same in a row")
    end
end
assert(#L.generate(song(128, 730, 60), "easy") < #L.generate(song(128, 730, 60), "normal"), "easy has fewer moves")
assert(#L.generate({}, "normal") == 0)
local silence = {}
for i = 1, 500 do silence[i] = {i * 33, 0, 0, 0} end
assert(#L.generate(silence, "hard") == 0)

-- scoring
local run = L.newRun("1000U,2000D,3000L,4000R", "normal")
assert(L.press(run, 1010, "U") == "perfect" and L.press(run, 2120, "D") == "good")
assert(L.percent(run) == 40 and run.combo == 2)
assert(L.press(run, 3000, "R") == "wrong" and run.combo == 0, "the wrong way misses the move")
assert(not L.finished(run) and L.pass(run, 4171) and L.finished(run), "the last one went by")
assert(L.percent(run) == 40 and run.best == 2)
run = L.newRun("1000U,2000D", "normal")
L.press(run, 990, "U")
for _ = 1, 3 do assert(L.press(run, 1500, "D") == "wrong") end
assert(L.percent(run) < 50, "hammering the keys costs points")
assert(L.press(L.newRun("1000U", "easy"), 1200, "U") == "good" and L.press(L.newRun("1000U", "hard"), 1200, "U") == "wrong")

-- who has to win
for players, needed in pairs({[1] = 1, [2] = 1, [3] = 2, [4] = 3}) do assert(L.winnersNeeded(players) == needed) end

-- the rival: near its skill, sometimes better and sometimes worse, never perfect
for _, skill in ipairs({20, 55, 80}) do
    local sum, low, high = 0, 100, 0
    for _ = 1, 400 do
        local letters, score = L.performance(120, skill)
        assert(#letters == 120 and score < 100 and score == L.rivalScore(letters, 120))
        sum, low, high = sum + score, math.min(low, score), math.max(high, score)
    end
    assert(math.abs(sum / 400 - skill) < 5, skill .. ": " .. sum / 400)
    assert(high - low > 8, "not the same every time")
end
for _ = 1, 200 do local _, score = L.performance(2, 95); assert(score < 100) end
assert(L.won(60, 60) and not L.won(59, 60) and L.won(70, 60, 70) and not L.won(70, 60, 71))
local seen = {}
for _, field in ipairs(D.inspector("lowrider")) do assert(not seen[field.key], "twice in the form: " .. field.key); seen[field.key] = true end

-- places
local base = {10, 20, 5, 0}
local opposite = L.spot({}, 0, base)
assert(opposite[1] == 10 and opposite[2] == 29 and opposite[4] == 180, "the rival faces the host")
assert(L.spot({spot0x = 1, spot0y = 2, spot0z = 3}, 0, base)[2] == 2)
assert(L.spot({}, 1, base)[1] == 10 and L.spot({}, 3, base)[1] == 18, "side by side")
local placed = L.spot({spot2x = 50, spot2y = 60, spot2z = 7, spot2rot = 90}, 2, base)
assert(placed[1] == 50 and placed[4] == 90)
placed = L.spot({spot2x = 50, spot2y = 60, spot2z = 7, spot2rot = 90}, 3, base)
assert(math.abs(placed[1] - 50) < 0.01 and math.abs(placed[2] - 64) < 0.01, "beside the player before")

-- what is still missing
local car = {model = 536}
assert(L.problem({}, nil) and L.problem({song = "x"}, {model = 481}))
assert(L.problem({song = ""}, car):find("song") and L.problem({song = "https://youtu.be/dQw4w9WgXcQ", chart = "1000U"}, car):find("YouTube"))
assert(L.problem({song = "https://x.y/z.mp3", chart = ""}, car):find("moves"))
assert(L.problem({song = "https://x.y/z.mp3", chart = "1000U"}, car) == nil)

-- server: four players, three have to win
local now, events, monitors, advanced, failed, occupants, handler = 0, {}, {}, 0, nil, {}, nil
function getTickCount() return now end
function isElement(e) return type(e) == "table" and not e.gone end
function isVehicleBlown() return false end
function getElementPosition(e) return e.x or 0, e.y or 0, e.z or 0 end
function getElementRotation(e) return 0, 0, e.rot or 0 end
function setElementPosition(e, x, y, z) e.x, e.y, e.z = x, y, z end
function setElementRotation(e, _, _, rot) e.rot = rot end
function getElementInterior() return 0 end
function getElementModel(e) return e.model end
function getVehicleOccupant(v, seat) return occupants[v] and occupants[v][seat] end
function getVehicleOccupants(v) return occupants[v] or {} end
function removePedFromVehicle(p) if p.car then occupants[p.car][p.seat] = nil end p.car = nil end
function isPedInVehicle(p) return p.car ~= nil end
function getPedOccupiedVehicle(p) return p.car end
function createVehicle(model, x, y, z, _, _, rot) return {model = model, x = x, y = y, z = z, rot = rot, upgrades = {}} end
function getVehicleUpgrades(v) return v.upgrades end
function addVehicleUpgrade(v, id) v.upgrades[#v.upgrades + 1] = id end
function getVehicleColor(v) return unpack(v.color or {1, 2, 3}) end
function setVehicleColor(v, ...) v.color = {...} end
function getVehiclePaintjob() return 1 end
function setVehiclePaintjob(v, id) v.paintjob = id end
function getVehiclePlateText() return "LOW" end
function setVehiclePlateText(v, text) v.plate = text end
function isElementFrozen(v) return v.frozen == true end
function setElementFrozen(v, on) v.frozen = on end
function createPed(model) return {model = model, ped = true} end
function warpPedIntoVehicle(p, v, seat) occupants[v] = {[seat] = p}; p.car = v end
for _, name in ipairs({"setVehicleDamageProof", "setElementVelocity", "setElementAngularVelocity", "fixVehicle", "setVehicleEngineState", "setElementInterior"}) do _G[name] = function() end end
function getPlayerName(p) return p.name end
function triggerClientEvent(to, name, _, ...) events[#events + 1] = {to = to, name = name, args = {...}} end
D.applyVehicleParts = function(v, row) v.parts = row end
DyomData = {set = function() end}
DyomPackages = {source = function(_, url) return "run:" .. url end}
DyomGame = {on = function(_, _, fn) handler = fn end}
local later = {}
DyomCore = {audience = function() return "all" end, after = function(_, _, fn) later[#later + 1] = fn end,
    advance = function() advanced = advanced + 1 end, fail = function(_, reason) failed = reason end,
    isCurrent = function() return true end, monitor = function(_, _, fn) monitors[#monitors + 1] = fn end,
    active = function(_, p) return not p.down end, activePlayers = function(s) return {unpack(s.players)} end,
    stopVehicleRoute = function() end, trackVehicle = function(s, v) s.made[#s.made + 1] = v; return v end,
    warpPlayer = function(_, p, v, seat)
        occupants[v] = occupants[v] or {}
        if occupants[v][seat] then return false end
        occupants[v][seat], p.car, p.seat = p, v, seat
        return true
    end}
dofile("server/server_lowrider.lua")
local objective = {type = "lowrider", target = 1, song = "song.mp3", chart = "1000U,2000D", lowScore = 60, rival = false, spot3x = 100, spot3y = 5, spot3z = 3, spot3rot = 180}
local function play(count, scores)
    events, monitors, later, advanced, failed, now = {}, {}, {}, 0, nil, 0
    local host = {name = "p1"}
    local lowrider = {model = 536, x = 10, y = 20, z = 5, rot = 0, upgrades = {1010}, color = {9, 8, 7}, frozen = true}
    local s = {m = {vehicles = {{model = 536, id = 1}}}, vehs = {lowrider}, players = {}, playerNumbers = {}, made = {}, player = host}
    for i = 1, count do
        s.players[i] = i == 1 and host or {name = "p" .. i}
        s.playerNumbers[s.players[i]] = i
    end
    -- the host already drives the car, the first guest is a passenger
    DyomCore.warpPlayer(s, host, lowrider, 0)
    if s.players[2] then DyomCore.warpPlayer(s, s.players[2], lowrider, 1) end
    DyomObjectiveKinds.lowrider(s, objective, host)
    assert(not failed, failed)
    local ticket
    for _, event in ipairs(events) do if event.name == "dyom:lowrider" then ticket = event.args[1].ticket end end
    source = resourceRoot
    for i, score in pairs(scores) do client = s.players[i]; handler(ticket, score, true) end
    monitors[1]()
    return s, ticket, lowrider
end
local s, ticket, lowrider = play(4, {})
assert(#s.made == 3 and advanced == 0 and #later == 0, "a copy for every guest, nobody is through yet")
for i, player in ipairs(s.players) do
    assert(player.car == (i == 1 and lowrider or s.made[i - 1]) and player.seat == 0, "each drives their own")
    local hydraulics
    for _, id in ipairs(player.car.upgrades) do hydraulics = hydraulics or id == 1087 end
    assert(hydraulics and player.car.frozen == false, "with hydraulics")
end
assert(s.made[1].model == 536 and s.made[1].upgrades[1] == 1010 and s.made[1].color[1] == 9 and s.made[1].plate == "LOW", "an exact copy")
assert(s.made[1].x == 14 and s.made[2].x == 100 and s.made[2].rot == 180, "on their spots")
local sent = 0
for _, event in ipairs(events) do if event.name == "dyom:lowrider" then sent = sent + 1; assert(event.args[1].song == "run:song.mp3") end end
assert(sent == 4)
client = {name = "stranger"}; handler(ticket, 100, true)
client = s.players[1]; handler(ticket, 0 / 0, true); handler(ticket, 500, false)
for _, player in ipairs(s.players) do client = player; handler(ticket, 80, true) end
client = s.players[1]; handler(ticket, 5, true)
monitors[1]()
assert(#later == 1 and advanced == 0, "the result shows first")
later[1]()
assert(advanced == 1 and not failed and s.players[2].car == nil and s.players[1].car == lowrider and lowrider.frozen, "guests step out, the host stays")
local function outcome(count, scores) play(count, scores); assert(#later == 1); later[1](); return advanced == 1 end
assert(outcome(1, {60}) and not outcome(1, {59}))
assert(outcome(2, {10, 90}) and not outcome(2, {10, 50}))
assert(outcome(3, {10, 90, 60}) and not outcome(3, {10, 20, 60}))
assert(outcome(4, {10, 90, 60, 70}) and not outcome(4, {10, 20, 60, 70}))
assert(failed:find("3 of 4"), failed)
s = play(3, {[1] = 90})
s.players[2].down, s.players[3].down = true, true
monitors[1]()
later[1]()
assert(advanced == 1, "players who left are not counted")
-- with a rival
objective.rival, objective.rivalSkill, objective.rivalGang, objective.rivalCar = true, 55, "vagos", "blade"
local performance = L.performance
L.performance = function(count) return ("P"):rep(count - 1) .. "M", 75 end
s = play(1, {70})
later[1]()
assert(failed and failed:find("rival made 75"), failed)
assert(#s.made == 2 and s.made[1].model == 536 and s.made[1].rot == 180 and s.made[2].model >= 108 and s.made[2].car == s.made[1], "a rival opposite")
play(1, {80}); later[1]()
assert(advanced == 1 and not failed)
for _, event in ipairs(events) do if event.name == "dyom:lowrider" then assert(event.args[1].rival == "PM" and event.args[1].rivalCar) end end
objective.rival, L.performance = false, performance
play(2, {[1] = 90})
assert(#later == 0)
now = 200000
monitors[1]()
assert(#later == 1, "a player whose game never answers does not stop the mission")

-- client: the clock follows the song, the keys score, the score goes to the server
local handlers, sentScores, sound = {}, {}, {kind = "sound", position = 0, paused = false}
function addEventHandler(name, _, fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end
function triggerServerEvent(_, _, ticket_, percent, done) sentScores[#sentScores + 1] = {ticket_, percent, done} end
function guiGetScreenSize() return 1280, 720 end
function getSoundLength() return 60 end
function getSoundPosition(x) return x.position end
function setSoundPosition(x, p) x.position = p end
function setSoundPaused(x, on) x.paused = on end
local controls, hops = {}, {}
function toggleControl(name, on) controls[name] = on end
function setPedControlState(_, name, on) hops[name] = on end
for _, name in ipairs({"playSoundFrontEnd", "outputChatBox", "cancelEvent"}) do _G[name] = function() end end
function isChatBoxInputActive() return false end
isMTAWindowActive = isChatBoxInputActive
function getElementVelocity() return 0, 0, 0 end
DyomAudio = {open = function() return {sound = sound} end, stop = function(h) if h then h.stopped = true end end, setVolume = function() end}
function getElementMatrix() return {{1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}} end
function isElementStreamedIn() return true end
local spins = 0
function setElementAngularVelocity() spins = spins + 1 end
function tocolor(r, g, b, a) return {r, g, b, a or 255} end
local drawn = {}
for _, name in ipairs({"dxDrawText", "dxDrawRectangle", "dxDrawImage", "dxDrawPrimitive"}) do
    _G[name] = function(...) drawn[#drawn + 1] = {name, ...} end
end
function svgCreate(w, h, art) return {svg = art} end
local held
DyomMusic = {hold = function(on) held = on end}
dofile("client/lowrider.lua")
local function frame(ms)
    now = now + ms
    if not sound.paused then sound.position = sound.position + ms / 1000 end
    for _, fn in ipairs(handlers.onClientPreRender) do fn() end
end
local function key(name) handlers.onClientKey[1](name, true) end
now = 0
handlers["dyom:lowrider"][1]({ticket = 5, chart = "1000U,2000D", song = "x", difficulty = "normal", target = 60, lead = 500, car = {},
    rival = "PM", rivalCar = {}, rivalPed = {}, rivalSpot = {0, 0, 0, 0}})
assert(controls.accelerate == false and held == true)
frame(10); assert(sound.paused, "the song waits for the countdown")
for _ = 1, 40 do frame(16) end
assert(not sound.paused)
while sound.position < 1.0 do frame(16) end
key("arrow_u")
assert(hops.special_control_up == true, "a hit makes the car hop")
for _ = 1, 20 do frame(16) end
assert(hops.special_control_up == false)
while sound.position < 2.0 do frame(16) end
key("s")
for _ = 1, 5 do frame(16) end
assert(spins == 1, "the rival's car hops for its hit, not for its miss")
for _, fn in ipairs(handlers.onClientRender) do fn() end
local texts = {}
for _, call in ipairs(drawn) do if call[1] == "dxDrawText" then texts[call[2]] = true end end
assert(texts["score 100%"] and texts["goal 60%"] and texts["rival 50%"] and texts["perfect!"])
if DUMP then DUMP(drawn) end
local last = sentScores[#sentScores]
assert(last[1] == 5 and last[2] == 100 and last[3] == true, "finished with everything hit")
handlers["dyom:objective"][1]()
assert(controls.accelerate == true and held == false and not DyomLowriderGame.active())
-- the song's position moves in steps; the clock does not
local clock
for i = 1, 200 do clock = DyomLowriderGame.follow(clock, math.floor(i * 16 / 50) * 50, 16) end
assert(math.abs(clock - 3200) < 60)
assert(DyomLowriderGame.follow(1000, 5000, 16) == 5000)
print("Lowrider: format, moves from a song, scoring, win rules, car spots, the objective and the player's game.")
