-- Mission element data goes only to the players of that mission.
--
-- setElementData's default "broadcast" mode sends every change (an actor's task, a car's route, an object's
-- health bar...) to every player on the server, and every player who joins gets all of it again, although only
-- the host and the partners of that one mission ever look at it. DyomData.set uses MTA's "subscribe" mode
-- instead: the players of the element's mission are subscribed to each key and nobody else gets it.
--
--  * Which players: server.lua tells us with DyomData.setAudience (the mission of a player, or the mission
--    whose dimension the element is in). Outside any mission the data is broadcast as before (for example a
--    trunk weapon variant in freeroam).
--  * A new key: MTA only adds subscribers to data that already exists in subscribe mode, so the first set
--    writes a placeholder (sent to nobody), subscribes the players, then writes the real value, which reaches
--    them at once.
--  * A partner who joins later: subscribed to every key of the mission's elements and sent the current values
--    in one event (client/data_snapshot.lua applies them locally, so their scripts see them like synced data).
--  * A partner who leaves: unsubscribed, and their copy of the values is cleared.
--  * removeElementData drops the subscribers, so DyomData.remove forgets the key: the next set starts afresh.
--
-- Clients may never change these keys (client changes policy "deny"), as before.

DyomData = {}

local keysOf = {}   -- [element] = { [key] = true } for every key currently in subscribe mode
local audienceOf = function() return nil end

local subscribeSupported = type(addElementDataSubscriber) == "function"

function DyomData.setAudience(fn) audienceOf = fn end

local function players(el)
    if not subscribeSupported then return nil end
    local list = audienceOf(el)
    if list == nil or list == false then return nil end
    if type(list) ~= "table" then list = {list} end
    local out = {}
    for _, p in ipairs(list) do if isElement(p) then out[#out + 1] = p end end
    return out
end

function DyomData.remove(el, key)
    local keys = keysOf[el]
    if keys then
        keys[key] = nil
        if next(keys) == nil then keysOf[el] = nil end
    end
    if isElement(el) then return removeElementData(el, key) end
    return false
end

-- extra arguments (the old synchronize / "deny") are accepted and ignored
function DyomData.set(el, key, value)
    if not isElement(el) then return false end
    if value == nil then return DyomData.remove(el, key) end
    local list = players(el)
    if not list then
        local keys = keysOf[el]
        if keys and keys[key] then
            keys[key] = nil
            if next(keys) == nil then keysOf[el] = nil end
        end
        return setElementData(el, key, value, true, "deny")
    end
    local keys = keysOf[el]
    if keys and keys[key] then
        return setElementData(el, key, value, "subscribe", "deny")
    end
    keys = keys or {}
    keysOf[el] = keys
    keys[key] = true
    -- the placeholder must differ from the value, or MTA skips the second write as unchanged
    setElementData(el, key, value == false and 0 or false, "subscribe", "deny")
    for _, p in ipairs(list) do addElementDataSubscriber(el, key, p) end
    return setElementData(el, key, value, "subscribe", "deny")
end

local function contains(list, p)
    for _, q in ipairs(list) do if q == p then return true end end
    return false
end

-- a player joined a mission (or came back): subscribe to everything of it and send the current values
function DyomData.subscribePlayer(player)
    if not subscribeSupported or not isElement(player) then return 0 end
    local rows = {}
    for el, keys in pairs(keysOf) do
        if isElement(el) then
            local list = players(el)
            if list and contains(list, player) then
                for key in pairs(keys) do
                    if not hasElementDataSubscriber(el, key, player) then
                        addElementDataSubscriber(el, key, player)
                        rows[#rows + 1] = {el, key, getElementData(el, key)}
                    end
                end
            end
        else
            keysOf[el] = nil
        end
    end
    if #rows > 0 then triggerClientEvent(player, "dyom:dataSnapshot", resourceRoot, rows) end
    return #rows
end

-- a player left a mission: no more updates, and their copy is cleared (unless they are quitting)
function DyomData.unsubscribePlayer(player, quitting)
    if not subscribeSupported or not isElement(player) then return 0 end
    local rows = {}
    for el, keys in pairs(keysOf) do
        if isElement(el) then
            for key in pairs(keys) do
                if hasElementDataSubscriber(el, key, player) then
                    removeElementDataSubscriber(el, key, player)
                    if el ~= player then rows[#rows + 1] = {el, key} end
                end
            end
        else
            keysOf[el] = nil
        end
    end
    if #rows > 0 and not quitting then triggerClientEvent(player, "dyom:dataClear", resourceRoot, rows) end
    return #rows
end

-- for tests and /dyomdatastats
function DyomData._keys() return keysOf end

if addEventHandler and root then
    addEventHandler("onElementDestroy", root, function() keysOf[source] = nil end)
    addEventHandler("onPlayerQuit", root, function() DyomData.unsubscribePlayer(source, true) end)
end
