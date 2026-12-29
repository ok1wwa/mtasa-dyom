-- Mission files > Links: mission files from Google Drive or Dropbox. The server downloads them into the mission's
-- folders (server/server_mission_links.lua) and the mission keeps the links, so a copy without the files fetches
-- them when it is started. Also the "downloading" line while that happens.
DyomMissionLinks = {}
local W = DyomMissionLinks
local window
local KINDS = {{"actors", "Actor / player skin"}, {"vehicles", "Vehicle"}, {"weapons", "Weapon"}, {"animations", "Animation (.ifp)"},
    {"images", "Picture"}, {"audio", "Audio"}}
local FOLDERS = {actors = "Actor skin", vehicles = "Vehicle", weapons = "Weapon", images = "Picture", audio = "Audio",
    animations = "Animation"}

function W.close()
    local old = window
    window = nil
    if old and isElement(old.frame) then destroyElement(old.frame) end
end
function W.isOpen() return window ~= nil end

local function fill()
    if not window then return end
    guiGridListClear(window.grid)
    for i, row in ipairs(window.links()) do
        local index = guiGridListAddRow(window.grid)
        guiGridListSetItemText(window.grid, index, 1, FOLDERS[row.dir] or row.dir, false, false)
        guiGridListSetItemText(window.grid, index, 2, row.name, false, false)
        guiGridListSetItemData(window.grid, index, 1, i)
    end
end

-- one link per line; a line that begins with "|" is the name for the link above it
function W.lines(text)
    local lines = {}
    for line in tostring(text or ""):gmatch("[^\r\n]+") do
        if line:find("^%s*|") and #lines > 0 then lines[#lines] = lines[#lines] .. " " .. line
        elseif line:find("%S") then lines[#lines + 1] = line end
    end
    return lines
end

-- links(list): reads the edited mission's links, or replaces them
function W.open(key, links)
    W.close()
    local sw, sh = guiGetScreenSize()
    local w, h = math.min(560, sw - 16), math.min(440, sh - 16)
    local frame = guiCreateWindow((sw - w) / 2, (sh - h) / 2, w, h, "Mission files from links", false)
    DyomLayout.styleWindow(frame)
    guiCreateLabel(12, 30, w - 24, 34, "Google Drive or Dropbox links, one per line (shared with \"Anyone with the link\").\n"
        .. "Up to 2 MB per file. To name a file yourself: link | name.dff", false, frame)
    local memo = guiCreateMemo(12, 66, w - 24, 78, "", false, frame)
    guiCreateLabel(12, 152, 130, 22, "The files are", false, frame)
    local kind = guiCreateComboBox(146, 149, 190, 170, "", false, frame)
    for _, entry in ipairs(KINDS) do guiComboBoxAddItem(kind, entry[2]) end
    guiComboBoxSetSelected(kind, 0)
    local grid = guiCreateGridList(12, 182, w - 24, h - 182 - 104, false, frame)
    guiGridListSetSortingEnabled(grid, false)
    guiGridListAddColumn(grid, "Type", 0.28)
    guiGridListAddColumn(grid, "File", 0.66)
    local status = guiCreateLabel(12, h - 98, w - 24, 54,
        "Choose what DFF and TXD files are for. Animations (.ifp), pictures and audio are recognised by themselves.", false, frame)
    guiLabelSetHorizontalAlign(status, "left", true)
    window = {frame = frame, grid = grid, status = status, links = links, key = key, memo = memo}
    local function button(i, text, action)
        local width = (w - 32) / 3
        local control = guiCreateButton(12 + i * (width + 4), h - 38, width, 26, text, false, frame)
        addEventHandler("onClientGUIClick", control, function(mouse) if mouse == "left" then action() end end, false)
    end
    button(0, "Download and add", function()
        if window.waiting and getTickCount() - window.waiting < 120000 then return guiSetText(status, "Still downloading...") end
        local lines = W.lines(guiGetText(memo))
        if #lines == 0 then return guiSetText(status, "Paste at least one link.") end
        if #lines > 16 then return guiSetText(status, "Add up to 16 links at a time.") end
        if #links() + #lines > 64 then return guiSetText(status, "A mission can have up to 64 file links.") end
        window.waiting = getTickCount()
        guiSetText(status, "Downloading to the server...")
        triggerServerEvent("dyom:addMissionLinks", resourceRoot, key, KINDS[guiComboBoxGetSelected(kind) + 1][1], lines)
    end)
    button(1, "Remove link", function()
        local row = guiGridListGetSelectedItem(grid)
        if not row or row < 0 then return guiSetText(status, "Select a file first.") end
        local index = guiGridListGetItemData(grid, row, 1)
        local list = {}
        for i, entry in ipairs(links()) do if i ~= index then list[#list + 1] = entry end end
        links(list)
        fill()
        guiSetText(status, "Link removed. The file itself stays in the mission's folder.")
    end)
    button(2, "Close", W.close)
    fill()
    guiBringToFront(frame)
    return true
end

addEvent("dyom:missionLinksProgress", true)
addEventHandler("dyom:missionLinksProgress", resourceRoot, function(key, done, total)
    if window and window.key == key and window.waiting then
        window.waiting = getTickCount()
        guiSetText(window.status, ("Downloading to the server... %d of %d"):format(done, total))
    end
end)

addEvent("dyom:missionLinks", true)
addEventHandler("dyom:missionLinks", resourceRoot, function(key, added, issues)
    if not window or window.key ~= key then return end
    window.waiting = nil
    local list, at = {}, {}
    for _, row in ipairs(window.links()) do
        list[#list + 1] = row
        at[row.dir .. "/" .. row.name:lower()] = #list
    end
    for _, row in ipairs(added) do
        local id = row.dir .. "/" .. row.name:lower()
        if at[id] then list[at[id]] = row else list[#list + 1] = row; at[id] = #list end
    end
    if #added > 0 then
        window.links(list)
        if #issues == 0 then guiSetText(window.memo, "") end
        DyomMissionModels.scan(true)
    end
    fill()
    local text = ("%d file%s added."):format(#added, #added == 1 and "" or "s")
    if #issues > 0 then text = text .. " " .. table.concat(issues, " ") else text = text .. " Save the mission to keep the links." end
    guiSetText(window.status, text)
end)

-------------------------------------------------------------------------------
-- before a mission starts
-------------------------------------------------------------------------------
local fetching
addEvent("dyom:fetchingFiles", true)
addEventHandler("dyom:fetchingFiles", resourceRoot, function(done, total)
    fetching = tonumber(total) and done < total and {done = done, total = total} or nil
end)
for _, name in ipairs({"dyom:runAssets", "dyom:playStarted", "dyom:ended", "dyom:banner"}) do
    addEvent(name, true)
    addEventHandler(name, resourceRoot, function() fetching = nil end)
end
addEventHandler("onClientRender", root, function()
    if not fetching then return end
    local w, h = guiGetScreenSize()
    local x, y = (w - 420) / 2, (h - 70) / 2
    dxDrawRectangle(x, y, 420, 70, tocolor(17, 24, 39, 245), true)
    dxDrawText(("The server is downloading mission files   %d / %d"):format(fetching.done, fetching.total),
        x + 20, y + 10, x + 400, y + 40, tocolor(232, 239, 255), 1, "default-bold", "left", "center", true, false, true)
    dxDrawRectangle(x + 20, y + 48, 380, 6, tocolor(65, 78, 101), true)
    dxDrawRectangle(x + 20, y + 48, 380 * fetching.done / math.max(1, fetching.total), 6, tocolor(118, 184, 255), true)
end)
