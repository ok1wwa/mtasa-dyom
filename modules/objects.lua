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
O.MAX_OBJECTS = 100
-- DYOM 8.1 missions hold 100 placed objects plus one per object objective (server_legacy.lua): up to 200
O.MAX_LEGACY_OBJECTS = 200
O.MAX_STRING_LEN = 120000

O.FLAG_BREAKABLE   = 1
O.FLAG_BAR         = 2
O.FLAG_COLLISIONS  = 4
O.FLAG_DOUBLESIDED = 8
O.FLAG_FROZEN      = 16
O.FLAG_ARROW       = 32
-- Objects are double-sided unless this says otherwise: missions from before have neither flag.
O.FLAG_SINGLESIDED = 64

O.OBJECTIVE_TYPES = {
    photoObject   = true,
    shootObject   = true,
    destroyObject = true,
    touchObject   = true,
}

O.CATEGORY_ORIGINAL = "Original DYOM"
O.CATEGORY_ALL = "All other objects"
O.CATEGORIES = {
    O.CATEGORY_ORIGINAL,
    O.CATEGORY_ALL,
    "Breakable & Destructible",
    "Barriers & Cover",
    "Props & Targets",
    "Structures & Ramps",
    "Lights & Effects",
}

-- Object models of the original DYOM 8.1, in DYOM order (number 1-387). They are looked up by model name on the
-- client (engineGetModelIDFromName), so the list needs no model IDs.
O.ORIGINAL_NAMES = {
    "CJ_MONEY_BAG", "TRAFFICCONE", "CLOTHESP", "GREEN_GLOOP", "BRIEFCASE", "KMB_RHYMESBOOK",
    "IMY_SHASH_WALL", "HEALTH", "BODYARMOUR", "BRIBE", "KEYCARD", "GUNPARA",
    "INFO", "CAMERAPICKUP", "MONEY", "CIGAR_GLOW", "WATERJUMP1", "LANDJUMP2",
    "WATERJUMPX2", "DYN_RAMP", "AD_JUMP", "ROADWORKBARRIER1", "DYN_ROADBARRIER_2", "DYN_ROADBARRIER_3",
    "DYN_ROADBARRIER_4", "IMY_TRACK_BARRIER", "BARRIER_4ANDY", "WS_APGATE", "GATE_AUTOL", "GATE_AUTOR",
    "WONGS_GATE", "CT_GATEXR", "KMB_SHUTTER", "SFCOPDR", "AD_FLATDOOR", "KB_BANDIT_U",
    "ROULETTE_TBL", "OTB_MACHINE", "CJ_COIN_OP_3", "CJ_COIN_OP_2", "CJ_COIN_OP_1", "CJ_COIN_OP",
    "SWANK_CONSOLE", "SNESISH", "LOW_CONSOLE", "VENDMACHFD", "VENDIN3", "CJ_SPRUNK1",
    "CJ_CANDYVENDOR", "CJ_EXT_CANDY", "CJ_EXT_SPRUNK", "ICESCART_PROP", "CHILLIDOGCART", "NOODLECART_PROP",
    "GYM_BIKE", "GYM_BENCH1", "GYM_TREADMILL", "GYM_MAT1", "BSKBALL_LAX", "VGSXREFBBALLNET",
    "VGSXREFBBALLNET2", "K_POOLTABLESM", "NEIL_SLOT", "CJ_SLOT_BANK", "BLCK_JACK", "WHEEL_O_FORTUNE",
    "WOODENBOX", "NF_BLACKBOARD", "GEN_DOOREXT03", "GEN_DOOREXT07", "GEN_DOORSHOP02", "GEN_DOOREXT04",
    "GEN_DOORSHOP3", "CUNTGIRLDOOR", "PIZZAHIGH", "CJ_PIZZA_1", "CJ_PIZZA_2", "BURGERHIGH",
    "CJ_BURG_1", "CJ_BURG_2", "CIGAR", "TRDCSGRGDOOR_LVS", "CR_DOOR_01", "CR_DOOR_03",
    "SHUTTER_VEGAS", "CR1_DOOR", "A51_BLASTDOORR", "A51_BLASTDOORL", "A51_LABDOOR", "A51_JETDOOR",
    "PORTAKABIN", "FREIGHT_SFW_DOOR", "AB_CASDORLOK", "IMY_SHASH_WALL", "TWRCRANE_M_04", "TWRCRANE_M_01",
    "A51_VENTCOVERB", "CARRIER_DOOR_SFSE", "CARRIER_LIFT2_SFSE", "CARRIER_LIFT1_SFSE", "GWFORUM1_LAE", "GANGSHOPS4_LAE2",
    "K_POOLQ", "K_POOLBALLCUE", "K_POOLBALLSPT01", "K_POOLBALLSPT02", "K_POOLBALLSPT03", "K_POOLBALLSPT04",
    "K_POOLBALLSPT05", "K_POOLBALLSPT06", "K_POOLBALLSPT07", "K_POOLBALL8", "K_POOLBALLSTP01", "K_POOLBALLSTP02",
    "K_POOLBALLSTP03", "K_POOLBALLSTP04", "K_POOLBALLSTP05", "K_POOLBALLSTP06", "K_POOLBALLSTP07", "K_POOLQ2",
    "DYN_WINE_BIG", "KB_BEER", "CASKET_LAW", "BD_WINDOW", "CR_AMMOBOX", "BD_WINDOW_SHATTER",
    "SEC_KEYPAD", "KMB_RAMP", "IMCMPTRKDRL_LAS", "IMCMPTRKDRR_LAS", "IMCOMPMOVEDR1_LAS", "BARREL4",
    "IMY_BBOX", "IMY_LA_DOOR", "DB_AMMO", "MED_BED_8", "CR_GUNCRATE", "GUNBOX",
    "TMP_BIN", "AMMOTRN_OBJ", "KMB_FRONTGATE", "WAREHOUSE_DOOR2B", "WAREHOUSE_DOOR1", "CJ_CARDBRD_PICKUP",
    "CM_BOX", "FAKE_MULE_COL", "CARDBOARDBOX2", "LAE_SMOKECUTSCENE", "IMMMCRAN", "KMB_SKIP",
    "STORM_DRAIN_COVER", "WHEEL_OR1", "DYN_WOODPILE2", "KMB_RHYMESBOOK", "CJ_JUICE_CAN", "KMB_GOFLAG",
    "IMY_SKYLIGHT", "KMB_TROLLEY", "LXR_MOTEL_DOORSIM", "LXR_MOTELVENT", "DYN_SCAFFOLD_4B", "MUNCH_DONUT",
    "WD_FENCE_ANIM", "CHOPCOP_ARMR", "CHOPCOP_LEGR", "CHOPCOP_HEAD", "CHOPCOP_TORSO", "CHOPCOP_ARML",
    "CHOPCOP_LEGL", "DYN_SCAFFOLD_3B", "KMB_ATM1", "KMB_ATM2", "KMB_ATM3", "MTSAFE",
    "MAN_SAFENEW", "KEV_SAFE", "RIDER1_DOOR", "KMB_MARIJUANA", "SW_HAYBREAK02", "GRASSPLANT",
    "PARKBENCH1", "PORTALOO", "CLOTHESP", "LAMPPOST3", "CT_STALL1", "CT_TABLE",
    "CHINATGARAGEDOOR", "CHINA_TOWN_GATEB", "A51_SPOTBASE", "A51_SPOTHOUSING", "A51_SPOTBULB", "KMB_CONTAINER_RED",
    "CJ_CHRIS_CRATE", "CJ_CHRIS_CRATE_LD", "CJ_CHRIS_CRATE_RD", "CJ_PADLOCK", "MOBILE1993B", "KMB_PACKET",
    "NTO_B_S", "CARDBOARDBOX", "DYN_DUMPSTER", "KMB_CONTAINER_BLUE", "KMB_CONTAINER_YEL", "KMB_CONTAINER_OPEN",
    "TEMP_STINGER2", "TRAFFICCONE", "GARYS_LUV_RAMP", "AD_ROADMARK1", "AD_ROADMARK2", "AD_FINISH",
    "MINIGUN_BASE", "WONGS_ERECTION", "WONGS_ERECTION2", "RCBOMB", "BARREL2", "MINI_MAGNET",
    "KMB_PLANK", "KMB_HOLDALL", "KMB_PARACHUTE", "AMMO_CAPSULE", "BARREL1", "KB_BARREL",
    "CR_CRATESTACK", "D9_RUNWAY", "CARGO_TEST", "CARGO_STUFF", "CARGO_STORE", "KMILITARY_CRATE",
    "KMILITARY_BASE", "BLOCKPALLET", "TEMP_CRATE1", "K_SMASHBOXES", "K_CARGO1", "K_CARGO4",
    "BASEJUMP_TARGET", "DES_QUARRYGATE2", "DES_QUARRYGATE", "CJ_DYN_PLUNGE_1", "DYNAMITE", "DYNO_BOX_A",
    "DYNO_BOX_B", "PRIVATESIGN3", "PRIVATESIGN1", "CJ_CHIP_MAKER_BITS", "CJ_CHIP_MAKER", "CJ_WHEELCHAIR1",
    "AB_CARCASS", "AB_HOOK", "FREEZER_DOOR", "CJ_MEAT_BAG_1", "CJ_MEAT_1", "CJ_MEAT_2",
    "JET_BAGGAGE_DOOR", "JET_INTERIOR", "SMLPLANE_DOOR", "JET_DOOR", "SMASH_BOX_STAY", "SMASH_BOX_BRK",
    "SMASHBOXPILE", "ST_ARCH_PLAN", "GEN_DOORINT01", "KMB_LOCKEDDOOR", "DYN_AIRCON", "GENERATOR_BIG",
    "AB_VAULTDOOR", "GENERATOR_BIG_D", "CARGO_REAR", "D9_RAMP", "OPMANS01_CUNTE", "MISSILE_07_SFXR",
    "KMB_KEYPAD", "BBALL_INGAME", "LA_FUCKCAR1", "LA_FUCKCAR2", "TARGET_FRAME", "TARGET_LLEG",
    "TARGET_RLEG", "TARGET_LTORSO", "TARGET_RTORSO", "TARGET_LARM", "TARGET_RARM", "TARGET_HEAD",
    "DEAD_TIED_COP", "DYN_QUARRYROCK03", "BLACKBAG2", "DYN_WOODPILE", "DYN_QUARRYROCK02", "BOUY",
    "BB_PICKUP", "CHIP_STACK07", "CHIP_STACK08", "CHIP_STACK12", "CHIP_STACK09", "CHIP_STACK11",
    "WHEEL_WEE", "ROULETTE_MARKER", "KMB_BPRESS", "BEACHTOWEL01", "BEACHTOWEL03", "BEACHTOWEL04",
    "KMB_DUMBBELL_R", "KMB_DUMBBELL_L", "BBALL_COL", "KMB_ROCK", "CHIP_STACK10", "CHIP_STACK13",
    "CHIP_STACK14", "WHEEL_SUPPORT", "WHEEL_TABLE", "CLICKER", "CJ_FF_TILL_QUE", "CJ_BURG_CHAIR",
    "CJ_PIZZA_CHAIR", "CJ_PIZZA_CHAIR2", "CJ_PIZZA_CHAIR3", "CJ_BARSTOOL", "CJ_BINCO_DOOR", "CJ_SUBURB_DOOR_2",
    "CJ_PRO_DOOR_01", "CJ_GAP_DOOR_", "CJ_VICTIM_DOOR", "CJ_DS_DOOR", "PIZZALOW", "PIZZAMED",
    "PIZZA_HEALTHY", "CLUCKLOW", "CLUCKMED", "CLUCKHIGH", "CLUCK_HEALTHY", "BURGERLOW",
    "BURGERMED", "BURGER_HEALTHY", "POLICE_BARRIER", "LAESKATETUBE1", "SFSE_ROADBLOCK5", "SFSE_ROADBLOCK2",
    "SUB_ROADRIGHT", "SUB_ROADLEFT", "ESCL_SINGLELA", "FER_CARS3_SFE", "VICJUMP_SFE", "OTTOS_RAMP",
    "ODRAMPBIT", "IMCOMPSTRS02", "LHROOFST14", "A51_SPOTTOWER", "DK_CARGOSHP03D", "W7BARK",
    "NWDKBRIDD_LAS2", "SW_JETTY", "LOOPBIG", "LOOPWEE", "KICKRAMP06", "SF_JUMP",
    "CONCPIPE_SFXRF", "ELECSTIONV_SFS", "DES_GUNBLDG01", "CRGOSTNTRMP", "SW_CONT05", "LAS2DKWAR04",
    "SFNVILLA001_CM", "VGSSREDBRIX02", "DES_INDRUIN02", "DES_PUEBLO3", "DES_PUEBLO4", "DES_PUEBLO06",
    "DES_PUEBLO1", "BIGHANGAR1_SFX", "GAZ4_LAW", "CHATEAU01_LAWN", "COMPBIGHO2_LAE", "COMPMEDHOS4_LAE",
    "LOGCABINN01", "OFFICEDESK1", "KB_SWIVELCHAIR2", "DYN_TABLE_03", "MRK_SEATING1", "MRK_BED1",
    "VEG_TREEA3", "VEG_PALWEE01", "VEG_PALMBIG14", "SJMCACTI03", "PINETREE01", "FIRTREE2",
    "SM_VEG_TREE5", "AW_STREETTREE1", "SUBMARR_SFE",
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

-- The editor's single-line fields use a byte limit. Keep the last complete
-- UTF-8 character when a catalogue name or an imported label is too long.
local function objectName(s)
    s = tostring(s or "Object"):gsub("%c"," ")
    local n = 40
    if #s <= n then return s end
    while n > 0 and s:byte(n+1) >= 128 and s:byte(n+1) < 192 do n=n-1 end
    return s:sub(1,n)
end

local function toHexStr(s)
    s = objectName(s)
    return (s:gsub(".", function(ch) return ("%02X"):format(ch:byte()) end))
end

local function fromHexStr(h)
    if type(h) ~= "string" or h == "" or (#h % 2) ~= 0 then return "Object" end
    if not h:match("^%x+$") then return "Object" end
    return objectName((h:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end)))
end

-- Security camera properties (a placed object with a `camera` table is a stealth camera).
-- Route movement: a placed object travels along waypoints (server-driven, synced), optionally facing the way it
-- travels and/or spinning. Objects with no waypoints but a spin simply rotate in place.
O.MOVE_MODES = { "once", "loop", "pingpong" }
O.MAX_ROUTE_POINTS = 14
O.MOVE_FIELDS = {
    { key = "speed",     label = "Route: speed (m/s)",                     default = 5,      min = 0.2,  max = 60,  float = true },
    { key = "mode",      label = "Route: mode",                            default = "loop", values = O.MOVE_MODES },
    { key = "face",      label = "Route: face the direction of travel",    default = true },
    { key = "yawOffset", label = "Route: facing offset (deg)",             default = 0,      min = 0,    max = 360, float = true, slider = true },
    { key = "spin",      label = "Spin around Z (deg/s, 0 = off)",         default = 0,      min = -360, max = 360, float = true },
    { key = "pause",     label = "Route: pause at each point (s)",         default = 0,      min = 0,    max = 60,  float = true },
    { key = "zOffset",   label = "Route: height offset (m)",               default = 0,      min = -100, max = 100, float = true },
}

local function normalizeMove(raw)
    if type(raw) ~= "table" then return nil end
    local move = { points = {} }
    for _, field in ipairs(O.MOVE_FIELDS) do
        local value = raw[field.key]
        if field.values then
            move[field.key] = field.default
            for _, allowed in ipairs(field.values) do if value == allowed then move[field.key] = value end end
        elseif type(field.default) == "boolean" then
            if value == nil then value = field.default end
            move[field.key] = value == true or value == 1 or value == "1"
        else
            move[field.key] = clamp(tonumber(value) or field.default, field.min, field.max)
        end
    end
    for _, p in ipairs(type(raw.points) == "table" and raw.points or {}) do
        if #move.points >= O.MAX_ROUTE_POINTS then break end
        local x, y, z = tonumber(p[1]), tonumber(p[2]), tonumber(p[3])
        if x and y and z and x == x and y == y and z == z and math.abs(x) <= 8000 and math.abs(y) <= 8000
            and z >= -1000 and z <= 8000 then
            local point = { x, y, z }
            -- optional absolute rotation the object turns to at this point (nil = automatic facing)
            local rx, ry, rz = tonumber(p[4]), tonumber(p[5]), tonumber(p[6])
            if rx and ry and rz and rx == rx and ry == ry and rz == rz then
                point[4], point[5], point[6] = rx % 360, ry % 360, rz % 360
            end
            move.points[#move.points + 1] = point
        end
    end
    if #move.points == 0 and move.spin == 0 then return nil end
    return move
end
O.normalizeMove = normalizeMove

local function encodeMove(move)
    local pts = {}
    for i, p in ipairs(move.points) do
        pts[i] = ("%.2f:%.2f:%.2f"):format(p[1], p[2], p[3])
        if p[4] then pts[i] = pts[i] .. (":%.1f:%.1f:%.1f"):format(p[4], p[5], p[6]) end
    end
    return ("%.2f!%s!%d!%.1f!%.1f!%.1f!%.2f!%s"):format(move.speed, move.mode, move.face and 1 or 0,
        move.yawOffset, move.spin, move.pause, move.zOffset, table.concat(pts, "/"))
end

local function decodeMove(text)
    if type(text) ~= "string" or text == "" then return nil end
    local sp, mode, face, yaw, spin, pause, zoff, pts = text:match(
        "^([^!]*)!([^!]*)!([^!]*)!([^!]*)!([^!]*)!([^!]*)!([^!]*)!(.*)$")
    if not sp then return nil end
    local raw = { speed = tonumber(sp), mode = mode, face = face == "1", yawOffset = tonumber(yaw),
        spin = tonumber(spin), pause = tonumber(pause), zOffset = tonumber(zoff), points = {} }
    for part in (pts .. "/"):gmatch("(.-)/") do
        local num = "([%-%d%.]+)"
        local x, y, z, rx, ry, rz = part:match("^" .. num .. ":" .. num .. ":" .. num .. ":" .. num .. ":" .. num .. ":" .. num .. "$")
        if not x then x, y, z = part:match("^" .. num .. ":" .. num .. ":" .. num .. "$") end
        if x then raw.points[#raw.points + 1] = { tonumber(x), tonumber(y), tonumber(z), tonumber(rx), tonumber(ry), tonumber(rz) } end
    end
    return normalizeMove(raw)
end

-- Effect objects: an invisible placed point that runs a fire / explosion / smoke effect while it is active
-- (between its Spawn and Hide objective). No server object; fires and visual effects run on the clients.
O.EFFECT_MODEL = 1318   -- arrow, only a marker for the editor
O.EXPLOSION_NAMES = { "grenade", "molotov", "rocket", "rocket_weak", "car", "car_quick", "boat", "heli", "mine",
    "object", "tank_grenade", "small", "tiny" }
O.EXPLOSION_TYPES = { grenade = 0, molotov = 1, rocket = 2, rocket_weak = 3, car = 4, car_quick = 5, boat = 6, heli = 7,
    mine = 8, object = 9, tank_grenade = 10, small = 11, tiny = 12 }
O.EFFECT_KINDS = { "explosion", "burning_fire", "fire", "flame", "fire_med", "fire_large", "explosion_small",
    "explosion_medium", "explosion_large", "explosion_fuel_car", "smoke30lit", "smoke30m", "smoke50lit", "smoke_flare",
    "riot_smoke", "teargas", "vent", "water_hydrant", "water_splash_big", "shootlight", "heli_dust", "extinguisher",
    "blood_heli", "insects",
    -- the rest of the game's effects (DYOM 8.1 offers all of them; legacy missions use them too)
    "camflash", "coke_puff", "explosion_crate", "explosion_door", "exhale", "gunflash", "gunsmoke", "puke",
    "tank_fire", "tree_hit_fir", "tree_hit_palm", "water_splash", "water_splsh_sml", "water_swim", "wallbust",
    "boat_prop", "carwashspray", "cement", "cloudfast", "coke_trail", "cigarette_smoke", "flamethrower", "fire_bike",
    "fire_car", "jetpack", "jetthrust", "nitro", "molotov_flame", "overheat_car", "prt_boatsplash", "prt_gunshell",
    "prt_sand", "prt_sand2", "prt_smoke_huge", "prt_spark", "prt_spark_2", "prt_splash", "prt_watersplash",
    "prt_wheeldirt", "petrolcan", "spraycan", "teargasAD", "vent2", "water_ripples", "water_speed", "waterfall_end",
    "water_fnt_tme", "water_fountain", "WS_factorysmoke" }
O.EFFECT_FIELDS = {
    { key = "kind",          label = "Effect: type",                              default = "smoke30m", values = O.EFFECT_KINDS },
    { key = "explosionType", label = "Effect: explosion type (explosion only)",   default = "grenade",  values = O.EXPLOSION_NAMES },
    { key = "fireSize",      label = "Effect: fire size (burning_fire only)",     default = 1.8,  min = 0.5, max = 5,   float = true },
    { key = "repeatSeconds", label = "Effect: repeat every (s, 0 = play once)",   default = 0,    min = 0,   max = 300, float = true },
}

function O.defaultEffect()
    local fx = {}
    for _, field in ipairs(O.EFFECT_FIELDS) do fx[field.key] = field.default end
    return fx
end

local function normalizeEffect(raw)
    if type(raw) ~= "table" then return nil end
    local fx = {}
    for _, field in ipairs(O.EFFECT_FIELDS) do
        local value = raw[field.key]
        if field.values then
            fx[field.key] = field.default
            for _, allowed in ipairs(field.values) do if value == allowed then fx[field.key] = value end end
        else
            fx[field.key] = clamp(tonumber(value) or field.default, field.min, field.max)
        end
    end
    return fx
end

local EFFECT_ORDER = { "kind", "explosionType", "fireSize", "repeatSeconds" }
local function encodeEffect(fx)
    local parts = {}
    for i, key in ipairs(EFFECT_ORDER) do parts[i] = tostring(fx[key]) end
    return table.concat(parts, "~")
end
local function decodeEffect(text)
    if type(text) ~= "string" or text == "" then return nil end
    local raw, i = {}, 0
    for part in (text .. "~"):gmatch("(.-)~") do
        i = i + 1
        local key = EFFECT_ORDER[i]
        if key then raw[key] = (key == "kind" or key == "explosionType") and part or tonumber(part) end
    end
    return normalizeEffect(raw)
end

-- Sound objects: an invisible placed point that plays a sound (mp3 / ogg link, Drive / Dropbox or YouTube) in 3D while
-- it is active (between its Spawn and Hide objective). The sound gets quieter with distance and is silent beyond
-- its radius. No server object; the sound is played on the clients.
O.SOUND_MODEL = 1318   -- arrow, only a marker for the editor
O.SOUND_FIELDS = {
    { key = "url",    label = "Audio source", default = "", length = 400, filePicker = true },
    { key = "volume", label = "Volume (%)", default = 50, min = 0, max = 100 },
    { key = "radius", label = "Radius (m)", default = 40, min = 5, max = 300, float = true },
    { key = "loop",   label = "Loop",       default = true },
}

function O.defaultSound()
    local snd = {}
    for _, field in ipairs(O.SOUND_FIELDS) do snd[field.key] = field.default end
    return snd
end

local function normalizeSound(raw)
    if type(raw) ~= "table" then return nil end
    local url = tostring(raw.url or "")
    local D = DyomOptions
    if D and D.musicUrl then url = D.musicUrl(url) or "" end
    return {
        url = url,
        volume = clamp(math.floor(tonumber(raw.volume) or 50), 0, 100),
        radius = clamp(tonumber(raw.radius) or 40, 5, 300),
        loop = raw.loop ~= false and raw.loop ~= 0,
    }
end

local SOUND_PREFIX = "snd~"
local function hexText(text)   -- links are longer than names, so they get their own hex helpers
    return (tostring(text):sub(1, 400):gsub(".", function(ch) return ("%02X"):format(ch:byte()) end))
end
local function unhexText(hex)
    if type(hex) ~= "string" or #hex % 2 ~= 0 or (hex ~= "" and not hex:match("^%x+$")) then return "" end
    return (hex:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end))
end
local function encodeSound(snd)
    return SOUND_PREFIX .. hexText(snd.url) .. "~" .. snd.volume .. "~" .. ("%.1f"):format(snd.radius) .. "~" .. (snd.loop and 1 or 0)
end
local function decodeSound(text)
    if type(text) ~= "string" or text:sub(1, #SOUND_PREFIX) ~= SOUND_PREFIX then return nil end
    local url, volume, radius, loop = text:sub(#SOUND_PREFIX + 1):match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)$")
    if not url then return nil end
    return normalizeSound({ url = unhexText(url), volume = tonumber(volume), radius = tonumber(radius), loop = tonumber(loop) ~= 0 })
end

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
        bar = false,
        collisions = true,
        doublesided = true,
        frozen = true,
        arrow = false,
        arrowSize = 1.0,
        arrowColor = "default",
        car = 0, ax = 0, ay = 0, az = 0, arx = 0, ary = 0, arz = 0,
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
    -- attached to a mission vehicle (not for cameras and effects; an attached object has no route of its own)
    local attachedTo = (raw.camera or raw.effect or raw.sound) and 0 or clamp(math.floor(tonumber(raw.car) or 0), 0, 50)
    local D = DyomOptions
    if arrowColor ~= "default" and not (D and D.arrowColors and D.arrowColors[arrowColor]) then
        arrowColor = "default"
    end
    return {
        name = objectName(raw.name or ("Object " .. model)),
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
        doublesided = raw.doublesided ~= false,
        frozen = raw.frozen ~= false,
        arrow = raw.arrow == true,
        arrowSize = clamp(tonumber(raw.arrowSize) or 1.0, 0.2, 5.0),
        arrowColor = arrowColor,
        camera = normalizeCamera(raw.camera),
        effect = normalizeEffect(raw.effect),
        sound = normalizeSound(raw.sound),
        move = (not raw.camera and not raw.effect and not raw.sound and attachedTo == 0) and normalizeMove(raw.move) or nil,
        car = attachedTo,
        ax = clamp(tonumber(raw.ax) or 0, -30, 30), ay = clamp(tonumber(raw.ay) or 0, -30, 30),
        az = clamp(tonumber(raw.az) or 0, -30, 30),
        arx = (tonumber(raw.arx) or 0) % 360, ary = (tonumber(raw.ary) or 0) % 360, arz = (tonumber(raw.arz) or 0) % 360,
    }
end

function O.encode(list)
    if type(list) ~= "table" or #list == 0 then return "" end
    local parts = {}
    if #list > O.MAX_OBJECTS then return nil, ("Object limit reached (%d)."):format(O.MAX_OBJECTS) end
    for i = 1, #list do
        -- Skipping a row would redirect every higher numbered objective.
        local obj = O.normalize(list[i])
        if not obj then return nil, ("Check the model and position of object #%d."):format(i) end
        local flags = 0
        if obj.breakable   then flags = flags + O.FLAG_BREAKABLE end
        if obj.bar         then flags = flags + O.FLAG_BAR end
        if obj.collisions  then flags = flags + O.FLAG_COLLISIONS end
        flags = flags + (obj.doublesided and O.FLAG_DOUBLESIDED or O.FLAG_SINGLESIDED)
        if obj.frozen      then flags = flags + O.FLAG_FROZEN end
        if obj.arrow       then flags = flags + O.FLAG_ARROW end
        local token = ("%d,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%.2f,%s,%s"):format(
            obj.model, obj.x, obj.y, obj.z, obj.rx, obj.ry, obj.rz,
            obj.scale, obj.interior, obj.spawn, obj.hide, flags, obj.hp,
            obj.arrowSize, obj.arrowColor, toHexStr(obj.name)
        )
        if obj.car > 0 then
            token = token .. ",,," .. "," .. ("%d:%.3f:%.3f:%.3f:%.2f:%.2f:%.2f"):format(
                obj.car, obj.ax, obj.ay, obj.az, obj.arx, obj.ary, obj.arz)
        elseif obj.sound then
            token = token .. ",,," .. encodeSound(obj.sound)
        elseif obj.effect then
            token = token .. ",,," .. encodeEffect(obj.effect)
        elseif obj.move then
            token = token .. "," .. (obj.camera and encodeCamera(obj.camera) or "") .. "," .. encodeMove(obj.move)
        elseif obj.camera then
            token = token .. "," .. encodeCamera(obj.camera)
        end
        parts[#parts + 1] = token
    end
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
            -- reading accepts a converted DYOM mission's 200; an editor mission is held to 100 in D.checkMission
            if #list >= O.MAX_LEGACY_OBJECTS then return nil, "Too many placed objects (max 200)." end
            local base = string.rep("([^,]+),", 15) .. "([^,]*)"
            local att
            local m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex, cam, mv, fx
            m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex, cam, mv, fx, att = token:match("^" .. base .. ",([^,]*),([^,]*),([^,]*),([^,]*)$")
            if not m then
                m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex, cam, mv, fx = token:match("^" .. base .. ",([^,]*),([^,]*),([^,]*)$")
            end
            if not m then
                m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex, cam, mv = token:match("^" .. base .. ",([^,]*),([^,]*)$")
            end
            if not m then
                m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex, cam = token:match("^" .. base .. ",([^,]*)$")
            end
            if not m then
                m, x, y, z, rx, ry, rz, sc, intId, sp, hd, fl, hp, asz, acol, nhex = token:match("^" .. base .. "$")
            end
            local attach = {}
            if att and att ~= "" then
                local car, ax, ay, az, arx, ary, arz = att:match("^([^:]*):([^:]*):([^:]*):([^:]*):([^:]*):([^:]*):([^:]*)$")
                attach = { car = tonumber(car), ax = tonumber(ax), ay = tonumber(ay), az = tonumber(az),
                    arx = tonumber(arx), ary = tonumber(ary), arz = tonumber(arz) }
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
                doublesided = not O.hasFlag(fl, O.FLAG_SINGLESIDED),
                frozen = O.hasFlag(fl, O.FLAG_FROZEN),
                arrow = O.hasFlag(fl, O.FLAG_ARROW),
                hp = hp, arrowSize = asz, arrowColor = acol,
                name = fromHexStr(nhex),
                camera = decodeCamera(cam),
                move = decodeMove(mv),
                effect = not decodeSound(fx) and decodeEffect(fx) or nil,
                sound = decodeSound(fx),
                car = attach.car, ax = attach.ax, ay = attach.ay, az = attach.az,
                arx = attach.arx, ary = attach.ary, arz = attach.arz,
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

-- Sound, effect and security camera models only exist in the editor.
-- When a vehicle disappears, its attached objects disappear with it.
function O.isTarget(spec,stage,vehicles)
    if type(spec) ~= "table" or spec.camera or spec.sound or spec.effect then return false end
    if not stage then return true end
    return O.inStage(spec,stage) and ((spec.car or 0) == 0 or O.inStage(vehicles and vehicles[spec.car],stage))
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
    { key = "bar",         label = "Show healthbar (breakable)",     default = false },
    { key = "car",         label = "Attach to vehicle (ID, 0 = none)", default = 0,  min = 0,     max = 50 },
    { key = "ax",          label = "Attached: offset X (m)",         default = 0,   min = -30,   max = 30,   float = true },
    { key = "ay",          label = "Attached: offset Y (m)",         default = 0,   min = -30,   max = 30,   float = true },
    { key = "az",          label = "Attached: offset Z (m)",         default = 0,   min = -30,   max = 30,   float = true },
    { key = "arx",         label = "Attached: rotation X",           default = 0,   min = 0,     max = 360,  float = true },
    { key = "ary",         label = "Attached: rotation Y",           default = 0,   min = 0,     max = 360,  float = true },
    { key = "arz",         label = "Attached: rotation Z",           default = 0,   min = 0,     max = 360,  float = true },
    { key = "frozen",      label = "Frozen (static)",                default = true },
    { key = "collisions",  label = "Collisions enabled",             default = true },
    { key = "doublesided", label = "Double-sided rendering",         default = true },
    { key = "arrow",       label = "Show marker",           default = false },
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
                if #objs > O.MAX_OBJECTS and not m.legacy then
                    return false, ("Too many placed objects (max %d)."):format(O.MAX_OBJECTS)
                end
                local objCount = #(m.objectives or {})
                for i, obj in ipairs(objs) do
                    if obj.spawn > objCount or obj.hide > objCount or (obj.hide > 0 and obj.hide < obj.spawn) then
                        return false, ("Invalid spawn/hide stage on Object #%d (%s)."):format(i, obj.name)
                    end
                    if obj.car > 0 then
                        local car = m.vehicles and m.vehicles[obj.car]
                        if not car then
                            return false, ("Object #%d (%s) is attached to vehicle ID %d, which does not exist."):format(i, obj.name, obj.car)
                        end
                        if not O.inStage(car,obj.spawn) then
                            return false, ("Vehicle #%d must be available when object #%d (%s) appears."):format(obj.car, i, obj.name)
                        end
                    end
                end
                for i, o in ipairs(m.objectives or {}) do
                    if o.type == "parallel" then
                        for _, suffix in ipairs({"A","B"}) do
                            local task = D.parallelTasks[o["task"..suffix]]
                            local obj = objs[o["ref"..suffix]]
                            if task.group == "objects" and (not O.isTarget(obj,i,m.vehicles)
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
                        if not O.isTarget(targetObj) then
                            return false, ("Objective #%d. Select a physical object instead of a camera, effect or sound."):format(i)
                        end
                        if not O.isTarget(targetObj,i,m.vehicles) then
                            return false, ("Objective #%d. Object ID %d is unavailable on this stage."):format(i, o.target)
                        end
                        if o.type == "destroyObject" and not targetObj.breakable then
                            return false, ("Objective #%d. Object ID %d must have the Breakable flag enabled."):format(i, o.target)
                        end
                    end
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
