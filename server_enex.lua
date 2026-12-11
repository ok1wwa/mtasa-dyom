-- Entrances and exits (the yellow arrows of single player) inside missions.
--
-- MTA has no single-player entrances of its own; servers get them from the default "interiors"
-- resource, whose markers live in the normal world (dimension 0). A mission runs in a dimension of
-- its own, so those markers were missing there and missions that send the player into a building
-- could not be finished. This file reads the interiors resource's entrance list (interiorEntry /
-- interiorReturn elements, linked by id / refid) and puts the same warp points into each mission's
-- dimension, for every player of the mission.

DyomEnex = {}
local E = DyomEnex

local COOLDOWN_MS = 2500
local FADE_MS = 450
local SIZE = 1.4

local pairsCache          -- list of {a={x,y,z,rot,int}, b={...}|nil (one way)}
local sessions = {}       -- [mission] = {markers = {[marker] = {to=side}}}
local cooldown = {}       -- [player] = tick

local function num(element, key, default)
    return tonumber(getElementData(element, key)) or default
end

local function side(element)
    return {x=num(element,"posX"),y=num(element,"posY"),z=num(element,"posZ"),rot=num(element,"rotation",0),
        int=math.floor(num(element,"interior",0))}
end

-- the interiors resource's warp points; read again when that resource (re)starts
local function loadPairs()
    if pairsCache then return pairsCache end
    local returns = {}
    for _, element in ipairs(getElementsByType("interiorReturn")) do
        local ref = getElementData(element, "refid")
        if ref then returns[tostring(ref)] = element end
    end
    local list = {}
    for _, entry in ipairs(getElementsByType("interiorEntry")) do
        local a = side(entry)
        local id = getElementData(entry, "id") or getElementID(entry)
        local back = id and returns[tostring(id)]
        -- the same rooms are offered in several dimensions of the normal world: one copy is enough
        local dim = num(entry, "dimension", 0)
        if a.x and a.y and a.z and back and dim == 0 then
            local b = side(back)
            if b.x and b.y and b.z then
                local oneway = tostring(getElementData(entry, "oneway")) == "true"
                list[#list+1] = {a=a, b=b, oneway=oneway}
            end
        end
    end
    pairsCache = list
    return list
end

addEventHandler("onResourceStart", root, function(resource)
    if getResourceName(resource) == "interiors" then pairsCache = nil end
end)

local function warp(mission, player, to)
    local now = getTickCount()
    if (cooldown[player] or 0) > now then return end
    cooldown[player] = now + COOLDOWN_MS + FADE_MS
    fadeCamera(player, false, FADE_MS/1000)
    setTimer(function()
        if not isElement(player) or not sessions[mission] then return end
        -- step out in front of the arrow, so the player does not land on the way back
        local r = math.rad(to.rot)
        local x, y = to.x - math.sin(r)*1.2, to.y + math.cos(r)*1.2
        setElementInterior(player, to.int, x, y, to.z)
        setElementPosition(player, x, y, to.z, true)
        setElementRotation(player, 0, 0, to.rot, "default", true)
        setCameraTarget(player, player)
        fadeCamera(player, true, FADE_MS/1000)
        cooldown[player] = getTickCount() + COOLDOWN_MS
    end, FADE_MS, 1)
end

local function marker(session, dim, at, to)
    local m = createMarker(at.x, at.y, at.z + 0.6, "arrow", SIZE, 255, 220, 40, 200)
    if not m then return end
    setElementInterior(m, at.int)
    setElementDimension(m, dim)
    session.markers[m] = {to=to}
end

-- called by the mission runtime once the mission's dimension is set
function E.start(mission)
    if not mission or sessions[mission] then return end
    local list = loadPairs()
    if #list == 0 then return end
    local session = {markers={}}
    sessions[mission] = session
    for _, pair in ipairs(list) do
        marker(session, mission.dim, pair.a, pair.b)
        if not pair.oneway then marker(session, mission.dim, pair.b, pair.a) end
    end
end

function E.stop(mission)
    local session = sessions[mission]
    if not session then return end
    sessions[mission] = nil
    for m in pairs(session.markers) do
        if isElement(m) then destroyElement(m) end
    end
end

addEventHandler("onMarkerHit", resourceRoot, function(player, sameDimension)
    if not sameDimension or not isElement(player) or getElementType(player) ~= "player" then return end
    if isPedInVehicle(player) or isPedDead(player) then return end
    for mission, session in pairs(sessions) do
        local entry = session.markers[source]
        if entry then
            if mission.failed or mission.done or (mission.hidden and mission.hidden[player])
                or (mission.routeFollowers and mission.routeFollowers[player]) or isElementFrozen(player) then return end
            if getElementInterior(player) ~= getElementInterior(source) then return end
            return warp(mission, player, entry.to)
        end
    end
end)

addEventHandler("onPlayerQuit", root, function() cooldown[source] = nil end)

addCommandHandler("dyomenex", function(player)
    pairsCache = nil
    local count = #loadPairs()
    outputChatBox(count > 0 and ("[DYOM] %d entrances found; missions started from now on get them."):format(count)
        or "[DYOM] No entrances found: start the 'interiors' resource (it ships with the MTA server).",
        player, 255, 220, 40)
end)
