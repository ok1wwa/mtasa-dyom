-- Effect objects (client): fires, smoke, sparks etc. run by placed Effect objects while they are active.
-- createFire / createEffect are client-side only, so the server tells every participant to create them.

local active = {}   -- [id] = {kind=, x=, y=, z=, size=, every=, effect=element|nil, last=ms}

addEvent("dyom:effectSet", true)
addEvent("dyom:effectClear", true)
addEvent("dyom:started", true)
addEvent("dyom:ended", true)

local function create(entry)
    entry.last = getTickCount()
    if entry.kind == "burning_fire" then
        createFire(entry.x, entry.y, entry.z, entry.size)      -- burns for a while and dies out by itself
        return
    end
    entry.effect = createEffect(entry.kind, entry.x, entry.y, entry.z, 0, 0, 0, 0, true)
end

local function remove(id)
    local entry = active[id]
    if entry and isElement(entry.effect) then destroyElement(entry.effect) end
    active[id] = nil
end

local function clearAll()
    for id in pairs(active) do remove(id) end
end

addEventHandler("dyom:effectSet", resourceRoot, function(id, kind, x, y, z, size, every)
    remove(id)
    local entry = { kind = kind, x = x, y = y, z = z, size = size, every = every }
    active[id] = entry
    create(entry)
end)
addEventHandler("dyom:effectClear", resourceRoot, remove)

-- repeating effects: create again when the interval has passed and the previous one has finished
setTimer(function()
    local now = getTickCount()
    for _, entry in pairs(active) do
        if entry.every > 0 and now - entry.last >= entry.every * 1000 and not isElement(entry.effect) then
            create(entry)
        end
    end
end, 500, 0)

addEventHandler("dyom:started", resourceRoot, clearAll)
addEventHandler("dyom:ended", resourceRoot, clearAll)
addEventHandler("onClientResourceStop", resourceRoot, clearAll)
