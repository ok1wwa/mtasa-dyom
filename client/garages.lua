-- Garage doors (see server_garages.lua): this game tells the server which garages the player is close to
-- and when their car stands inside a Pay 'n' Spray. A door MTA cannot open is removed from this game's
-- world instead, so the garage can still be used.

addEvent("dyom:garageStuck", true)

local SPRAY = {[8]=true,[11]=true,[12]=true,[19]=true,[24]=true,[27]=true,[32]=true,[36]=true,[40]=true,[41]=true,[47]=true}
local NEAR = 14              -- metres from the door
local garages                -- [id] = {x,y,z, w,e,s,n}
local lastSent, lastSentAt = "", 0
local inSpray                -- garage the car is standing in (reported once)
local removed = {}

local function load()
    if garages then return garages end
    garages = {}
    for id = 0, 49 do
        local x, y, z = getGaragePosition(id)
        local w, e, s, n = getGarageBoundingBox(id)
        if x and w then garages[id] = {x, y, z, w, e, s, n} end
    end
    return garages
end

-- distance from a point to the garage's floor box (0 inside)
local function boxDistance(g, x, y)
    local dx = math.max(g[4] - x, 0, x - g[5])
    local dy = math.max(g[6] - y, 0, y - g[7])
    return math.sqrt(dx * dx + dy * dy)
end

setTimer(function()
    local x, y, z = getElementPosition(localPlayer)
    local list = {}
    local vehicle = getPedOccupiedVehicle(localPlayer)
    local standingIn
    for id, g in pairs(load()) do
        local d = boxDistance(g, x, y)
        if d < NEAR and math.abs(z - g[3]) < 8 then
            list[#list + 1] = id
            if d == 0 and SPRAY[id] then standingIn = id end
        end
    end
    table.sort(list)
    local key = table.concat(list, ",")
    local now = getTickCount()
    if #list > 0 and #list <= 8 and (key ~= lastSent or now - lastSentAt > 2500) then
        triggerServerEvent("dyom:garagesNear", resourceRoot, list)
        lastSent, lastSentAt = key, now
    elseif #list == 0 then
        lastSent = ""
    end
    -- Pay 'n' Spray: the driver stopped inside
    if standingIn and vehicle and getVehicleOccupant(vehicle, 0) == localPlayer then
        local vx, vy, vz = getElementVelocity(vehicle)
        if inSpray ~= standingIn and (vx * vx + vy * vy + vz * vz) < 0.0004 then
            inSpray = standingIn
            triggerServerEvent("dyom:payNSpray", resourceRoot, standingIn)
        end
    elseif not standingIn then
        inSpray = nil
    end
end, 500, 0)

-- A door MTA cannot open: find it by looking out of the garage in eight directions. The building around
-- the garage is hit from most sides; the door is the model seen on one side only. It is removed here only
-- (removeWorldModel on this game), the rest of the building stays.
local function removeDoor(id)
    if removed[id] then return end
    local g = load()[id]
    if not g then return end
    removed[id] = true
    local cx, cy, cz = (g[4] + g[5]) / 2, (g[6] + g[7]) / 2, g[3] + 1.2
    local reach = math.max(g[5] - g[4], g[7] - g[6]) / 2 + 4
    local seen, where, sides = {}, {}, 0
    for k = 0, 7 do
        local a = math.rad(k * 45)
        local hit, hx, hy, hz, _, _, _, _, _, _, _, model, mx, my, mz, _, _, _, lod = processLineOfSight(cx, cy, cz,
            cx + math.cos(a) * reach, cy + math.sin(a) * reach, cz, true, false, false, true, false, false, false, false,
            nil, true)
        if hit and model then
            sides = sides + 1
            seen[model] = (seen[model] or 0) + 1
            where[model] = {mx or hx, my or hy, mz or hz, lod}
        end
    end
    local common, most = nil, 0
    for model, count in pairs(seen) do
        if count > most then common, most = model, count end
    end
    for model, count in pairs(seen) do
        if model ~= common and count <= 3 and sides >= 4 then
            local p = where[model]
            removeWorldModel(model, 6, p[1], p[2], p[3])
            if p[4] and p[4] > 0 then removeWorldModel(p[4], 6, p[1], p[2], p[3]) end
            outputDebugString(("[DYOM] garage %d: door model %d removed (it cannot be opened)"):format(id, model))
        end
    end
end

addEventHandler("dyom:garageStuck", resourceRoot, function(id)
    if type(id) == "number" then removeDoor(id) end
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
    triggerServerEvent("dyom:garagesReady", resourceRoot)
end)
