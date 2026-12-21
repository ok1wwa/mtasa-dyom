-- Race objective on screen (server/server_race.lua): the countdown, then the place, lap and checkpoint count at
-- the right, like the races in GTA San Andreas.
DyomRace = {}
local race
local sw, sh = guiGetScreenSize()

for _, name in ipairs({"dyom:race", "dyom:raceCheckpoint", "dyom:objective", "dyom:ended", "dyom:banner"}) do addEvent(name, true) end

local function ordinal(n)
    local tens, last = n % 100, n % 10
    if tens >= 11 and tens <= 13 then return n .. "th" end
    return n .. (last == 1 and "st" or last == 2 and "nd" or last == 3 and "rd" or "th")
end
DyomRace.ordinal = ordinal

addEventHandler("dyom:race", resourceRoot, function(state)
    if type(state) ~= "table" then return end
    local countdownEnds = race and race.idx == state.idx and race.countdownEnds
    race = state
    if state.countdown and state.countdown > 0 then
        countdownEnds = getTickCount() + state.countdown * 1000
        race.beeped = nil
    end
    race.countdownEnds = countdownEnds
end)

addEventHandler("dyom:raceCheckpoint", resourceRoot, function() playSoundFrontEnd(43) end)

addEventHandler("dyom:objective", resourceRoot, function(_, _, idx)
    if race and race.idx ~= idx then race = nil end
end)
for _, name in ipairs({"dyom:ended", "dyom:banner"}) do
    addEventHandler(name, resourceRoot, function() race = nil end)
end

local function shadowText(text, x, y, right, bottom, color, scale, alignX, alignY)
    dxDrawText(text, x + 2, y + 2, right + 2, bottom + 2, tocolor(0, 0, 0, 220), scale, "pricedown", alignX, alignY)
    dxDrawText(text, x, y, right, bottom, color, scale, "pricedown", alignX, alignY)
end

addEventHandler("onClientRender", root, function()
    if not race or dyomCutsceneActive then return end
    local scale = sh / 720
    local now = getTickCount()
    if race.countdownEnds then
        local left = race.countdownEnds - now
        if left > -900 then
            local second = math.ceil(left / 1000)
            if race.beeped ~= second then
                race.beeped = second
                playSoundFrontEnd(second > 0 and 44 or 45)
            end
            local text = second > 0 and tostring(second) or "GO!"
            shadowText(text, 0, 0, sw, sh * 0.8, second > 0 and tocolor(240, 200, 60, 255) or tocolor(90, 210, 90, 255),
                3.2 * scale, "center", "center")
        else
            race.countdownEnds = nil
        end
    end
    local right, y = sw - 30 * scale, sh * 0.3
    local white, gold = tocolor(225, 225, 225, 255), tocolor(240, 200, 60, 255)
    shadowText(("%s / %d"):format(ordinal(race.place), race.racers), 0, y, right, y + 50 * scale, gold, 1.5 * scale, "right", "top")
    y = y + 48 * scale
    if race.laps > 1 then
        shadowText(("LAP %d / %d"):format(race.lap, race.laps), 0, y, right, y + 40 * scale, white, 1.05 * scale, "right", "top")
        y = y + 34 * scale
    end
    shadowText(("CHECKPOINT %d / %d"):format(math.min(race.total, race.passed + 1), race.total), 0, y, right, y + 40 * scale,
        white, 0.85 * scale, "right", "top")
end)
