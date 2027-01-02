-- Run from the repository root with Lua 5.1 or texlua: the test resource for AIs (tools/dyom_tester) against the real
-- mission server: requests, autoplay, stuck objectives, script errors, screenshots, and what it refuses.
-- With DYOM_TESTER_IO=<folder> it keeps running on real files, for ai/dyom-test.js (needs texlua's lfs).
local unpack = table.unpack or unpack
local J = dofile("tests/support/json.lua")
local events,commands,_,clock,_,scheduled = dofile("tests/support/mission_sim.lua")
local real = os.getenv("DYOM_TESTER_IO")
DyomObjects.decode = DyomObjects.decode or function() return {} end
DyomObjects.OBJECTIVE_TYPES = DyomObjects.OBJECTIVE_TYPES or {}

-- a clock that runs every timer when it is due
local queue = {}
function setTimer(fn,ms,repeats,...)
    local arguments = {...}
    local timer = {at=clock.now+ms,ms=ms,left=repeats or 1,fn=function() fn(unpack(arguments)) end}
    queue[#queue+1] = timer
    return timer
end
function killTimer(timer) timer.dead = true end
function isTimer(timer) return type(timer) == "table" and timer.fn ~= nil and not timer.dead end
local function advance(ms)
    local goal = clock.now+ms
    while true do
        local due
        for i = #queue,1,-1 do
            if queue[i].dead then table.remove(queue,i) elseif queue[i].at <= goal and (not due or queue[i].at < due.at) then due = queue[i] end
        end
        if not due then break end
        clock.now = math.max(clock.now,due.at)
        due.at = due.at+math.max(50,due.ms)
        if due.left ~= 0 then due.left = due.left-1; if due.left == 0 then due.dead = true end end
        due.fn()
    end
    clock.now = goal
end
for ms,list in pairs(scheduled) do for _,row in ipairs(list) do setTimer(row.callback,ms,row.repeats) end end

local host = {name="host",kind="player",x=0,y=0,z=0,account="Karo"}
DyomGame.authorized = function(p) return p == host and not host.loggedOut end
function killPed(ped,killer) ped.dead = true; source = ped; if events.onPedWasted then events.onPedWasted(0,killer,30,3) end; return true end
function isPedDead(ped) return ped.dead == true end
function getElementsByType(kind) return kind == "player" and {host} or {} end
function isElementWithinColShape() return false end

-- files: in memory, or real ones
local files = {}
local function full(path) return real and real.."/"..path:gsub("^io/","") end
function fileExists(path)
    if path:sub(1,3) ~= "io/" then return files[path] ~= nil end
    if real then local f = io.open(full(path),"rb"); if f then f:close() end; return f ~= nil end
    return files[path] ~= nil
end
function fileOpen(path)
    if real and path:sub(1,3) == "io/" then local f = io.open(full(path),"rb"); local data = f:read("*a"); f:close(); return {data=data} end
    return {data=files[path]}
end
function fileGetSize(file) return #file.data end
function fileRead(file) return file.data end
function fileCreate(path) return {path=path,data=""} end
function fileWrite(file,data) file.data = file.data..data; return #data end
function fileClose(file)
    if not file.path then return end
    if real and file.path:sub(1,3) == "io/" then local f = assert(io.open(full(file.path),"wb")); f:write(file.data); f:close() else files[file.path] = file.data end
end
function fileDelete(path) if real and path:sub(1,3) == "io/" then os.remove(full(path)) else files[path] = nil end; return true end
function pathListDir(path)
    local list = {}
    if real and path:sub(1,3) == "io/" then for name in lfs.dir(full(path)) do list[#list+1] = name end; return list end
    local seen = {}
    for file in pairs(files) do
        if file:sub(1,#path+1) == path.."/" then
            local name = file:sub(#path+2):match("^[^/]+")
            if not seen[name] then seen[name],list[#list+1] = true,name end
        end
    end
    return list
end
function fileRename(from,to) if not files[from] then return false end; files[to],files[from] = files[from],nil; return true end
function getPlayerAccount(p) return p.account end
function isGuestAccount(account) return not account end
function getAccountName(account) return account end
function getRealTime() return {timestamp=1000} end
function pathIsDirectory(path) return #pathListDir(path) > 0 end
pathIsFile = fileExists
toJSON,fromJSON = J.encode,J.decode

-- MTA DYOM's side of the door
local DYOM,TESTER = {name="mtasa-dyom"},{name="dyom_tester"}
function getResourceName(resource) return resource.name end
function outputServerLog() end
local samples = os.getenv("DYOM_SAMPLES")
dofile("server/server_data.lua")
dofile("server/server_legacy.lua")
dofile("server/server_legacy_random.lua")
local website,serverOnline = nil,true      -- website(id) = the bytes of a download
function hasObjectPermissionTo() return serverOnline end
function decodeString(_,bytes) return bytes end
function fetchRemote(url,_,fn)
    local id = url:match("download/(%d+)")
    setTimer(function()
        local bytes = id and website and website(id)
        fn(bytes or "",{success=bytes ~= nil,statusCode=bytes and 200 or 404})
    end,200,1)
    return true
end
-- without real .dat files (never in the repository) a "file" is a mission as JSON with a short head
local realConvert = DyomLegacy.convert
function DyomLegacy.convert(data,key)
    if data:sub(1,8) ~= "FAKEDAT!" then
        if samples then return realConvert(data,key) end
        return nil,"Not a DYOM mission."
    end
    local raw = J.decode(data:sub(9))
    local clean,reason = DyomCore.clean(raw)
    if not clean then return nil,reason end
    clean.legacy,clean.legacyKey,clean.legacyInfo = true,key,{leave={},enter={},chase={}}
    return clean,nil,{mission=clean,digest=hash("sha256",data),author="Dutchy",skipped={"Adjusted: Objective #2 radius 35 -> 20"}}
end
dofile("server/server_tester.lua")
assert(not dyomTester("state",host),"only for another resource")
sourceResource = {name="evil"}; assert(not dyomTester("start",host,"x")); sourceResource = nil

-- the test resource, in a world of its own
local handlers,screens,said,walks = {},{status="ok"},{},{}
local menus = {}
local env = setmetatable({},{__index=_G})
env.resourceRoot,env.root = {},{}
env.addEvent = function() end
env.addEventHandler = function(name,_,fn) handlers[name] = fn end
env.addCommandHandler = function(name,fn) handlers["/"..name] = fn end
env.getThisResource = function() return TESTER end
env.getResourceFromName = function(name) return name == DYOM.name and DYOM or false end
env.getResourceState = function() return "running" end
env.call = function(resource,name,...)
    assert(resource == DYOM and name == "dyomTester")
    sourceResource = TESTER
    local result = {dyomTester(...)}
    sourceResource = nil
    return unpack(result)
end
env.outputChatBox = function(text) said[#said+1] = text end
env.getRealTime = function() return {hour=12,minute=0,second=0,timestamp=1000} end
env.getPlayerPing = function() return 20 end
env.getVehicleName = function() return "Car" end
env.getPlayerAccount = function() return {} end
env.isGuestAccount = function() return false end
env.getAccountName = function() return "admin" end
env.aclGetGroup = function() return {} end
env.isObjectInACLGroup = function() return not host.notAdmin end
env.executeCommandHandler = function(name) return name == "dyomenex" end
env.giveWeapon = function() return true end
env.takePlayerScreenShot = function(player,_,_,tag)
    setTimer(function()
        source = player
        handlers.onPlayerScreenShot(TESTER,screens.status,screens.status == "ok" and "\255\216jpg" or false,0,tag)
    end,120,1)
    return true
end
env.triggerClientEvent = function(player,name,_,ticket,what,data)
    if name ~= "dyomtester:ask" then return end
    local value = what == "fps" and 60 or what == "probe" and {floor=data[3]-1} or what == "walk" and {arrived=true} or true
    if what == "menu" then menus[#menus+1] = tostring(data[2]).." "..tostring(data[3]); value = {page="legacy",items={}} end
    if what == "walk" then walks[#walks+1] = data; host.x,host.y = data[1],data[2] end
    setTimer(function() client = player; handlers["dyomtester:answer"](ticket,value); client = nil end,60,1)
end
local source_ = assert(io.open("tools/dyom_tester/server.lua")):read("*a")
if setfenv then setfenv(assert(loadstring(source_,"@tester")),env)() else assert(load(source_,"@tester","t",env))() end
handlers.onResourceStart()

local mission = {name="Tester demo",author="Karo",start={x=0,y=0,z=3,rot=0,int=0},player={skin=7},
    peds={{name="Target",model=7,x=10,y=0,z=3,rot=0,group="enemy1",spawn=3}},vehicles={{name="Car",model=411,x=5,y=5,z=3,rot=0}},
    objectives={{type="message",text="Hello",seconds=1},{type="checkpoint",text="Go there",x=50,y=60,z=3,size=3},
        {type="kill",text="Kill him",target=1},{type="keyInput",text="Press E",inputKey="e"},{type="message",text="Bye",seconds=1}}}
files["missions/Demo/mission.json"] = J.encode(mission)
-- the collision shapes of the real game: inside when close to the objective's point
function isElementWithinColShape(p) return p == host and math.abs(host.x-50) < 3 and math.abs(host.y-60) < 3 end

if real then
    handlers["/dyomtester"](host,"dyomtester","on")
    print("ready"); io.stdout:flush()
    local ends = os.time()+tonumber(os.getenv("DYOM_TESTER_SECONDS") or 20)
    while os.time() < ends do advance(400); os.execute("sleep 0.02") end
    return
end

local id = 0
local function request(steps,extra)
    id = id+1
    local name = ("%03d-test.json"):format(id)
    local body = {agent="test",steps=steps}
    for key,value in pairs(extra or {}) do body[key] = value end
    files["io/in/"..name] = J.encode(body)
    for _ = 1,4000 do
        advance(100)
        if files["io/out/"..name] then return J.decode(files["io/out/"..name]) end
    end
    error("no answer")
end

-- nothing happens before a player allowed it
local answer = request({{["do"]="start",mission="Demo"}})
assert(not answer.ok and answer.results[1].problem:find("/dyomtester on",1,true))
host.notAdmin = true; handlers["/dyomtester"](host,"dyomtester","on")
assert(not request({{["do"]="screenshot"}}).ok,"admins only")
host.notAdmin = nil; handlers["/dyomtester"](host,"dyomtester","on")
assert(J.decode(files["io/alive.json"]).player == "host")

answer = request({{["do"]="status"},{["do"]="missions"},{["do"]="check",mission="Demo"}})
assert(answer.ok and answer.results[1].result.dyom == "mtasa-dyom" and answer.results[1].result.fps == 60)
assert(answer.results[2].result.saved[1] == "Demo" and answer.results[3].result.valid and answer.results[3].result.objectives == 5)

-- unpublished missions are private: another account gets neither the list entry nor the mission
host.account = "Somebody"
answer = request({{["do"]="missions"}}); assert(answer.ok and #answer.results[1].result.saved == 0,J.encode(answer))
answer = request({{["do"]="start",mission="Demo"}}); assert(not answer.ok and not DyomCore.running[host] and answer.results[1].problem:find("private draft",1,true))
host.account = "Karo"

-- step by step
answer = request({{["do"]="start",mission="demo"},{["do"]="state"},{["do"]="wait_for",objective=2,seconds=20},{["do"]="screenshot",label="../here"},
    {["do"]="walk",x=50,y=60,z=3},{["do"]="wait_for",objective=3,seconds=20},{["do"]="stop"}})
assert(answer.ok,J.encode(answer))
assert(answer.results[2].result.objective.text == "Hello" and answer.results[3].result.reached)
local picture = answer.results[4].result.image
assert(picture:match("^io/shots/[%w%-_%.]+%.jpg$") and not picture:find("..",1,true) and files[picture]:find("jpg"))
assert(#walks == 1 and answer.results[6].result.reached and not DyomCore.running[host])

-- a whole mission by itself: the key is for a player, so it is skipped and reported
answer = request({{["do"]="autoplay",mission="Demo"}})
local report = answer.results[1].result
assert(answer.ok and report.result == "passed" and #report.objectives == 5,J.encode(answer))
assert(report.objectives[2].result == "ok" and report.objectives[3].result == "ok" and report.objectives[4].result:find("skipped"),J.encode(report.objectives))
assert(files[report.report]:find("Kill him",1,true) and files[report.report]:find("../shots/",1,true))
advance(8000)

-- a mission that breaks: the reason and the script errors are in the report
mission.peds,mission.objectives = {},{{type="countdown",text="Wait",seconds=30}}
files["io/missions/mine.json"] = J.encode(mission)
setTimer(function()
    handlers.onDebugMessage("attempt to index a nil value",1,"server/server.lua",10)
    DyomCore.fail(DyomCore.running[host],"The car was destroyed.")
end,6000,1)
answer = request({{["do"]="autoplay",mission="io:mine",screenshots=false}})
report = answer.results[1].result
assert(report.result == "failed" and report.reason == "The car was destroyed." and report.problems[1].line == 10 and not report.objectives[1].image,J.encode(report))
request({{["do"]="stop"}})

-- DYOM Legacy: the .dat files of the server, with what was adjusted, and the ones that do not load
local function fake(name) return "FAKEDAT!"..J.encode({name=name,author="Dutchy",start={x=0,y=0,z=3,rot=0,int=0},player={skin=7},peds={},vehicles={},
    objectives={{type="message",text="Hi",seconds=1},{type="checkpoint",text="Go",x=50,y=60,z=3,size=3}}}) end
files["legacy/Old.dat"],files["legacy/Broken.dat"] = fake("Old story"),"12345678 no mission"
answer = request({{["do"]="legacy"},{["do"]="missions"},{["do"]="check",mission="legacy:Old"},{["do"]="check",mission="legacy:None"}})
local list = answer.results[1].result
assert(#list == 2 and list[1].key == "legacy:Broken" and list[1].error and list[2].name == "Old story" and list[2].notes == 1,J.encode(answer))
assert(answer.results[2].result.legacy == 1 and answer.results[3].result.notes[1]:find("^Adjusted") and answer.results[4].result.valid == false)
host.x,host.y = 0,0
answer = request({{["do"]="autoplay",mission="legacy:Old"}})
report = answer.results[1].result
assert(report.result == "passed" and report.key == "legacy:Old" and report.author == "Dutchy" and not report.link,J.encode(answer))
assert(files[report.report]:find("Adjusted or not supported",1,true) and files[report.report]:find("radius 35",1,true))
advance(8000)
-- random ones from the website: deleted IDs are skipped, each mission gets a report, and there is a summary
local asked = 0
website = function(id) asked = asked+1; if asked%2 == 1 then return "<html>gone" end; host.x,host.y = 0,0; return fake("Web "..id) end
answer = request({{["do"]="test_random",count=3,screenshots=false}})
local result = answer.results[1].result
assert(answer.ok and #result.missions == 3 and asked == 6,J.encode(answer))
for _,row in ipairs(result.missions) do
    assert(row.result == "passed" and row.key:find("^legacy:random_%d+$") and row.link:find("^https://dyom.gtagames.nl/show/%d+$") and files[row.report],J.encode(row))
end
assert(files[result.summary]:find("| 3 | [Web ",1,true) and not DyomCore.running[host])
-- one of the server's own, and a website that cannot be used
answer = request({{["do"]="start",mission="random:local"},{["do"]="state"},{["do"]="stop"}})
assert(answer.ok and answer.results[2].result.legacy and answer.results[2].result.name,J.encode(answer))
serverOnline = false
answer = request({{["do"]="test_random",count=5}})
assert(#answer.results[1].result.missions == 2 and answer.results[1].result.missions[1].reason:find("Click Allow",1,true),J.encode(answer))
serverOnline = true; files["legacy/Old.dat"] = nil

-- the menu: every question goes to DYOM's own page in the player's game
menus = {}
answer = request({{["do"]="menu",action="open",page="legacy"},{["do"]="menu",action="click",what="Random online"}})
assert(answer.ok and menus[1] == "open legacy" and answer.results[2].result.menu.page == "legacy",J.encode(answer))
assert(not request({{["do"]="menu",action="click"}}).ok and not request({{["do"]="menu",action="delete"}}).ok)

-- refused: unknown steps, code, files elsewhere, commands that are not DYOM's
for _,step in ipairs({{["do"]="lua",code="x=1"},{["do"]="start",mission="io:../../secret"},{["do"]="start",mission="../x"},
    {["do"]="command",name="stopall"},{["do"]="press",controls={"console"}},{["do"]="teleport",x="a"}}) do
    answer = request({step}); assert(not answer.ok and answer.results[1].problem,J.encode(answer))
end
files["io/in/999-bad.json"] = "{"; advance(1000); assert(files["io/out/999-bad.json"]:find("A request is",1,true))
assert(request({{["do"]="lua"},{["do"]="status"}},{keepGoing=true}).results[2].ok)
screens.status = "minimized"; answer = request({{["do"]="screenshot"}}); assert(answer.results[1].problem:find("minimized")); screens.status = "ok"
host.loggedOut = true; assert(not request({{["do"]="start",mission="Demo"}}).ok); host.loggedOut = nil
-- an invalid mission says why
mission.objectives = {}; files["io/missions/mine.json"] = J.encode(mission)
answer = request({{["do"]="check",mission="io:mine"}}); assert(answer.ok and not answer.results[1].result.valid and answer.results[1].result.reason)
handlers["/dyomtester"](host,"dyomtester","off"); assert(not request({{["do"]="screenshot"}}).ok)
print("AI tester: requests, steps, autoplay, reports, script errors, screenshots and refusals passed.")
