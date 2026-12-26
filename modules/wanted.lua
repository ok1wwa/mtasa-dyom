-- Shared Wanted Level & Police System definitions + DyomOptions integration.
-- Adds 3 mission objectives under the "Police" category:
--   setWantedLevel     (Set wanted level, with a minimum floor, a maximum cap and an optional lock)
--   clearWantedLevel   (Clear wanted level)
--   disableWantedLevel (Turn off wanted level for the whole mission)

DyomWanted = {}
local W = DyomWanted

W.OBJECTIVE_TYPES = {
    setWantedLevel     = true,
    clearWantedLevel   = true,
    disableWantedLevel = true,
}

-- Star tier configuration inspired by GTA: San Andreas
--   maxVehicles : max simultaneous police road vehicles
--   maxFootCops : max simultaneous police officers spawned on foot
--   hasHeli     : whether a Police Maverick spawns at this tier
--   evadeSec    : seconds out of police sight required to lose 1 star
--   vehicles    : pool of GTA vehicle model IDs
--   skins       : pool of officer skin IDs
--   weapons     : pool of officer weapon IDs
--   accuracy    : officer shooting accuracy (0-100)
W.TIERS = {
    [1] = {
        maxVehicles = 1, maxFootCops = 2, hasHeli = false, evadeSec = 18,
        vehicles = { 596, 596, 597, 598, 523 },       -- LSPD (weighted), SFPD, LVPD, HPV1000 Police Bike
        skins    = { 280, 281, 282 },                 -- LSPD, SFPD, LVPD
        weapons  = { 3 },                             -- Nightstick only on 1 star
        accuracy = 12,
    },
    [2] = {
        maxVehicles = 2, maxFootCops = 3, hasHeli = false, evadeSec = 24,
        vehicles = { 596, 596, 597, 598, 523, 599 },  -- LSPD, SFPD, LVPD, Police Bike, Ranger
        skins    = { 280, 281, 282, 283 },
        weapons  = { 22, 22, 22, 3 },                 -- Mostly 9mm Pistol (low accuracy) + occasional nightstick
        accuracy = 16,
    },
    [3] = {
        maxVehicles = 2, maxFootCops = 3, hasHeli = true, evadeSec = 30,
        vehicles = { 596, 596, 597, 598, 599, 523 },  -- Cruisers, Ranger, Bike + Maverick
        skins    = { 280, 281, 282, 283 },
        weapons  = { 22, 25, 29 },                    -- 9mm, Shotgun, MP5
        accuracy = 24,
    },
    [4] = {
        maxVehicles = 3, maxFootCops = 3, hasHeli = true, evadeSec = 36,
        vehicles = { 427, 596, 597, 598, 601 },       -- SWAT Enforcer, LSPD/SFPD/LVPD, SWAT Tank
        skins    = { 285, 280, 281 },                 -- SWAT + Patrol
        weapons  = { 29, 25, 31 },                    -- MP5, Shotgun, M4
        accuracy = 34,
    },
    [5] = {
        maxVehicles = 3, maxFootCops = 4, hasHeli = true, evadeSec = 42,
        vehicles = { 490, 528, 427, 596 },            -- FBI Rancher, FBI Truck, Enforcer, LSPD
        skins    = { 286, 285 },                      -- FBI + SWAT
        weapons  = { 29, 31 },                        -- MP5, M4
        accuracy = 44,
    },
    [6] = {
        maxVehicles = 3, maxFootCops = 4, hasHeli = true, evadeSec = 50,
        vehicles = { 470, 433, 432, 427 },            -- Patriot, Barracks, Rhino, Enforcer
        skins    = { 287 },                           -- Army
        weapons  = { 31, 25 },                        -- M4, Shotgun
        accuracy = 55,
    },
}

-- Heat thresholds for gaining stars naturally during mission gameplay (gradual buildup)
W.STAR_HEAT = { 55, 140, 260, 420, 620, 860 }

-- Heat for killing mission actors (police kills are separate). Mild: about 8 enemy kills for the first star, and
-- enemy kills alone never take the player past 2 stars. Friends cost more; bystanders a little.
W.KILL_HEAT = { enemy = 7, friend = 18, neutral = 10, enemyMaxStars = 2 }

-- Officers on foot pull a player out of the driver's seat of a car that stands still, up to 4 stars
W.COP_DRAG = { maxStars = 4, maxSpeed = 3, reach = 4.5, coolMs = 8000, lockMs = 3000 }

-- Resolve the effective star range of a setWantedLevel objective.
-- A locked level behaves like a minimum equal to the set level (older missions).
function W.starRange(o)
    local stars = math.max(1, math.min(6, math.floor(tonumber(o.stars) or 2)))
    local maxStars = math.max(1, math.min(6, math.floor(tonumber(o.maxStars) or 6)))
    local minStars = math.max(0, math.min(6, math.floor(tonumber(o.minStars) or 0)))
    if o.lockWanted == true then minStars = math.max(minStars, stars) end
    maxStars = math.max(maxStars, minStars)
    stars = math.max(minStars, math.min(maxStars, stars))
    return stars, minStars, maxStars
end

function W.starsForHeat(heat)
    local stars = 0
    for s = 1, 6 do
        if heat >= W.STAR_HEAT[s] then stars = s end
    end
    return stars
end

-------------------------------------------------------------------------------
-- Integrate with DyomOptions (options.lua needs zero manual edits)
-------------------------------------------------------------------------------
local D = DyomOptions
if D then
    local newTypes = {
        { "setWantedLevel",     "Set wanted level" },
        { "clearWantedLevel",   "Clear wanted level" },
        { "disableWantedLevel", "Turn off wanted level (mission)" },
    }
    for _, row in ipairs(newTypes) do
        D.names[row[1]] = row[2]
        local found = false
        for _, existing in ipairs(D.types) do
            if existing[1] == row[1] then found = true; break end
        end
        if not found then D.types[#D.types + 1] = row end
    end

    local wantedFields = {
        setWantedLevel = {
            { key = "text",       label = "Objective text (optional)",           default = "", length = 100 },
            { key = "timeLimit",  label = "Time limit (seconds, 0 = off)",       default = 0,  min = 0, max = 3600 },
            { key = "stars",      label = "Wanted level (1-6 stars)",            default = 2,  min = 1, max = 6 },
            { key = "minStars",   label = "Minimum stars (never drops below, 0 = none)", default = 0, min = 0, max = 6 },
            { key = "maxStars",   label = "Maximum stars (crimes cannot raise above)",  default = 6, min = 1, max = 6 },
            { key = "lockWanted", label = "Lock for whole mission (cannot lose)", default = false },
        },
        clearWantedLevel = {
            { key = "text",      label = "Objective text (optional)",     default = "", length = 100 },
            { key = "timeLimit", label = "Time limit (seconds, 0 = off)", default = 0,  min = 0, max = 3600 },
        },
        disableWantedLevel = {
            { key = "text",      label = "Objective text (optional)",     default = "", length = 100 },
            { key = "timeLimit", label = "Time limit (seconds, 0 = off)", default = 0,  min = 0, max = 3600 },
        },
    }

    if type(D.objective) == "function" then
        local origObjective = D.objective
        D.objective = function(kind)
            if wantedFields[kind] then return wantedFields[kind] end
            return origObjective(kind)
        end
    end

    if type(D.inspector) == "function" then
        local origInspector = D.inspector
        D.inspector = function(kind)
            if wantedFields[kind] then return wantedFields[kind] end
            return origInspector(kind)
        end
    end

end

-------------------------------------------------------------------------------
-- Server-side broadcast hook (chains cleanly with objects.lua)
-------------------------------------------------------------------------------
if not localPlayer and type(triggerClientEvent) == "function" then
    local origTriggerClientEvent = triggerClientEvent
    W._rawTriggerClientEvent = origTriggerClientEvent
    triggerClientEvent = function(...)
        local res = origTriggerClientEvent(...)
        if type(W._onServerBroadcast) == "function" then
            W._onServerBroadcast(...)
        end
        return res
    end
end
