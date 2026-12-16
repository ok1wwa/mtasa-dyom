-- Shared vehicle colour helpers, custom RGB hex support, and DyomOptions integration.
-- Supports Primary, Secondary, and Headlight colours (presets + custom #RRGGBB).

DyomColors = {}
local VC = DyomColors

VC.PRESETS = {
    { name = "Default",        hex = "" },
    { name = "Jet Black",      hex = "#101010" },
    { name = "Pure White",     hex = "#F2F2F2" },
    { name = "Silver",         hex = "#AAAFB5" },
    { name = "Graphite",       hex = "#4B5057" },
    { name = "Crimson Red",    hex = "#B42128" },
    { name = "Racing Red",     hex = "#DC1E1E" },
    { name = "Burgundy",       hex = "#611622" },
    { name = "Sunset Orange",  hex = "#D9681F" },
    { name = "Taxi Yellow",    hex = "#EAC02A" },
    { name = "Gold",           hex = "#C8A032" },
    { name = "Lime Green",     hex = "#5CC83C" },
    { name = "Grove Green",    hex = "#2A753F" },
    { name = "Forest Green",   hex = "#194628" },
    { name = "Teal",           hex = "#248C8C" },
    { name = "Sky Blue",       hex = "#4CA8EB" },
    { name = "Royal Blue",     hex = "#2451A1" },
    { name = "Midnight Navy",  hex = "#1E2749" },
    { name = "Ballas Purple",  hex = "#713E88" },
    { name = "Hot Pink",       hex = "#D85C9B" },
    { name = "Chestnut Brown", hex = "#6D452E" },
    { name = "Sand Beige",     hex = "#C7B18E" },
    { name = "Police Blue",    hex = "#1B3B73" },
    { name = "Olive Drab",     hex = "#56633D" },
}

local function clampByte(v)
    v = math.floor((tonumber(v) or 0) + 0.5)
    if v < 0 then return 0 end
    if v > 255 then return 255 end
    return v
end

function VC.parseHex(hex)
    if type(hex) ~= "string" then return nil end
    local r, g, b = hex:match("^%s*#?(%x%x)(%x%x)(%x%x)%s*$")
    if not r then return nil end
    return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
end

function VC.toHex(r, g, b)
    return ("#%02X%02X%02X"):format(clampByte(r), clampByte(g), clampByte(b))
end

function VC.normalizeHex(hex)
    local r, g, b = VC.parseHex(hex)
    if not r then return "" end
    return VC.toHex(r, g, b)
end

function VC.resolveChannel(hexValue, presetName)
    local r, g, b = VC.parseHex(hexValue)
    if r then return { r, g, b } end
    local D = DyomOptions
    if D and D.vehiclePaint and presetName and D.vehiclePaint[presetName] then
        return D.vehiclePaint[presetName]
    end
    return nil
end

local D = DyomOptions
if D then
    local colorFields = {
        { key = "paintPrimaryHex",   label = "Primary hex (#RRGGBB)",   default = "", length = 7, hidden = true },
        { key = "paintSecondaryHex", label = "Secondary hex (#RRGGBB)", default = "", length = 7, hidden = true },
        { key = "headlightHex",      label = "Headlight hex (#RRGGBB)", default = "", length = 7, hidden = true },
    }

    if type(D.vehicles) == "table" then
        local existing = {}
        for _, field in ipairs(D.vehicles) do existing[field.key] = true end
        local insertPos = #D.vehicles + 1
        for i, field in ipairs(D.vehicles) do
            if field.key == "paintSecondary" then
                insertPos = i + 1
                break
            end
        end
        for _, cf in ipairs(colorFields) do
            if not existing[cf.key] then
                table.insert(D.vehicles, insertPos, cf)
                insertPos = insertPos + 1
            end
        end
    end

    D.applyVehiclePaint = function(vehicle, data)
        if not isElement(vehicle) or type(data) ~= "table" then return end
        local primary = VC.resolveChannel(data.paintPrimaryHex, data.paintPrimary)
        local secondary = VC.resolveChannel(data.paintSecondaryHex, data.paintSecondary)
        if primary or secondary then
            local colors = { getVehicleColor(vehicle, true) }
            for i = 1, 3 do
                if primary then colors[i] = primary[i] end
                if secondary then colors[i + 3] = secondary[i] end
            end
            setVehicleColor(vehicle, unpack(colors))
        end
        local hr, hg, hb = VC.parseHex(data.headlightHex)
        if hr then
            setVehicleHeadLightColor(vehicle, hr, hg, hb)
        end
    end

    if type(D.checkMission) == "function" then
        local origCheckMission = D.checkMission
        D.checkMission = function(m)
            if type(m) == "table" then
                for i, v in ipairs(m.vehicles or {}) do
                    if type(v) == "table" then
                        for _, k in ipairs({ "paintPrimaryHex", "paintSecondaryHex", "headlightHex" }) do
                            if v[k] and v[k] ~= "" then
                                local norm = VC.normalizeHex(v[k])
                                if norm == "" then
                                    return false, ("Vehicle ID %d has an invalid colour code."):format(i)
                                end
                                v[k] = norm
                            end
                        end
                    end
                end
            end
            return origCheckMission(m)
        end
    end
end
