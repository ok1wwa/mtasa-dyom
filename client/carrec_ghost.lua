-- Editor route ghosts: translucent copies of vehicles and actors that replay their routes in a loop,
-- so the author can see how a recorded (carrec) route, a waypoint route or an actor patrol will move.
-- Toggle with the "Ghost preview" button on the Vehicles tab or /dyomghost. Editor only.

local C = DyomCarrec

function C.gunOrigin(vehicle)
    local m = getElementMatrix(vehicle)
    local sea = getElementModel(vehicle) == C.SEA_SPARROW
    local side,forward,up = sea and -0.5 or 0, sea and 2.4 or 5, sea and -0.785 or -1
    local function axis(i)
        return m[4][i]+side*m[1][i]+forward*m[2][i]+up*m[3][i]
    end
    return axis(1),axis(2),axis(3)
end

-- Visual interpolation only. Rocket impacts are dispatched by the server.
function C.drawAircraftFire(vehicle,decoded,t)
    if getElementInterior(vehicle)~=getElementInterior(localPlayer)
        or getElementDimension(vehicle)~=getElementDimension(localPlayer) then return end
    for _,e in ipairs(decoded.shots) do
        if e.launch and e.launch<=t and t<e.time then
            local u=(t-e.launch)/(e.time-e.launch)
            local tail=math.max(0,u-120/(e.time-e.launch))
            local x,y,z=C.lerp(e.sx,e.x,u),C.lerp(e.sy,e.y,u),C.lerp(e.sz,e.z,u)
            dxDrawLine3D(C.lerp(e.sx,e.x,tail),C.lerp(e.sy,e.y,tail),C.lerp(e.sz,e.z,tail),
                x,y,z,tocolor(220,220,220,170),4)
            dxDrawLine3D(x,y,z,x,y,z+0.12,tocolor(255,176,65),8)
        elseif e.kind==0 and t>=e.time and t-e.time<55 then
            local x,y,z=C.gunOrigin(vehicle)
            dxDrawLine3D(x,y,z,e.x,e.y,e.z,tocolor(255,218,120,165),1.5)
        end
    end
end
local D = DyomOptions

local GHOST_ALPHA = 105
local PAUSE_MS = 1500
local GAIT = {
    walk = {speed = 1.6, anim = "WALK_player"},
    run = {speed = 4.5, anim = "run_player"},
    sprint = {speed = 7, anim = "sprint_civi"},
}

local enabled = false
local ghosts = {}
local signature = ""
local lastCheck = 0
local toggleButton

local function readWaypoints(path)
    if type(path) ~= "string" or path == "" then return nil end
    local points = D.waypoints(path)
    if type(points) ~= "table" or #points == 0 then return nil end
    return points
end

local function destroyGhosts()
    for _, g in ipairs(ghosts) do
        if isElement(g.driver) then destroyElement(g.driver) end
        if isElement(g.element) then destroyElement(g.element) end
    end
    ghosts = {}
end

local function polyline(points, loop)
    local poly = {}
    for _, p in ipairs(points) do poly[#poly + 1] = {p[1], p[2], p[3]} end
    if loop and #poly > 1 then poly[#poly + 1] = {poly[1][1], poly[1][2], poly[1][3]} end
    local cum = {0}
    for i = 2, #poly do
        local a, b = poly[i - 1], poly[i]
        cum[i] = cum[i - 1] + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
    end
    return poly, cum
end

local function placeInWorld(element, interior)
    setElementInterior(element, interior and interior >= 0 and interior or getElementInterior(localPlayer))
    setElementDimension(element, getElementDimension(localPlayer))
    setElementAlpha(element, GHOST_ALPHA)
    setElementCollisionsEnabled(element, false)
end

local function ghostVehicle(row, interior, decoded, points, loop, speed, scale, label)
    local x, y, z = row.x, row.y, row.z
    if decoded then x, y, z = decoded.frames[1][2], decoded.frames[1][3], decoded.frames[1][4]
    elseif points then x, y, z = points[1][1], points[1][2], points[1][3] end
    local vehicle = createVehicle(row.model, x, y, z)
    if not vehicle then return end
    placeInWorld(vehicle, interior)
    setVehicleColor(vehicle, 120, 200, 255, 120, 200, 255)
    setElementFrozen(vehicle, true)
    setVehicleDamageProof(vehicle, true)
    if row.customModel then DyomMissionModels.carrecVehicle(vehicle,row) end
    local g = {kind = "vehicle", element = vehicle, decoded = decoded, loop = loop, scale = scale, t0 = getTickCount(), speed = speed,
        base = getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) or 0.6}
    if points then g.poly, g.cum = polyline(points, loop) end
    if row.driverHidden ~= true then
        local ped = createPed(tonumber(row.driverSkin) or 7, x, y, z)
        if ped then
            placeInWorld(ped, interior)
            if warpPedIntoVehicle(ped, vehicle, 0) then g.driver = ped else destroyElement(ped) end
        end
    end
    ghosts[#ghosts + 1] = g
end

local function vehicleSource(row, vehicleRow, interior, recordedOnly)
    local rec = row.routeRec
    local decoded = rec and rec ~= "" and C.decode(rec) or nil
    if recordedOnly and not decoded then return end
    local points = not decoded and readWaypoints(row.drivePath) or nil
    if decoded or points then
        local speed = (tonumber(row.routeSpeed) or 30) / 3.6
        ghostVehicle(vehicleRow, interior, decoded, points, row.routeLoop == true, speed,
            (tonumber(row.routeScale) or 100) / 100)
    end
end

local function addOtherVehicles(current)
    local mission = dyomEditorMission and dyomEditorMission()
    if mission then
        for _,car in ipairs(mission.vehicles or {}) do
            if car ~= current then vehicleSource(car,car,car.interior,true) end
            for _,step in ipairs(car.actions or {}) do
                if step.kind=="drive" then vehicleSource(step,car,car.interior,true) end
            end
        end
        for _,obj in ipairs(mission.objectives or {}) do
            if obj.type=="vehicleRoute" and obj.routeAction=="drive" then
                local car = mission.vehicles[obj.target]
                if car and car ~= current then vehicleSource(obj,car,car.interior,true) end
            end
        end
    end
end

local liveOwner
-- A paused take can be inspected before saving it to the mission.
local draft = false
function dyomPreviewTake(row,decoded,loop,owner,scale)
    destroyGhosts()
    signature = ""
    draft, liveOwner = false, nil
    if not row then return false end
    ghostVehicle(row,row.interior,decoded,nil,loop,0,(tonumber(scale) or 100)/100)
    if #ghosts == 0 then return false end
    draft = true
    addOtherVehicles(owner or row)
    -- Start every track on the same tick, after loading all the models.
    local now = getTickCount()
    for _,g in ipairs(ghosts) do g.t0 = now end
    return true
end

local function ghostPed(row, points, loop, gait)
    local info = GAIT[gait] or GAIT.walk
    local ped = createPed(DyomMissionModels.id("actors",row.model or 0,row.customModel), points[1][1], points[1][2], points[1][3])
    if not ped then return end
    placeInWorld(ped, row.interior)
    if row.model==0 and not row.customModel then DyomPlayerPreview.style(ped,row.clothes) end
    setElementFrozen(ped, true)
    setPedAnimation(ped, "ped", info.anim, -1, true, true, false, false)
    local g = {kind = "ped", element = ped, loop = loop, t0 = getTickCount(), speed = info.speed}
    g.poly, g.cum = polyline(points, loop)
    ghosts[#ghosts + 1] = g
end

local function build()
    destroyGhosts()
    local M = dyomEditorMission and dyomEditorMission()
    if not M then return end
    for _, v in ipairs(M.vehicles or {}) do
        vehicleSource(v, v, v.interior)
        for _, step in ipairs(v.actions or {}) do
            if step.kind == "drive" then vehicleSource(step, v, v.interior) end
        end
    end
    for _, o in ipairs(M.objectives or {}) do
        if o.type == "vehicleRoute" and o.routeAction == "drive" then
            local car = M.vehicles and M.vehicles[o.target]
            if car then
                local merged = {model = car.model, customModel=car.customModel, x = car.x, y = car.y, z = car.z,
                    driverSkin = o.driverSkin or car.driverSkin, driverHidden = o.driverHidden}
                vehicleSource(o, merged, car.interior)
            end
        elseif o.type == "actorTask" and (o.task == "move" or o.task == "patrol") then
            local actor = M.peds and M.peds[o.target]
            local points = readWaypoints(o.path)
            if actor and points then ghostPed(actor, points, o.task == "patrol" and o.patrolLoop ~= false, o.patrolSpeed) end
        end
    end
    for _, p in ipairs(M.peds or {}) do
        if p.behaviour == "PATROL" then
            local points = readWaypoints(p.patrolPath)
            if points and #points > 1 then ghostPed(p, points, p.patrolLoop ~= false, p.patrolSpeed) end
        end
        for _, step in ipairs(p.actions or {}) do
            if step.kind == "move" then
                local points = readWaypoints(step.path)
                if points then
                    table.insert(points, 1, {p.x, p.y, p.z})
                    ghostPed(p, points, step.loop == true, step.speed)
                    break
                end
            end
        end
    end
end

local function currentSignature()
    local M = dyomEditorMission and dyomEditorMission()
    if not M then return "" end
    local parts = {}
    for _, v in ipairs(M.vehicles or {}) do
        parts[#parts + 1] = table.concat({DyomMissionModels.id("vehicles",v.model,v.customModel), v.x, v.y, v.z, #(v.routeRec or ""), v.drivePath or "", tostring(v.routeLoop),
            v.routeScale or "", v.routeSpeed or "", v.driverSkin or "", tostring(v.driverHidden)}, ",")
        for _, step in ipairs(v.actions or {}) do
            parts[#parts + 1] = table.concat({step.kind, #(step.routeRec or ""), step.drivePath or "", tostring(step.routeLoop), step.routeScale or ""}, ",")
        end
    end
    for _, p in ipairs(M.peds or {}) do
        local steps = {}
        for _, step in ipairs(p.actions or {}) do steps[#steps + 1] = (step.path or "") .. tostring(step.loop) .. (step.speed or "") end
        parts[#parts + 1] = table.concat({DyomMissionModels.id("actors",p.model,p.customModel), p.x, p.y, p.z, p.behaviour or "", p.patrolPath or "", tostring(p.patrolLoop),
            p.patrolSpeed or "", p.clothes or "", table.concat(steps, "|")}, ",")
    end
    for _, o in ipairs(M.objectives or {}) do
        if o.type == "vehicleRoute" or o.type == "actorTask" then
            parts[#parts + 1] = table.concat({o.type, o.target or "", #(o.routeRec or ""), o.drivePath or "", o.path or "",
                tostring(o.routeLoop), tostring(o.patrolLoop), o.driverSkin or "", tostring(o.driverHidden)}, ",")
        end
    end
    return table.concat(parts, ";")
end

local function updateButton()
    if isElement(toggleButton) then guiSetText(toggleButton, "Ghost preview: " .. (enabled and "On" or "Off")) end
end

function dyomGhostIsOn() return enabled end

function dyomGhostToggle(state)
    if state == nil then state = not enabled end
    enabled = state == true
    if not enabled and not liveOwner and not draft then destroyGhosts(); signature = "" end
    updateButton()
    outputChatBox("[Route Ghost] " .. (enabled and "ON - translucent copies replay vehicle and actor routes." or "OFF."), 120, 220, 255)
    return enabled
end

function dyomGhostRegisterButton(button)
    toggleButton = button
    updateButton()
end

addCommandHandler("dyomghost", function() dyomGhostToggle() end)

local function moveAlong(g, now)
    local elapsed = (now - g.t0) / 1000 * (g.scale or 1)
    local total = g.cum[#g.cum]
    if total < 0.05 then return end
    local cycle = total / g.speed + PAUSE_MS / 1000
    local t = elapsed % cycle
    local s = math.min(total, t * g.speed)
    if g.loop then s = (elapsed * g.speed) % total end
    local i = 2
    while i < #g.poly and g.cum[i] < s do i = i + 1 end
    local a, b = g.poly[i - 1], g.poly[i]
    local len = g.cum[i] - g.cum[i - 1]
    local u = len > 0.001 and (s - g.cum[i - 1]) / len or 1
    local x, y, z = a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u
    local heading = -math.deg(math.atan2(b[1] - a[1], b[2] - a[2])) % 360
    if g.kind == "ped" then
        setElementPosition(g.element, x, y, z, false)
        setPedRotation(g.element, heading)
    else
        setElementPosition(g.element, x, y, z + (g.base or 0.6), false)
        setElementRotation(g.element, 0, 0, heading)
    end
end

addEventHandler("onClientPreRender", root, function()
    local now = getTickCount()
    local owner, clock
    if dyomCarrecRecordingClock then owner, clock = dyomCarrecRecordingClock(now) end
    if liveOwner ~= owner then
        destroyGhosts()
        signature, liveOwner = "", owner
        if owner then addOtherVehicles(owner) end
    end
    if not owner and not enabled and not draft then return end
    if not owner and not draft and (not (dyomEditorPreviewing and dyomEditorPreviewing()) or (dyomCarrecBusy and dyomCarrecBusy())) then
        if #ghosts > 0 then destroyGhosts(); signature = "" end
        return
    end
    if not owner and not draft and now - lastCheck > 500 then
        lastCheck = now
        local current = currentSignature()
        if current ~= signature then signature = current; build() end
    end
    for _, g in ipairs(ghosts) do
        if isElement(g.element) then
            if g.decoded then
                local dur = g.decoded.duration
                local elapsed = (clock or (now - g.t0)) * (g.scale or 1)
                local t = g.loop and (elapsed % dur) or math.min(clock and elapsed or elapsed % (dur + PAUSE_MS), dur)
                local x, y, z, rx, ry, rz, _, _, _, _, _, _, yaw, pitch = C.sample(g.decoded, t, nil)
                setElementPosition(g.element, x, y, z, false)
                setElementRotation(g.element, rx, ry, rz)
                if g.decoded.aircraft then
                    if g.decoded.aircraft == C.HYDRA then setVehicleAdjustableProperty(g.element,yaw) end
                    C.drawAircraftFire(g.element,g.decoded,t)
                elseif yaw and getElementModel(g.element) == C.RHINO then
                    setVehicleTurretPosition(g.element, yaw, pitch)
                end
            elseif g.poly then
                moveAlong(g, now)
            end
        end
    end
end)

addEventHandler("dyom:started", resourceRoot, function()
    destroyGhosts(); signature = ""
    enabled, draft = false, false
    updateButton()
end)
addEventHandler("onClientResourceStop", resourceRoot, destroyGhosts)
