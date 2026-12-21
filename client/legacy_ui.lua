-- /dyomlegacy: list of original DYOM (.dat) missions. Play only, no editing.
local sw, sh = guiGetScreenSize()
local win, missions, players, info, roster, snow
local partners = {}
local deleteButton, pendingDelete, entries
local function resetDelete()
    pendingDelete=nil
    guiSetText(deleteButton,DyomMenuUI.tr("Delete","Usuń"))
end
local rows = {}
local errors = {}

local function selectedKey()
    local row = guiGridListGetSelectedItem(missions)
    if row and row >= 0 then return rows[row + 1] end
end

local function refreshPlayers()
    partners = {}
    guiGridListClear(players)
    for _, p in ipairs(getElementsByType("player")) do
        if p ~= localPlayer and not DyomCoop.inLobby(p) then
            local row = guiGridListAddRow(players)
            guiGridListSetItemText(players, row, 1, getPlayerName(p):gsub("#%x%x%x%x%x%x", ""), false, false)
            partners[row + 1] = p
        end
    end
end

local function closeWindow()
    DyomCoop.closeSkins()
    if isElement(win) then destroyElement(win) end
    win = nil
    showCursor(DyomHome.inMenu())
end

DyomHome = DyomHome or {}
DyomHome.legacyOpen = function() return isElement(win) end
DyomHome.closeLegacy = function() if isElement(win) then closeWindow() end end

function DyomHome.legacyError(text) guiSetText(info,text) end

function DyomHome.refreshLegacyLobby()
    if not isElement(win) then return end
    refreshPlayers()
    local lobby, members = DyomCoop.roster()
    guiCheckBoxSetSelected(snow,DyomCoop.snowMode())
    guiSetEnabled(snow,not lobby or lobby.host==localPlayer)
    local lines = {("Lobby   %d / 4"):format(DyomCoop.joinedCount())}
    local function add(p,status)
        if isElement(p) then
            lines[#lines+1] = getPlayerName(p):gsub("#%x%x%x%x%x%x","") .. "  -  " .. status
        end
    end
    add(lobby and lobby.host or localPlayer,"Host")
    for _,member in ipairs(members) do add(member.player,member.joined and "Joined" or "Invited") end
    guiSetText(roster,table.concat(lines,"\n"))
    guiSetText(info,lobby and (lobby.name .. (lobby.host==localPlayer and "  -  /dyomstart" or "  -  Waiting for host"))
        or "Choose a partner and a mission, or leave the mission unselected for a random one.")
end

local function openWindow()
    if DyomHome.inMenu() then return DyomHome.showLibrary("legacy") end
    if not DyomHome.loggedIn() or DyomReplay.playing or DyomEditorApi.listOpen() or DyomEditorApi.testing() then return end
    if isElement(win) then return closeWindow() end
    local w, h = 560, 420
    win = guiCreateWindow((sw - w) / 2, (sh - h) / 2, w, h, "DYOM Legacy (experimental) - original .dat missions", false)
    guiWindowSetSizable(win, false)
    missions = guiCreateGridList(10, 28, 360, 202, false, win)
    guiGridListAddColumn(missions, "Mission", 0.55)
    guiGridListAddColumn(missions, "Author", 0.25)
    guiGridListAddColumn(missions, "Obj.", 0.12)
    players = guiCreateGridList(380, 28, 170, 202, false, win)
    guiGridListSetSortingEnabled(players, false)
    guiGridListSetSortingEnabled(missions, false)
    roster = guiCreateLabel(10, 236, 360, 98, "", false, win)
    snow = guiCreateCheckBox(380,236,170,26,DyomMenuUI.tr("Snow Mode","Tryb śniegu"),false,false,win)
    addEventHandler("onClientGUIClick",snow,function(button)
        if button=="left" then DyomCoop.toggleSnow() end
    end,false)
    local skins=guiCreateButton(380,270,170,32,DyomMenuUI.tr("Player skins","Skiny graczy"),false,win)
    addEventHandler("onClientGUIClick",skins,function(button)
        if button~="left" or DyomAssetPreview.isOpen() then return end
        local visible=guiGetVisible(DyomLayout.window)
        DyomLayout.setVisible(false)
        guiSetVisible(win,false)
        DyomMenuUI.open()
        DyomCoop.openSkins("legacy:",function()
            DyomMenuUI.close()
            DyomLayout.setVisible(visible)
            if isElement(win) then guiSetVisible(win,true) end
        end)
    end,false)
    guiGridListAddColumn(players, "Co-op partner", 0.9)
    info = guiCreateLabel(10, 336, 540, 20, " ", false, win)
    local play = guiCreateButton(10, 364, 70, 40, "Play", false, win)
    local random = guiCreateButton(84, 364, 116, 40, "Random (online)", false, win)
    local invite = guiCreateButton(204, 364, 78, 40, "Invite", false, win)
    local refresh = guiCreateButton(286, 364, 78, 40, "Refresh", false, win)
    deleteButton = guiCreateButton(368, 364, 100, 40, "", false, win)
    entries,pendingDelete=nil,nil
    guiSetVisible(deleteButton,false)
    local close = guiCreateButton(472, 364, 78, 40, "Close", false, win)
    addEventHandler("onClientGUIClick",deleteButton,function()
        local index=guiGridListGetSelectedItem(missions)
        local entry=index and entries and entries[index+1]
        if not entry or not entry.filename then
            resetDelete()
            return guiSetText(info,DyomMenuUI.tr("Select a mission","Wybierz misję"))
        end
        if pendingDelete~=entry then
            pendingDelete=entry
            guiSetText(deleteButton,DyomMenuUI.tr("Confirm","Potwierdź"))
            return guiSetText(info,DyomMenuUI.tr("Delete for everyone? ","Usunąć dla wszystkich? ")..entry.name)
        end
        resetDelete()
        triggerServerEvent("dyom:legacyDelete",resourceRoot,entry.filename,entry.digest)
    end,false)
    addEventHandler("onClientGUIClick", random, function()
        closeWindow()
        triggerServerEvent("dyom:legacyRandom", resourceRoot)
    end, false)
    DyomHome.refreshLegacyLobby()
    showCursor(true)
    triggerServerEvent("dyom:legacyRequest", resourceRoot)
    addEventHandler("onClientGUIClick", missions, function()
        if pendingDelete then resetDelete(); guiSetText(info,"") end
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
        if key == "" then return guiSetText(info,"Select a valid mission.") end
        local code = DyomCoop.inviteLegacy(key,partners[row + 1])
        guiSetText(info,DyomCoop.errorText(code))
    end, false)
    addEventHandler("onClientGUIClick", refresh, function()
        refreshPlayers()
        triggerServerEvent("dyom:legacyRequest", resourceRoot)
    end, false)
    addEventHandler("onClientGUIClick", close, closeWindow, false)
end

addEvent("dyom:legacyList", true)
addEventHandler("dyom:legacyList", resourceRoot, function(list,manage)
    if not isElement(win) then return end
    entries=list
    resetDelete()
    guiSetVisible(deleteButton,manage==true)
    guiGridListClear(missions)
    rows, errors = {}, {}
    if #list == 0 then
        guiSetText(info, "No .dat files found in the resource's legacy folder.")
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

local deletionMessages={
    deleted={"Mission removed from Legacy.","Usunięto misję z Legacy."},
    busy={"Mission or lobby in use.","Misja lub lobby jest w użyciu."},
    denied={"Admin access required.","Wymagane uprawnienia administratora."},
    changed={"Mission changed. Refresh the list.","Misja się zmieniła. Odśwież listę."},
    failed={"Could not remove mission.","Nie udało się usunąć misji."}
}
function DyomHome.legacyDeleteText(code)
    return DyomMenuUI.tr(unpack(deletionMessages[code] or deletionMessages.failed))
end
addEvent("dyom:legacyDeleteResult",true)
addEventHandler("dyom:legacyDeleteResult",resourceRoot,function(code)
    if isElement(win) then guiSetText(info,DyomHome.legacyDeleteText(code)) end
end)

addCommandHandler("dyomlegacy", openWindow)
