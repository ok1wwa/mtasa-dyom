-- "Co-op players" window: a place and a skin of their own for players 2 to 4, for the start of the mission (Player tab)
-- and for a Teleport player objective. The same choices are a page of the classic menu (DyomClassicMenu.openTeam).
DyomCoopEditor = {}
local E = DyomCoopEditor
local C = DyomCoopPlayers
local D = DyomOptions

-- spec: title, note, text (see DyomCoopPlayers), base = {x,y,z,rot,interior} of player 1 or nil, skin/customModel = what
-- the others wear without a skin of their own (for the preview), placeDefault and skinDefault = what no choice means,
-- change(text) after every change, done() when the author closes it, cancel() when the editor closes it,
-- hide() and show() the editor around the free camera.
local function controller(spec)
    local self = {players = C.copy(C.read(spec.text)), spec = spec}
    local function save()
        spec.text = C.write(self.players)
        self.players = C.copy(C.read(spec.text))
        spec.change(spec.text)
    end
    local function row(id)
        self.players[id] = self.players[id] or {}
        return self.players[id]
    end
    function self.placeText(id)
        local own = self.players[id]
        if not own or not own.x then return spec.placeDefault end
        return ("%.0f, %.0f, %.0f"):format(own.x, own.y, own.z) .. (own.interior ~= 0 and (" (interior %d)"):format(own.interior) or "")
    end
    function self.skinText(id)
        local own = self.players[id]
        if not own or not own.skin then return spec.skinDefault end
        return D.teleportSkinLabel(own)
    end
    function self.placed(id) return self.players[id] ~= nil and self.players[id].x ~= nil end
    function self.dressed(id) return self.players[id] ~= nil and self.players[id].skin ~= nil end
    function self.clearPlace(id)
        local own = row(id)
        own.x, own.y, own.z, own.rot, own.interior = nil, nil, nil, nil, nil
        save()
    end
    function self.setSkin(id, item)
        local own = row(id)
        own.skin, own.customModel = item and item.model or nil, item and item.customModel or nil
        save()
    end
    function self.browse(id, changed, closed)
        local own = self.players[id] or {}
        return DyomAssetPreview.browsePlayerSkins({skin = own.skin or spec.skin or 0, customModel = own.skin and own.customModel or not own.skin and spec.customModel or nil},
            function(item) self.setSkin(id, item); changed() end, closed)
    end
    -- the free camera; close() takes the window or page away first, the same window opens again afterwards
    function self.place(id, close)
        if dyomCameraBusy() then return outputChatBox("[Co-op] Finish the current camera tool first.", 240, 200, 90) end
        close()
        spec.hide()
        local here = getElementInterior(localPlayer)
        local own, base = self.players[id] or {}, spec.base
        -- (a place in another interior cannot be seen from here: the camera starts at the author then)
        local seen = own.x and own.interior == here
        local look = base and (base.interior or 0) == here and {base.x, base.y, base.z} or nil
        local skin, custom = own.skin or spec.skin or 0, spec.customModel
        if own.skin then custom = own.customModel end
        local function back()
            spec.show()
            E.open(spec)
        end
        local started = DyomGlueEditor.startGround(("Player %d"):format(id), DyomMissionModels.id("actors", skin, custom),
            {x = seen and own.x, y = seen and own.y, z = seen and own.z - 1, rz = seen and own.rot or base and base.rot or 0}, function(result)
                if result then
                    local target = row(id)
                    target.x, target.y, target.z, target.rot, target.interior = result.x, result.y, result.z + 1, result.rz % 360, here
                    save()
                end
                back()
            end, {look = look, what = "player " .. id, hint = ("Click on the ground to choose where player %d stands"):format(id)})
        if not started then
            outputChatBox("[Co-op] The free camera could not start.", 240, 200, 90)
            back()
        end
    end
    return self
end
E.controller = controller

local function window(spec)
    local self = controller(spec)
    local frame, w, h = dyomOpenPanel(spec.title, 470, 412, spec.cancel)
    local note = guiCreateLabel(16, 30, w - 32, 36, spec.note, false, frame)
    guiLabelSetHorizontalAlign(note, "left", true)
    guiLabelSetColor(note, 170, 180, 200)
    local refreshers = {}
    local function refresh() for _, update in ipairs(refreshers) do update() end end
    local function button(x, y, width, text, run)
        local control = guiCreateButton(x, y, width, 25, text, false, frame)
        addEventHandler("onClientGUIClick", control, function(key)
            if key == nil or key == "left" then run() end
        end, false)
        return control
    end
    local y = 74
    for id = C.FIRST, C.LAST do
        local heading = guiCreateLabel(16, y, 200, 20, ("Player %d"):format(id), false, frame)
        guiSetFont(heading, "default-bold-small")
        guiLabelSetColor(heading, 150, 186, 255)
        local place = guiCreateLabel(28, y + 25, w - 226, 20, "", false, frame)
        local skin = guiCreateLabel(28, y + 55, w - 226, 20, "", false, frame)
        button(w - 190, y + 21, 110, "Set position", function() self.place(id, dyomFinishPanel) end)
        local noPlace = button(w - 74, y + 21, 58, "Reset", function() self.clearPlace(id); refresh() end)
        button(w - 190, y + 51, 110, "Select skin", function()
            local function closed() if isElement(frame) then guiSetVisible(frame, true) end end
            if self.browse(id, function() closed(); refresh() end, closed) then guiSetVisible(frame, false) end
        end)
        local noSkin = button(w - 74, y + 51, 58, "Reset", function() self.setSkin(id); refresh() end)
        refreshers[#refreshers + 1] = function()
            guiSetText(place, "Position: " .. self.placeText(id))
            guiSetText(skin, "Skin: " .. self.skinText(id))
            guiSetEnabled(noPlace, self.placed(id))
            guiSetEnabled(noSkin, self.dressed(id))
        end
        y = y + 95
    end
    button(w - 126, h - 41, 110, "Done", function()
        dyomFinishPanel()
        spec.done()
    end)
    refresh()
    return frame
end

function E.open(spec)
    if DyomClassicMenu and DyomClassicMenu.wantsForms() then return DyomClassicMenu.openTeam(controller(spec)) end
    return window(spec)
end

-- the co-op button of a Teleport player objective: tools = reopen(), changed(), hide(), show(), cancel()
function E.action(draft, player, tools)
    local chosen = C.summary(draft.coopPlayers)
    return {label = "Co-op players" .. (chosen == "" and "..." or ": " .. chosen), run = function(values)
        for key, value in pairs(values) do draft[key] = value end
        return true, nil, function()
            local dressed = (draft.skin or -1) >= 0 and draft or player
            E.open({title = "Teleport: co-op players", text = draft.coopPlayers, base = draft,
                note = "Without a position of their own, players stand beside player 1. Without a skin of their own, they follow the objective's Player skin.",
                skin = dressed.skin, customModel = dressed.customModel or nil, placeDefault = "beside player 1", skinDefault = "like the objective",
                change = function(text) draft.coopPlayers = text; tools.changed() end,
                done = tools.reopen, cancel = tools.cancel, hide = tools.hide, show = tools.show})
        end
    end}
end
