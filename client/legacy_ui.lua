-- /dyomlegacy: list of original DYOM (.dat) missions. Play only, no editing.
local sw, sh = guiGetScreenSize()
local win, missions, players, info
local rows = {}
local errors = {}

local function selectedKey()
    local row = guiGridListGetSelectedItem(missions)
    if row and row >= 0 then return rows[row + 1] end
end

local function refreshPlayers()
    guiGridListClear(players)
    for _, p in ipairs(getElementsByType("player")) do
        if p ~= localPlayer then
            local row = guiGridListAddRow(players)
            guiGridListSetItemText(players, row, 1, getPlayerName(p):gsub("#%x%x%x%x%x%x", ""), false, false)
            guiGridListSetItemData(players, row, 1, p)
        end
    end
end

local function closeWindow()
    if isElement(win) then destroyElement(win) end
    win = nil
    showCursor(DyomHome.inMenu())
end

DyomHome = DyomHome or {}
DyomHome.legacyOpen = function() return isElement(win) end
DyomHome.closeLegacy = function() if isElement(win) then closeWindow() end end

local function openWindow()
    if DyomHome.inMenu() then return DyomHome.showLibrary("legacy") end
    if not DyomHome.loggedIn() or DyomReplay.playing or DyomEditorApi.listOpen() or DyomEditorApi.testing() then return end
    if isElement(win) then return closeWindow() end
    local w, h = 560, 420
    win = guiCreateWindow((sw - w) / 2, (sh - h) / 2, w, h, "DYOM Legacy (experimental) - original .dat missions", false)
    guiWindowSetSizable(win, false)
    missions = guiCreateGridList(10, 28, 360, 300, false, win)
    guiGridListAddColumn(missions, "Mission", 0.55)
    guiGridListAddColumn(missions, "Author", 0.25)
    guiGridListAddColumn(missions, "Obj.", 0.12)
    players = guiCreateGridList(380, 28, 170, 300, false, win)
    guiGridListAddColumn(players, "Co-op partner", 0.9)
    info = guiCreateLabel(10, 336, 540, 20, "Co-op: pick a player, Invite (no mission selected = random mission), they /dyomjoin, you /dyomstart.", false, win)
    local play = guiCreateButton(10, 364, 100, 40, "Play", false, win)
    local random = guiCreateButton(118, 364, 100, 40, "Random (online)", false, win)
    local invite = guiCreateButton(226, 364, 100, 40, "Invite", false, win)
    local refresh = guiCreateButton(334, 364, 100, 40, "Refresh", false, win)
    local close = guiCreateButton(450, 364, 100, 40, "Close", false, win)
    addEventHandler("onClientGUIClick", random, function()
        closeWindow()
        triggerServerEvent("dyom:legacyRandom", resourceRoot)
    end, false)
    refreshPlayers()
    showCursor(true)
    triggerServerEvent("dyom:legacyRequest", resourceRoot)
    addEventHandler("onClientGUIClick", missions, function()
        local row = guiGridListGetSelectedItem(missions)
        if row and row >= 0 and errors[row + 1] then guiSetText(info, errors[row + 1]) end
    end, false)
    addEventHandler("onClientGUIClick", play, function()
        local key = selectedKey()
        if not key or key == "" then return end
        closeWindow()
        triggerServerEvent("dyom:legacyPlay", resourceRoot, key)
    end, false)
    addEventHandler("onClientGUIClick", invite, function()
        local key = selectedKey()
        local row = guiGridListGetSelectedItem(players)
        if not row or row < 0 then
            return guiSetText(info, "Select a player first (and a mission, or none for a random one).")
        end
        -- no mission selected: invite to a random DYOM mission, picked when the host starts
        local random = not key or key == ""
        local guest = guiGridListGetItemData(players, row, 1)
        if isElement(guest) then
            triggerServerEvent("dyom:invite", resourceRoot, random and "legacy-random:online" or key, guest, false)
            guiSetText(info, random and "Invited to a random mission. When they /dyomjoin, press Random or type /dyomstart."
                or "Invitation sent. When they accepted (/dyomjoin) type /dyomstart.")
        end
    end, false)
    addEventHandler("onClientGUIClick", refresh, function()
        refreshPlayers()
        triggerServerEvent("dyom:legacyRequest", resourceRoot)
    end, false)
    addEventHandler("onClientGUIClick", close, closeWindow, false)
end

addEvent("dyom:legacyList", true)
addEventHandler("dyom:legacyList", resourceRoot, function(list)
    if not isElement(win) then return end
    guiGridListClear(missions)
    rows, errors = {}, {}
    if #list == 0 then
        guiSetText(info, "No .dat files found in the resource's legacy folder (add them to meta.xml as files).")
    end
    for _, entry in ipairs(list) do
        local row = guiGridListAddRow(missions)
        guiGridListSetItemText(missions, row, 1, entry.name .. (entry.error and "  [error]" or ""), false, false)
        guiGridListSetItemText(missions, row, 2, entry.error or entry.author or "", false, false)
        guiGridListSetItemText(missions, row, 3, tostring(entry.count or 0), false, false)
        rows[row + 1] = entry.key
        errors[row + 1] = entry.error
        if entry.error then guiGridListSetItemColor(missions, row, 1, 255, 100, 100) end
    end
end)

addCommandHandler("dyomlegacy", openWindow)
