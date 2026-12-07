-- Mission effects (client): fires, smoke, sparks etc. created by the Effect objective.
-- createFire / createEffect are client-side only, so the server tells every participant to create them.

local active = {}   -- {effect = element|nil, timers = {}}

addEvent("dyom:effect", true)

local function destroyAll()
    for _, entry in ipairs(active) do
        for _, timer in ipairs(entry.timers) do if isTimer(timer) then killTimer(timer) end end
        if isElement(entry.effect) then destroyElement(entry.effect) end
    end
    active = {}
end

local function create(kind, x, y, z, size)
    if kind == "burning_fire" then
        createFire(x, y, z, size)      -- burns for a while and dies out by itself
        return nil
    end
    return createEffect(kind, x, y, z, 0, 0, 0, 0, true)
end

addEventHandler("dyom:effect", resourceRoot, function(kind, x, y, z, size, seconds)
    local entry = { timers = {} }
    active[#active + 1] = entry
    entry.effect = create(kind, x, y, z, size)
    if seconds and seconds > 0 then
        -- keep the effect alive: recreate it if it burnt out, remove it when the time is up
        local started = getTickCount()
        local tick = setTimer(function()
            if getTickCount() - started >= seconds * 1000 then return end
            if kind == "burning_fire" or not isElement(entry.effect) then
                entry.effect = create(kind, x, y, z, size)
            end
        end, kind == "burning_fire" and 4000 or 1000, 0)
        entry.timers[#entry.timers + 1] = tick
        entry.timers[#entry.timers + 1] = setTimer(function()
            if isTimer(tick) then killTimer(tick) end
            if isElement(entry.effect) then destroyElement(entry.effect) end
            entry.effect = nil
        end, seconds * 1000, 1)
    end
end)

addEvent("dyom:started", true)
addEvent("dyom:ended", true)
addEventHandler("dyom:started", resourceRoot, destroyAll)
addEventHandler("dyom:ended", resourceRoot, destroyAll)
addEventHandler("onClientResourceStop", resourceRoot, destroyAll)
