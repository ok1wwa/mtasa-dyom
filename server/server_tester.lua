-- The door for the separate test resource "dyom_tester" (an AI or a script plays missions with it on a test server).
-- Does nothing unless that resource is running: the export answers to it alone, and the test resource only acts on
-- players who typed /dyomtester on.
local D = DyomOptions
local runs = setmetatable({},{__mode="k"})   -- [player] = their last run, to tell a finished mission from a stopped one
local actions = {}

local HIDDEN = {routeRec=true,routePoints=true,trainRide=true,chart=true,mapObjects=true}
local function plain(row)
    local out = {}
    for key,value in pairs(row or {}) do
        if not HIDDEN[key] and type(value) ~= "table" then out[key] = value end
    end
    return out
end

local function read(path)
    if not fileExists(path) then return nil end
    local file = fileOpen(path,true)
    if not file then return nil end
    local size = fileGetSize(file)
    local data = size > 0 and size <= 1024*1024 and fileRead(file,size)
    fileClose(file)
    return data or nil
end

-- Unpublished missions are private: the test player gets the ones of his own account and the published ones.
local function folders(player)
    local list,visible = {},DyomCore.visibleFolders(player)
    for _,name in ipairs(pathListDir("missions") or {}) do
        if visible[name:lower()] and fileExists("missions/"..name.."/mission.json") then list[#list+1] = name end
    end
    table.sort(list)
    return list
end

local function elementRow(id,row,element)
    local out = {id=id,name=row.name,element=element}
    if not isElement(element) then out.exists = false; return out end
    out.x,out.y,out.z = getElementPosition(element)
    out.interior,out.health,out.exists = getElementInterior(element),math.floor(getElementHealth(element)),true
    return out
end

function actions.missions(player) return folders(player) end

-- The .dat missions of the Legacy page. notes = values brought into range and features that are not supported.
function actions.legacy()
    local rows = DyomLegacy.list()
    for _,row in ipairs(rows) do row.notes = row.notes and #row.notes or 0 end
    return rows
end

-- The same as Random online on the Legacy page. The mission starts by itself once it is there (see randomState).
function actions.random(player)
    if DyomCore.running[player] then return false,"Finish the running mission first." end
    if isPedInVehicle(player) then removePedFromVehicle(player) end
    if DyomLegacy.randomState(player) then return true end
    DyomLegacy.playRandom(player)
    local busy,code = DyomLegacy.randomState(player)
    if not busy and not DyomCore.running[player] then return false,code or "unavailable" end
    return true
end
function actions.randomState(player)
    local busy,code,client = DyomLegacy.randomState(player)
    return {busy=busy,code=code,inGame=client}
end

-- mission = a folder under missions/, legacy:<file name> for a .dat, or the mission itself as a table
function actions.check(player,mission)
    local raw,folder = mission,nil
    if type(mission) == "string" and mission:sub(1,7):lower() == "legacy:" then
        local legacy,reason,entry = DyomLegacy.load(mission:sub(8))
        if not legacy then return false,reason or "Mission not found." end
        return legacy,nil,entry
    end
    if type(mission) == "string" then
        for _,name in ipairs(folders(player)) do if name:lower() == mission:lower() then folder = name end end
        if not folder then return false,"There is no mission folder called "..mission..", or it is somebody's private draft." end
        local data = (read("missions/"..folder.."/mission.json") or ""):gsub("^\239\187\191","")
        raw = fromJSON(data)
    end
    if type(raw) ~= "table" then return false,"The mission is not valid JSON." end
    local clean,reason = DyomCore.clean(raw)
    if not clean then return false,reason end
    clean.packageFolder = folder
    clean.author = type(raw.author) == "string" and raw.author or "Test"
    return clean
end

function actions.start(player,mission,startAt)
    local clean,reason = actions.check(player,mission)
    if not clean then return false,reason end
    if DyomCore.occupied(player) then return false,"busy" end
    if isPedInVehicle(player) then removePedFromVehicle(player) end
    startAt = math.floor(tonumber(startAt) or 1)
    if startAt < 2 or startAt > #clean.objectives then startAt = nil end
    DyomCore.start(player,clean,false,nil,nil,nil,startAt)
    runs[player] = DyomCore.running[player]
    if not runs[player] then return false,"The mission did not start." end
    return {name=clean.name,objectives=#clean.objectives,startAt=startAt or 1}
end

function actions.stop(player)
    if DyomCore.running[player] then DyomCore.stop(player,true) end
    return true
end

function actions.next(player)
    if not DyomCore.running[player] then return false,"No mission is running." end
    DyomCore.running[player].m.skipped = true
    DyomCore.advance(player)
    return true
end

function actions.state(player)
    local s = DyomCore.running[player]
    if s and runs[player] ~= s then runs[player] = s end   -- a retry makes a new run
    local last = runs[player]
    if not last then return {running=false} end
    local out = {running=s ~= nil,passed=last.done == true,failed=last.failed == true,reason=last.failReason,
        legacy=last.m.legacyKey,author=last.m.author,name=last.m.name,index=last.idx,total=#last.m.objectives,dimension=last.dim,startInterior=last.m.start.int,
        loading=last.pendingAssets ~= nil,actors={},vehicles={},objects={},pickups={},targets={}}
    local objective = last.m.objectives[last.idx]
    if objective then
        out.objective = plain(objective)
        out.objective.typeName = D.names[objective.type]
    end
    if not s then return out end
    for _,id in ipairs(s.targets or {}) do out.targets[#out.targets+1] = id end
    for id,row in ipairs(s.m.peds) do
        if s.peds[id] then
            local actor = elementRow(id,row,s.peds[id])
            actor.group = row.group
            if actor.exists then
                actor.dead = isPedDead(s.peds[id])
                local car = getPedOccupiedVehicle(s.peds[id])
                for other,vehicle in pairs(s.vehs) do if vehicle == car then actor.vehicle = other end end
            end
            out.actors[#out.actors+1] = actor
        end
    end
    for id,row in ipairs(s.m.vehicles) do
        if s.vehs[id] then
            local car = elementRow(id,row,s.vehs[id])
            car.model = row.model
            if car.exists then car.blown = isVehicleBlown(s.vehs[id]) end
            out.vehicles[#out.vehicles+1] = car
        end
    end
    for id,row in ipairs(s.m.pickups) do
        if s.pickups[id] then out.pickups[#out.pickups+1] = elementRow(id,row,s.pickups[id]) end
    end
    if objective and DyomObjects.OBJECTIVE_TYPES[objective.type] then
        local entry = DyomObjects.runEntry(player,objective.target)
        if entry then out.objects[1] = elementRow(objective.target,entry.spec,entry.el) end
    end
    return out
end

function dyomTester(action,player,...)
    if not sourceResource or getResourceName(sourceResource) ~= "dyom_tester" then return false,"Only dyom_tester may use this." end
    if not actions[action] then return false,"Unknown action." end
    if action == "missions" then return actions.missions(player) end
    if action == "legacy" then return actions.legacy() end
    if action == "check" then
        local clean,reason,entry = actions.check(player,...)
        if not clean then return false,reason end
        return {name=clean.name,author=clean.author or entry and entry.author,objectives=#clean.objectives,actors=#clean.peds,
            vehicles=#clean.vehicles,notes=entry and entry.skipped or nil}
    end
    if not isElement(player) or not DyomGame.authorized(player) then return false,"Log in to DYOM on the test player first." end
    return actions[action](player,...)
end
