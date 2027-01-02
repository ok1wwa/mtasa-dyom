-- DYOM tester: plays and inspects MTA DYOM missions for an AI or a script.
--
-- It talks through files, so any program that can write a file can use it (ai/dyom-test.js does it for Claude,
-- Gemini and the command line):
--   io/in/<name>.json    a request: {"agent":"gemini","steps":[{"do":"status"},{"do":"screenshot"}]}
--   io/out/<name>.json   the answer: {"ok":true,"results":[...],"log":[...]}
--   io/shots/*.jpg       screenshots,  io/missions/*.json  missions to try,  io/reports/*.md  reports
--   io/alive.json        written every 3 s while the resource runs
--
-- Nothing happens to a player who has not typed /dyomtester on. Requests can only name the steps below: no Lua
-- code from a request is ever run.
local DYOM_NAMES = {"mtasa-dyom","dyom_mta","dyom","mta-dyom"}
local POLL_MS,MAX_STEPS,MAX_REQUEST = 400,200,2*1024*1024
local LOG_LINES = 300

local tester            -- the player who plays for the tests
local busyWith          -- the request being worked on
local log,logCount = {},0
local shots = {}        -- [tag] = the screenshot being waited for
local asks = {}         -- [ticket] = an answer of the player's game being waited for
local serial = 0
local steps = {}

-------------------------------------------------------------------------------
-- Files
-------------------------------------------------------------------------------
local function write(path,data)
    if fileExists(path) then fileDelete(path) end
    local file = fileCreate(path)
    if not file then return false end
    fileWrite(file,data)
    fileClose(file)
    return true
end

local function read(path)
    local file = fileExists(path) and fileOpen(path,true)
    if not file then return nil end
    local size = fileGetSize(file)
    local data = size > 0 and size <= MAX_REQUEST and fileRead(file,size) or nil
    fileClose(file)
    return data
end

-- a file name without any way out of its folder
local function safe(name)
    name = tostring(name or ""):gsub("[^%w%._%-]","_"):gsub("%.%.+","_"):gsub("^%.+","")
    return name ~= "" and name:sub(1,80) or nil
end

-------------------------------------------------------------------------------
-- The log: script errors and warnings of the server and of the test player's game
-------------------------------------------------------------------------------
local levels = {[0]="debug","error","warning","info"}
local function note(side,message,level,file,line)
    local last = log[#log]
    local text = tostring(message)
    if last and last.text == text and last.side == side and last.line == line then last.times = last.times+1; return end
    logCount = logCount+1
    log[#log+1] = {n=logCount,side=side,level=levels[level] or "info",text=text:sub(1,500),file=file or nil,line=line or nil,times=1}
    if #log > LOG_LINES then table.remove(log,1) end
end
addEventHandler("onDebugMessage",root,function(message,level,file,line) note("server",message,level,file,line) end)
addEvent("dyomtester:log",true)
addEventHandler("dyomtester:log",resourceRoot,function(message,level,file,line)
    if client and client == tester then note("client",message,tonumber(level),file,line) end
end)

local function logSince(n,onlyProblems)
    local out = {}
    for _,row in ipairs(log) do
        if row.n > (n or 0) and (not onlyProblems or row.level == "error" or row.level == "warning") then out[#out+1] = row end
    end
    return out
end

-------------------------------------------------------------------------------
-- DYOM and the test player
-------------------------------------------------------------------------------
local function dyom()
    for _,name in ipairs(DYOM_NAMES) do
        local resource = getResourceFromName(name)
        if resource and getResourceState(resource) == "running" then return resource end
    end
    -- installed under another name: the one that has the export
    for _,resource in ipairs(getResources()) do
        if getResourceState(resource) == "running" then
            for _,name in ipairs(getResourceExportedFunctions(resource) or {}) do
                if name == "dyomTester" then return resource end
            end
        end
    end
end

local function ask(action,...)
    local resource = dyom()
    if not resource then return false,"MTA DYOM is not running, or this version has no test support." end
    return call(resource,"dyomTester",action,tester,...)
end

local function need()
    if not isElement(tester) then error({text="No test player. Join the server, log in and type /dyomtester on."},0) end
    return tester
end
local function stop(text) error({text=text},0) end

-- Everything below runs in a coroutine: pause() lets the game go on.
local function pause(ms)
    local current = busyWith
    setTimer(function() if busyWith == current then current.resume() end end,math.max(50,ms),1)
    coroutine.yield()
end

-- pcall for functions that pause (Lua 5.1 cannot pause inside pcall)
local function try(action,...)
    local co = coroutine.create(action)
    local ok,value = coroutine.resume(co,...)
    while coroutine.status(co) ~= "dead" do
        coroutine.yield()
        ok,value = coroutine.resume(co)
    end
    return ok,value
end

local function waitFor(ms,check)
    local started = getTickCount()
    while true do
        local value = check()
        if value then return value end
        if getTickCount()-started >= ms then return nil end
        pause(100)
    end
end

-- a question to the test player's game
local function client_(what,data,timeout)
    need()
    serial = serial+1
    local ticket = serial
    asks[ticket] = {}
    triggerClientEvent(tester,"dyomtester:ask",resourceRoot,ticket,what,data or {})
    local answer = waitFor(timeout or 5000,function() return asks[ticket].done and asks[ticket] end)
    asks[ticket] = nil
    if not answer then stop("The game did not answer in time ("..what..").") end
    if answer.problem then stop(answer.problem) end
    return answer.value
end
addEvent("dyomtester:answer",true)
addEventHandler("dyomtester:answer",resourceRoot,function(ticket,value,problem)
    if client ~= tester or type(ticket) ~= "number" or not asks[ticket] then return end
    asks[ticket] = {done=true,value=value,problem=problem}
end)

local function number(step,key,default,low,high)
    local value = tonumber(step[key])
    if not value or value ~= value then
        if default == nil then stop(("Step \"%s\" needs a number \"%s\"."):format(tostring(step["do"]),key)) end
        return default
    end
    return math.max(low or -9000,math.min(high or 9000,value))
end

local function vehicleOrPlayer() return getPedOccupiedVehicle(tester) or tester end

local function place(x,y,z,interior,rotation,onFoot)
    local target = vehicleOrPlayer()
    if onFoot and target ~= tester then removePedFromVehicle(tester); target = tester end
    if interior and interior >= 0 and getElementInterior(target) ~= interior then
        if target ~= tester then setElementInterior(target,interior) end
        setElementInterior(tester,interior)
    end
    setElementVelocity(target,0,0,0)
    setElementPosition(target,x,y,z)
    if rotation then setElementRotation(target,0,0,rotation,"default",true) end
end

-- the state without MTA elements, for the answer
local function state(full)
    local now,reason = ask("state")
    if not now then stop(reason or "No state.") end
    if full then return now end
    for _,group in ipairs({"actors","vehicles","objects","pickups"}) do
        for _,row in ipairs(now[group] or {}) do
            row.element = nil
            for _,axis in ipairs({"x","y","z"}) do if row[axis] then row[axis] = math.floor(row[axis]*100+0.5)/100 end end
        end
    end
    return now
end

local function playerRow()
    if not isElement(tester) then return nil end
    local x,y,z = getElementPosition(tester)
    local _,_,rotation = getElementRotation(tester)
    local car = getPedOccupiedVehicle(tester)
    return {name=getPlayerName(tester):gsub("#%x%x%x%x%x%x",""),x=math.floor(x*100)/100,y=math.floor(y*100)/100,z=math.floor(z*100)/100,
        rotation=math.floor(rotation),interior=getElementInterior(tester),dimension=getElementDimension(tester),
        health=math.floor(getElementHealth(tester)),armour=math.floor(getPedArmor(tester)),dead=isPedDead(tester),
        weapon=getPedWeapon(tester),vehicle=car and getVehicleName(car) or nil,ping=getPlayerPing(tester)}
end

local function screenshot(label,width,height)
    need()
    serial = serial+1
    local clock = getRealTime()
    local name = ("%02d%02d%02d-%04d%s"):format(clock.hour,clock.minute,clock.second,serial,label and "-"..safe(label) or "")
    local tag = "dyomtester:"..name
    shots[tag] = {path="io/shots/"..name..".jpg"}
    if not takePlayerScreenShot(tester,width or 960,height or 540,tag,70,2000000,5000) then
        shots[tag] = nil
        return nil,"MTA refused the screenshot."
    end
    local done = waitFor(12000,function() return shots[tag].status and shots[tag] end)
    shots[tag] = nil
    if not done then return nil,"The screenshot did not arrive." end
    if done.status ~= "ok" then
        return nil,done.status == "minimized" and "The game is minimized. Bring the MTA window back."
            or done.status == "disabled" and "Screenshots are off: MTA Settings > Multiplayer > Allow screen upload."
            or "The screenshot failed ("..tostring(done.status)..")."
    end
    return done.path
end
addEventHandler("onPlayerScreenShot",root,function(resource,status,data,_,tag)
    local shot = resource == getThisResource() and shots[tag]
    if not shot or source ~= tester then return end
    if status == "ok" and not write(shot.path,data) then status = "the picture could not be written" end
    shot.status = status
end)

-------------------------------------------------------------------------------
-- The steps
-------------------------------------------------------------------------------
function steps.status()
    local resource = dyom()
    local out = {dyom=resource and getResourceName(resource) or false,player=playerRow(),players=#getElementsByType("player"),
        fps=isElement(tester) and client_("fps") or nil}
    if resource then
        local now = ask("state")
        if now then out.mission = now.running and {name=now.name,objective=now.index,of=now.total} or false
        else out.login = "The test player is not logged in to DYOM." end
    end
    return out
end

function steps.missions()
    local list,reason = ask("missions")
    if not list then stop(reason) end
    local mine = {}
    for _,name in ipairs(pathListDir("io/missions") or {}) do
        if name:sub(-5):lower() == ".json" then mine[#mine+1] = "io:"..name:sub(1,-6) end
    end
    local legacy = 0
    for _,row in ipairs(ask("legacy") or {}) do if not row.error then legacy = legacy+1 end end
    return {saved=list,toTry=mine,legacy=legacy}
end

-- the original DYOM missions (.dat): which ones load, and how many values were adjusted or features are missing
function steps.legacy()
    local rows,reason = ask("legacy")
    if not rows then stop(reason) end
    return rows
end

-- "io:name" = io/missions/name.json, "legacy:name" = an original DYOM .dat, anything else = a saved mission's folder
local function mission(name)
    name = tostring(name or "")
    if name:sub(1,3) ~= "io:" then return name end
    local file = safe(name:sub(4))
    local data = file and read("io/missions/"..file..".json")
    if not data then stop("There is no file io/missions/"..tostring(file)..".json.") end
    local raw = fromJSON((data:gsub("^\239\187\191","")))
    if type(raw) ~= "table" then stop("io/missions/"..file..".json is not valid JSON.") end
    return raw
end

function steps.check(step)
    local answer,reason = ask("check",mission(step.mission))
    if not answer then return {valid=false,reason=reason} end
    answer.valid = true
    return answer
end

-- files are sent and the screen fades in first
local function arrive()
    if not waitFor(90000,function()
        local now = ask("state")
        return now and (now.index >= 1 or now.failed) and not now.loading
    end) then stop("The mission did not get to its first objective.") end
end

local RANDOM = {failed="No playable mission was found, and there is none in the legacy folder.",timeout="The download took too long.",
    permission="MTA asks in the game whether dyom.gtagames.nl may be used. Click Allow once, then try again.",
    save="The server could not save the mission (legacy folder not writable).",waiting="An invited player has not answered yet.",
    unplayable="The mission could not be loaded.",unavailable="A mission cannot be started now."}

-- a random original DYOM mission from the website (the button "Random online"), or one from the server's own folder
local function startRandom(from)
    if from == "local" then
        local good = {}
        for _,row in ipairs(ask("legacy") or {}) do if not row.error then good[#good+1] = row.key end end
        if #good == 0 then stop("There is no playable .dat in the legacy folder.") end
        local key = good[math.random(#good)]
        local answer,reason = ask("start",key)
        if not answer then stop(reason or "The mission did not start.") end
        arrive()
        return answer
    end
    local ok,reason = ask("random")
    if not ok then stop(RANDOM[reason] or reason) end
    local last,inGame
    local answer = waitFor(200000,function()
        local now = ask("state")
        if now and now.running then return now end
        last = ask("randomState") or last
        inGame = inGame or last and last.inGame
        if last and not last.busy then return {problem=last.code == "timeout" and inGame and RANDOM.permission or RANDOM[last.code] or RANDOM.failed} end
    end)
    if not answer then stop(inGame and RANDOM.permission or RANDOM.timeout) end
    if answer.problem then stop(answer.problem) end
    arrive()
    return {name=answer.name,objectives=answer.total,startAt=1}
end

local function start(name,objective)
    need()
    if isPedDead(tester) then stop("The test player is dead.") end
    local random = ({random="online",["random:online"]="online",["random:local"]="local"})[tostring(name or ""):lower()]
    local what = not random and mission(name)
    if ask("state") and ask("state").running then ask("stop"); pause(1500) end
    local answer,reason
    if random then answer = startRandom(random)
    else
        answer,reason = ask("start",what,objective)
        if not answer then stop(reason or "The mission did not start.") end
        arrive()
    end
    -- an original DYOM mission: who made it, where it is, and what DYOM for MTA changed or does not support
    local key = (ask("state") or {}).legacy
    if key then
        answer.key = "legacy:"..key
        local about = ask("check",answer.key)
        if about then answer.author,answer.notes = about.author,about.notes end
        local id = key:match("^random_(%d+)$")
        answer.link = id and "https://dyom.gtagames.nl/show/"..id or nil
    end
    return answer
end

function steps.start(step) return start(step.mission,step.objective) end
function steps.stop() need(); ask("stop"); pause(800); return true end
function steps.state() need(); return state() end
function steps.next()
    need()
    local ok,reason = ask("next")
    if not ok then stop(reason) end
    pause(600)
    local now = state()
    return {index=now.index,total=now.total,objective=now.objective}
end

function steps.wait(step) pause(number(step,"seconds",1,0.05,120)*1000); return true end
-- until the mission is at this objective, has ended, or the time is up
function steps.wait_for(step)
    need()
    local goal = number(step,"objective",nil,1,101)
    local now
    waitFor(number(step,"seconds",30,0.1,600)*1000,function()
        now = ask("state")
        return now and (not now.running or now.failed or now.passed or now.index >= goal)
    end)
    return {reached=now.index >= goal,index=now.index,running=now.running,failed=now.failed,reason=now.reason,passed=now.passed}
end

function steps.screenshot(step)
    local path,reason = screenshot(step.label,number(step,"width",960,160,1920),number(step,"height",540,90,1080))
    if not path then stop(reason) end
    return {image=path}
end

-- look at a place from a camera without moving the player: {"do":"view","x":..,"y":..,"z":..,"toX":..,"toY":..,"toZ":..}
function steps.view(step)
    local interior = number(step,"interior",getElementInterior(need()),0,255)
    local before = getElementInterior(tester)
    if interior ~= before then setElementInterior(tester,interior) end
    client_("view",{number(step,"x"),number(step,"y"),number(step,"z"),number(step,"toX"),number(step,"toY"),number(step,"toZ"),
        number(step,"fov",70,20,120)})
    pause(number(step,"seconds",2.5,0.3,15)*1000)   -- the place has to load
    local path,reason = screenshot(step.label or "view")
    client_("viewEnd")
    if interior ~= before then setElementInterior(tester,before) end
    if not path then stop(reason) end
    return {image=path}
end

-- is there floor, water or a wall at these points? {"do":"probe","points":[[x,y,z],...],"interior":0}
-- The player is moved close to every point, because GTA only has the map around the player.
function steps.probe(step)
    need()
    if type(step.points) ~= "table" or #step.points == 0 or #step.points > 100 then stop("probe needs 1 to 100 points: [[x,y,z],...].") end
    local target = vehicleOrPlayer()
    local x,y,z = getElementPosition(target)
    local before = getElementInterior(tester)
    local interior = number(step,"interior",before,0,255)
    setElementFrozen(target,true)
    if interior ~= before then setElementInterior(tester,interior) end
    local out,lx,ly = {}
    local ok,problem = try(function()
        for i,point in ipairs(step.points) do
            local px,py,pz = tonumber(point[1]),tonumber(point[2]),tonumber(point[3])
            if not px or not py or not pz then stop("Point "..i.." is not [x,y,z].") end
            if not lx or getDistanceBetweenPoints2D(lx,ly,px,py) > 60 then
                setElementPosition(target,px,py,pz+1)
                lx,ly = px,py
                pause(700)
            end
            out[i] = client_("probe",{px,py,pz},6000)
        end
    end)
    if isElement(target) then setElementPosition(target,x,y,z); setElementFrozen(target,false) end
    if interior ~= before then setElementInterior(tester,before) end
    if not ok then error(problem,0) end
    return out
end

function steps.teleport(step)
    need()
    place(number(step,"x"),number(step,"y"),number(step,"z"),step.interior and number(step,"interior",0,0,255),
        step.rotation and number(step,"rotation",0,0,360),step.onFoot == true)
    pause(500)
    return playerRow()
end

-- walk like a player would, with the keys: reports whether it got there
function steps.walk(step)
    local seconds = number(step,"seconds",30,1,180)
    local answer = client_("walk",{number(step,"x"),number(step,"y"),number(step,"z",0),step.speed == "walk" and "walk" or step.speed == "sprint" and "sprint" or "run",
        seconds,number(step,"radius",1.5,0.5,20)},seconds*1000+3000)
    answer.player = playerRow()
    return answer
end

local CONTROLS = {}
for _,name in ipairs({"forwards","backwards","left","right","jump","sprint","crouch","fire","aim_weapon","enter_exit","enter_passenger",
    "next_weapon","previous_weapon","accelerate","brake_reverse","vehicle_left","vehicle_right","handbrake","horn","vehicle_fire",
    "vehicle_look_left","vehicle_look_right","action","walk"}) do CONTROLS[name] = true end
-- hold controls: {"do":"press","controls":["forwards","sprint"],"seconds":2}
function steps.press(step)
    local controls = type(step.controls) == "table" and step.controls or {step.control}
    if #controls == 0 then stop("press needs \"controls\".") end
    for _,name in ipairs(controls) do if not CONTROLS[name] then stop("Unknown control "..tostring(name)..".") end end
    local seconds = number(step,"seconds",0.3,0.05,60)
    client_("press",{controls,seconds},seconds*1000+3000)
    return playerRow()
end

-- a key for scripts that listen to keys (E for the trunk and mission items, letters of Key input...)
function steps.key(step)
    local key = tostring(step.key or ""):lower()
    if not key:match("^[%w_]+$") then stop("key needs \"key\", such as \"e\".") end
    client_("key",{key})
    return true
end

local function targetElement(step)
    local now = state(true)
    for field,group in pairs({actor="actors",vehicle="vehicles"}) do
        if step[field] then
            for _,row in ipairs(now[group] or {}) do
                if row.id == tonumber(step[field]) and isElement(row.element) then return row.element,row end
            end
            stop(("There is no %s %s now."):format(field,tostring(step[field])))
        end
    end
    stop("Name an \"actor\" or a \"vehicle\".")
end

-- aim and fire at an actor or vehicle with the weapon in hand
function steps.shoot(step)
    need()
    local element = targetElement(step)
    if step.weapon then giveWeapon(tester,number(step,"weapon",30,1,46),number(step,"ammo",200,1,9999),true); pause(600) end
    local seconds = number(step,"seconds",5,0.5,60)
    local answer = client_("shoot",{element,seconds},seconds*1000+3000)
    answer.health = isElement(element) and math.floor(getElementHealth(element)) or 0
    answer.dead = not isElement(element) or getElementType(element) == "ped" and isPedDead(element)
        or getElementType(element) == "vehicle" and isVehicleBlown(element)
    answer.player = playerRow()
    return answer
end

function steps.enter(step)
    need()
    local car = targetElement({vehicle=step.vehicle})
    if isPedInVehicle(tester) then removePedFromVehicle(tester) end
    if not warpPedIntoVehicle(tester,car,number(step,"seat",0,0,8)) then stop("That seat is not free.") end
    pause(700)
    return playerRow()
end
function steps.leave() need(); if isPedInVehicle(tester) then removePedFromVehicle(tester) end; pause(400); return playerRow() end
function steps.give(step) need(); return giveWeapon(tester,number(step,"weapon",nil,1,46),number(step,"ammo",200,1,9999),true) end
function steps.heal() need(); setElementHealth(tester,200); setPedArmor(tester,100); return true end

-- DYOM's own chat commands, as the test player: {"do":"command","name":"dyomhelp"}
function steps.command(step)
    need()
    local name = tostring(step.name or ""):lower()
    if not name:match("^dyom%w*$") then stop("Only DYOM's own commands (dyom...) can be used.") end
    local arguments = tostring(step.arguments or ""):sub(1,100)
    local onServer = executeCommandHandler(name,tester,arguments)
    local onClient = client_("command",{name,arguments})
    if not onServer and not onClient then stop("There is no command /"..name..".") end
    pause(500)
    return true
end

function steps.log(step) return logSince(number(step,"since",0,0,1e9),step.all ~= true) end

-------------------------------------------------------------------------------
-- Autoplay: goes through a whole mission by itself and reports every objective.
-- It takes shortcuts a player would not (it moves to the place, the target just dies), so it finds missions that
-- get stuck, fail, or throw errors. What looks or plays badly is on the screenshots, or for walk / shoot / press.
-------------------------------------------------------------------------------
local WAITS = {cutscene=true,message=true,wait=true,dialogue=true,playerDialogue=true,phoneCall=true,pager=true,picture=true,countdown=true,
    playerRoute=true,animation=true,actorAnimation=true,actorTask=true,board=true,vehicleRoute=true,stripWeapons=true,teleport=true,
    missionTimer=true,money=true,retryPoint=true,changeEnvironment=true,modifyVehicle=true,glue=true,gunner=true,pov=true,povOff=true,warp=true,
    setTraffic=true,setRiot=true,legacyWalk=true,legacySeat=true,setWantedLevel=true,clearWantedLevel=true,disableWantedLevel=true}

local function find(rows,id)
    for _,row in ipairs(rows or {}) do if row.id == tonumber(id) and isElement(row.element) then return row.element,row end end
end
local function beside(element,distance)
    if not element then return end
    local x,y,z = getElementPosition(element)
    place(x+(distance or 2),y,z+0.5,getElementInterior(element))
end
local function interiorOf(now,interior) return interior and interior >= 0 and interior or now.startInterior or 0 end

local solve = {}
function solve.checkpoint(now,o)
    if o.inVehicle and not isPedInVehicle(tester) then
        for _,car in ipairs(now.vehicles) do
            if isElement(car.element) and not car.blown and not getVehicleOccupant(car.element,0) then warpPedIntoVehicle(tester,car.element); pause(500); break end
        end
    end
    place(o.x,o.y,o.z+0.5,interiorOf(now,o.interior))
end
solve.collect,solve.missionItemDeliver = solve.checkpoint,solve.checkpoint
function solve.missionItemCollect(now,o) solve.checkpoint(now,o); pause(600); client_("key",{"e"}) end
function solve.kill(now)
    for _,id in ipairs(now.targets) do
        local actor = find(now.actors,id)
        if actor and not isPedDead(actor) then killPed(actor,tester,getPedWeapon(tester),3) end
    end
end
function solve.approach(now,o) beside(find(now.actors,o.target),1.2) end
function solve.stalkActor(now,o) beside(find(now.actors,o.target),((o.minimum or 7)+(o.maximum or 35))/2) end
function solve.stalkVehicle(now,o) beside(find(now.vehicles,o.target),((o.minimum or 7)+(o.maximum or 35))/2) end
function solve.enter(now,o)
    local car = find(now.vehicles,o.target)
    if car and getPedOccupiedVehicle(tester) ~= car then
        if isPedInVehicle(tester) then removePedFromVehicle(tester) end
        local driver = getVehicleOccupant(car,0)
        if driver then removePedFromVehicle(driver) end
        warpPedIntoVehicle(tester,car)
    end
end
function solve.deliver(now,o)
    solve.enter(now,o); pause(600)
    place(o.x,o.y,o.z+1,interiorOf(now,o.interior))
end
function solve.destroy(now,o) local car = find(now.vehicles,o.target); if car then blowVehicle(car) end end
function solve.damage(now,o)
    local car = find(now.vehicles,o.target)
    if car then setElementHealth(car,250+math.max(1,(o.threshold or 50)-5)*7.5) end
end
function solve.collectSet(now,o)
    for id in tostring(o.pickups or ""):gmatch("%d+") do
        local item = find(now.pickups,id)
        if item then
            local x,y,z = getElementPosition(item)
            place(x,y,z+0.3,getElementInterior(item),nil,true)
            pause(900)
        end
    end
end
function solve.parallel(now,o)
    for _,suffix in ipairs({"A","B"}) do
        local task,id = o["task"..suffix],o["ref"..suffix]
        if task == "Checkpoint" then place(o["x"..suffix],o["y"..suffix],o["z"..suffix]+0.5,interiorOf(now,o["interior"..suffix]))
        elseif task == "Approach actor" then beside(find(now.actors,id),1.2)
        elseif task == "Defeat actor" then local actor = find(now.actors,id); if actor then killPed(actor,tester) end
        elseif task == "Enter vehicle" then solve.enter(now,{target=id}) end
        pause(1500)
    end
end
function solve.touchObject(now) local object = now.objects[1] and now.objects[1].element; if isElement(object) then beside(object,0.5) end end

-- DYOM texts carry colour codes: ~r~, ~w~
local function plain(text) return type(text) == "string" and (text:gsub("~%a~",""):gsub("#%x%x%x%x%x%x",""):gsub("[%s_]+$","")) or text end
local function seconds(ms) return math.floor(ms/100+0.5)/10 end

local function autoplay(step)
    local wanted = type(step.screenshots) ~= "boolean" or step.screenshots
    local limit = number(step,"maxSeconds",600,10,3600)*1000
    local stuckAfter = number(step,"stuckSeconds",12,3,120)*1000
    local first = start(step.mission,step.objective)
    local began,logStart = getTickCount(),logCount
    local report = {mission=plain(first.name),key=first.key,author=plain(first.author),link=first.link,notes=first.notes,total=first.objectives,objectives={}}
    local current,entered,row,tries,mark
    local function close(result)
        if not row then return end
        row.seconds,row.result = seconds(getTickCount()-entered),row.result or result
        local problems = {}
        for _,entry in ipairs(logSince(mark,true)) do
            problems[#problems+1] = ("%s: %s%s%s"):format(entry.level,entry.file and entry.file..":"..tostring(entry.line).." " or "",entry.text,
                entry.times > 1 and " (x"..entry.times..")" or "")
            if #problems >= 10 then break end
        end
        if #problems > 0 then row.log = problems end
    end
    while true do
        if not isElement(tester) then report.result = "the test player left"; break end
        local now = ask("state")
        if not now then report.result = "no state"; break end
        if now.failed then close("failed here"); report.result,report.reason = "failed",now.reason; break end
        if now.passed then close("ok"); report.result = "passed"; break end
        if not now.running then close("stopped"); report.result = "stopped"; break end
        if getTickCount()-began > limit then close("still going"); report.result = "time is up"; break end
        if now.index ~= current then
            close("ok")
            current,entered,tries,mark = now.index,getTickCount(),0,logCount
            local o = now.objective or {}
            row = {index=current,type=o.typeName or o.type,text=o.text ~= "" and plain(o.text) or nil}
            report.objectives[#report.objectives+1] = row
            pause(700)
            if wanted and o.type ~= nil then
                local path,reason = screenshot(("obj%03d"):format(current),640,360)
                row.image,row.noImage = path,reason
            end
        else
            local o = now.objective or {}
            local waited = getTickCount()-entered
            setElementHealth(tester,200)
            local patience = WAITS[o.type] and ((tonumber(o.seconds) or 0)*1000+math.max(stuckAfter,20000)) or stuckAfter+(tonumber(o.seconds) or 0)*1000
            if solve[o.type] and tries < 4 and waited > tries*2500 then
                tries = tries+1
                local ok,problem = try(solve[o.type],now,o)
                if not ok then row.problem = type(problem) == "table" and problem.text or tostring(problem) end
            elseif waited > patience then
                row.result = solve[o.type] and "STUCK (skipped)" or WAITS[o.type] and "STUCK (skipped)" or "skipped (a player has to do this one)"
                ask("next")
            end
            pause(300)
        end
    end
    report.seconds = seconds(getTickCount()-began)
    report.problems = {}
    for _,entry in ipairs(logSince(logStart,true)) do report.problems[#report.problems+1] = entry end
    if wanted then pause(1000); report.lastImage = screenshot("end",640,360) end
    return report
end

local function markdown(report)
    local lines = {"# Test of "..tostring(report.mission),"",
        ("- Result: **%s**%s"):format(tostring(report.result),report.reason and " ("..report.reason..")" or ""),
        ("- Objectives: %d of %d, %s s"):format(#report.objectives,report.total or 0,tostring(report.seconds)),
        ("- Script problems: %d"):format(#report.problems)}
    if report.key then
        lines[#lines+1] = ("- Original DYOM mission: `%s`%s%s"):format(report.key,report.author and " by "..report.author or "",
            report.link and ", "..report.link or "")
    end
    if report.notes and #report.notes > 0 then
        lines[#lines+1] = ""; lines[#lines+1] = "## Adjusted or not supported"; lines[#lines+1] = ""
        for _,note in ipairs(report.notes) do lines[#lines+1] = "- "..tostring(note) end
    end
    lines[#lines+1] = ""; lines[#lines+1] = "## Objectives"; lines[#lines+1] = ""
    for _,row in ipairs(report.objectives) do
        lines[#lines+1] = ("- **%d. %s:** %s, %s s%s"):format(row.index,tostring(row.type),tostring(row.result),tostring(row.seconds),
            row.text and " - \""..row.text.."\"" or "")
        if row.problem then lines[#lines+1] = "  - "..row.problem end
        for _,entry in ipairs(row.log or {}) do lines[#lines+1] = "  - "..entry end
        if row.image then lines[#lines+1] = "  - ![objective "..row.index.."](../"..row.image:sub(4)..")" end
    end
    if #report.problems > 0 then
        lines[#lines+1] = ""; lines[#lines+1] = "## Script problems"; lines[#lines+1] = ""
        for _,entry in ipairs(report.problems) do
            lines[#lines+1] = ("- %s %s: %s:%s %s (x%d)"):format(entry.side,entry.level,tostring(entry.file or "?"),tostring(entry.line or "?"),entry.text,entry.times)
        end
    end
    return table.concat(lines,"\n").."\n"
end

local function reportFile(name,text)
    serial = serial+1
    local path = ("io/reports/%s-%d-%d.md"):format(safe(name) or "mission",getRealTime().timestamp,serial)
    return write(path,text) and path or nil
end

function steps.autoplay(step)
    local report = autoplay(step)
    report.report = reportFile(report.mission,markdown(report))
    return report
end

-- several random original missions in a row, each with its own report, and one summary
function steps.test_random(step)
    local count = math.floor(number(step,"count",3,1,20))
    local from = step.from == "local" and "local" or "online"
    local rows,inRow = {},0
    for i = 1,count do
        local row = {n=i}
        rows[i] = row
        local ok,report = try(autoplay,{mission="random:"..from,maxSeconds=number(step,"maxSeconds",240,10,1800),
            stuckSeconds=step.stuckSeconds,screenshots=step.screenshots})
        if ok then
            inRow = 0
            row.mission,row.key,row.author,row.link,row.result,row.reason = report.mission,report.key,report.author,report.link,report.result,report.reason
            row.objectives,row.seconds,row.scriptProblems,row.notes = ("%d of %d"):format(#report.objectives,report.total or 0),report.seconds,#report.problems,#(report.notes or {})
            row.stuck = {}
            for _,objective in ipairs(report.objectives) do
                if tostring(objective.result):find("STUCK",1,true) then row.stuck[#row.stuck+1] = objective.index..". "..tostring(objective.type) end
            end
            row.report = reportFile(report.mission,markdown(report))
        else
            row.result,inRow = "not played",inRow+1
            row.reason = type(report) == "table" and report.text or tostring(report)
        end
        if not isElement(tester) then break end
        if ask("state") and ask("state").running then ask("stop") end
        -- the website or the player's permission is missing: more tries would fail the same way
        if inRow >= 2 then break end
        if i < count then pause(2500) end
    end
    local lines = {"# Random DYOM Legacy missions","",("%d asked for, %d tried (%s)."):format(count,#rows,from),"",
        "| | Mission | Result | Objectives | Stuck | Script problems | Adjusted or missing |","|---|---|---|---|---|---|---|"}
    for _,row in ipairs(rows) do
        local name = tostring(row.mission or "-"):gsub("|","/")
        lines[#lines+1] = ("| %d | %s | %s%s | %s | %s | %s | %s |"):format(row.n,row.link and ("[%s](%s)"):format(name,row.link) or name,row.result,
            row.reason and " ("..tostring(row.reason):gsub("|","/")..")" or "",row.objectives or "-",
            row.stuck and #row.stuck > 0 and table.concat(row.stuck,", ") or "-",row.scriptProblems or "-",row.notes or "-")
    end
    lines[#lines+1] = ""
    for _,row in ipairs(rows) do if row.report then lines[#lines+1] = ("- [Report %d](%s)"):format(row.n,row.report:match("[^/]+$")) end end
    return {missions=rows,summary=reportFile("random-missions",table.concat(lines,"\n").."\n")}
end

-------------------------------------------------------------------------------
-- The main menu, as the player sees it: {"do":"menu","action":"open","page":"legacy"}
-------------------------------------------------------------------------------
function steps.menu(step)
    need()
    local action = tostring(step.action or "read")
    local resource = dyom()
    if not resource then stop("MTA DYOM is not running.") end
    local name = getResourceName(resource)
    local function menu(...) return client_("menu",{name,...},15000) end
    local out = {}
    if action == "open" then
        if ask("state") and ask("state").running then ask("stop"); pause(1500) end
        menu("open",step.page or "legacy")
    elseif action == "click" then
        if step.what == nil then stop("click needs \"what\": a number, an id or the words of something on the page.") end
        menu("read")
        out = menu("click",step.what)
    elseif action == "type" then
        menu("read")
        out = menu("type",step.field,step.text)
    elseif action ~= "read" then stop("action is open, read, click or type.") end
    -- the page afterwards: lists and downloads need a moment
    pause(number(step,"seconds",action == "read" and 0.1 or 1,0.05,30)*1000)
    local ok,page = try(menu,"read")
    if ok then out.menu = page
    else out.menu,out.note = false,type(page) == "table" and page.text or tostring(page) end
    if step.screenshot == true then out.image = screenshot("menu") end
    return out
end

-------------------------------------------------------------------------------
-- Requests, one at a time
-------------------------------------------------------------------------------
local function work(request,done)
    local results,mark = {},logCount
    local job = {agent=tostring(request.agent or "?"):sub(1,30)}
    busyWith = job
    local co = coroutine.create(function()
        for i,step in ipairs(request.steps) do
            local name = type(step) == "table" and step["do"]
            local action = type(name) == "string" and steps[name]
            local ok,value
            if action then ok,value = try(action,step) else ok,value = false,{text="Unknown step "..tostring(name).."."} end
            if ok then results[i] = {["do"]=name,ok=true,result=value}
            else
                results[i] = {["do"]=name or "?",ok=false,problem=type(value) == "table" and value.text or tostring(value)}
                if request.keepGoing ~= true then break end
            end
        end
    end)
    function job.resume()
        local ok,problem = coroutine.resume(co)
        if coroutine.status(co) ~= "dead" then return end
        busyWith = nil
        if not ok then results[#results+1] = {["do"]="?",ok=false,problem=tostring(problem)} end
        local good = #results == #request.steps
        for _,row in ipairs(results) do good = good and row.ok end
        done({ok=good,results=results,log=logSince(mark,true)})
    end
    job.resume()
end

local function poll()
    if busyWith then return end
    local names = {}
    for _,name in ipairs(pathListDir("io/in") or {}) do if name:sub(-5) == ".json" then names[#names+1] = name end end
    if #names == 0 then return end
    table.sort(names)
    local name = names[1]
    local request = fromJSON(read("io/in/"..name) or "")
    fileDelete("io/in/"..name)
    local function answer(value) write("io/out/"..(safe(name) or "answer.json"),toJSON(value,true)) end
    if type(request) ~= "table" or type(request.steps) ~= "table" or #request.steps == 0 or #request.steps > MAX_STEPS then
        return answer({ok=false,results={},log={},problem="A request is {\"agent\":\"name\",\"steps\":[{\"do\":\"status\"}]}, with 1 to "..MAX_STEPS.." steps."})
    end
    if isElement(tester) then outputChatBox("[Tester] "..tostring(request.agent or "?"):sub(1,30)..": "..#request.steps.." step(s)",tester,150,200,255) end
    work(request,answer)
end

local function alive()
    write("io/alive.json",toJSON({time=getRealTime().timestamp,player=isElement(tester) and getPlayerName(tester) or false,
        dyom=dyom() and getResourceName(dyom()) or false,busy=busyWith and busyWith.agent or false},true))
end

local function allowed(player)
    local account = getPlayerAccount(player)
    local group = aclGetGroup("Admin")
    return account and not isGuestAccount(account) and group and isObjectInACLGroup("user."..getAccountName(account),group)
end

addCommandHandler("dyomtester",function(player,_,action,name)
    if getElementType(player) ~= "player" then return end
    local function say(text) outputChatBox("[Tester] "..text,player,150,200,255) end
    if not allowed(player) then return say("Only an admin of this server can use the tester.") end
    if action == "on" then
        tester = player
        triggerClientEvent(player,"dyomtester:on",resourceRoot,true)
        alive()
        say("On: an AI can now play with your character and take pictures of your game. /dyomtester off stops it.")
    elseif action == "off" then
        if tester == player then triggerClientEvent(player,"dyomtester:on",resourceRoot,false); tester = nil end
        say("Off.")
    elseif action == "play" and name then
        if tester ~= player then return say("Type /dyomtester on first.") end
        if busyWith then return say("Busy with a test of "..busyWith.agent..".") end
        say("Testing "..name.."...")
        work({agent="player",steps={{["do"]="autoplay",mission=name}}},function(answer)
            local row = answer.results[1]
            if not isElement(player) then return end
            if row.ok then say(("%s. Report: %s"):format(tostring(row.result.result),tostring(row.result.report)))
            else say(tostring(row.problem)) end
        end)
    else say("/dyomtester on | off | play <mission folder, io:file, legacy:file, random or random:local>") end
end)

addEventHandler("onPlayerQuit",root,function() if source == tester then tester = nil end end)
addEventHandler("onResourceStart",resourceRoot,function()
    for _,folder in ipairs({"in","out","shots","missions","reports"}) do
        if not fileExists("io/"..folder.."/about.txt") then write("io/"..folder.."/about.txt","See ai/AI_GUIDE.md\n") end
    end
    alive()
    setTimer(alive,3000,0)
    setTimer(poll,POLL_MS,0)
end)
addEventHandler("onResourceStop",resourceRoot,function() if fileExists("io/alive.json") then fileDelete("io/alive.json") end end)
