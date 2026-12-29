-- Lowrider challenge (Optional: Vehicles): hit the hydraulics in time with a song. Shared by the editor, the
-- server and the game: the moves ("chart"), the generator that makes them from the song, and the scoring.
--
-- A chart is a list of moves in the order of the song: "<milliseconds><U|D|L|R>" separated by commas.
DyomLowrider = {}
local L = DyomLowrider
local D = DyomOptions

L.MAX_MOVES = 600
L.HYDRAULICS = 1087
L.PLAYERS = 4
L.AHEAD = 9         -- metres between the host's car and the rival's
L.DIRECTIONS = {U = "up", D = "down", L = "left", R = "right"}
-- how far off (ms) still counts; perfect scores 100 %, good 60 %
L.WINDOWS = {easy = {110, 230}, normal = {85, 170}, hard = {60, 120}}
L.GOOD, L.WRONG = 0.6, 0.25
-- the generator's shortest pause between two moves (ms)
L.SPACING = {easy = 850, normal = 440, hard = 290}

-- the rival's people and cars
L.RIVALS = {ballas = {102, 103, 104}, vagos = {108, 109, 110}, aztecas = {114, 115, 116}, grove = {105, 106, 107}}
L.CARS = {blade = 536, savanna = 567, slamvan = 535, tornado = 576, voodoo = 412, remington = 534, broadway = 575}

-- 1 player: that player must win. 2: one of them. 3: two of them. 4: three of them.
function L.winnersNeeded(players)
    return math.max(1, players - 1)
end

-- a player's result: the score to beat, and at least as good as the rival (when there is one)
function L.won(score, target, rival)
    return score >= target and (not rival or score >= rival)
end

function L.decode(chart)
    if type(chart) ~= "string" then return nil end
    local moves, last = {}, -1
    if chart == "" then return moves end
    for part in (chart .. ","):gmatch("(.-),") do
        local ms, direction = part:match("^(%d+)([UDLR])$")
        ms = tonumber(ms)
        if not ms or ms <= last or ms > 3600000 or #moves >= L.MAX_MOVES then return nil end
        moves[#moves + 1], last = {ms, direction}, ms
    end
    return moves
end

function L.encode(moves)
    local parts = {}
    for i, move in ipairs(moves) do parts[i] = ("%d%s"):format(math.floor(move[1] + 0.5), move[2]) end
    return table.concat(parts, ",")
end

-- Moves recorded or generated: sorted, never two at once, not before the song has run for a moment.
function L.tidy(moves, spacing)
    table.sort(moves, function(a, b) return a[1] < b[1] end)
    local out = {}
    for _, move in ipairs(moves) do
        local ms = math.floor(move[1] + 0.5)
        if ms >= 500 and L.DIRECTIONS[move[2]] and #out < L.MAX_MOVES
            and (#out == 0 or ms - out[#out][1] >= (spacing or 120)) then out[#out + 1] = {ms, move[2]} end
    end
    return out
end

-------------------------------------------------------------------------------
-- Moves from the song
-------------------------------------------------------------------------------
-- samples: {{ms, bass, middle, treble}, ...} loudness of three ranges, about 30 times a second of the song
-- (client/lowrider_editor.lua listens to it). A beat is where the loudness jumps: the jumps give the tempo, the
-- moves are put on its grid where the song really has a beat, and the range that jumps most picks the direction.
local ORDER = {{"D", "U"}, {"L", "R"}, {"R", "U"}}

local function jumps(samples)
    local list = {}
    for i = 2, #samples do
        local a, b = samples[i - 1], samples[i]
        local rise = {math.max(0, b[2] - a[2]), math.max(0, b[3] - a[3]), math.max(0, b[4] - a[4])}
        list[#list + 1] = {b[1], rise[1] * 1.6 + rise[2] + rise[3] * 0.7, rise}
    end
    return list
end

local function peaks(list)
    local found, from, to, sum = {}, 1, 0, 0
    for i, jump in ipairs(list) do
        while to < #list and list[to + 1][1] <= jump[1] + 700 do to = to + 1; sum = sum + list[to][2] end
        while list[from][1] < jump[1] - 700 do sum = sum - list[from][2]; from = from + 1 end
        local mean = sum / math.max(1, to - from + 1)
        local before, after = list[i - 1], list[i + 1]
        if jump[2] > mean * 1.5 + 1e-6 and jump[2] >= (before and before[2] or 0) and jump[2] > (after and after[2] or 0) then
            local last = found[#found]
            if last and jump[1] - last[1] < 140 then
                if jump[2] > last[2] then found[#found] = jump end
            else found[#found + 1] = jump end
        end
    end
    return found
end

-- the beat's length and first moment that fit the peaks best, and which share of them it explains
local function tempo(found)
    if #found < 8 then return nil end
    local function fit(period)
        local x, y, weight = 0, 0, 0
        for _, peak in ipairs(found) do
            local angle = peak[1] / period * 2 * math.pi
            x, y, weight = x + math.cos(angle) * peak[2], y + math.sin(angle) * peak[2], weight + peak[2]
        end
        return math.sqrt(x * x + y * y) / math.max(1e-9, weight), (math.atan2(y, x) / (2 * math.pi) % 1) * period
    end
    local best, period, phase = 0, nil, nil
    -- 75 to 170 beats a minute; finer steps near the best one keep the grid in time over the whole song
    for candidate = 353, 800, 0.5 do
        local score, at = fit(candidate)
        if score > best then best, period, phase = score, candidate, at end
    end
    if not period then return nil end
    -- twice as long fits as well: the slower beat is the real one
    if period * 2 <= 802 then
        local slow, at, score = period * 2, nil, nil
        score, at = fit(slow)
        if score >= best * 0.9 then best, period, phase = score, slow, at end
    end
    local centre = period
    for step = -50, 50 do
        local score, at = fit(centre + step * 0.01)
        if score > best then best, period, phase = score, centre + step * 0.01, at end
    end
    local hit = 0
    for _, peak in ipairs(found) do
        local off = (peak[1] - phase) % (period / 2)
        if math.min(off, period / 2 - off) < 45 then hit = hit + 1 end
    end
    return period, phase, hit / #found
end

function L.generate(samples, difficulty)
    local spacing = L.SPACING[difficulty] or L.SPACING.normal
    local found = peaks(jumps(samples))
    local period, phase, share = tempo(found)
    local moves = {}
    local function add(ms, jump)
        local rise = jump[3]
        local range = 1
        for i = 2, 3 do if rise[i] * (i == 2 and 1.6 or 1.9) > rise[range] * (range == 1 and 1 or range == 2 and 1.6 or 1.9) then range = i end end
        local pair = ORDER[range]
        moves[#moves + 1] = {ms, pair[(math.floor(ms / 10) + #moves) % 2 + 1]}
    end
    local steady = period and share >= 0.55
    local last = -1e9
    for _, peak in ipairs(found) do
        local ms = peak[1]
        if steady then
            -- on the beat, or half way between two on hard
            local grid = difficulty == "hard" and period / 2 or period
            local nearest = phase + math.floor((ms - phase) / grid + 0.5) * grid
            ms = math.abs(nearest - ms) <= 90 and nearest or nil
        end
        if ms and ms >= 1500 and ms - last >= spacing - 20 then
            add(ms, peak)
            last = ms
        end
    end
    -- never the same direction more than twice in a row
    for i = 3, #moves do
        if moves[i][2] == moves[i - 1][2] and moves[i][2] == moves[i - 2][2] then
            moves[i][2] = ({U = "D", D = "L", L = "R", R = "U"})[moves[i][2]]
        end
    end
    return L.tidy(moves, spacing - 25), steady and 60000 / period or nil
end

-------------------------------------------------------------------------------
-- Scoring (one player's run through the chart)
-------------------------------------------------------------------------------
function L.newRun(chart, difficulty)
    return {moves = L.decode(chart) or {}, windows = L.WINDOWS[difficulty] or L.WINDOWS.normal, next = 1, points = 0,
        results = {}, combo = 0, best = 0}
end

function L.percent(run)
    if #run.moves == 0 then return 0 end
    return math.max(0, math.min(100, math.floor(run.points / #run.moves * 100 + 0.5)))
end

local function settle(run, index, result, points)
    run.results[index] = result
    run.points = math.max(0, run.points + points)
    run.combo = (result == "perfect" or result == "good") and run.combo + 1 or 0
    run.best = math.max(run.best, run.combo)
end

-- moves whose time is over: returns true when one was missed
function L.pass(run, now)
    local missed = false
    while run.moves[run.next] and (run.results[run.next] or now > run.moves[run.next][1] + run.windows[2]) do
        if not run.results[run.next] then settle(run, run.next, "miss", 0); missed = true end
        run.next = run.next + 1
    end
    return missed
end

-- a key was pressed: "perfect", "good", "wrong" (the wrong way, or nothing was due) and the move it hit
function L.press(run, now, direction)
    L.pass(run, now)
    local move = run.moves[run.next]
    local off = move and math.abs(now - move[1])
    if not move or off > run.windows[2] then
        run.points, run.combo = math.max(0, run.points - L.WRONG), 0
        return "wrong"
    end
    local index = run.next
    if move[2] ~= direction then settle(run, index, "miss", 0); L.pass(run, now); return "wrong", index end
    local result = off <= run.windows[1] and "perfect" or "good"
    settle(run, index, result, result == "perfect" and 1 or L.GOOD)
    L.pass(run, now)
    return result, index
end

-- How the rival plays this time: one letter for every move (P perfect, G good, M missed) and the score it makes.
-- skill is the score it makes on average; it has good and bad days, and is never perfect.
function L.performance(count, skill, random)
    random = random or math.random
    local day = math.max(5, math.min(95, skill + (random() + random() - 1) * 16)) / 100
    local letters, points = {}, 0
    for i = 1, count do
        -- it keeps near its score of the day: more careful when behind, sloppier when ahead
        local behind = day * i - points
        local chance = math.max(0.04, math.min(0.96, day + (behind - day) * 0.35))
        local roll = random()
        if roll < chance * 0.7 then letters[i], points = "P", points + 1
        elseif roll < chance * 0.7 + chance * 0.5 then letters[i], points = "G", points + L.GOOD
        else letters[i] = "M" end
    end
    if count > 0 and points >= count then
        local slip = random(count)
        letters[slip], points = "M", points - 1
    end
    return table.concat(letters), L.rivalScore(table.concat(letters), count)
end

-- the rival's score after its first moves
function L.rivalScore(performance, done)
    local points = 0
    for i = 1, math.min(done, #performance) do
        local letter = performance:sub(i, i)
        points = points + (letter == "P" and 1 or letter == "G" and L.GOOD or 0)
    end
    return #performance == 0 and 0 or math.floor(points / #performance * 100 + 0.5)
end

function L.finished(run) return run.next > #run.moves end

-------------------------------------------------------------------------------
-- The objective
-------------------------------------------------------------------------------
if D then
    D.types[#D.types + 1] = {"lowrider", "Lowrider challenge"}
    D.names.lowrider = "Lowrider challenge"
    D.vehicleTargets.lowrider = true
    local difficulty = {key = "lowDifficulty", label = "Difficulty", default = "normal", values = {"easy", "normal", "hard"}}
    difficulty.optionLabel = function(value) return (tostring(value):gsub("^%l", string.upper)) end
    local function choice(key, label, default, values, labels)
        return {key = key, label = label, default = default, values = values,
            optionLabel = function(value) return labels[value] or (tostring(value):gsub("^%l", string.upper)) end}
    end
    local list = {
        {key = "target", label = "Vehicle ID", default = 1, min = 1, max = 50},
        {key = "song", label = "Song (link or audio folder)", default = "", length = 400, filePicker = true},
        {key = "songVolume", label = "Song volume %", default = 80, min = 0, max = 100},
        difficulty,
        {key = "lowScore", label = "Score to beat (%)", default = 60, min = 10, max = 100},
        {key = "rival", label = "Rival opposite the host", default = true},
        {key = "rivalSkill", label = "Rival's skill (its usual score, %)", default = 55, min = 10, max = 95},
        choice("rivalGang", "Rival", "ballas", {"ballas", "vagos", "aztecas", "grove"},
            {ballas = "Ballas", vagos = "Vagos", aztecas = "Aztecas", grove = "Grove Street"}),
        choice("rivalCar", "Rival's car", "same", {"same", "blade", "savanna", "slamvan", "tornado", "voodoo", "remington", "broadway"},
            {same = "Same as the players'"}),
        {key = "chart", label = "Moves", default = "", length = 9000, hidden = true},
    }
    -- where each player's car stands; 0, 0, 0 = beside the player before (the first: where the car is)
    -- 0 is the rival: opposite the host
    for i = 0, L.PLAYERS do
        for _, axis in ipairs({"x", "y", "z", "rot"}) do
            list[#list + 1] = {key = "spot" .. i .. axis, label = (i == 0 and "Rival" or "Player " .. i) .. " spot " .. axis:upper(), default = 0,
                min = axis == "rot" and 0 or -8000, max = axis == "rot" and 360 or 8000, float = true, hidden = true}
        end
    end
    -- (the form, D.inspector, is made from the same list)
    local original = D.objective
    function D.objective(kind)
        local fields = original(kind)
        if kind == "lowrider" then for _, field in ipairs(list) do fields[#fields + 1] = field end end
        return fields
    end
end

function L.isCar(model) return getVehicleType(model) == "Automobile" end

-- why the objective cannot be played yet, or nil
function L.problem(o, car)
    if not car or not L.isCar(car.model) then return "Choose a car: only cars have hydraulics." end
    if (o.song or "") == "" then return "Choose a song (Song button)." end
    if D.youtubeId(o.song) then return "A YouTube link cannot be used for the song. Use an audio file or a direct link." end
    local moves = L.decode(o.chart)
    if not moves then return "The moves are damaged. Create them again." end
    if #moves == 0 then return "Create the moves: Generate from song, or Record moves." end
end

-- the place of a player's car: {x, y, z, rot}; base = where the mission's car stands
function L.spot(o, player, base)
    local function own(i)
        local x, y, z = o["spot" .. i .. "x"] or 0, o["spot" .. i .. "y"] or 0, o["spot" .. i .. "z"] or 0
        if x ~= 0 or y ~= 0 or z ~= 0 then return {x, y, z + 0.9, o["spot" .. i .. "rot"] or 0} end
    end
    local place = own(1) or base
    if player == 0 then
        local r = math.rad(place[4])
        return own(0) or {place[1] - math.sin(r) * L.AHEAD, place[2] + math.cos(r) * L.AHEAD, place[3], (place[4] + 180) % 360}
    end
    for i = 2, player do
        local r = math.rad(place[4])
        place = own(i) or {place[1] + math.cos(r) * 4, place[2] + math.sin(r) * 4, place[3], place[4]}
    end
    return place
end
