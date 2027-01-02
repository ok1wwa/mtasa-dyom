-- F9 help: a list of topics on the left and the chosen one on the right, each feature in a sentence or two. It opens on the first
-- menu after signing in (gamemode/client.lua calls DyomHelp.entered) unless "Don’t show this on startup" is
-- ticked; F9 or /dyomhelp opens it any time. The objective topics are built from the editor's own objective list
-- and descriptions (client/editor.lua, client/editor_workflow.lua), so new objectives show up by themselves.
DyomHelp = {}
local H = DyomHelp
local D = DyomOptions
local W = DyomEditorWorkflow

H.DISCORD = "discord.gg/HWQC9KeG9D"
H.KEY = "f9"
local preferencePath = "@dyom-interface.xml"   -- the editor's private settings file (client/editor.lua)

local function getPreference(name)
    if not fileExists(preferencePath) then return nil end
    local file = xmlLoadFile(preferencePath, true)
    if not file then return nil end
    local value = xmlNodeGetAttribute(file, name)
    xmlUnloadFile(file)
    return value
end
local function savePreference(name, value)
    local file = (fileExists(preferencePath) and xmlLoadFile(preferencePath)) or xmlCreateFile(preferencePath, "interface")
    if not file then return false end
    local saved = xmlNodeSetAttribute(file, name, value) and xmlSaveFile(file)
    xmlUnloadFile(file)
    return saved
end
function H.hiddenAtStart() return getPreference("hideHelp") == "true" end
function H.setHiddenAtStart(hidden) return savePreference("hideHelp", hidden and "true" or "false") end

-- at most two sentences of a description
function H.brief(text)
    text = tostring(text or "")
    local count, from = 0, 1
    while true do
        local stop = text:find("[%.%!%?] ", from)
        if not stop then return text end
        count = count + 1
        if count == 2 then return text:sub(1, stop) end
        from = stop + 2
    end
end

local function keyName(key) return tostring(key or "?"):upper() end
local function shortcuts()
    return dyomEditorShortcuts and dyomEditorShortcuts() or {}
end
-- the help key, unless one of the editor shortcuts was moved onto it
function H.keyFree()
    for _, key in pairs(shortcuts()) do
        if key == H.KEY then return false end
    end
    return true
end

-------------------------------------------------------------------------------
-- Text
-------------------------------------------------------------------------------
-- Pages are plain text: "# Heading", "- Name: description" (shown as a table) and paragraphs.
local function lines(list) return table.concat(list, "\n") end
local function item(title, text) return "- " .. title .. ": " .. text end

local function welcome()
    return lines({
        "# Welcome to MTA DYOM",
        "MTA DYOM brings Design Your Own Mission to Multi Theft Auto. Build your own missions in the editor, "
            .. "play them alone or in co-op with friends, and play classic DYOM missions from San Andreas.",
        "",
        "Choose a topic on the left. Press "
            .. (H.keyFree() and keyName(H.KEY) or "/dyomhelp") .. " any time to open this window again.",
        "",
        "# Play missions",
        item("My missions", "saved drafts are private until you choose Publish. You can add up to three genres, "
            .. "change the tags or unpublish a mission later."),
        item("Reviews", "select a mission and turn the mouse wheel over its panel. Below the buttons are your own rating and the reviews of others."),
        item("Co-op lobby", "open Play missions and select the Co-op lobby tab to invite players. In classic style, choose Co-op."),
        item("CJ appearance", "use Settings to change the clothes and build of your character in the editor."),
        "",
        "# Community",
        item("Discord", H.DISCORD .. "  (news, help with the editor, shared missions and test sessions)"),
        "",
        "# Reporting a bug",
        item("Where", "the bug report channel on our Discord."),
        item("What happened", "what you did, what you expected and what you saw instead."),
        item("Mission", "its name or DYOM link and the objective number. Attach the mission file if you can."),
        item("Solo or co-op", "tell us how you played it."),
        item("Picture", "a screenshot or a short video helps a lot."),
    })
end

local function keysText()
    local k = shortcuts()
    return lines({
        "# Keys",
        item(keyName(k.menuKey or "u"), "open or close the editor menu."),
        item(keyName(k.homeKey or "f1"), "go back to the main menu."),
        item(keyName(k.toolsKey or "f2"), "open the tools panel."),
        item(keyName(k.testKey or "f3"), "test the mission from the editor."),
        item(keyName(k.exitKey or "f4"), "leave a mission you are testing or playing (/dyomexitkey changes the key)."),
        item(keyName(k.passKey or "f6"), "hold it to pass an objective that is stuck, such as an enemy inside a wall. The run then pays no reward."),
        item("2", "fly on or off in the editor."),
        item(H.keyFree() and keyName(H.KEY) or "/dyomhelp", "this help."),
    })
end

local function editorText()
    return lines({
        "# Building a mission",
        item("Objectives", "the mission runs them in order from the top. Each one has its own settings in the editor."),
        item("Placing in the classic style", "arrow keys move, Q / E rotate, Page Up / Down change the height, Space confirms "
            .. "and F goes back. Hold Shift for faster steps, Alt for exact ones."),
        item("Animations in the classic style", "the animation under the cursor plays on the actor. If you cannot see him, "
            .. "a double beside you shows it."),
        item("Placing", "place with the left mouse button and rotate with the mouse wheel. The right mouse button "
            .. "returns to the editor."),
        item("Several in a row", "hold Shift while placing a checkpoint or a delivery point to place the next one "
            .. "straight away."),
        item("Spawn and hide", "new actors, vehicles, pick-ups and objects appear at the objective you placed last. "
            .. "Change Spawn at objective (0 = mission start) and Hide after objective to set when they come and go."),
        item("Point and edit", "with the mouse on, click an actor, vehicle, pick-up or object in the world to open its settings; "
            .. "Ctrl + click selects several. With the menu closed, look at it and press E."),
        item("Edit several", "select rows with Ctrl or Shift, then right-click > Edit selected. "
            .. "Only the settings you fill in change, in all of them at once."),
        item("Assign elements", "select an objective to change the spawn stage of several elements at once."),
        item("The editor's world", "you see the other players who are designing, but not what they build. Settings > "
            .. "Solo session (or /dyomworld) gives you a world of your own."),
        item("Design together", "invite a player in the Co-op lobby and click Design together. "
            .. "Whoever opens a page works on it, and the other one uses the rest."),
        item("Invite from the editor", "use Developer Tools or /dyomdesign followed by a player’s name. "
            .. "If they accept during a test, shared editing starts when the test ends."),
        item("Player sequence", "Player tab: animations, walks and jumps for the player, each played at the "
            .. "objective you choose for it."),
        item("Sounds and timing", "an objective's sound plays to its end (a looping one stops with its objective). "
            .. "Dialogue, cutscene and animation lengths take fractions of a second, such as 2.35."),
        item("Cutscenes", "Slow motion plays a shot slower. Copy last frame starts a shot where the previous cutscene "
            .. "ended, with its field of view and other camera settings."),
        item("Freecam", "look around and draw routes with the free camera. Enter or Backspace closes it."),
        item("Testing", "a test plays the mission from the start; leaving it brings you back to the editor."),
    })
end

local function filesText()
    return lines({
        "# Mission files",
        item("Folders", "each mission has a folder for skins, vehicles, weapons, pictures, sounds and animations. "
            .. "Mission files in the editor shows where it is and checks what is in it."),
        item("Files from links", "Mission files: paste Google Drive links (up to 2 MB per file) to skins, vehicles, weapons, pictures, sounds and "
            .. "animations. The server puts each file in the mission's folder and everyone gets it before the mission begins."),
        item("Own animations", "an .ifp file in the mission's animations folder, or added from a link, becomes a block of "
            .. "its own in the animation browser, for actors and the player."),
    })
end

local function entityText(kind)
    if kind == "actors" then
        return {
            item("Group", "enemies attack the players and their friends; friends and followers fight on the players' "
                .. "side; neutral actors keep out of it."),
            item("Behaviour", "Legacy plays like the original DYOM; Guard holds a post, Assault attacks, Patrol walks "
                .. "waypoints, and Ally Hold / Ally Follow are for friends."),
            item("Combat", "Enhanced combat uses cover, bursts and combat styles; Classic keeps the original DYOM fight."),
            item("Patrol and routes", "walkers hop over low obstacles and walk round walls and parked cars."),
            item("Vehicles", "put an actor in a seat to drive or ride, choose its driver AI, or glue it to a vehicle "
                .. "at an offset."),
            item("Waypoints", "hold Shift while placing one to put it between the two points it is closest to."),
            item("Action queue", "a sequence of steps (walk, animation, get in a car, change group) that starts at "
                .. "a chosen objective."),
            item("Survival", "Must survive fails the mission when the actor dies; Protect through objective keeps it "
                .. "alive until then."),
            item("Melee", "Difficulty Hard makes an actor attack without pause with special moves, block most hits and "
                .. "shove people so they stumble. Choose its fighting style and the melee damage in percent."),
            item("Dialogue box", "optional: a line above the actor's head that shows when a player is close. It can disappear for "
                .. "good after an objective you choose."),
            item("Extras", "accuracy, headshot rule, weapon skill, random skin or weapon, and a pick-up it drops on death."),
        }
    elseif kind == "vehicles" then
        return {
            item("Car settings", "locked, invulnerable, bulletproof or explosion-proof, starting integrity, colours, "
                .. "paintjob and rims."),
            item("Trunk", "a vehicle can carry weapons and items in its trunk for the player to take."),
            item("Drive to position", "drive the selected vehicle to its starting point. Press Enter to place it or Backspace to cancel."),
            item("Recorded routes", "record a route by driving it (carrec), then seat an actor as driver for playback. "
                .. "The route stops if the driver dies or leaves."),
            item("Vehicle sequence", "gives a vehicle more routes and stops, one after another or from a chosen objective. "
                .. "Each route begins where the one before it ends, and the car needs an actor at the wheel."),
            item("Robotic routes", "drawn waypoints a car drives along on the ground; it tilts with slopes and waits "
                .. "or passes beside traffic in its way."),
            item("Drawing a route", "T over a line adds a point between its two points, and each point shows its height and travel time. "
                .. "Red lines warn that the car would go through a wall."),
            item("Chasers and escorts", "drivers can attack or follow the player; they flip back or rejoin behind "
                .. "the player when they crash out of sight."),
            item("Damage", "burst tyres slow a route car down and a burning wreck stops."),
            item("Trains", "a train runs on either track at a set speed or follows a recorded ride; carriages follow "
                .. "the engine they are attached to."),
        }
    elseif kind == "objects" then
        return {
            item("Pick-ups", "weapons, health, armour, bribes, the jetpack or any object. Weapons are taken with TAB "
                .. "so a fight does not swap your gun."),
            item("Respawn", "a pick-up can come back after a set number of seconds."),
            item("Objects", "any GTA object, from the lists or by its model ID, with collisions, frozen or loose. "
                .. "Breakable objects can have a health bar."),
            item("Moving objects", "gates, doors and lifts open while a player is near; route objects move along "
                .. "their points."),
            item("Effects and sounds", "fire, smoke, explosions and other effects, and sounds that play at a spot."),
            item("Security cameras", "cameras that watch an area and spot the player."),
        }
    end
    return {}
end

local policeIntro = {
    item("Stars", "crimes raise the wanted level: shooting, hitting or killing police, explosions and killing people. "
        .. "Killing mission actors counts only a little."),
    item("Losing them", "stay out of the police's sight until the stars run out, take a bribe or use a Pay 'n' Spray."),
    item("Police", "cars chase and ram you, officers on foot pull you out of a car that stands still (up to 4 stars), "
        .. "and the helicopter from 3 stars shoots at you above 3 stars."),
    item("Riot mode", "Settings > World: people on the street fight each other and the players, and drivers speed and "
            .. "ignore red lights. The Riot mode objective turns it on or off during the mission."),
}

local playingText = {
    item("Missions", "pick a mission from the main menu: your own, other players' or the library."),
    item("Publishing", "a mission needs a description, at least one tag and one run by its author to the end. "
        .. "Skipped objectives do not count."),
    item("Classic DYOM", "missions made with the original DYOM for San Andreas (.dat files) play here too."),
    item("Cutscenes", "tap Space to skip one shot or hold it for one second to skip consecutive shots. "
        .. "Only the host can skip in co-op, including in DYOM Legacy."),
    item("Co-op missions", "Player > Co-op players gives players 2 to 4 a starting point and a skin of their own. "
        .. "Teleport player has the same choice."),
    item("Co-op", "the host starts a mission for the whole lobby; partners join and play the same objectives."),
    item("Lowrider challenge", "hit the arrows in the ring with the arrow keys or W A S D. Beat the goal and the rival; "
        .. "in co-op 1 of 2, 2 of 3 or 3 of 4 players have to."),
    item("Objective counter", "Settings can show which objective you are on (3/12) above the objective text."),
    item("Retry", "after a failure you can try again, from the last respawn point if the mission has one."),
    item("Replays", "finished attempts are saved and can be watched again from the menu."),
}

-- objective tab -> the editor's category labels shown on it
local OBJECTIVE_TABS = {
    {id = "events", title = "Events", labels = {Events = true}},
    {id = "player", title = "Player", labels = {Player = true}},
    {id = "actors", title = "Actors", labels = {Actors = true}},
    {id = "vehicles", title = "Vehicles", labels = {Vehicles = true}},
    {id = "objects", title = "Pick-ups & objects", labels = {Objects = true}},
    {id = "police", title = "Police & traffic", labels = {Police = true, Traffic = true}},
}

local function objectiveLines(labels)
    local out = {}
    local several = next(labels, next(labels)) ~= nil      -- a page about two kinds of things names them
    local descriptions = W and W.objectiveDescriptions or {}
    for _, category in ipairs(DyomObjectiveCategories or {}) do
        if labels[category.label] then
            local kinds = {}
            -- "Placed pick-up" and the old timeout only come from older missions
            for kind in pairs(category.types or {}) do
                if kind ~= "collect" and kind ~= "wait" then kinds[#kinds + 1] = kind end
            end
            table.sort(kinds, function(a, b) return (D.names[a] or a) < (D.names[b] or b) end)
            if #kinds > 0 then
                out[#out + 1] = "# " .. (category.section or "") .. " objectives"
                    .. (several and ": " .. (category.shortName or category.label) or "")
                for _, kind in ipairs(kinds) do
                    local text = descriptions[kind]
                    out[#out + 1] = item(D.names[kind] or kind, text and H.brief(text) or "")
                end
                out[#out + 1] = ""
            end
        end
    end
    return out
end

-- every page as {id=, title=, text=, group=}; group is a caption above it in the list
function H.pages()
    local pages = {
        {id = "welcome", title = "Welcome", text = welcome(), group = "Start"},
        {id = "playing", title = "Playing", text = lines({"# Playing missions", lines(playingText)})},
        {id = "keys", title = "Keys", text = keysText(), group = "Editor"},
        {id = "editor", title = "Building a mission", text = editorText()},
        {id = "files", title = "Mission files", text = filesText()},
    }
    for i, tab in ipairs(OBJECTIVE_TABS) do
        local out = {}
        local features = tab.id == "police" and policeIntro or entityText(tab.id)
        if #features > 0 then
            out[#out + 1] = tab.id == "police" and "# Wanted level and traffic" or "# " .. tab.title
            for _, line in ipairs(features) do out[#out + 1] = line end
        end
        for _, line in ipairs(objectiveLines(tab.labels)) do out[#out + 1] = line end
        pages[#pages + 1] = {id = tab.id, title = tab.title, text = lines(out), group = i == 1 and "Features and objectives" or nil}
    end
    return pages
end

-- a page's text as a list of {heading=}, {name=, text=} and {text=}
function H.blocks(text)
    local blocks = {}
    for line in text:gmatch("[^\n]+") do
        local heading = line:match("^# (.+)$")
        local name, about = line:match("^%- (.-): (.*)$")
        if heading then blocks[#blocks + 1] = {heading = heading}
        elseif name then blocks[#blocks + 1] = {name = name, text = about:find("^%S+/") and about or (about:gsub("^%l", string.upper))}
        else blocks[#blocks + 1] = {text = line} end
    end
    return blocks
end

-- text cut into lines that fit width; measure(text) gives a text's width
function H.wrap(text, width, measure)
    local out, line = {}, ""
    for word in text:gmatch("%S+") do
        local longer = line == "" and word or line .. " " .. word
        if line ~= "" and measure(longer) > width then
            out[#out + 1] = line
            line = word
        else line = longer end
    end
    out[#out + 1] = line
    return out
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
local ui
local cursorBefore = false
local INK, SOFT, NAME, HEAD, CAPTION = {226, 231, 243}, {196, 204, 222}, {150, 186, 255}, {255, 255, 255}, {128, 141, 170}
local ROW, ROW_ALT, SIDE, SIDE_HOVER, SIDE_ON = "FF1F2536", "FF242B3F", "FF141824", "FF2C3650", "FF3655CF"
local fonts

local function paint(image, colour)
    guiSetProperty(image, "ImageColours", ("tl:%s tr:%s bl:%s br:%s"):format(colour, colour, colour, colour))
end
local function box(x, y, w, h, colour, parent)
    local image = guiCreateStaticImage(x, y, w, h, "client/ui/panel.png", false, parent)
    paint(image, colour)
    guiSetEnabled(image, false)
    return image
end

-- bigger, clearer letters than MTA's own GUI font; they follow the screen and the editor's text size setting
local function loadFonts(sh)
    local size = math.max(0.82, math.min(1.6, sh / 1080)) * math.max(0.9, math.min(1.25, DyomTextScale or 1))
    if fonts and fonts.size == size then return fonts end
    local function font(file, points, instead)
        return guiCreateFont and guiCreateFont("client/ui/" .. file, math.floor(points * size + 0.5)) or instead
    end
    for _, old in pairs(fonts or {}) do if isElement(old) then destroyElement(old) end end
    fonts = {size = size, body = font("Poppins-Regular.ttf", 12, "clear-normal"), name = font("Poppins-Bold.ttf", 12, "default-bold-small"),
        head = font("Poppins-Bold.ttf", 17, "default-bold-small"), caption = font("Poppins-Bold.ttf", 9, "default-bold-small")}
    return fonts
end

local function text(x, y, w, h, words, font, colour, parent, align)
    local label = guiCreateLabel(x, y, w, h, words, false, parent)
    guiSetFont(label, font)
    guiLabelSetColor(label, colour[1], colour[2], colour[3])
    guiLabelSetHorizontalAlign(label, align or "left", false)
    guiLabelSetVerticalAlign(label, "center")
    guiSetEnabled(label, false)
    return label
end

-- a flat button; returns it with a function that sets whether it is the chosen one
local function flatButton(x, y, w, h, words, font, parent, align, colour, onClick)
    local back = box(x, y, w, h, colour, parent)
    local inset = align == "left" and 14 or 0
    local label = text(x + inset, y, w - inset, h, words, font, INK, parent, align)
    local button = guiCreateButton(x, y, w, h, "", false, parent)
    guiSetAlpha(button, 0)
    local on, over = false, false
    local function refresh() paint(back, on and SIDE_ON or over and SIDE_HOVER or colour) end
    addEventHandler("onClientMouseEnter", button, function() over = true; refresh() end, false)
    addEventHandler("onClientMouseLeave", button, function() over = false; refresh() end, false)
    addEventHandler("onClientGUIClick", button, function(key, state)
        if key ~= nil and (key ~= "left" or state and state ~= "up") then return end
        onClick()
    end, false)
    return button, function(chosen)
        on = chosen
        refresh()
        guiLabelSetColor(label, unpack(chosen and HEAD or INK))
    end
end

function H.isOpen() return ui ~= nil and isElement(ui.window) and guiGetVisible(ui.window) end

function H.close()
    if not ui then return end
    if isElement(ui.window) then destroyElement(ui.window) end
    ui = nil
    if not cursorBefore then showCursor(false) end
end

-- the width of a text in a font, from a hidden label
local function measurer(font)
    local ruler = guiCreateLabel(0, 0, 10, 10, "", false, ui.window)
    guiSetFont(ruler, font)
    guiSetVisible(ruler, false)
    return function(words)
        guiSetText(ruler, words)
        return guiLabelGetTextExtent(ruler) or #words * 7
    end, math.ceil((guiLabelGetFontHeight(ruler) or 15) * 1.02), ruler
end

function H.show(id)
    if not H.isOpen() then return end
    local page
    for _, candidate in ipairs(ui.pages) do
        if candidate.id == id then page = candidate end
        ui.choose[candidate.id](candidate.id == id)
    end
    if not page then return end
    if isElement(ui.pane) then destroyElement(ui.pane) end
    local x, y, w, h = unpack(ui.area)
    -- (a new pane for every page: a pane keeps the height of what it has held)
    ui.pane = guiCreateScrollPane(x, y, w, h, false, ui.window)
    ui.page, ui.offset, ui.target = id, 0, nil
    local pane, f = ui.pane, fonts
    local bodyWidth, line, bodyRuler = measurer(f.body)
    local nameWidth, nameLine, nameRuler = measurer(f.name)
    local width = w - 26                    -- room for the scroll bar
    local pad = math.floor(9 * f.size + 0.5)
    local column = math.floor(width * 0.27)
    local top, odd = 0, false
    for _, block in ipairs(H.blocks(page.text)) do
        if block.heading then
            local height = math.floor(38 * f.size)
            if top > 0 then top = top + math.floor(16 * f.size) end
            text(2, top, width - 4, height, block.heading, f.head, HEAD, pane)
            box(2, top + height, width - 4, 2, "FF5176FF", pane)
            top, odd = top + height + math.floor(8 * f.size), false
        elseif block.name then
            local names = H.wrap(block.name, column - 2 * pad, nameWidth)
            local about = H.wrap(block.text, width - column - 2 * pad, bodyWidth)
            local height = math.max(#names * nameLine, #about * line) + 2 * pad
            box(0, top, width, height, odd and ROW_ALT or ROW, pane)
            -- name and description start on the same line
            for i, words in ipairs(names) do text(pad, top + pad + (i - 1) * nameLine, column - pad, nameLine, words, f.name, NAME, pane) end
            for i, words in ipairs(about) do text(column + pad, top + pad + (i - 1) * line, width - column - pad, line, words, f.body, INK, pane) end
            top, odd = top + height + 2, not odd
        else
            for _, words in ipairs(H.wrap(block.text, width - 8, bodyWidth)) do
                text(2, top, width - 4, line, words, f.body, SOFT, pane)
                top = top + line
            end
            top = top + math.floor(10 * f.size)
        end
    end
    destroyElement(bodyRuler)
    destroyElement(nameRuler)
    ui.range = math.max(0, top - h)
    guiScrollPaneSetScrollBars(pane, false, ui.range > 0)
    guiScrollPaneSetVerticalScrollPosition(pane, 0)
end

function H.open(tabId)
    if H.isOpen() then H.close() end
    local sw, sh = guiGetScreenSize()
    local f = loadFonts(sh)
    local w, h = math.floor(math.min(1140 * f.size, sw - 40)), math.floor(math.min(790 * f.size, sh - 40))
    local window = guiCreateWindow((sw - w) / 2, (sh - h) / 2, w, h, "MTA DYOM help", false)
    if DyomLayout and DyomLayout.styleWindow then DyomLayout.styleWindow(window) else guiWindowSetSizable(window, false) end
    local side, footer = math.floor(230 * f.size), math.floor(52 * f.size)
    ui = {window = window, pages = H.pages(), choose = {}, tabs = {}, offset = 0, range = 0}
    ui.area = {side + 22, 36, w - side - 32, h - 36 - footer - 6}
    box(4, 23, side, h - 27 - footer, SIDE, window)

    -- the list gets tighter on a small screen
    local captions = 0
    for _, page in ipairs(ui.pages) do if page.group then captions = captions + 1 end end
    local step = math.min(34 * f.size, (h - footer - 40) / (#ui.pages + captions * 0.85))
    local y = 30
    for _, page in ipairs(ui.pages) do
        if page.group then
            text(18, y + step * 0.15, side - 20, step * 0.7, page.group:upper(), f.caption, CAPTION, window)
            y = y + step * 0.85
        end
        ui.tabs[page.id], ui.choose[page.id] = flatButton(10, y, side - 12, step - 3, page.title, f.body, window, "left", SIDE, function() H.show(page.id) end)
        y = y + step
    end

    local row, height = h - footer + 6 * f.size, math.floor(34 * f.size)
    local check = guiCreateCheckBox(18, row, w * 0.4, height, "Don’t show this on startup", H.hiddenAtStart(), false, window)
    guiSetFont(check, f.body)
    addEventHandler("onClientGUIClick", check, function()
        H.setHiddenAtStart(guiCheckBoxGetSelected(check))
    end, false)
    local closeWidth, copyWidth = math.floor(120 * f.size), math.floor(200 * f.size)
    ui.copy = flatButton(w - closeWidth - copyWidth - 24, row, copyWidth, height, "Copy Discord link", f.name, window, "center", "FF2A3348", function()
        if setClipboard("https://" .. H.DISCORD) then outputChatBox("Discord link copied: " .. H.DISCORD, 120, 200, 255) end
    end)
    ui.closeButton = flatButton(w - closeWidth - 14, row, closeWidth, height, "Close", f.name, window, "center", "FF3655CF", function() H.close() end)
    ui.checkbox = check
    cursorBefore = isCursorShowing()
    showCursor(true)
    H.show(tabId and ui.choose[tabId] and tabId or "welcome")
    guiBringToFront(window)
    return window
end

-- The wheel glides three lines at a time. GTA's GUI may move the pane for the same turn: the offset kept here wins.
function H.scroll(direction)
    if ui.range <= 0 then return end
    ui.target = math.max(0, math.min(ui.range, (ui.target or ui.offset) + direction * 90 * fonts.size))
end
addEventHandler("onClientPreRender", root, function(elapsed)
    if not H.isOpen() or not isElement(ui.pane) or ui.range <= 0 then return end
    if not ui.target then
        ui.offset = (guiScrollPaneGetVerticalScrollPosition(ui.pane) or 0) * ui.range / 100
        return
    end
    local left = ui.target - ui.offset
    if math.abs(left) < 1.5 then ui.offset = ui.target else ui.offset = ui.offset + left * math.min(1, (elapsed or 16) / 70) end
    guiScrollPaneSetVerticalScrollPosition(ui.pane, ui.offset / ui.range * 100)
    if ui.offset == ui.target then ui.target = nil end
end)

function H.toggle(tabId)
    if H.isOpen() then H.close() else H.open(tabId) end
end

-- the first menu after signing in
function H.entered()
    if H.hiddenAtStart() then return end
    setTimer(function() if not H.isOpen() then H.open("welcome") end end, 400, 1)
end

bindKey(H.KEY, "down", function()
    if not H.keyFree() or isMTAWindowActive() or isChatBoxInputActive() or (guiGetInputEnabled() and not H.isOpen())
        or (dyomInputUses and dyomInputUses(H.KEY)) then return end
    H.toggle()
end)
addCommandHandler("dyomhelp", function() H.toggle() end)
-- Escape closes the help instead of opening the MTA menu
addEventHandler("onClientKey", root, function(key, down)
    if not H.isOpen() then return end
    if key == "mouse_wheel_up" or key == "mouse_wheel_down" then
        H.scroll(key == "mouse_wheel_up" and -1 or 1)
    elseif down and key == "escape" then
        cancelEvent()
        H.close()
    end
end)
