-- F9 help: a window with one tab per part of the mod, each feature in a sentence or two. It opens on the first
-- menu after signing in (gamemode/client.lua calls DyomHelp.entered) unless "Don’t show this on startup" is
-- ticked; F9 or /dyomhelp opens it any time. The objective tabs are built from the editor's own objective list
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
local function lines(list) return table.concat(list, "\n") end
local function item(title, text) return "- " .. title .. ": " .. text end

local function welcome()
    return lines({
        "Welcome to MTA DYOM!",
        "",
        "MTA DYOM brings Design Your Own Mission to Multi Theft Auto. Build your own missions in the editor, "
            .. "play them alone or in co-op with friends, and play classic DYOM missions from San Andreas.",
        "",
        "Each tab of this window explains one part of the mod in a sentence or two. Press "
            .. (H.keyFree() and keyName(H.KEY) or "/dyomhelp") .. " any time to open it again.",
        "",
        "Discord: " .. H.DISCORD,
        "Join the community for news, help with the editor, sharing missions and test sessions.",
        "",
        "Reporting a bug",
        "Post it in the bug report channel on our Discord. Write what happened and what you expected, the mission "
            .. "name (or its DYOM link) and the objective number, and whether you played solo or in co-op.",
        "A screenshot or a short video helps a lot. If the bug is in a mission file, attach the mission too.",
    })
end

local function editorText()
    local k = shortcuts()
    return lines({
        "Keys",
        item(keyName(k.menuKey or "u"), "open or close the editor menu."),
        item(keyName(k.homeKey or "f1"), "go back to the main menu."),
        item(keyName(k.toolsKey or "f2"), "open the tools panel."),
        item(keyName(k.testKey or "f3"), "test the mission from the editor."),
        item(keyName(k.exitKey or "f4"), "leave a mission you are testing or playing (/dyomexitkey changes the key)."),
        item("2", "fly on or off in the editor."),
        item(H.keyFree() and keyName(H.KEY) or "/dyomhelp", "this help."),
        "",
        "Building a mission",
        item("Objectives", "the mission runs them in order from the top. Each one has its own settings in the editor."),
        item("Placing", "place with the left mouse button and rotate with the mouse wheel. The right mouse button "
            .. "returns to the editor."),
        item("Several in a row", "hold Shift while placing a checkpoint or a delivery point to place the next one "
            .. "straight away."),
        item("Spawn and hide", "new actors, vehicles, pick-ups and objects appear at the objective you placed last. "
            .. "Change Spawn at objective (0 = mission start) and Hide after objective to set when they come and go."),
        item("Player sequence", "Player tab: animations, walks and jumps for the player, each played at the "
            .. "objective you choose for it."),
        item("Sounds and timing", "an objective's sound plays to its end (a looping one stops with its objective). "
            .. "Dialogue, cutscene and animation lengths take fractions of a second, such as 2.35."),
        item("Cutscenes", "Slow motion plays a shot slower. Copy last frame starts a shot where the previous cutscene "
            .. "ended, with its field of view and other camera settings."),
        item("Files from links", "Mission files: paste Google Drive links (up to 2 MB per file) to skins, vehicles, weapons, pictures, sounds and "
            .. "animations. The server puts each file in the mission's folder and everyone gets it before the mission begins."),
        item("Own animations", "an .ifp file in the mission's animations folder, or added from a link, becomes a block of "
            .. "its own in the animation browser, for actors and the player."),
        item("Riot mode", "Settings > World: people on the street fight each other and the players, and drivers speed and "
            .. "ignore red lights. The Riot mode objective turns it on or off during the mission."),
        item("Freecam", "look around and draw routes with the free camera. Enter or Backspace closes it."),
        item("Testing", "a test plays the mission from the start; leaving it brings you back to the editor."),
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
            item("Action queue", "a sequence of steps (walk, animation, get in a car, change group) that starts at "
                .. "a chosen objective."),
            item("Survival", "Must survive fails the mission when the actor dies; Protect through objective keeps it "
                .. "alive until then."),
            item("Fist fights", "Difficulty Hard makes an actor attack without pause with special moves, block most hits and "
                .. "shove people so they stumble. Choose its fighting style and the melee damage in percent."),
            item("Dialogue box", "a line above the actor's head that shows when a player is close. It can disappear for "
                .. "good after an objective you choose."),
            item("Extras", "accuracy, headshot rule, weapon skill, random skin or weapon, and a pick-up it drops on death."),
        }
    elseif kind == "vehicles" then
        return {
            item("Car settings", "locked, invulnerable, bulletproof or explosion-proof, starting integrity, colours, "
                .. "paintjob and rims."),
            item("Trunk", "a vehicle can carry weapons and items in its trunk for the player to take."),
            item("Recorded routes", "record a route by driving it (carrec); the car replays it exactly and pushes "
                .. "through whatever is in the way."),
            item("Robotic routes", "drawn waypoints a car drives along on the ground; it tilts with slopes and waits "
                .. "or passes beside traffic in its way."),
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
            item("Objects", "any GTA object, with collisions, frozen or loose, and breakable with a health bar."),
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
}

local playingText = {
    item("Missions", "pick a mission from the main menu: your own, other players' or the library."),
    item("Classic DYOM", "missions made with the original DYOM for San Andreas (.dat files) play here too."),
    item("Cutscenes", "tap Space to skip one shot or hold it for one second to skip consecutive shots. "
        .. "Only the host can skip in co-op, including in DYOM Legacy."),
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
                out[#out + 1] = (category.section or "") .. " objectives: " .. (category.shortName or category.label)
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

-- every tab as {id=, title=, text=}
function H.pages()
    local pages = {
        {id = "welcome", title = "Welcome", text = welcome()},
        {id = "editor", title = "Editor", text = editorText()},
    }
    for _, tab in ipairs(OBJECTIVE_TABS) do
        local out = {}
        local features = tab.id == "police" and policeIntro or entityText(tab.id)
        if #features > 0 then
            out[#out + 1] = tab.id == "police" and "Wanted level" or "Placing"
            for _, line in ipairs(features) do out[#out + 1] = line end
            out[#out + 1] = ""
        end
        for _, line in ipairs(objectiveLines(tab.labels)) do out[#out + 1] = line end
        pages[#pages + 1] = {id = tab.id, title = tab.title, text = lines(out)}
    end
    pages[#pages + 1] = {id = "playing", title = "Playing", text = lines(playingText)}
    return pages
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
local ui
local cursorBefore = false

function H.isOpen() return ui ~= nil and isElement(ui.window) and guiGetVisible(ui.window) end

function H.close()
    if not ui then return end
    if isElement(ui.window) then destroyElement(ui.window) end
    ui = nil
    if not cursorBefore then showCursor(false) end
end

function H.open(tabId)
    if H.isOpen() then H.close() end
    local sw, sh = guiGetScreenSize()
    local w, h = math.min(780, sw - 40), math.min(540, sh - 40)
    local window = guiCreateWindow((sw - w) / 2, (sh - h) / 2, w, h, "MTA DYOM help", false)
    if DyomLayout and DyomLayout.styleWindow then DyomLayout.styleWindow(window) else guiWindowSetSizable(window, false) end
    local panel = guiCreateTabPanel(10, 28, w - 20, h - 78, false, window)
    ui = {window = window, panel = panel, tabs = {}}
    local selected
    for _, page in ipairs(H.pages()) do
        local tab = guiCreateTab(page.title, panel)
        local memo = guiCreateMemo(6, 6, w - 34, h - 118, page.text, false, tab)
        guiMemoSetReadOnly(memo, true)
        ui.tabs[page.id] = tab
        if page.id == tabId then selected = tab end
    end
    if selected then guiSetSelectedTab(panel, selected) end
    local box = guiCreateCheckBox(14, h - 42, 260, 22, "Don’t show this on startup", H.hiddenAtStart(), false, window)
    addEventHandler("onClientGUIClick", box, function()
        H.setHiddenAtStart(guiCheckBoxGetSelected(box))
    end, false)
    local copy = guiCreateButton(w - 300, h - 44, 170, 28, "Copy Discord link", false, window)
    addEventHandler("onClientGUIClick", copy, function()
        if setClipboard("https://" .. H.DISCORD) then outputChatBox("Discord link copied: " .. H.DISCORD, 120, 200, 255) end
    end, false)
    local close = guiCreateButton(w - 120, h - 44, 106, 28, "Close", false, window)
    addEventHandler("onClientGUIClick", close, function() H.close() end, false)
    ui.checkbox, ui.copy, ui.closeButton = box, copy, close
    cursorBefore = isCursorShowing()
    showCursor(true)
    guiBringToFront(window)
    return window
end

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
    if down and key == "escape" and H.isOpen() then
        cancelEvent()
        H.close()
    end
end)
