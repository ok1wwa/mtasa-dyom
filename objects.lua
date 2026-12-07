-- Shared Map-Editor Object system:
-- * Compact serialization (mo1|...) persisted inside player.mapObjects
-- * Curated GTA:SA object catalogue (with Breakable presets)
-- * 4 new mission objectives under the "Objects" category:
--     photoObject   (Photograph object)
--     shootObject   (Shoot object)
--     destroyObject (Destroy object — requires Breakable flag)
--     touchObject   (Touch object)
-- * Server-side triggerClientEvent lifecycle bridge for server_objects.lua

DyomObjects = {}
local O = DyomObjects

O.HEADER = "mo1|"
O.MAX_OBJECTS = 80
O.MAX_STRING_LEN = 120000

O.FLAG_BREAKABLE   = 1
O.FLAG_BAR         = 2
O.FLAG_COLLISIONS  = 4
O.FLAG_DOUBLESIDED = 8
O.FLAG_FROZEN      = 16
O.FLAG_ARROW       = 32

O.OBJECTIVE_TYPES = {
    photoObject   = true,
    shootObject   = true,
    destroyObject = true,
    touchObject   = true,
}

O.CATEGORIES = {
    "All",
    "Breakable & Destructible",
    "Barriers & Cover",
    "Props & Targets",
    "Structures & Ramps",
    "Lights & Effects",
}

O.CATALOG = {
    -- Breakable & Destructible
    { model = 1225, name = "Explosive Barrel",    cat = "Breakable & Destructible", breakable = true,  hp = 60,  explosive = true },
    { model = 1676, name = "Gas Pump",            cat = "Breakable & Destructible", breakable = true,  hp = 120, explosive = true },
    { model = 1654, name = "Dynamite / Bomb",     cat = "Breakable & Destructible", breakable = true,  hp = 40,  explosive = true },
    { model = 1224, name = "Large Wooden Crate",  cat = "Breakable & Destructible", breakable = true,  hp = 100 },
    { model = 1221, name = "Small Wooden Crate",  cat = "Breakable & Destructible", breakable = true,  hp = 70 },
    { model = 1220, name = "Cardboard Box",       cat = "Breakable & Destructible", breakable = true,  hp = 40 },
    { model = 1271, name = "Supply Crate",        cat = "Breakable & Destructible", breakable = true,  hp = 100 },
    { model = 1337, name = "Trash Can",           cat = "Breakable & Destructible", breakable = true,  hp = 60 },
    { model = 1226, name = "Street Lamp",         cat = "Breakable & Destructible", breakable = true,  hp = 90 },
    { model = 1423, name = "Wooden Road Barrier", cat = "Breakable & Destructible", breakable = true,  hp = 80 },
    { model = 1422, name = "Small Roadblock",     cat = "Breakable & Destructible", breakable = true,  hp = 60 },
    { model = 1411, name = "Wooden Fence",        cat = "Breakable & Destructible", breakable = true,  hp = 80 },
    { model = 1211, name = "Fire Hydrant",        cat = "Breakable & Destructible", breakable = true,  hp = 70 },
    { model = 1886, name = "Security Camera",     cat = "Breakable & Destructible", breakable = true,  hp = 50 },
    { model = 3031, name = "Satellite Dish",      cat = "Breakable & Destructible", breakable = true,  hp = 200 },
    { model = 2669, name = "Power Generator",     cat = "Breakable & Destructible", breakable = true,  hp = 250, explosive = true },
    { model = 2190, name = "Computer Terminal",   cat = "Breakable & Destructible", breakable = true,  hp = 80 },
    { model = 1747, name = "Television",          cat = "Breakable & Destructible", breakable = true,  hp = 60 },
    { model = 3851, name = "Glass Window Pane",   cat = "Breakable & Destructible", breakable = true,  hp = 40 },
    { model = 2690, name = "Fire Extinguisher",   cat = "Breakable & Destructible", breakable = true,  hp = 50 },
    -- Barriers & Cover
    { model = 1228, name = "Warning Barrier",     cat = "Barriers & Cover", breakable = false, hp = 100 },
    { model = 978,  name = "Concrete Jersey",     cat = "Barriers & Cover", breakable = false, hp = 200 },
    { model = 1237, name = "Street Bollard",      cat = "Barriers & Cover", breakable = false, hp = 100 },
    { model = 1238, name = "Traffic Cone",        cat = "Barriers & Cover", breakable = true,  hp = 30 },
    { model = 2060, name = "Sandbag Wall",        cat = "Barriers & Cover", breakable = false, hp = 250 },
    { model = 971,  name = "Metal Sliding Gate",  cat = "Barriers & Cover", breakable = false, hp = 300 },
    { model = 2957, name = "Warehouse Door",      cat = "Barriers & Cover", breakable = false, hp = 300 },
    { model = 970,  name = "Chainlink Fence",     cat = "Barriers & Cover", breakable = true,  hp = 120 },
    { model = 1282, name = "Steel Post",          cat = "Barriers & Cover", breakable = false, hp = 150 },
    -- Props & Targets
    { model = 1210, name = "Briefcase",           cat = "Props & Targets", breakable = false, hp = 100 },
    { model = 1550, name = "Money Bag",           cat = "Props & Targets", breakable = false, hp = 100 },
    { model = 2332, name = "Steel Safe",          cat = "Props & Targets", breakable = false, hp = 300 },
    { model = 1575, name = "Drug Package",        cat = "Props & Targets", breakable = true,  hp = 50 },
    { model = 2894, name = "Secret Dossier",      cat = "Props & Targets", breakable = false, hp = 50 },
    { model = 1581, name = "Keycard",             cat = "Props & Targets", breakable = false, hp = 50 },
    { model = 2226, name = "Boombox / Radio",     cat = "Props & Targets", breakable = true,  hp = 60 },
    { model = 1583, name = "Shooting Target",     cat = "Props & Targets", breakable = true,  hp = 80 },
    { model = 3082, name = "Weapon Case",         cat = "Props & Targets", breakable = false, hp = 120 },
    -- Structures & Ramps
    { model = 1634, name = "Stunt Ramp",          cat = "Structures & Ramps", breakable = false, hp = 500 },
    { model = 1655, name = "Wooden Jump Ramp",    cat = "Structures & Ramps", breakable = false, hp = 300 },
    { model = 2935, name = "Shipping Container (Red)",   cat = "Structures & Ramps", breakable = false, hp = 500 },
    { model = 2932, name = "Shipping Container (Blue)",  cat = "Structures & Ramps", breakable = false, hp = 500 },
    { model = 2934, name = "Shipping Container (Green)", cat = "Structures & Ramps", breakable = false, hp = 500 },
    { model = 3399, name = "Scaffolding Tower",   cat = "Structures & Ramps", breakable = false, hp = 500 },
    { model = 3279, name = "Guard Watchtower",    cat = "Structures & Ramps", breakable = false, hp = 500 },
    { model = 3924, name = "Helipad Platform",    cat = "Structures & Ramps", breakable = false, hp = 500 },
    -- Lights & Effects
    { model = 1215, name = "Portable Worklight",  cat = "Lights & Effects", breakable = true,  hp = 60 },
    { model = 2887, name = "Area Floodlight",     cat = "Lights & Effects", breakable = true,  hp = 80 },
    { model = 3525, name = "Flaming Torch",       cat = "Lights & Effects", breakable = false, hp = 100 },
    { model = 1318, name = "Arrow Marker Prop",   cat = "Lights & Effects", breakable = false, hp = 100 },
}

O.EXPLOSIVE_MODELS = {
    [1225] = true,
    [1676] = true,
    [1654] = true,
    [2669] = true,
}

O.CATALOG_BY_MODEL = {}
for _, item in ipairs(O.CATALOG) do
    O.CATALOG_BY_MODEL[item.model] = item
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function isFinite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function O.hasFlag(flags, bit)
    return math.floor((flags or 0) / bit) % 2 == 1
end

local function toHexStr(s)
    s = tostring(s or "Object"):gsub("%c", " "):sub(1, 40)
    return (s:gsub(".", function(ch) return ("%02X"):format(ch:byte()) end))
end

local function fromHexStr(h)
    if type(h) ~= "string" or h == "" or (#h % 2) ~= 0 then return "Object" end
    if not h:match("^%x+$") then return "Object" end
    return (h:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end)):gsub("%c", " "):sub(1, 40)
end

-- Security camera properties (a placed object with a `camera` table is a stealth camera).
O.CAMERA_MODEL = 1886
O.CAMERA_ACTIONS = { "fail", "alarm" }
O.CAMERA_FIELDS = {
    { key = "range",        label = "Camera: vision range (m)",            default = 25,  min = 5,   max = 80,  float = true, slider = true },
    { key = "coneAngle",    label = "Camera: cone of vision width (deg)",  default = 60,  min = 10,  max = 170, float = true, slider = true },
    { key = "pitch",        label = "Camera: tilt down (deg)",             default = 20,  min = 0,   max = 80,  float = true, slider = true },
    { key = "sweepAngle",   label = "Camera: sweep angle (deg, 0 = fixed)", default = 0,  min = 0,   max = 360, float = true, slider = true },
    { key = "sweepSeconds", label = "Camera: seconds per sweep",           default = 8,   min = 2,   max = 60,  float = true },
    { key = "spotSeconds",  label = "Camera: time in view before spotted (s)", default = 1.5, min = 0.2, max = 10, float = true },
    { key = "onSpotted",    label = "Camera: when spotted",                default = "fail", values = { "fail", "alarm" } },
    { key = "alarmRadius",  label = "Camera: alarm radius for enemies (m)", default = 60, min = 5,   max = 300 },
    { key = "alarmSeconds", label = "Camera: alarm duration (s)",          default = 20,  min = 3,   max = 300 },
}

function O.defaultCamera()
    local camera = {}
    for _, field in ipairs(O.CAMERA_FIELDS) do camera[field.key] = field.default end
    return camera
end

local function normalizeCamera(raw)
    if type(raw) ~= "table" then return nil end
    local camera = {}
    for _, field in ipairs(O.CAMERA_FIELDS) do
        local value = raw[field.key]
        if field.values then
            camera[field.key] = field.default
            for _, allowed in ipairs(field.values) do
                if value == allowed then camera[field.key] = value end
            end
        else
            camera[field.key] = clamp(tonumber(value) or field.default, field.min, field.max)
        end
    end
    return camera
end

local CAMERA_ORDER = { "range", "coneAngle", "pitch", "sweepAngle", "sweepSeconds", "spotSeconds", "onSpotted", "alarmRadius", "alarmSeconds" }

local function encodeCamera(camera)
    local parts = {}
    for i, key in ipairs(CAMERA_ORDER) do parts[i] = tostring(camera[key]) end
    return table.concat(parts, "~")
end

local function decodeCamera(text)
    if type(text) ~= "string" or text == "" then return nil end
    local raw, i = {}, 0
    for part in (text .. "~"):gmatch("(.-)~") do
        i = i + 1
        local key = CAMERA_ORDER[i]
        if key then raw[key] = (key == "onSpotted") and part or tonumber(part) end
    end
    return normalizeCamera(raw)
end

function O.defaultObject(model, x, y, z, rx, ry, rz, interior)
    local m = math.floor(tonumber(model) or 1225)
    local preset = O.CATALOG_BY_MODEL[m]
    local isBrk = preset and preset.breakable == true or false
    return {
        name = preset and preset.name or ("Object " .. m),
        model = clamp(m, 321, 19999),
        x = tonumber(x) or 0,
        y = tonumber(y) or 0,
        z = tonumber(z) or 0,
        rx = (tonumber(rx) or 0) % 360,
        ry = (tonumber(ry) or 0) % 360,
        rz = (tonumber(rz) or 0) % 360,
        scale = 1.0,
        interior = clamp(math.floor(tonumber(interior) or 0), 0, 255),
        spawn = 0,
        hide = 0,
        breakable = isBrk,
        hp = preset and preset.hp or 100,
        bar = isBrk,
        collisions = true,
        doublesided = false,
        frozen = true,
        arrow = false,
        arrowSize = 1.0,
        arrowColor = "default",
    }
end

function O.normalize(raw)
    if type(raw) ~= "table" then return nil end
    local model = math.floor(tonumber(raw.model) or 1225)
    if model < 321 or model > 19999 then return nil end
    local x, y, z = tonumber(raw.x), tonumber(raw.y), tonumber(raw.z)
    if not (isFinite(x) and isFinite(y) and isFinite(z)) then return nil end
    if math.abs(x) > 8000 or math.abs(y) > 8000 or z < -1000 or z > 8000 then return nil end
    local rx = (tonumber(raw.rx) or 0) % 360
    local ry = (tonumber(raw.ry) or 0) % 360
    local rz = (tonumber(raw.rz ~= nil and raw.rz or raw.rot) or 0) % 360
    local arrowColor = tostring(raw.arrowColor or "default")
    local D = DyomOptions
    if arrowColor ~= "default" and not (D and D.arrowColors and D.arrowColors[arrowColor]) then
        arrowColor = "default"
    end
    return {
        name = tostring(raw.name or ("Object " .. model)):gsub("%c", " "):sub(1, 40),
        model = model,
        x = x, y = y, z = z,
        rx = rx, ry = ry, rz = rz,
        scale = clamp(tonumber(raw.scale) or 1.0, 0.1, 5.0),
        interior = clamp(math.floor(tonumber(raw.interior) or 0), 0, 255),
        spawn = clamp(math.floor(tonumber(raw.spawn) or 0), 0, 100),
        hide = clamp(math.floor(tonumber(raw.hide) or 0), 0, 100),
        breakable = raw.breakable == true,
        hp = clamp(math.floor(tonumber(raw.hp) or 100), 10, 5000),
        bar = raw.bar == true,
        collisions = raw.collisions ~= false,
        doublesided = raw.doublesided == true,
        frozen = raw.frozen ~= false,
        arrow = raw.arrow == true,
        arrowSize = clamp(tonumber(raw.arrowSize) or 1.0, 0.2, 5.0),
        arrowColor = arrowColor,
        camera = normalizeCamera(raw.camera),
    }
end

function O.encode(list)
    if type(list) ~= "table" or #list == 0 then return "" end
    local parts = {}
    local count = math.min(#list, O.MAX_OBJECTS)
    for i = 1, count do
        local obj = O.normalize(list[i])
        if obj then
            local flags = 0
            if obj.breakable   then flags = flags + O.FLAG_BREAKABLE end
            if obj.bar         then flags = flags + O.FLAG_BAR end
            if obj.collisions  then flags = flags + O.FLAG_COLLISIONS end
            if obj.doublesided then flags = flags + O.FLAG_DOUBLESIDED end
            if obj.frozen      then flags = flags + O.FLAG_FROZEN end
            if obj.arrow       then flags = flags + O.FLAG_ARROW end
            local token = ("%d,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%.2f,%s,%s"):format(
                obj.model, obj.x, obj.y, obj.z, obj.rx, obj.ry, obj.rz,
                obj.scale, obj.interior, obj.spawn, obj.hide, flags, obj.hp,
                obj.arrowSize, obj.arrowColor, toHexStr(obj.name)
            )
            if obj.camera then token = token .. "," .. encodeCamera(obj.camera) end
            parts[#parts + 1] = token
        end
    end
    if #parts == 0 then return "" end
    local encoded = O.HEADER .. table.concat(parts, ";")
    if #encoded > O.MAX_STRING_LEN then return nil, "Object data exceeds size limit." end
    return encoded
end

function O.decode(data)
    if data == nil or data == "" then return {} end
    if type(data) ~= "string" then return nil, "Invalid map objects format." end
    if #data > O.MAX_STRING_LEN then return nil, "Map objects data is too large." end
    if data:sub(1, #O.HEADER) ~= O.HEADER then return nil, "Unsupported map objects header." end

    local body = data:sub(#O.HEADER + 1)
    if body == "" then return {} end

    local list = {}
    for token in (body .. ";"):gmatch("(.-);") do
        if token ~= "" then
            if #list >= O.MAX_OBJECTS then return nil, "Too many placed objects (max 80)." end
            local m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex, cam = token:match(
                "^([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]*),([^,]*)$"
            )
            if not m then
                m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex = token:match(
                    "^([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]*)$"
                )
            end
            m, x, y, z = tonumber(m), tonumber(x), tonumber(y), tonumber(z)
            rx, ry, rz, sc = tonumber(rx), tonumber(ry), tonumber(rz), tonumber(sc)
            intId, sp, hd, fl, hp, asz = tonumber(intId), tonumber(sp), tonumber(hd), tonumber(fl), tonumber(hp), tonumber(asz)
            if not (isFinite(m) and isFinite(x) and isFinite(y) and isFinite(z)
                and isFinite(rx) and isFinite(ry) and isFinite(rz) and isFinite(sc)
                and isFinite(intId) and isFinite(sp) and isFinite(hd)
                and isFinite(fl) and isFinite(hp) and isFinite(asz)) then
                return nil, "Placed object contains invalid numbers."
            end
            local obj = O.normalize({
                model = m, x = x, y = y, z = z,
                rx = rx, ry = ry, rz = rz, scale = sc,
                interior = intId, spawn = sp, hide = hd,
                breakable = O.hasFlag(fl, O.FLAG_BREAKABLE),
                bar = O.hasFlag(fl, O.FLAG_BAR),
                collisions = O.hasFlag(fl, O.FLAG_COLLISIONS),
                doublesided = O.hasFlag(fl, O.FLAG_DOUBLESIDED),
                frozen = O.hasFlag(fl, O.FLAG_FROZEN),
                arrow = O.hasFlag(fl, O.FLAG_ARROW),
                hp = hp, arrowSize = asz, arrowColor = acol,
                name = fromHexStr(nhex),
                camera = decodeCamera(cam),
            })
            if not obj then return nil, "Placed object has out-of-range values." end
            list[#list + 1] = obj
        end
    end
    return list
end

function O.inStage(obj, stageIdx)
    if not obj then return false end
    return (obj.spawn or 0) <= stageIdx and ((obj.hide or 0) == 0 or obj.hide >= stageIdx)
end

function O.getMissionObjects(m)
    if type(m) ~= "table" or type(m.player) ~= "table" then return {} end
    local list = O.decode(m.player.mapObjects)
    return list or {}
end

-- Inspector field definitions for editing a placed object
O.inspectorFields = {
    { key = "spawn",       label = "Spawn at objective (0 = start)", default = 0,   min = 0,     max = 100 },
    { key = "hide",        label = "Hide after objective (0 = never)", default = 0, min = 0,     max = 100 },
    { key = "name",        label = "Object name",                    default = "Object", length = 40 },
    { key = "model",       label = "Object model ID",                default = 1225, min = 321,  max = 19999 },
    { key = "x",           label = "Position X",                     default = 0,   min = -8000, max = 8000, float = true },
    { key = "y",           label = "Position Y",                     default = 0,   min = -8000, max = 8000, float = true },
    { key = "z",           label = "Position Z",                     default = 0,   min = -1000, max = 8000, float = true },
    { key = "rx",          label = "Rotation X (pitch)",             default = 0,   min = 0,     max = 360,  float = true, slider = true },
    { key = "ry",          label = "Rotation Y (roll)",              default = 0,   min = 0,     max = 360,  float = true, slider = true },
    { key = "rz",          label = "Rotation Z (yaw)",               default = 0,   min = 0,     max = 360,  float = true, slider = true },
    { key = "scale",       label = "Scale",                          default = 1.0, min = 0.1,   max = 5.0,  float = true, slider = true },
    { key = "breakable",   label = "Breakable (destructible)",       default = false },
    { key = "hp",          label = "Breakable health (HP)",          default = 100, min = 10,    max = 5000 },
    { key = "bar",         label = "Show healthbar (breakable)",     default = true },
    { key = "frozen",      label = "Frozen (static)",                default = true },
    { key = "collisions",  label = "Collisions enabled",             default = true },
    { key = "doublesided", label = "Double-sided rendering",         default = false },
    { key = "arrow",       label = "Show a mission arrow",           default = false },
    { key = "arrowSize",   label = "Arrow size",                     default = 1.0, min = 0.2,   max = 5.0,  float = true },
    { key = "arrowColor",  label = "Arrow colour",                   default = "default",
      values = { "default", "red", "green", "blue", "yellow", "orange", "purple", "white", "cyan", "pink" } },
}

-------------------------------------------------------------------------------
-- Integrate with DyomOptions (options.lua needs zero manual edits)
-------------------------------------------------------------------------------
local D = DyomOptions
if D then
    -- 1. Hidden persistence field on D.player so server.lua cleanMission preserves objects
    if type(D.player) == "table" then
        local exists = false
        for _, field in ipairs(D.player) do
            if field.key == "mapObjects" then exists = true; break end
        end
        if not exists then
            D.player[#D.player + 1] = {
                key = "mapObjects",
                label = "Map Objects",
                default = "",
                length = O.MAX_STRING_LEN,
                hidden = true,
            }
        end
    end

    -- 2. Register the 4 new Object objective types
    D.objectTargets = O.OBJECTIVE_TYPES
    local newTypes = {
        { "photoObject",   "Photograph object" },
        { "shootObject",   "Shoot object" },
        { "destroyObject", "Destroy object" },
        { "touchObject",   "Touch object" },
    }
    for _, row in ipairs(newTypes) do
        D.names[row[1]] = row[2]
        local found = false
        for _, existing in ipairs(D.types) do
            if existing[1] == row[1] then found = true; break end
        end
        if not found then D.types[#D.types + 1] = row end
    end

    local markerColorField = {
        key = "markerColor", label = "Marker colour", default = "default",
        values = { "default", "red", "green", "blue", "yellow", "orange", "purple", "white", "cyan", "pink" },
    }
    local objObjectiveFields = {
        photoObject = {
            { key = "text",      label = "Objective text",                default = "", length = 100 },
            { key = "timeLimit", label = "Time limit (seconds, 0 = off)", default = 0,  min = 0, max = 3600 },
            { key = "target",    label = "Object ID",                     default = 1,  min = 1, max = O.MAX_OBJECTS },
            { key = "maximum",   label = "Camera range (m)",              default = 35, min = 3, max = 100 },
            markerColorField,
        },
        shootObject = {
            { key = "text",      label = "Objective text",                default = "", length = 100 },
            { key = "timeLimit", label = "Time limit (seconds, 0 = off)", default = 0,  min = 0, max = 3600 },
            { key = "target",    label = "Object ID",                     default = 1,  min = 1, max = O.MAX_OBJECTS },
            { key = "hits",      label = "Required hits",                 default = 1,  min = 1, max = 50 },
            markerColorField,
        },
        destroyObject = {
            { key = "text",      label = "Objective text",                default = "", length = 100 },
            { key = "timeLimit", label = "Time limit (seconds, 0 = off)", default = 0,  min = 0, max = 3600 },
            { key = "target",    label = "Object ID (must be Breakable)", default = 1,  min = 1, max = O.MAX_OBJECTS },
            markerColorField,
        },
        touchObject = {
            { key = "text",      label = "Objective text",                default = "", length = 100 },
            { key = "timeLimit", label = "Time limit (seconds, 0 = off)", default = 0,  min = 0, max = 3600 },
            { key = "target",    label = "Object ID",                     default = 1,  min = 1, max = O.MAX_OBJECTS },
            { key = "radius",    label = "Touch radius (m)",              default = 2.0, min = 0.5, max = 15.0, float = true, slider = true },
            markerColorField,
        },
    }

    if type(D.objective) == "function" then
        local origObjective = D.objective
        D.objective = function(kind)
            if objObjectiveFields[kind] then return objObjectiveFields[kind] end
            return origObjective(kind)
        end
    end

    if type(D.inspector) == "function" then
        local origInspector = D.inspector
        D.inspector = function(kind)
            if objObjectiveFields[kind] then return objObjectiveFields[kind] end
            return origInspector(kind)
        end
    end

    -- 3. Validate placed objects & object objectives in D.checkMission
    if type(D.checkMission) == "function" then
        local origCheckMission = D.checkMission
        D.checkMission = function(m)
            local ok, reason = origCheckMission(m)
            if not ok then return ok, reason end

            if type(m) == "table" then
                local raw = type(m.player) == "table" and m.player.mapObjects or ""
                local objs, err = O.decode(raw)
                if not objs then
                    return false, err or "Invalid placed objects."
                end
                local objCount = #(m.objectives or {})
                for i, obj in ipairs(objs) do
                    if obj.spawn > objCount or obj.hide > objCount or (obj.hide > 0 and obj.hide < obj.spawn) then
                        return false, ("Invalid spawn/hide stage on Object #%d (%s)."):format(i, obj.name)
                    end
                end
                for i, o in ipairs(m.objectives or {}) do
                    if o.type == "parallel" then
                        for _, suffix in ipairs({"A","B"}) do
                            local task = D.parallelTasks[o["task"..suffix]]
                            local obj = objs[o["ref"..suffix]]
                            if task.group == "objects" and (not O.inStage(obj,i)
                                or (task.action == "destroy" and not obj.breakable)) then
                                return false, ("Objective #%d. Task %s needs an available object (Breakable for Destroy)."):format(i,suffix)
                            end
                        end
                    end
                    if O.OBJECTIVE_TYPES[o.type] then
                        local targetObj = objs[o.target]
                        if not targetObj then
                            return false, ("Objective #%d. Object ID %s does not exist."):format(i, tostring(o.target))
                        end
                        if not O.inStage(targetObj, i) then
                            return false, ("Objective #%d. Object ID %d is unavailable on this stage."):format(i, o.target)
                        end
                        if o.type == "destroyObject" and not targetObj.breakable then
                            return false, ("Objective #%d. Object ID %d must have the Breakable flag enabled."):format(i, o.target)
                        end
                    end
                end
                if type(O._onMissionValidated) == "function" then
                    O._onMissionValidated(m, objs)
                end
            end
            return true
        end
    end
end

-------------------------------------------------------------------------------
-- Server-side broadcast hook (runs BEFORE server.lua loads)
-------------------------------------------------------------------------------
if not localPlayer and type(triggerClientEvent) == "function" then
    local origTriggerClientEvent = triggerClientEvent
    O._rawTriggerClientEvent = origTriggerClientEvent
    triggerClientEvent = function(...)
        local res = origTriggerClientEvent(...)
        if type(O._onServerBroadcast) == "function" then
            O._onServerBroadcast(...)
        end
        return res
    end
end
