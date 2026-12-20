-- Server-side Map Object runtime & Object Objectives runner
-- Handles:
--   * Spawning/hiding placed mission objects per objective stage (spawn/hide)
--   * Breakable object health tracking, co-op damage sync, & destruction FX
--   * All 4 Object objectives (photoObject, shootObject, destroyObject, touchObject)
--   * Atomic mission advancement synced with server.lua (solo & co-op)

local O = DyomObjects
local D = DyomOptions

local rawTriggerClient = O._rawTriggerClientEvent or triggerClientEvent

local sessions = {}          -- [host] = session state
local missionByHost = {}     -- [host] = last mission validated for this host (retry support)
local recentValidated = {}   -- { m = mission, objs = list, tick = ms, player = client }
local pendingAdvance = {}    -- [host] = { obj = o, origType = str, idx = n }

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function isLivingPlayer(p)
    return isElement(p) and getElementType(p) == "player"
        and not isPedDead(p) and getElementAlpha(p) > 0 and not getElementData(p,"dyom:incapacitated")
end

local function sessionAudience(s)
    local list = {}
    if isElement(s.host) then list[#list + 1] = s.host end
    for _, g in ipairs(s.members or {}) do
        if isElement(g) then list[#list + 1] = g end
    end
    return list
end

local function playerSession(p)
    if sessions[p] then return sessions[p] end
    for _, s in pairs(sessions) do
        for _, g in ipairs(s.members or {}) do
            if g == p then return s end
        end
    end
    return nil
end

local function setVisibility(el, s)
    if not isElement(el) then return end
    setElementVisibleTo(el, root, false)
    for _, p in ipairs(sessionAudience(s)) do
        setElementVisibleTo(el, p, true)
    end
end

local function createArrowFor(s, el, r, g, b, size, zOffset)
    if not isElement(el) then return nil end
    local x, y, z = getElementPosition(el)
    local arrow = createMarker(x, y, z + zOffset, "arrow", size or 0.7, r, g, b, 230)
    if not arrow then return nil end
    setElementInterior(arrow, getElementInterior(el))
    setElementDimension(arrow, s.dim)
    setVisibility(arrow, s)
    attachElements(arrow, el, 0, 0, zOffset)
    DyomData.set(arrow, "dyom:arrowOffset", zOffset)
    return arrow
end

local function removeEffect(s, entry)
    if entry and entry.effect then
        if isTimer(entry.timer) then killTimer(entry.timer) end
        entry.timer = nil
        rawTriggerClient(sessionAudience(s), entry.sound and "dyom:soundClear" or "dyom:effectClear", resourceRoot, entry.id)
    end
end

-- Sound objects play on the clients (client/object_sound.lua); the entry only tracks the lifecycle.
local function installSound(s, id, spec)
    local entry = { id = id, spec = spec, hp = 1, maxHp = 1, broken = false, effect = true, sound = true }
    s.objects[id] = entry
    local snd = spec.sound
    local core = DyomCore.running[s.host]
    local audioSource = DyomPackages.source(core and core.package,snd.url)
    if audioSource ~= "" then
        rawTriggerClient(sessionAudience(s), "dyom:soundSet", resourceRoot, id, audioSource, snd.volume,
            spec.x, spec.y, spec.z, snd.radius, snd.loop, spec.interior)
    end
    return entry
end

local function installEffect(s, id, spec)
    local fx = spec.effect
    local entry = { id = id, spec = spec, hp = 1, maxHp = 1, broken = false, effect = true }
    s.objects[id] = entry
    if fx.kind == "explosion" then
        local kind = O.EXPLOSION_TYPES[fx.explosionType] or 0
        createExplosion(spec.x, spec.y, spec.z, kind)
        if fx.repeatSeconds > 0 then
            entry.timer = setTimer(function()
                if s.objects[id] ~= entry then return end
                createExplosion(spec.x, spec.y, spec.z, kind)
            end, math.max(500, fx.repeatSeconds * 1000), 0)
        end
    else
        rawTriggerClient(sessionAudience(s), "dyom:effectSet", resourceRoot, id, fx.kind,
            spec.x, spec.y, spec.z, fx.fireSize, fx.repeatSeconds)
    end
    return entry
end

local function destroyObjMarker(entry)
    if not entry then return end
    if isElement(entry.arrow) then destroyElement(entry.arrow) end
    entry.arrow = nil
end

local function clearCurrentObjective(s)
    for _, el in ipairs(s.curElements or {}) do
        if isElement(el) then destroyElement(el) end
    end
    s.curElements = {}
    s.lastObjObjective = nil
    s.curObj = nil
    s.curIdx = nil
    s.curTargetId = nil
    s.curHits = 0
    s.curAdvancing = false
    if s.touchTimer and isTimer(s.touchTimer) then killTimer(s.touchTimer) end
    s.touchTimer = nil
end

local function restorePendingAdvance(host)
    local p = pendingAdvance[host]
    if p and p.obj and p.origType then
        p.obj.type = p.origType
    end
    pendingAdvance[host] = nil
end

local function destroySessionObjects(s)
    clearCurrentObjective(s)
    if isTimer(s.attachWatch) then killTimer(s.attachWatch) end
    s.attachWatch = nil
    for id, entry in pairs(s.objects or {}) do
        if entry.camera then DyomCameras.remove(s, id) end
        removeEffect(s, entry)
        destroyObjMarker(entry)
        if isElement(entry.el) then destroyElement(entry.el) end
    end
    s.objects = {}
end

local function cleanupSession(host)
    restorePendingAdvance(host)
    local s = sessions[host]
    if not s then return end
    sessions[host] = nil
    destroySessionObjects(s)
end

-- Request server.lua to advance cleanly via atomic dyom:skipCutscene bounce
local function completeObjectObjective(s, stageIdx)
    if not s or s.curAdvancing or s.idx ~= stageIdx then return end
    local o = s.m and s.m.objectives and s.m.objectives[stageIdx]
    if not o or not O.OBJECTIVE_TYPES[o.type] then return end
    if not isElement(s.host) then return end

    s.curAdvancing = true
    clearCurrentObjective(s)

    pendingAdvance[s.host] = { obj = o, origType = o.type, idx = stageIdx }
    rawTriggerClient(s.host, "dyom:objAdvance", resourceRoot, stageIdx)

    -- Retry bounce once if packet is delayed
    setTimer(function()
        local p = pendingAdvance[s.host]
        if p and p.idx == stageIdx and isElement(s.host) then
            rawTriggerClient(s.host, "dyom:objAdvance", resourceRoot, stageIdx)
        end
    end, 400, 1)
end

-- High-priority handler runs right BEFORE server.lua's dyom:skipCutscene handler
addEvent("dyom:skipCutscene", true)
DyomGame.on("dyom:skipCutscene", resourceRoot, function(index)
    if source ~= resourceRoot or not client then return end
    local p = pendingAdvance[client]
    if p and p.idx == index and p.obj then
        p.obj.type = "cutscene"
    end
end, false, "high")

-- Low-priority handler restores original type in the exact same tick right AFTER server.lua
DyomGame.on("dyom:skipCutscene", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    restorePendingAdvance(client)
end, false, "low")

-------------------------------------------------------------------------------
-- Object spawning, hiding, and breakable damage / destruction
-------------------------------------------------------------------------------
local function startObjectMove(s, entry, resume)
    local spec, el = entry.spec, entry.el
    local mv = spec.move
    if not mv or not isElement(el) then return end
    local nodes = { { spec.x, spec.y, spec.z } }
    for _, p in ipairs(mv.points) do nodes[#nodes + 1] = { p[1], p[2], p[3] + mv.zOffset, p[4], p[5], p[6] } end
    local st = { i = resume and resume.i or 2, dir = resume and resume.dir or 1 }
    entry.moveState = st
    local function alive() return s.objects[entry.id] == entry and isElement(el) and not entry.broken end
    local step
    local function arrive()
        if not alive() then return end
        local n = #nodes
        if mv.mode == "loop" then
            st.i = st.i % n + 1
        elseif mv.mode == "pingpong" then
            local nextI = st.i + st.dir
            if nextI > n then st.dir, nextI = -1, n - 1 elseif nextI < 1 then st.dir, nextI = 1, 2 end
            st.i = nextI
        else
            if st.i >= n then return end
            st.i = st.i + 1
        end
        if mv.pause > 0 then setTimer(step, mv.pause * 1000, 1) else step() end
    end
    step = function()
        if not alive() then return end
        if #nodes < 2 then
            if mv.spin ~= 0 then
                local x, y, z = getElementPosition(el)
                moveObject(el, 1000, x, y, z, 0, 0, mv.spin, "Linear")
                setTimer(step, 1010, 1)
            end
            return
        end
        local target = nodes[clamp(st.i, 1, #nodes)]
        local cx, cy, cz = getElementPosition(el)
        local dx, dy, dz = target[1] - cx, target[2] - cy, target[3] - cz
        local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        local function go()
            if not alive() then return end
            local time = math.max(50, dist / mv.speed * 1000)
            local drx, dry, drz = 0, 0, mv.spin * time / 1000
            local hasRotation = target[4] ~= nil
            if hasRotation then
                -- turn to the point's own rotation by the shortest way while travelling there
                local rx, ry, rz = getElementRotation(el)
                drx, dry = (target[4] - rx + 180) % 360 - 180, (target[5] - ry + 180) % 360 - 180
                drz = (target[6] - rz + 180) % 360 - 180 + drz
            end
            moveObject(el, time, target[1], target[2], target[3], drx, dry, drz, "Linear")
            setTimer(function()
                if hasRotation and alive() and mv.spin == 0 then setElementRotation(el, target[4], target[5], target[6]) end
                arrive()
            end, time + 25, 1)
        end
        if mv.face and target[4] == nil and dx * dx + dy * dy > 0.01 then
            local want = (-math.deg(math.atan2(dx, dy)) + mv.yawOffset) % 360
            local _, _, rz = getElementRotation(el)
            local diff = (want - rz + 180) % 360 - 180
            if math.abs(diff) > 4 then
                local turn = clamp(math.abs(diff) / 120 * 1000, 120, 1500)
                moveObject(el, turn, cx, cy, cz, 0, 0, diff, "InOutQuad")
                setTimer(go, turn + 25, 1)
                return
            end
        end
        go()
    end
    step()
end

-- Objects attached to vehicles: attach when the vehicle appears, remove the object when its vehicle is gone.
local function watchAttached(s)
    local any
    for id, entry in pairs(s.objects or {}) do
        if entry.car and isElement(entry.el) then
            any = true
            local spec = entry.spec
            local car = DyomRunVehicle(s.host, entry.car)
            if not car then
                if entry.attached then
                    entry.attached = nil
                    if s.objects[id] == entry then
                        if entry.camera then DyomCameras.remove(s, id) end
                        removeEffect(s, entry)
                        destroyObjMarker(entry)
                        destroyElement(entry.el)
                        s.objects[id] = nil
                    end
                end
            elseif entry.attached ~= car then
                attachElements(entry.el, car, spec.ax, spec.ay, spec.az, spec.arx, spec.ary, spec.arz)
                entry.attached = car
            end
        end
    end
    if not any and isTimer(s.attachWatch) then killTimer(s.attachWatch); s.attachWatch = nil end
end

local function spawnObjectEntry(s, id, spec, noMove)
    if spec.sound then return installSound(s, id, spec) end
    if spec.effect then return installEffect(s, id, spec) end
    if spec.camera then
        -- security cameras are drawn and run client-side (client/cameras.lua), no server object
        s.objects[id] = { id = id, spec = spec, hp = 1, maxHp = 1, broken = false, camera = true }
        DyomCameras.install(s, id, spec)
        return s.objects[id]
    end
    local el = createObject(spec.model, spec.x, spec.y, spec.z, spec.rx, spec.ry, spec.rz)
    if not el then return nil end
    setElementInterior(el, spec.interior or s.defaultInt)
    setElementDimension(el, s.dim)
    setObjectScale(el, spec.scale or 1.0)
    setElementCollisionsEnabled(el, spec.collisions ~= false)
    setElementDoubleSided(el, spec.doublesided == true)
    setElementFrozen(el, spec.frozen ~= false)

    local entry = {
        id = id,
        el = el,
        spec = spec,
        hp = spec.hp or 100,
        maxHp = spec.hp or 100,
        broken = false,
        arrow = nil,
    }
    s.objects[id] = entry

    DyomData.set(el, "dyom:mapObj", {
        id = id,
        name = spec.name,
        breakable = spec.breakable == true,
        hp = entry.hp,
        maxHp = entry.maxHp,
        explosive = O.EXPLOSIVE_MODELS[spec.model] == true,
        -- DYOM missions: a door model swings open when pushed, as in DYOM (client/objects.lua); not one that
        -- moves along a route or rides on a car
        door = (s.m and s.m.legacy and not spec.move and (spec.car or 0) == 0) or nil,
    })

    if spec.breakable and spec.bar then
        DyomData.set(el, "dyom:objHealthbar", { spec.name, entry.hp, entry.maxHp })
    end

    if spec.arrow then
        local color = (D and D.arrowColors and D.arrowColors[spec.arrowColor]) or { 255, 195, 70 }
        entry.arrow = createArrowFor(s, el, color[1], color[2], color[3], (spec.arrowSize or 1.0) * 0.7, 1.4)
    end
    if (spec.car or 0) > 0 then
        entry.car = spec.car
        local car = DyomRunVehicle(s.host, spec.car)
        if car then
            attachElements(el, car, spec.ax, spec.ay, spec.az, spec.arx, spec.ary, spec.arz)
            entry.attached = car
        end
        s.attachWatch = s.attachWatch or setTimer(function() watchAttached(s) end, 400, 0)
    elseif spec.move and not noMove then startObjectMove(s, entry) end
    return entry
end

local function updateObjectStage(s, stageIdx)
    if not s or not s.objectSpecs then return end
    for id, spec in ipairs(s.objectSpecs) do
        local entry = s.objects[id]
        if spec.hide > 0 and spec.hide < stageIdx then
            if entry then
                if entry.camera then DyomCameras.remove(s, id) end
                removeEffect(s, entry)
                destroyObjMarker(entry)
                if isElement(entry.el) then destroyElement(entry.el) end
                s.objects[id] = nil
            end
        elseif spec.spawn == stageIdx and not entry then
            spawnObjectEntry(s, id, spec)
        end
    end
end

local function breakMissionObject(s, entry, killer)
    if not entry or entry.broken then return end
    entry.broken = true
    entry.hp = 0
    destroyObjMarker(entry)

    local el = entry.el
    if isElement(el) then
        local x, y, z = getElementPosition(el)
        DyomData.remove(el, "dyom:objHealthbar")
        DyomData.set(el, "dyom:mapObj", {
            id = entry.id,
            name = entry.spec.name,
            breakable = true,
            hp = 0,
            maxHp = entry.maxHp,
            broken = true,
        })

        local aud = sessionAudience(s)
        if #aud > 0 then
            rawTriggerClient(aud, "dyom:objBroken", resourceRoot, el, x, y, z, entry.spec.model,
                O.EXPLOSIVE_MODELS[entry.spec.model] == true)
        end

        -- Keep element alive briefly so clients can play breakObject() / shatter particles, then clean up
        setElementCollisionsEnabled(el, false)
        setTimer(function()
            if isElement(el) then destroyElement(el) end
        end, 450, 1)
    end

    if s.curObj and s.curObj.type == "destroyObject" and s.curTargetId == entry.id then
        completeObjectObjective(s, s.curIdx)
    end
end

-- Co-op rejoin: a player who joins a running mission gets what the others already see from this module:
-- blips and arrows (visible only to the mission's players), effects and 3D sounds, and the current
-- object objective. Mission objects themselves are ordinary elements in the mission's dimension.
function O.syncPlayer(host, player)
    local s = sessions[host]
    if not s or not isElement(player) then return end
    for _, el in ipairs(s.curElements or {}) do
        if isElement(el) then setElementVisibleTo(el, player, true) end
    end
    local core = DyomCore.running and DyomCore.running[host]
    for id, entry in pairs(s.objects or {}) do
        if isElement(entry.arrow) then setElementVisibleTo(entry.arrow, player, true) end
        if entry.effect and not entry.broken then
            local spec = entry.spec
            if entry.sound then
                local snd = spec.sound
                local audioSource = DyomPackages.source(core and core.package, snd.url)
                if audioSource ~= "" then
                    rawTriggerClient(player, "dyom:soundSet", resourceRoot, id, audioSource, snd.volume,
                        spec.x, spec.y, spec.z, snd.radius, snd.loop, spec.interior)
                end
            elseif spec.effect and spec.effect.kind ~= "explosion" then
                rawTriggerClient(player, "dyom:effectSet", resourceRoot, id, spec.effect.kind,
                    spec.x, spec.y, spec.z, spec.effect.fireSize, spec.effect.repeatSeconds)
            end
        end
    end
    local last = s.lastObjObjective
    if last and isElement(last[2]) then
        rawTriggerClient(player, "dyom:objObjective", resourceRoot, last[1], last[2], last[3], last[4])
    end
end

function O.prepareRun(host,mission)
    missionByHost[host] = {m=mission,objs=O.getMissionObjects(mission),tick=getTickCount(),prepared=true}
end

function O._session(host) return sessions[host] end   -- tests

function O.runEntry(host,id)
    local s = sessions[host]
    return s and s.objects[id]
end

function O.captureRunState(host)
    local result = {}
    local s = sessions[host]
    if not s then return result end
    for id,entry in pairs(s.objects) do
        local state = {hp=entry.hp,broken=entry.broken,move=entry.moveState and {i=entry.moveState.i,dir=entry.moveState.dir} or nil}
        if isElement(entry.el) and not state.broken then
            state.position = {getElementPosition(entry.el)}
            state.rotation = {getElementRotation(entry.el)}
        end
        result[id] = state
    end
    return result
end

function O.restoreRunState(host,rows,stage)
    local s = sessions[host]
    if not s then return false end
    s.idx = stage
    destroySessionObjects(s)
    for id,state in pairs(rows) do
        local spec = s.objectSpecs[id]
        if state.broken then
            s.objects[id] = {id=id,spec=spec,hp=0,maxHp=spec.hp,broken=true}
        else
            local entry = spawnObjectEntry(s,id,spec,true)
            if not entry then return false end
            if not entry.camera and not entry.effect then
                entry.hp = state.hp
                if state.position and not entry.car then
                    setElementPosition(entry.el,unpack(state.position))
                    setElementRotation(entry.el,unpack(state.rotation))
                end
                if spec.move then startObjectMove(s,entry,state.move) end
                local data = getElementData(entry.el,"dyom:mapObj")
                data.hp = state.hp
                DyomData.set(entry.el,"dyom:mapObj",data)
                if spec.breakable and spec.bar then
                    DyomData.set(entry.el,"dyom:objHealthbar",{spec.name,entry.hp,entry.maxHp})
                end
            end
        end
    end
    return true
end

local function beginObjectObjective(s, idx, o)
    clearCurrentObjective(s)
    local entry = s.objects[o.target]
    if not entry then
        -- If object was somehow not spawned yet, try spawning if valid
        local spec = s.objectSpecs[o.target]
        if spec and O.inStage(spec, idx) then
            entry = spawnObjectEntry(s, o.target, spec)
        end
    end
    if not entry then return end

    if o.type == "destroyObject" and (entry.broken or not isElement(entry.el)) then
        -- Already destroyed earlier in the mission
        setTimer(function() completeObjectObjective(s, idx) end, 150, 1)
        return
    end
    if not isElement(entry.el) then return end

    s.curObj = o
    s.curIdx = idx
    s.curTargetId = o.target
    s.curHits = 0
    s.curAdvancing = false

    local el = entry.el
    local defaultColors = {
        photoObject   = { 100, 210, 255 },
        shootObject   = { 255, 165, 50 },
        destroyObject = { 255, 55, 55 },
        touchObject   = { 255, 215, 65 },
    }
    local rgb = (D and D.arrowColors and D.arrowColors[o.markerColor]) or defaultColors[o.type] or { 255, 215, 65 }

    local blip = createBlipAttachedTo(el, 0, 2, rgb[1], rgb[2], rgb[3], 255, 0, 99999)
    if blip then
        setElementInterior(blip, getElementInterior(el))
        setElementDimension(blip, s.dim)
        setVisibility(blip, s)
        s.curElements[#s.curElements + 1] = blip
    end
    local arrow = createArrowFor(s, el, rgb[1], rgb[2], rgb[3], 0.85, 1.8)
    if arrow then s.curElements[#s.curElements + 1] = arrow end

    local aud = sessionAudience(s)
    if o.type == "photoObject" then
        for _, p in ipairs(aud) do
            if isLivingPlayer(p) and (getPedWeapon(p, 9) ~= 43 or (getPedTotalAmmo(p, 9) or 0) < 1) then
                giveWeapon(p, 43, 12, false)
            end
        end
        s.lastObjObjective = { "photoObject", el, idx, { maxRange = o.maximum or 35 } }
        rawTriggerClient(aud, "dyom:objObjective", resourceRoot, "photoObject", el, idx, { maxRange = o.maximum or 35 })
    elseif o.type == "shootObject" then
        s.lastObjObjective = { "shootObject", el, idx, { hits = o.hits or 1 } }
        rawTriggerClient(aud, "dyom:objObjective", resourceRoot, "shootObject", el, idx, { hits = o.hits or 1 })
    elseif o.type == "destroyObject" then
        -- Always display healthbar during a Destroy object objective
        DyomData.set(el, "dyom:objHealthbar", { entry.spec.name, entry.hp, entry.maxHp })
        s.lastObjObjective = { "destroyObject", el, idx, {} }
        rawTriggerClient(aud, "dyom:objObjective", resourceRoot, "destroyObject", el, idx, {})
    elseif o.type == "touchObject" then
        local radius = clamp(tonumber(o.radius) or 2.0, 0.5, 15.0)
        s.lastObjObjective = { "touchObject", el, idx, { radius = radius } }
        rawTriggerClient(aud, "dyom:objObjective", resourceRoot, "touchObject", el, idx, { radius = radius })
        s.touchTimer = setTimer(function()
            if not sessions[s.host] or s.curIdx ~= idx or s.curAdvancing or not isElement(el) then return end
            local ox, oy, oz = getElementPosition(el)
            local oint = getElementInterior(el)
            local effRadius = radius + (entry.spec.scale or 1.0) * 0.6
            for _, p in ipairs(sessionAudience(s)) do
                if isLivingPlayer(p) and getElementDimension(p) == s.dim and getElementInterior(p) == oint then
                    local ref = getPedOccupiedVehicle(p) or p
                    local px, py, pz = getElementPosition(ref)
                    if getDistanceBetweenPoints3D(px, py, pz, ox, oy, oz) <= effRadius then
                        completeObjectObjective(s, idx)
                        return
                    end
                end
            end
        end, 150, 0)
    end
end

-------------------------------------------------------------------------------
-- Client -> Server interaction events (damage, photo, shoot, touch)
-------------------------------------------------------------------------------
local function damageBreakable(s, entry, damage, attacker)
    if not entry.spec.breakable or entry.broken then return end
    entry.hp = math.max(0, entry.hp - clamp(tonumber(damage) or 15, 1, 500))
    if entry.hp <= 0 then
        breakMissionObject(s, entry, attacker)
    elseif entry.spec.bar or (s.curObj and s.curObj.type == "destroyObject" and s.curTargetId == entry.id) then
        DyomData.set(entry.el, "dyom:objHealthbar", { entry.spec.name, entry.hp, entry.maxHp })
    end
end

-- Apply scripted blast damage once per mission, without crediting a viewer
-- with a player-only shoot objective.
function O.tankImpact(vehicle, x, y, z, kind)
    local dim, interior = getElementDimension(vehicle), getElementInterior(vehicle)
    for _, s in pairs(sessions) do
        if s.dim == dim then
            for _, entry in pairs(s.objects) do
                if isElement(entry.el) and entry.spec.breakable and getElementInterior(entry.el) == interior then
                    local d = getDistanceBetweenPoints3D(x, y, z, getElementPosition(entry.el))
                    if kind == 0 then
                        if d <= 1.5 then damageBreakable(s, entry, 25, vehicle) end
                    elseif d <= 10.5 then
                        damageBreakable(s, entry, math.max(25, math.floor((1 - d / 11) * 160)), vehicle)
                    end
                end
            end
        end
    end
end

addEvent("dyom:objHit", true)
DyomGame.on("dyom:objHit", resourceRoot, function(el, damage, weapon)
    if source ~= resourceRoot or not client or not isElement(el) then return end
    local s = playerSession(client)
    if not s or not isLivingPlayer(client) or getElementDimension(client) ~= s.dim then return end

    local foundEntry = nil
    for _, entry in pairs(s.objects) do
        if entry.el == el then foundEntry = entry; break end
    end
    if not foundEntry or foundEntry.broken then return end

    -- Range check
    local px, py, pz = getElementPosition(client)
    local ox, oy, oz = getElementPosition(el)
    if getDistanceBetweenPoints3D(px, py, pz, ox, oy, oz) > 180 then return end

    -- Progress "Shoot object" objective if active on this object
    if s.curObj and s.curObj.type == "shootObject" and s.curTargetId == foundEntry.id and not s.curAdvancing then
        s.curHits = (s.curHits or 0) + 1
        local needed = s.curObj.hits or 1
        if s.curHits >= needed then
            completeObjectObjective(s, s.curIdx)
        else
            local aud = sessionAudience(s)
            rawTriggerClient(aud, "dyom:subtitle", resourceRoot,
                ("Target hit (%d/%d)"):format(s.curHits, needed), 1800)
        end
    end

    damageBreakable(s, foundEntry, damage, client)
end)

addEvent("dyom:objPhotoTaken", true)
DyomGame.on("dyom:objPhotoTaken", resourceRoot, function(el, stageIdx)
    if source ~= resourceRoot or not client or not isElement(el) then return end
    local s = playerSession(client)
    if not s or not isLivingPlayer(client) or s.curAdvancing or s.curIdx ~= stageIdx then return end
    if not s.curObj or s.curObj.type ~= "photoObject" then return end

    local entry = s.objects[s.curTargetId]
    if not entry or entry.el ~= el then return end
    if getPedWeapon(client) ~= 43 or getElementDimension(client) ~= s.dim
        or getElementInterior(client) ~= getElementInterior(el) then return end

    local px, py, pz = getElementPosition(client)
    local ox, oy, oz = getElementPosition(el)
    local maxRange = (s.curObj.maximum or 35) + 3
    if getDistanceBetweenPoints3D(px, py, pz, ox, oy, oz) <= maxRange then
        completeObjectObjective(s, stageIdx)
    end
end)

addEvent("dyom:objTouched", true)
DyomGame.on("dyom:objTouched", resourceRoot, function(el, stageIdx)
    if source ~= resourceRoot or not client or not isElement(el) then return end
    local s = playerSession(client)
    if not s or not isLivingPlayer(client) or s.curAdvancing or s.curIdx ~= stageIdx then return end
    if not s.curObj or s.curObj.type ~= "touchObject" then return end

    local entry = s.objects[s.curTargetId]
    if not entry or entry.el ~= el then return end
    if getElementDimension(client) ~= s.dim or getElementInterior(client) ~= getElementInterior(el) then return end

    local ref = getPedOccupiedVehicle(client) or client
    local px, py, pz = getElementPosition(ref)
    local ox, oy, oz = getElementPosition(el)
    -- the player's game measures against the object's own shape (client/objects.lua); a big object's origin can be
    -- far from the side the player touches, so the check here only rules out reports from far away
    local radius = (s.curObj.radius or 2.0) + (entry.spec.scale or 1.0) * 12 + 4.0
    if getDistanceBetweenPoints3D(px, py, pz, ox, oy, oz) <= radius then
        completeObjectObjective(s, stageIdx)
    end
end)

-------------------------------------------------------------------------------
-- Lifecycle hooks from objects.lua (D.checkMission + triggerClientEvent)
-------------------------------------------------------------------------------
O._onMissionValidated = function(m, objs)
    local rec = { m = m, objs = objs, tick = getTickCount() }
    recentValidated = rec
    if isElement(client) then
        missionByHost[client] = rec
    end
end

local function extractHost(sendTo)
    if isElement(sendTo) and getElementType(sendTo) == "player" then return sendTo end
    if type(sendTo) == "table" and isElement(sendTo[1]) then return sendTo[1] end
    return nil
end

O._onServerBroadcast = function(sendTo, eventName, _, a1, a2, a3)
    if eventName == "dyom:started" then
        local host = isElement(a1) and a1 or extractHost(sendTo)
        if not host then return end
        cleanupSession(host)

        -- the mission being started (O.prepareRun, called by the start itself) wins; otherwise the one validated
        -- right before this start, then the host's last validated one
        local rec = missionByHost[host]
        local fresh = recentValidated and recentValidated.m and recentValidated.tick
            and getTickCount() - recentValidated.tick <= 100
        if not (rec and rec.prepared) and fresh and (not rec or (rec.tick or 0) <= recentValidated.tick) then
            rec = recentValidated
        end
        if not rec then return end
        rec.prepared = nil             -- used up: a later start that skips O.prepareRun does not reuse it
        missionByHost[host] = rec

        local s = {
            host = host,
            members = type(a2) == "table" and a2 or {},
            dim = nil, -- populated on dyom:env (after spawnParticipant moves host to mission dim)
            defaultInt = rec.m.start and rec.m.start.int or getElementInterior(host),
            m = rec.m,
            objectSpecs = rec.objs or O.getMissionObjects(rec.m),
            objects = {},
            curElements = {},
            idx = 0,
            stage0Spawned = false,
        }
        sessions[host] = s

    elseif eventName == "dyom:env" then
        local host = extractHost(sendTo)
        local s = host and sessions[host]
        if not s then return end
        local dim = getElementDimension(host)
        if dim and dim ~= 0 then s.dim = dim end
        if not s.stage0Spawned and s.dim then
            s.stage0Spawned = true
            updateObjectStage(s, 0)
        end

    elseif eventName == "dyom:objective" then
        local host = extractHost(sendTo)
        local s = host and sessions[host]
        if not s then return end
        local dim = getElementDimension(host)
        if dim and dim ~= 0 then s.dim = dim end
        if not s.stage0Spawned and s.dim then
            s.stage0Spawned = true
            updateObjectStage(s, 0)
        end
        restorePendingAdvance(host)
        local idx = tonumber(a3)
        if not idx then return end
        s.idx = idx
        clearCurrentObjective(s)
        updateObjectStage(s, idx)
        local o = s.m and s.m.objectives and s.m.objectives[idx]
        if o and O.OBJECTIVE_TYPES[o.type] then
            beginObjectObjective(s, idx, o)
        end

    elseif eventName == "dyom:banner" then
        local host = extractHost(sendTo)
        if host then
            restorePendingAdvance(host)
            local s = sessions[host]
            if s then clearCurrentObjective(s) end
        end

    elseif eventName == "dyom:ended" then
        local host = extractHost(sendTo)
        if host then cleanupSession(host) end
    end
end

addEventHandler("onPlayerQuit", root, function()
    cleanupSession(source)
    missionByHost[source] = nil
end)

addEventHandler("onResourceStop", resourceRoot, function()
    for host in pairs(sessions) do
        cleanupSession(host)
    end
end)
