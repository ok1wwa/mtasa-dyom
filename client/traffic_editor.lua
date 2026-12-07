-- Editor "Traffic" category (Set traffic On / Off) in the Objectives tab.
-- The ambient traffic/ped AI itself lives in traffic_paths.lua + traffic_ai.lua.

local T = DyomTraffic
local D = DyomOptions
local L = DyomLayout

-------------------------------------------------------------------------------
-- Integrate "Traffic" category into Mission Editor's Objectives tab
-------------------------------------------------------------------------------
local liveMission = nil
local trafficIntegrated = false
local objCatCombo, objTypeCombo, objTextEdit, objLimitEdit, objListGrid
local origAddObjBtn, customTrafficAddBtn
local TRAFFIC_CAT_INDEX = nil
local TRAFFIC_TYPES_LIST = {
    { "setTraffic", "Set traffic (On / Off)" },
}

local function describeTrafficObjective(o)
    local enabled = (o.trafficEnabled ~= false)
    local d = enabled
        and ("Traffic: ON (cars %.1f, peds %.1f)"):format(tonumber(o.carDensity) or 1.0, tonumber(o.pedDensity) or 0.5)
        or "Traffic: OFF"
    if (o.timeLimit or 0) > 0 then d = d .. " [limit " .. o.timeLimit .. "s]" end
    return d
end

local function patchTrafficGridRows()
    if not isElement(objListGrid) or not liveMission or type(liveMission.objectives) ~= "table" then return end
    local count = guiGridListGetRowCount(objListGrid)
    for i = 1, math.min(count, #liveMission.objectives) do
        local o = liveMission.objectives[i]
        if o and T.OBJECTIVE_TYPES[o.type] then
            guiGridListSetItemText(objListGrid, i - 1, 2, "Traffic", false, false)
            guiGridListSetItemText(objListGrid, i - 1, 3, describeTrafficObjective(o), false, false)
        end
    end
end

local origToJSON = toJSON
toJSON = function(val, compact, pretty)
    if type(val) == "table" and type(val.peds) == "table"
        and type(val.vehicles) == "table" and type(val.objectives) == "table" then
        liveMission = val
        setTimer(patchTrafficGridRows, 0, 1)
    end
    return origToJSON(val, compact, pretty)
end

addEventHandler("dyom:missionData", resourceRoot, function(m)
    if type(m) == "table" then
        liveMission = m
        setTimer(patchTrafficGridRows, 80, 1)
    end
end, true, "low")

local function syncTrafficAddBtn()
    if not (isElement(objCatCombo) and isElement(origAddObjBtn) and isElement(customTrafficAddBtn)) then return end
    local bx, by = guiGetPosition(origAddObjBtn, false)
    local bw, bh = guiGetSize(origAddObjBtn, false)
    guiSetPosition(customTrafficAddBtn, bx, by, false)
    guiSetSize(customTrafficAddBtn, bw, bh, false)

    local isTrf = (guiComboBoxGetSelected(objCatCombo) == TRAFFIC_CAT_INDEX)
    local isNative = (L and type(L.isNative) == "function" and L.isNative()) or false
    guiSetAlpha(customTrafficAddBtn, isNative and 1 or 0)

    if isTrf then
        guiSetVisible(customTrafficAddBtn, true)
        guiBringToFront(customTrafficAddBtn)
        guiSetVisible(origAddObjBtn, not isNative)
    else
        guiSetVisible(customTrafficAddBtn, false)
    end
end

local function integrateTrafficCategory()
    if trafficIntegrated or not L or not isElement(L.objectives) then return end
    local sc = L.scale or 1

    local combos, edits = {}, {}
    for _, child in ipairs(getElementChildren(L.objectives)) do
        local kind = getElementType(child)
        if kind == "gui-combobox" then combos[#combos + 1] = child
        elseif kind == "gui-edit" then edits[#edits + 1] = child
        elseif kind == "gui-gridlist" then objListGrid = child
        elseif kind == "gui-button" and guiGetText(child) == "Add objective" and not origAddObjBtn then
            origAddObjBtn = child
        end
    end

    table.sort(combos, function(a, b) return (guiGetPosition(a, false)) < (guiGetPosition(b, false)) end)
    table.sort(edits,  function(a, b) return select(2, guiGetPosition(a, false)) < select(2, guiGetPosition(b, false)) end)
    objCatCombo, objTypeCombo = combos[1], combos[2]
    objTextEdit, objLimitEdit = edits[1], edits[2]
    if not (isElement(objCatCombo) and isElement(objTypeCombo) and isElement(origAddObjBtn)) then return end

    trafficIntegrated = true
    local cw = guiGetSize(objCatCombo, false)
    guiSetSize(objCatCombo, cw, 260 * sc, false)
    TRAFFIC_CAT_INDEX = guiComboBoxAddItem(objCatCombo, "Original: Traffic")

    local bx, by = guiGetPosition(origAddObjBtn, false)
    local bw, bh = guiGetSize(origAddObjBtn, false)
    customTrafficAddBtn = guiCreateButton(bx, by, bw, bh, "Add objective", false, L.objectives)
    guiSetAlpha(customTrafficAddBtn, 0)
    guiSetVisible(customTrafficAddBtn, false)

    for _, fnName in ipairs({ "useNative", "setTheme", "applyTheme" }) do
        if type(L[fnName]) == "function" then
            local origFn = L[fnName]
            L[fnName] = function(...)
                local res = origFn(...)
                setTimer(syncTrafficAddBtn, 0, 1)
                return res
            end
        end
    end

    addEventHandler("onClientGUIComboBoxAccepted", objCatCombo, function()
        local isTrf = (guiComboBoxGetSelected(objCatCombo) == TRAFFIC_CAT_INDEX)
        if isTrf then
            guiComboBoxClear(objTypeCombo)
            for _, item in ipairs(TRAFFIC_TYPES_LIST) do
                guiComboBoxAddItem(objTypeCombo, item[2])
            end
            guiComboBoxSetSelected(objTypeCombo, 0)
        end
        syncTrafficAddBtn()
    end, false, "low")

    addEventHandler("onClientGUIClick", customTrafficAddBtn, function(btn, state)
        if btn ~= "left" or (state and state ~= "up") then return end
        if not liveMission then
            return outputChatBox("[Editor] Place a player start first.", 120, 220, 255)
        end
        if #liveMission.objectives >= 100 then
            return outputChatBox("[Editor] Objective limit reached (100).", 120, 220, 255)
        end

        local text = isElement(objTextEdit) and (guiGetText(objTextEdit):gsub("[\r\n]", "")) or ""
        local limit = isElement(objLimitEdit) and (tonumber(guiGetText(objLimitEdit)) or 0) or 0
        local newObj = {
            type = "setTraffic",
            text = text,
            timeLimit = math.max(0, math.floor(limit)),
            trafficEnabled = true,
            carDensity = 1.0,
            pedDensity = 0.5,
        }

        local sel = isElement(objListGrid) and (guiGridListGetSelectedItem(objListGrid) + 1) or 0
        local insertIdx = (sel > 0 and sel <= #liveMission.objectives) and (sel + 1) or (#liveMission.objectives + 1)
        table.insert(liveMission.objectives, insertIdx, newObj)

        if isElement(objListGrid) then
            guiGridListClear(objListGrid)
            for i, o in ipairs(liveMission.objectives) do
                local r = guiGridListAddRow(objListGrid)
                guiGridListSetItemText(objListGrid, r, 1, tostring(i), false, false)
                local catName = T.OBJECTIVE_TYPES[o.type] and "Traffic" or "Mission"
                local desc = T.OBJECTIVE_TYPES[o.type] and describeTrafficObjective(o) or (D.names[o.type] or o.type)
                guiGridListSetItemText(objListGrid, r, 2, catName, false, false)
                guiGridListSetItemText(objListGrid, r, 3, desc, false, false)
                guiGridListSetItemText(objListGrid, r, 4, o.text or "", false, false)
            end
            guiGridListSetSelectedItem(objListGrid, insertIdx - 1, 1)
        end

        dyomOpenInspector("Set traffic (On / Off)", D.inspector("setTraffic"), newObj, function(result)
            for k, v in pairs(result) do newObj[k] = v end
            patchTrafficGridRows()
            if isElement(objListGrid) then
                guiGridListSetItemText(objListGrid, insertIdx - 1, 4, newObj.text or "", false, false)
            end
        end)
    end, false)
end

if L and type(L.styleButton) == "function" then
    local origStyle = L.styleButton
    L.styleButton = function(element, parent, label, x, y, w, h)
        local res = origStyle(element, parent, label, x, y, w, h)
        if not trafficIntegrated and parent == L.objectives and label == "Add objective" then
            setTimer(integrateTrafficCategory, 40, 1)
        end
        return res
    end
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    setTimer(integrateTrafficCategory, 450, 1)
end, true, "low")
