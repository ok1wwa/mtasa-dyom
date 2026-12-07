-- Client-side visual vehicle colour picker with live 3D preview.
-- Public API:
--   dyomOpenVehicleColorPicker(vehicleRow, previewVehicle, onApply)
--   dyomCloseVehicleColorPicker()
--   dyomColorPickerOpen()

local VC = DyomColors
local D = DyomOptions
local picker = nil

local function clampByte(v)
    v = math.floor((tonumber(v) or 0) + 0.5)
    if v < 0 then return 0 end
    if v > 255 then return 255 end
    return v
end

local function restorePreview(p)
    if not p or not isElement(p.vehicle) then return end
    if p.origColors then
        setVehicleColor(p.vehicle, unpack(p.origColors))
    end
    if p.origHeadlights then
        setVehicleHeadLightColor(p.vehicle, unpack(p.origHeadlights))
    end
end

local function applyLivePreview(p)
    if not p or not isElement(p.vehicle) then return end
    if p.defaultColors then
        setVehicleColor(p.vehicle, unpack(p.defaultColors))
    end
    if p.defaultHeadlights then
        setVehicleHeadLightColor(p.vehicle, unpack(p.defaultHeadlights))
    end
    local temp = {
        paintPrimary = p.draft.paintPrimary,
        paintSecondary = p.draft.paintSecondary,
        paintPrimaryHex = p.draft.paintPrimaryHex,
        paintSecondaryHex = p.draft.paintSecondaryHex,
        headlightHex = p.draft.headlightHex,
    }
    if D and D.applyVehiclePaint then
        D.applyVehiclePaint(p.vehicle, temp)
    end
end

function dyomColorPickerOpen()
    return picker ~= nil and isElement(picker.frame)
end

function dyomCloseVehicleColorPicker(keepPreview)
    local p = picker
    if not p then return end
    picker = nil
    if not keepPreview then
        restorePreview(p)
    end
    if isElement(p.frame) then
        destroyElement(p.frame)
    end
    if p.onClose then p.onClose() end
end

local function activeHexKey(channel)
    if channel == "secondary" then return "paintSecondaryHex" end
    if channel == "headlight" then return "headlightHex" end
    return "paintPrimaryHex"
end

local function activePresetKey(channel)
    if channel == "secondary" then return "paintSecondary" end
    if channel == "primary" then return "paintPrimary" end
    return nil
end

local function getChannelRGB(p, channel)
    local hexKey = activeHexKey(channel)
    local presetKey = activePresetKey(channel)
    local rgb = VC.resolveChannel(p.draft[hexKey], presetKey and p.draft[presetKey])
    if rgb then return rgb[1], rgb[2], rgb[3], false end
    if channel == "headlight" then
        if p.defaultHeadlights then return p.defaultHeadlights[1], p.defaultHeadlights[2], p.defaultHeadlights[3], true end
        return 255, 255, 255, true
    elseif channel == "secondary" then
        if p.defaultColors then return p.defaultColors[4], p.defaultColors[5], p.defaultColors[6], true end
    else
        if p.defaultColors then return p.defaultColors[1], p.defaultColors[2], p.defaultColors[3], true end
    end
    return 200, 200, 200, true
end

function dyomOpenVehicleColorPicker(vehicleRow, previewVehicle, onApply, options)
    dyomCloseVehicleColorPicker(false)
    if type(vehicleRow) ~= "table" then return end

    options = options or {}
    local sw, sh = guiGetScreenSize()
    local w, h = math.min(440, sw - 16), math.min(430, sh - 16)
    local frame = guiCreateWindow(options.right and sw-w-14 or (sw-w)/2, (sh-h)/2, w, h, "Vehicle colour picker", false)
    guiWindowSetSizable(frame, false)

    local origColors = isElement(previewVehicle) and { getVehicleColor(previewVehicle, true) } or nil
    local origHeadlights = isElement(previewVehicle) and { getVehicleHeadLightColor(previewVehicle) } or nil

    local p = {
        frame = frame,
        row = vehicleRow,
        vehicle = previewVehicle,
        origColors = origColors,
        origHeadlights = origHeadlights,
        defaultColors = options.defaultColors or origColors,
        defaultHeadlights = options.defaultHeadlights or origHeadlights,
        onClose = options.onClose,
        channel = "primary",
        updating = false,
        swatches = {},
        draft = {
            paintPrimary = vehicleRow.paintPrimary or "Default",
            paintSecondary = vehicleRow.paintSecondary or "Default",
            paintPrimaryHex = vehicleRow.paintPrimaryHex or "",
            paintSecondaryHex = vehicleRow.paintSecondaryHex or "",
            headlightHex = vehicleRow.headlightHex or "",
        },
    }
    picker = p

    -- Channel tabs
    local tabW = math.floor((w - 36) / 3)
    local btnPri = guiCreateButton(12, 30, tabW, 26, "[Primary]", false, frame)
    local btnSec = guiCreateButton(18 + tabW, 30, tabW, 26, "Secondary", false, frame)
    local btnLgt = guiCreateButton(24 + tabW * 2, 30, tabW, 26, "Headlights", false, frame)

    -- Preset swatches (4 rows x 6 cols)
    local cols = 6
    local swGap = 6
    local swW = math.floor((w - 24 - swGap * (cols - 1)) / cols)
    local swH = 26
    local swStartY = 66
    for i, preset in ipairs(VC.PRESETS) do
        local col = (i - 1) % cols
        local rIdx = math.floor((i - 1) / cols)
        local sx = 12 + col * (swW + swGap)
        local sy = swStartY + rIdx * (swH + swGap)
        local btn = guiCreateButton(sx, sy, swW, swH, preset.hex == "" and "Default" or "", false, frame)
        if preset.hex ~= "" then
            guiSetAlpha(btn, 0.15)
        end
        p.swatches[i] = { btn = btn, x = sx, y = sy, w = swW, h = swH, preset = preset }
    end

    -- RGB sliders + Hex edit
    local ctrlY = swStartY + 4 * (swH + swGap) + 10
    local sliderW = w - 140

    guiCreateLabel(14, ctrlY + 3, 24, 20, "R", false, frame)
    local barR = guiCreateScrollBar(38, ctrlY, sliderW, 22, true, false, frame)
    local valR = guiCreateEdit(44 + sliderW, ctrlY, 44, 22, "0", false, frame)
    guiEditSetMaxLength(valR, 3)

    guiCreateLabel(14, ctrlY + 31, 24, 20, "G", false, frame)
    local barG = guiCreateScrollBar(38, ctrlY + 28, sliderW, 22, true, false, frame)
    local valG = guiCreateEdit(44 + sliderW, ctrlY + 28, 44, 22, "0", false, frame)
    guiEditSetMaxLength(valG, 3)

    guiCreateLabel(14, ctrlY + 59, 24, 20, "B", false, frame)
    local barB = guiCreateScrollBar(38, ctrlY + 56, sliderW, 22, true, false, frame)
    local valB = guiCreateEdit(44 + sliderW, ctrlY + 56, 44, 22, "0", false, frame)
    guiEditSetMaxLength(valB, 3)

    guiCreateLabel(14, ctrlY + 90, 74, 20, "Hex code", false, frame)
    local hexEdit = guiCreateEdit(92, ctrlY + 87, 94, 24, "", false, frame)
    guiEditSetMaxLength(hexEdit, 7)

    local resetBtn = guiCreateButton(196, ctrlY + 87, 118, 24, "Reset channel", false, frame)
    local status = guiCreateLabel(14, h - 66, w - 28, 20, "", false, frame)
    guiLabelSetColor(status, 220, 220, 220)

    local applyBtn = guiCreateButton(14, h - 38, 130, 26, "Apply colours", false, frame)
    local cancelBtn = guiCreateButton(w - 118, h - 38, 104, 26, "Cancel", false, frame)

    local function syncControls()
        p.updating = true
        guiSetText(btnPri, p.channel == "primary" and "[Primary]" or "Primary")
        guiSetText(btnSec, p.channel == "secondary" and "[Secondary]" or "Secondary")
        guiSetText(btnLgt, p.channel == "headlight" and "[Headlights]" or "Headlights")

        local r, g, b, isDefault = getChannelRGB(p, p.channel)
        guiScrollBarSetScrollPosition(barR, r * 100 / 255)
        guiScrollBarSetScrollPosition(barG, g * 100 / 255)
        guiScrollBarSetScrollPosition(barB, b * 100 / 255)
        guiSetText(valR, tostring(r))
        guiSetText(valG, tostring(g))
        guiSetText(valB, tostring(b))
        guiSetText(hexEdit, isDefault and "" or VC.toHex(r, g, b))
        guiSetText(status, isDefault and "Using vehicle default for this channel." or ("Active: " .. VC.toHex(r, g, b)))
        p.updating = false
    end

    local function setActiveRGB(r, g, b)
        local hex = VC.toHex(r, g, b)
        local hexKey = activeHexKey(p.channel)
        local presetKey = activePresetKey(p.channel)
        p.draft[hexKey] = hex
        if presetKey then p.draft[presetKey] = "Default" end
        applyLivePreview(p)
        syncControls()
    end

    local function resetActiveChannel()
        local hexKey = activeHexKey(p.channel)
        local presetKey = activePresetKey(p.channel)
        p.draft[hexKey] = ""
        if presetKey then p.draft[presetKey] = "Default" end
        applyLivePreview(p)
        syncControls()
    end

    addEventHandler("onClientGUIClick", btnPri, function() p.channel = "primary"; syncControls() end, false)
    addEventHandler("onClientGUIClick", btnSec, function() p.channel = "secondary"; syncControls() end, false)
    addEventHandler("onClientGUIClick", btnLgt, function() p.channel = "headlight"; syncControls() end, false)

    for _, swItem in ipairs(p.swatches) do
        addEventHandler("onClientGUIClick", swItem.btn, function()
            if swItem.preset.hex == "" then
                resetActiveChannel()
            else
                local r, g, b = VC.parseHex(swItem.preset.hex)
                if r then setActiveRGB(r, g, b) end
            end
        end, false)
    end

    local function onScroll()
        if p.updating then return end
        local r = clampByte(guiScrollBarGetScrollPosition(barR) * 255 / 100)
        local g = clampByte(guiScrollBarGetScrollPosition(barG) * 255 / 100)
        local b = clampByte(guiScrollBarGetScrollPosition(barB) * 255 / 100)
        setActiveRGB(r, g, b)
    end
    addEventHandler("onClientGUIScroll", barR, onScroll, false)
    addEventHandler("onClientGUIScroll", barG, onScroll, false)
    addEventHandler("onClientGUIScroll", barB, onScroll, false)

    local function onRgbEdit()
        if p.updating then return end
        local r = tonumber(guiGetText(valR))
        local g = tonumber(guiGetText(valG))
        local b = tonumber(guiGetText(valB))
        if r and g and b then setActiveRGB(r, g, b) end
    end
    addEventHandler("onClientGUIChanged", valR, onRgbEdit, false)
    addEventHandler("onClientGUIChanged", valG, onRgbEdit, false)
    addEventHandler("onClientGUIChanged", valB, onRgbEdit, false)

    addEventHandler("onClientGUIChanged", hexEdit, function()
        if p.updating then return end
        local r, g, b = VC.parseHex(guiGetText(hexEdit))
        if r then setActiveRGB(r, g, b) end
    end, false)

    addEventHandler("onClientGUIClick", resetBtn, resetActiveChannel, false)

    addEventHandler("onClientGUIClick", applyBtn, function()
        vehicleRow.paintPrimary = p.draft.paintPrimary
        vehicleRow.paintSecondary = p.draft.paintSecondary
        vehicleRow.paintPrimaryHex = p.draft.paintPrimaryHex
        vehicleRow.paintSecondaryHex = p.draft.paintSecondaryHex
        vehicleRow.headlightHex = p.draft.headlightHex
        applyLivePreview(p)
        dyomCloseVehicleColorPicker(true)
        if onApply then onApply(p.draft) end
    end, false)

    addEventHandler("onClientGUIClick", cancelBtn, function()
        dyomCloseVehicleColorPicker(false)
    end, false)

    applyLivePreview(p)
    syncControls()
    guiBringToFront(frame)
end

-- Draw coloured preset tiles and live 3-channel swatch bar over the CEGUI picker
addEventHandler("onClientRender", root, function()
    local p = picker
    if not p or not isElement(p.frame) or not guiGetVisible(p.frame) then return end
    local wx, wy = guiGetPosition(p.frame, false)
    local ww, wh = guiGetSize(p.frame, false)

    for _, item in ipairs(p.swatches) do
        local r, g, b = VC.parseHex(item.preset.hex)
        if r then
            local x, y, w, h = wx + item.x, wy + item.y, item.w, item.h
            dxDrawRectangle(x, y, w, h, tocolor(25, 25, 25, 230), true)
            dxDrawRectangle(x + 2, y + 2, w - 4, h - 4, tocolor(r, g, b, 255), true)
        end
    end

    -- Live 3-channel swatch strip on the bottom-right next to Reset button
    local barY = wy + wh - 118
    local bx = wx + 324
    local bw = math.max(24, math.floor((ww - 338) / 3))
    local channels = { "primary", "secondary", "headlight" }
    for idx, ch in ipairs(channels) do
        local r, g, b = getChannelRGB(p, ch)
        local x = bx + (idx - 1) * (bw + 3)
        local border = (p.channel == ch) and tocolor(255, 230, 90, 255) or tocolor(40, 40, 40, 230)
        dxDrawRectangle(x, barY, bw, 24, border, true)
        dxDrawRectangle(x + 2, barY + 2, bw - 4, 20, tocolor(r, g, b, 255), true)
    end
end)

addEventHandler("dyom:started", resourceRoot, function()
    dyomCloseVehicleColorPicker(false)
end, true, "high")

----------------------------------------------------------------------------
