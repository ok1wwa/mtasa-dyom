-- Entrances and exits (the yellow arrows of single player) inside missions. Standing in an arrow, the player
-- presses E to go through (client/enex.lua).
--
-- MTA has no single-player entrances of its own. DYOM brings its own list (enex_data.lua, the same
-- warp points as the server's "interiors" resource, which is no longer needed) and puts them into each
-- mission's dimension, for every player of the mission. Several entrances share one room (24/7 shops,
-- Ammu-Nations, burger bars...): the room gets one exit, and it takes each player back out through the
-- entrance they came in by.

DyomEnex = {}
local E = DyomEnex

local COOLDOWN_MS = 450
local FADE_MS = 450
local SIZE = 1.4

local pairsCache          -- list of {id=, a={x,y,z,rot,int} outside, b={...} inside}
local sessions = {}       -- [mission] = {markers = {[marker] = {to=side} | {exit=list of pairs}}, came={[player]=pair}}
local cooldown = {}       -- [player] = tick

local function side(x, y, z, rot, int)
    return {x=x, y=y, z=z, rot=rot or 0, int=int or 0}
end

local function loadPairs()
    if pairsCache then return pairsCache end
    local list = {}
    for _, row in ipairs(DyomEnexData or {}) do
        list[#list+1] = {id=row[1], a=side(row[2],row[3],row[4],row[5],row[6]), b=side(row[7],row[8],row[9],row[10],row[11])}
    end
    pairsCache = list
    return list
end

local function warp(mission, player, to, entrance)
    local now = getTickCount()
    if (cooldown[player] or 0) > now then return end
    cooldown[player] = now + COOLDOWN_MS + FADE_MS
    local session = sessions[mission]
    local origin = getElementInterior(player)
    local ox,oy,oz = getElementPosition(player)
    triggerClientEvent(player,"dyom:doorFade",resourceRoot,false,FADE_MS)
    setTimer(function()
        if not isElement(player) then return end
        local px,py,pz = getElementPosition(player)
        if sessions[mission] ~= session or mission.failed or mission.done or isPedDead(player)
            or isPedInVehicle(player) or getElementDimension(player) ~= mission.dim
            or getElementInterior(player) ~= origin or getDistanceBetweenPoints3D(px,py,pz,ox,oy,oz) > 4 then
            triggerClientEvent(player,"dyom:doorFade",resourceRoot,true,FADE_MS)
            return
        end
        session.came[player] = entrance
        -- Use the mapped doorway. The cooldown prevents an immediate return.
        local x, y = to.x, to.y
        setElementInterior(player, to.int, x, y, to.z)
        setElementPosition(player, x, y, to.z, true)
        setElementRotation(player, 0, 0, to.rot, "default", true)
        setElementVelocity(player,0,0,0)
        setCameraTarget(player, player)
        triggerClientEvent(player,"dyom:doorLanding",resourceRoot,x,y,to.z,to.int,mission.dim)
        triggerClientEvent(player,"dyom:doorFade",resourceRoot,true,FADE_MS)
        cooldown[player] = getTickCount() + COOLDOWN_MS
    end, FADE_MS, 1)
end

local function marker(session, dim, at, info)
    local m = createMarker(at.x, at.y, at.z + 1.25, "arrow", SIZE, 255, 220, 40, 200)
    if not m then return end
    setElementInterior(m, at.int)
    setElementDimension(m, dim)
    DyomData.set(m, "dyom:enex", info.to and "enter" or "exit")   -- client/enex.lua shows "E" there
    session.markers[m] = info
end

-- called by the mission runtime once the mission's dimension is set
function E.start(mission)
    if not mission or sessions[mission] then return end
    local list = loadPairs()
    if #list == 0 then return end
    local session = {markers={}, came=setmetatable({},{__mode="k"})}
    sessions[mission] = session
    -- one exit per room: inside points of the same interior closer than 2 m are the same door
    local exits = {}
    for _, pair in ipairs(list) do
        marker(session, mission.dim, pair.a, {to=pair.b, pair=pair})
        local found
        for _, exit in ipairs(exits) do
            local b = exit.at
            if b.int == pair.b.int and math.abs(b.x-pair.b.x) < 2 and math.abs(b.y-pair.b.y) < 2 and math.abs(b.z-pair.b.z) < 2 then
                found = exit
                break
            end
        end
        if found then found.pairs[#found.pairs+1] = pair
        else exits[#exits+1] = {at=pair.b, pairs={pair}} end
    end
    for _, exit in ipairs(exits) do marker(session, mission.dim, exit.at, {exit=exit.pairs}) end
end

function E.stop(mission)
    local session = sessions[mission]
    if not session then return end
    sessions[mission] = nil
    for m in pairs(session.markers) do
        if isElement(m) then destroyElement(m) end
    end
end

-- An objective inside a building: its point lies somewhere else on the map, so until a player is inside, the
-- minimap shows them the entrance instead (the closest one of the room's entrances).
-- blip = the objective's own blip, in s.cur; it is gone when its part of the objective is done.
local GUIDE_MS = 500
local GUIDE_RANGE = 120     -- m from the room's door to the objective

local function roomEntrances(x, y, z, int)
    local door, best
    for _, pair in ipairs(loadPairs()) do
        local b = pair.b
        if b.int == int then
            local d = getDistanceBetweenPoints3D(x, y, z, b.x, b.y, b.z)
            if d <= GUIDE_RANGE and (not best or d < best) then door, best = b, d end
        end
    end
    local list = {}
    for _, pair in ipairs(door and loadPairs() or {}) do
        local b = pair.b
        if b.int == int and pair.a.int == 0 and math.abs(b.x-door.x) < 2 and math.abs(b.y-door.y) < 2
            and math.abs(b.z-door.z) < 2 then list[#list+1] = pair.a end
    end
    return list
end

function E.guide(s, blip)
    local int = isElement(blip) and getElementInterior(blip) or 0
    if int == 0 then return end
    local x, y, z = getElementPosition(blip)
    local entrances = roomEntrances(x, y, z, int)
    if #entrances == 0 then return end
    local r, g, b, a = getBlipColor(blip)
    local outside = {}      -- [player] = a blip of their own: the closest entrance depends on where they are
    local timer
    local function update()
        if not isElement(blip) then
            for _, own in pairs(outside) do if isElement(own) then destroyElement(own) end end
            if isTimer(timer) then killTimer(timer) end
            return
        end
        local players = {s.player}
        for _, guest in ipairs(s.members or {}) do players[#players+1] = guest end
        for _, player in ipairs(players) do
            if isElement(player) then
                local inside = getElementInterior(player) == int
                if isElementVisibleTo(blip, player) ~= inside then setElementVisibleTo(blip, player, inside) end
                local own = outside[player]
                if inside then
                    if isElement(own) then destroyElement(own) end
                    outside[player] = nil
                elseif getElementInterior(player) == 0 or not own then
                    local px, py = getElementPosition(player)
                    local at, best
                    for _, entrance in ipairs(entrances) do
                        local d = (entrance.x-px)^2+(entrance.y-py)^2
                        if not best or d < best then at, best = entrance, d end
                    end
                    if not isElement(own) then
                        own = createBlip(at.x, at.y, at.z, 0, 2, r, g, b, a, 0, 16383, player)
                        if own then
                            setElementDimension(own, s.dim)
                            s.cur[#s.cur+1] = own
                            outside[player] = own
                        end
                    else
                        setElementPosition(own, at.x, at.y, at.z)
                    end
                end
                -- a player who came back to the mission was shown everything
                for owner, other in pairs(outside) do
                    if owner ~= player and isElement(other) and isElementVisibleTo(other, player) then
                        setElementVisibleTo(other, player, false)
                    end
                end
            end
        end
    end
    update()
    timer = setTimer(update, GUIDE_MS, 0)
    s.objTimers[#s.objTimers+1] = timer
end

-- The player stands in an arrow and presses E (client/enex.lua): go through it.
addEvent("dyom:enexUse", true)
DyomGame.on("dyom:enexUse", resourceRoot, function(marker)
    local player = client
    if source ~= resourceRoot or not player or not isElement(marker) then return end
    if isPedInVehicle(player) or isPedDead(player) then return end
    for mission, session in pairs(sessions) do
        local entry = session.markers[marker]
        if entry then
            if mission.failed or mission.done or (mission.hidden and mission.hidden[player])
                or (mission.routeFollowers and mission.routeFollowers[player]) or isElementFrozen(player) then return end
            if getElementDimension(player) ~= getElementDimension(marker)
                or getElementInterior(player) ~= getElementInterior(marker) then return end
            local x, y, z = getElementPosition(player)
            local mx, my, mz = getElementPosition(marker)
            if getDistanceBetweenPoints2D(x, y, mx, my) > SIZE + 1.5 or math.abs(z - mz) > 3 then return end
            if entry.to then
                return warp(mission, player, entry.to, entry.pair)
            end
            -- an exit: back out through the entrance this player used, else the first one of the room
            local back = entry.exit[1]
            for _, pair in ipairs(entry.exit) do
                if pair == session.came[player] then back = pair end
            end
            return warp(mission, player, back.a)
        end
    end
end)

addEventHandler("onPlayerQuit", root, function() cooldown[source] = nil end)

DyomGame.command("dyomenex", function(player)
    outputChatBox(("[DYOM] %d entrances are built in; every mission gets them."):format(#loadPairs()), player, 255, 220, 40)
end)
