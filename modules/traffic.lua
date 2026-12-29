-- Shared Traffic Control definitions + DyomOptions integration.
-- Adds the "setTraffic" objective (Set traffic On / Off) for server-side npchlc_traffic
-- and private mission-dimension traffic.

DyomTraffic = {}
local T = DyomTraffic

T.OBJECTIVE_TYPES = {
    setTraffic = true,
    setRiot = true,
}

-- Riot mode (mission setting, "Riot mode" objective, Legacy DYOM): pedestrians fight each other, passers-by and
-- sometimes the players, the rest run about; drivers speed and ignore red lights. No fires, smoke or tinted sky.
-- More people are on the streets than usual. Some rioters carry these melee weapons.
T.RIOT = {pedFactor = 2, maxPeds = 16, weapons = {5, 2, 6, 7}, armed = 0.35, fighters = 0.65, corpseMs = 15000}

-- MTA's named zones keep nearby towns and the rest of each county open.
local excludedSpawnZones = {
    ["Los Santos International"] = true,
    ["Easter Bay Airport"] = true,
    ["Las Venturas Airport"] = true,
    ["Verdant Meadows"] = true,
    ["Restricted Area"] = true, -- Area 69 airfield
    ["Back o Beyond"] = true,
    ["Shady Creeks"] = true,
    ["Shady Cabin"] = true,
    ["Leafy Hollow"] = true,
    ["Mount Chiliad"] = true,
    ["The Panopticon"] = true,
    ["Fern Ridge"] = true,
    ["Las Brujas"] = true,      -- abandoned towns
    ["Aldea Malvada"] = true,
}

function T.isSpawnAllowed(x, y, z)
    return not excludedSpawnZones[getZoneName(x, y, z)]
end

-- Civilian traffic vehicle models & driver skins (used when spawning in private mission dimensions)
T.CAR_MODELS = {
    400, 401, 404, 405, 410, 412, 418, 419, 420, 421, 422, 426,
    436, 439, 445, 458, 466, 467, 474, 475, 479, 480, 489, 491,
    492, 496, 500, 507, 516, 517, 518, 526, 527, 529, 534, 535,
    536, 540, 542, 546, 547, 549, 550, 551, 558, 560, 561, 562,
    566, 567, 575, 576, 579, 580, 585, 587, 589, 600, 602, 603,
}

T.PED_SKINS = {
    7, 9, 10, 11, 12, 13, 14, 15, 17, 19, 20, 21, 22, 23, 24, 25,
    28, 29, 30, 32, 33, 34, 35, 36, 37, 40, 41, 43, 44, 46, 47, 48,
    55, 56, 57, 58, 59, 60, 66, 67, 68, 69, 72, 73, 93, 94, 95, 98,
}

-------------------------------------------------------------------------------
-- Integrate with DyomOptions (options.lua needs zero manual edits)
-------------------------------------------------------------------------------
local D = DyomOptions
if D then
    local row = { "setTraffic", "Set traffic" }
    D.names[row[1]] = row[2]
    local found = false
    for _, existing in ipairs(D.types) do
        if existing[1] == row[1] then found = true; break end
    end
    if not found then
        D.types[#D.types + 1] = row
        D.types[#D.types + 1] = { "setRiot", "Riot mode" }
        D.names.setRiot = "Riot mode"
    end

    local trafficFields = {
        setTraffic = {
            { key = "text",           label = "Objective text (optional)",     default = "",    length = 100 },
            { key = "timeLimit",      label = "Time limit (seconds, 0 = off)", default = 0,     min = 0, max = 3600 },
            { key = "trafficEnabled", label = "Traffic enabled (On / Off)",    default = true },
            { key = "carDensity",     label = "Vehicle density (0.0 - 2.0)",   default = 1.0,   min = 0.0, max = 2.0, float = true, slider = true },
            { key = "pedDensity",     label = "Pedestrian density (0.0 - 2.0)",default = 0.5,   min = 0.0, max = 2.0, float = true, slider = true },
            -- Legacy DYOM's "peds / cars behaviour" sets riot mode together with the traffic; in the editor it
            -- has its own objective
            { key = "riot", label = "Riot mode", default = "unchanged", values = { "unchanged", "on", "off" }, hidden = true },
        },
        setRiot = {
            { key = "text",           label = "Objective text (optional)",     default = "",    length = 100 },
            { key = "timeLimit",      label = "Time limit (seconds, 0 = off)", default = 0,     min = 0, max = 3600 },
            { key = "riotEnabled",    label = "Riot mode (On / Off)",          default = true },
        },
    }

    if type(D.objective) == "function" then
        local origObjective = D.objective
        D.objective = function(kind)
            if trafficFields[kind] then return trafficFields[kind] end
            return origObjective(kind)
        end
    end

    if type(D.inspector) == "function" then
        local origInspector = D.inspector
        D.inspector = function(kind)
            if trafficFields[kind] then return trafficFields[kind] end
            return origInspector(kind)
        end
    end

end

-------------------------------------------------------------------------------
-- Server-side broadcast hook (chains cleanly with objects.lua & wanted.lua)
-------------------------------------------------------------------------------
if not localPlayer and type(triggerClientEvent) == "function" then
    local origTriggerClientEvent = triggerClientEvent
    T._rawTriggerClientEvent = origTriggerClientEvent
    triggerClientEvent = function(...)
        local res = origTriggerClientEvent(...)
        if type(T._onServerBroadcast) == "function" then
            T._onServerBroadcast(...)
        end
        return res
    end
end
