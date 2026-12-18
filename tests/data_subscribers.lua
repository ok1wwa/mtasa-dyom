-- Run from the repository root. Mission element data reaches only that mission's players (MTA "subscribe"
-- mode), a late partner gets the current values, a leaving one stops getting updates, and data outside any
-- mission is still broadcast. MTA's element data is modelled here, including skipping an unchanged write.
root, resourceRoot = {}, {}
local handlers = {}
function addEventHandler(name, _, fn) handlers[name] = fn end
local elements = {}
local function element(kind, dim) local e = {kind = kind, dim = dim}; elements[e] = true; return e end
function isElement(e) return elements[e] == true end
local host, guest, late, outsider = element("player", 5), element("player", 5), element("player", 5), element("player", 0)
local everyone = {host, guest, late, outsider}
local seen = {}   -- [player][element][key] = value as that client sees it
for _, p in ipairs(everyone) do seen[p] = setmetatable({}, {__mode = "k"}) end
local function see(p, el, key, value)
    seen[p][el] = seen[p][el] or {}
    seen[p][el][key] = value
end
local store, subs = {}, {}
local sent = 0
local function deliver(el, key, value, list) for _, p in ipairs(list) do see(p, el, key, value); sent = sent + 1 end end
function getElementData(el, key) local d = store[el] and store[el][key]; return d and d.value or false end
function setElementData(el, key, value, mode, policy)
    assert(policy == "deny", "clients may not change mission data")
    mode = (mode == true or mode == nil) and "broadcast" or mode
    store[el] = store[el] or {}
    local old = store[el][key]
    if old and old.value == value and old.mode == mode then return true end   -- MTA skips unchanged writes
    if not old or old.mode ~= mode then subs[el] = subs[el] or {}; subs[el][key] = {} end
    store[el][key] = {value = value, mode = mode}
    if mode == "broadcast" then deliver(el, key, value, everyone)
    else local list = {}; for p in pairs(subs[el][key]) do list[#list + 1] = p end; deliver(el, key, value, list) end
    return true
end
function removeElementData(el, key)
    if store[el] then store[el][key] = nil end
    if subs[el] then subs[el][key] = nil end
    deliver(el, key, false, everyone)
    return true
end
function addElementDataSubscriber(el, key, p)
    local d = store[el] and store[el][key]
    if not d or d.mode ~= "subscribe" then return false end
    subs[el][key][p] = true
    return true
end
function hasElementDataSubscriber(el, key, p) return subs[el] and subs[el][key] and subs[el][key][p] == true or false end
function removeElementDataSubscriber(el, key, p) if subs[el] and subs[el][key] then subs[el][key][p] = nil end return true end
function triggerClientEvent(p, name, _, rows)
    for _, row in ipairs(rows) do
        if name == "dyom:dataSnapshot" then see(p, row[1], row[2], row[3]) else see(p, row[1], row[2], false) end
    end
end
function getElementType(e) return e.kind end
function getElementDimension(e) return e.dim end
dofile("server/server_data.lua")

local members = {guest}
DyomData.setAudience(function(el)
    if el.dim ~= 5 or el == outsider then return nil end
    local list = {host}
    for _, m in ipairs(members) do list[#list + 1] = m end
    return list
end)

local ped = element("ped", 5)
DyomData.set(ped, "dyom:task", {mode = "walk"}, true, "deny")
assert(seen[host][ped]["dyom:task"].mode == "walk" and seen[guest][ped]["dyom:task"].mode == "walk")
assert(not seen[outsider][ped], "a player outside the mission gets nothing")
assert(not seen[late][ped], "nor does one not in it yet")
DyomData.set(ped, "dyom:task", {mode = "run"})
assert(seen[guest][ped]["dyom:task"].mode == "run")
-- the same value as a placeholder would be: still arrives
DyomData.set(ped, "dyom:hold", false)
assert(seen[host][ped]["dyom:hold"] == false)
DyomData.set(ped, "dyom:guarded", true)

-- a partner joins later: subscribed, and the current values arrive in one go
members[#members + 1] = late
assert(DyomData.subscribePlayer(late) == 3)
assert(seen[late][ped]["dyom:task"].mode == "run" and seen[late][ped]["dyom:guarded"] == true)
DyomData.set(ped, "dyom:task", {mode = "stand"})
assert(seen[late][ped]["dyom:task"].mode == "stand")

-- a partner leaves: their copy is cleared and no more updates come
table.remove(members, 1)
DyomData.unsubscribePlayer(guest)
assert(seen[guest][ped]["dyom:task"] == false)
DyomData.set(ped, "dyom:task", {mode = "flee"})
assert(seen[guest][ped]["dyom:task"] == false and seen[late][ped]["dyom:task"].mode == "flee")

-- removed and set again: the players are subscribed afresh
DyomData.remove(ped, "dyom:guarded")
DyomData.set(ped, "dyom:guarded", true)
assert(seen[host][ped]["dyom:guarded"] == true and seen[late][ped]["dyom:guarded"] == true)
assert(not seen[outsider][ped]["dyom:guarded"], "only the removal itself reaches everyone")

-- outside any mission (a trunk weapon in freeroam) it is broadcast as before
DyomData.set(outsider, "dyom:weaponVariant", "gold")
for _, p in ipairs(everyone) do assert(seen[p][outsider]["dyom:weaponVariant"] == "gold") end

-- a destroyed element is forgotten
elements[ped] = nil
source = ped; handlers.onElementDestroy()
assert(DyomData._keys()[ped] == nil)
print("Mission data goes only to the mission's players; late partners catch up, leavers are cleared.")
