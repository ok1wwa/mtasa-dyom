-- Designers in one world and "Design together": the real server (accounts, lobby, design) with two players, each with
-- their own client/design.lua and mission; only MTA and the editor window are simulated.
-- Run: texlua tests/codesign.lua
unpack = unpack or table.unpack
local events,commands,timers = assert(loadfile("tests/support/coop_server.lua"))("gamemode")
local function noop() end
local accounts,players,clock = {},{},1000
function getTickCount() return clock end
getElementsByType = function() return players end
function getServerName() return "Local" end
function getServerPort() return 22003 end
function getPlayerAccount(p) return p.account end
function getAccountName(a) return a.name end
function getAccount(n) return accounts[n] end
function addAccount(n,pass) accounts[n] = {name=n,pass=pass}; return accounts[n] end
function logIn(p,a) p.account = a; return true end
function isGuestAccount() return false end
function hasObjectPermissionTo(_,right,default) return right == "function.addAccount" or default end
function setElementDimension(p,n) p.dim = n end
function setElementPosition(p,x,y,z) p.x,p.y,p.z = x,y,z end
function getElementPosition(p) return p.x or 0,p.y or 0,p.z or 0 end
function spawnPlayer(p,_,_,_,_,_,_,dim) p.dim = dim; return true end
function getElementType(e) return e.kind or "player" end
for _,n in ipairs({"setElementAlpha","setElementCollisionsEnabled","setPedAnimation","setElementModel","setElementVelocity","addPedClothes",
    "getPedClothes","outputServerLog","setElementCollidableWith"}) do _G[n] = noop end

-- JSON as MTA gives it back: the same values, keys in any order
local function encode(v)
    if type(v) == "string" then return ("%q"):format(v):gsub("\n","n") end
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys+1] = k end
    for i = #keys,2,-1 do local j = math.random(i); keys[i],keys[j] = keys[j],keys[i] end
    for i,k in ipairs(keys) do keys[i] = "["..encode(k).."]="..encode(v[k]) end
    return "{"..table.concat(keys,",").."}"
end
function toJSON(v) return encode(v) end
function fromJSON(text) return assert((loadstring or load)("return "..text))() end
local function copy(v)
    if type(v) ~= "table" or v.isPlayer or v == resourceRoot then return v end
    local out = {}
    for k,x in pairs(v) do out[k] = copy(x) end
    return out
end

dofile("modules/objects.lua"); dofile("client/editor_workflow.lua")
dofile("gamemode/tools_server.lua")
DyomTraffic = {editorPreview=noop}
dofile("server/server_design.lua")

-- the network: in order, copies, delivered by deliver()
local mail = {}
local function deliver()
    while mail[1] do table.remove(mail,1)() end
end
local function toClient(p,name,...)
    local args = {...}
    for i = 1,select("#",...) do args[i] = copy(args[i]) end
    local count = select("#",...)
    for _,q in ipairs(p.isPlayer and {p} or p) do
        mail[#mail+1] = function() if q.emit then q.emit(name,unpack(args,1,count)) end end
    end
    return true
end
function triggerClientEvent(p,name,_,...) return toClient(p,name,...) end
function triggerLatentClientEvent(p,name,_,_,_,...) return toClient(p,name,...) end

local function newClient(title)
    local p = {isPlayer=true,name=title,said={},x=0,y=0,z=0}
    local env = setmetatable({localPlayer=p},{__index=_G})
    local handlers,ticks = {},{}
    function p.emit(name,...)
        if name == "dyom:screen" then p.screen = ... end
        if name == "dyom:invitePrompt" then p.invited = ... end
        if name == "dyom:coopError" then p.problem = ... end
        for _,fn in ipairs(handlers[name] or {}) do fn(...) end
    end
    function env.addEvent() end
    function env.addEventHandler(name,_,fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name],fn) end
    function env.addCommandHandler(name,fn) p.commands = p.commands or {}; p.commands[name] = fn end
    function env.setTimer(fn,ms) ticks[ms] = fn end
    function env.triggerEvent(name,_,...) p.emit(name,...) end
    local function toServer(name,...)
        local args,count = {...},select("#",...)
        for i = 1,count do args[i] = copy(args[i]) end
        mail[#mail+1] = function() source,client = resourceRoot,p; if events[name] then events[name](unpack(args,1,count)) end end
        return true
    end
    function env.triggerServerEvent(name,_,...) return toServer(name,...) end
    function env.triggerLatentServerEvent(name,_,_,_,...) return toServer(name,...) end
    for _,n in ipairs({"dxDrawText","isCursorShowing"}) do env[n] = noop end
    function env.getPedOccupiedVehicle() return false end
    env.DyomLayout = {setPageBlocked=function(text) p.blocked = text end}
    env.DyomDrafts = {baseline=function(data) p.baseline = data end}

    -- the editor: a mission, a page, a form that may be open
    local function blank() return {name="My mission",weather=0,player={skin=0,health=100,mapObjects=""},peds={},vehicles={},pickups={},objectives={}} end
    local e = {m=blank(),active=false,page=nil,busy=false,redraws=0}
    p.editor = e
    local D
    env.DyomEditorApi = {
        mission=function() return e.m end,say=function(text) p.said[#p.said+1] = text end,
        active=function() return e.active end,testing=function() return e.testing end,
        save=function() e.saves = (e.saves or 0)+1; return true end,
        returnHome=function() e.active = false; e.busy = false; toServer("dyom:editor",false) end,
        resetAccount=function() e.m = blank(); e.reset = true end,
        privateWorld=function(value) if value ~= nil then e.private = value; toServer("dyom:world",value) end; return e.private end,
        shared={
            syncMeta=function() e.m.player.minute = e.m.player.minute or 0 end,snapshot=function() return "snapshot" end,
            newMission=function() e.m = blank(); e.active = true; toServer("dyom:editor",true) end,
            resetHistory=noop,loadModels=function() e.models = true end,menuOpen=function() return not e.hidden end,
            redraw=function(meta,renumbered) e.redraws = e.redraws+1; e.meta = meta end,
            section=function() return e.page end,pages=noop,fieldsOpen=function() return false end,
            busy=function() return e.busy end,free=function() return e.active and not e.busy and not e.testing end,
            close=function() e.busy = false; e.closed = (e.closed or 0)+1 end,
        },
    }
    env.addEventHandler("dyom:missionData",nil,function(m) e.m = m; e.active = true end)
    local chunk = io.open("client/design.lua"):read("*a")
    if setfenv then setfenv(assert(loadstring(chunk)),env)() else assert(load(chunk,"design","t",env))() end
    D = env.DyomDesign
    p.D = D
    function p.tick() ticks[200]() end
    -- what the editor does when the author changes a list
    function p.splice(group,at,insert,remove)
        if not D.ready(group) then return end
        local m = e.m
        local ids,err = DyomEditorWorkflow.splice({peds=m.peds,vehicles=m.vehicles,pickups=m.pickups,objectives=m.objectives,
            objects={},settings={m}},group,at,insert or {},remove or {})
        if not ids then p.said[#p.said+1] = err; return end
        return D.commit() and ids or nil
    end
    function p.last() return p.said[#p.said] or "" end
    players[#players+1] = p
    return p
end
local kuba,ola = newClient("Kuba"),newClient("Ola")
local function run(times)
    for _ = 1,times or 3 do
        clock = clock+200
        for _,p in ipairs(players) do p.tick() end
        deliver()
    end
end
local function send(p,name,...) source,client = resourceRoot,p; events[name](...); deliver() end
for _,p in ipairs(players) do
    send(p,"dyom:ready"); send(p,"dyom:account","register",p.name,"test-pass")
    assert(p.screen == "menu",p.name)
end

-- one world for everybody in the editor, a private one on request
send(kuba,"dyom:editor",true); send(ola,"dyom:editor",true)
assert(kuba.dim == 99 and ola.dim == 99,"designers share a world")
send(ola,"dyom:world",true)
assert(ola.dim ~= 99 and ola.dim >= 100 and ola.screen == "editor","a world of one's own")
send(ola,"dyom:world",false); assert(ola.dim == 99)
-- the traffic preview is real for everyone in a world, so it gets a private one
send(ola,"dyom:tool",99,"traffic",true); assert(ola.dim >= 100)
send(ola,"dyom:tool",ola.dim,"traffic",false); assert(ola.dim == 99)
-- the choice is kept for the next time
send(ola,"dyom:world",true); send(ola,"dyom:editor",false); send(ola,"dyom:editor",true); assert(ola.dim >= 100)
send(ola,"dyom:world",false)
send(kuba,"dyom:editor",false); send(ola,"dyom:editor",false)
assert(kuba.dim == 0 and ola.dim == 0)

-- the lobby
send(kuba,"dyom:designStart"); assert(kuba.problem == "invite")
send(kuba,"dyom:invite",DyomCore.DESIGN_KEY,ola)
send(kuba,"dyom:designStart"); assert(kuba.problem == "wait")
send(ola,"dyom:answerInvite",ola.invited,true)
send(kuba,"dyom:startCoop"); assert(kuba.problem == "designonly","a mission that does not exist cannot be played")
local eve = newClient("Eve")
send(eve,"dyom:ready"); send(eve,"dyom:account","register","Eve","test-pass")
send(kuba,"dyom:invite",DyomCore.DESIGN_KEY,eve)
send(kuba,"dyom:designStart"); assert(kuba.problem == "designtwo","two players at most")
send(eve,"dyom:answerInvite",eve.invited,false)
send(ola,"dyom:editor",true); send(kuba,"dyom:designStart"); assert(kuba.problem == "designmenu"); send(ola,"dyom:editor",false)
send(ola,"dyom:designStart"); assert(ola.problem == "invite","only the host starts")
send(kuba,"dyom:designStart"); run()
assert(kuba.D.active() and ola.D.active() and not kuba.D.guest() and ola.D.guest())
assert(kuba.editor.active and ola.editor.active and kuba.dim == ola.dim and kuba.dim >= 100,"a world for the two")
send(eve,"dyom:editor",true); assert(eve.dim == 99 and eve.dim ~= kuba.dim,"others are not in it")
send(kuba,"dyom:world",false); assert(kuba.dim == ola.dim,"no way out of it while designing")

local function agree(why)
    run(4)
    local function plain(v)
        if type(v) ~= "table" then return tostring(v) end
        local keys,out = {},{}
        for k in pairs(v) do keys[#keys+1] = k end
        table.sort(keys,function(a,b) return tostring(a) < tostring(b) end)
        for _,k in ipairs(keys) do out[#out+1] = tostring(k).."="..plain(v[k]) end
        return "{"..table.concat(out,",").."}"
    end
    assert(plain(kuba.editor.m) == plain(ola.editor.m),why.."\n"..plain(kuba.editor.m).."\n"..plain(ola.editor.m))
end
agree("the guest starts with the host's mission")

-- the queue: whoever opens a page first designs it, the other reads who and can do something else
local function page(p,section) p.editor.page = section; run() end
page(kuba,"objectives"); page(ola,"objectives")
assert(ola.blocked == "Kuba is designing objectives." and not kuba.blocked,tostring(ola.blocked))
assert(not ola.splice("objectives",1,{{type="message"}}) and ola.last():find("Kuba is designing objectives") and #ola.editor.m.objectives == 0)
kuba.name = "#FF0000Ku#00FF00ba"; run(); assert(ola.blocked == "Kuba is designing objectives.","the player's own name, without colour codes"); kuba.name = "Kuba"
page(ola,"peds"); assert(not ola.blocked)
assert(kuba.splice("objectives",1,{{type="checkpoint",x=1,y=2,z=3},{type="message",text="two"},{type="message",text="three"}}))
assert(ola.splice("peds",1,{{name="Guard",model=7,spawn=3,hide=0},{name="Boss",model=9,spawn=0,hide=0,customModel="boss"}}))
agree("both lists reach both players")
assert(#ola.editor.m.objectives == 3 and #kuba.editor.m.peds == 2 and kuba.editor.models,"and the custom skin is loaded")
assert(ola.D.mark("objectives") == "  (Kuba)" and ola.D.mark("vehicles") == "")
-- waiting: the page opens by itself when the other one leaves it
page(ola,"objectives"); assert(ola.blocked)
page(kuba,"vehicles"); run(); assert(not ola.blocked and ola.last():find("free now"),ola.last())
page(ola,"peds"); page(kuba,"objectives")

-- rows that stay the same stay the same tables (open panels keep pointing at them)
local guard = ola.editor.m.peds[1]
kuba.editor.m.objectives[2].text = "changed"; kuba.D.changed(); agree("a changed field")
assert(ola.editor.m.objectives[2].text == "changed" and ola.editor.m.peds[1] == guard)
-- a change that renumbers the other player's rows is fine while they have nothing open...
assert(kuba.splice("objectives",1,nil,{[1]=true})); agree("renumbered")
assert(ola.editor.m.peds[1].spawn == 2 and #ola.editor.m.objectives == 2)
-- ...and is taken back while they do
ola.editor.busy = true; run()
assert(not kuba.splice("objectives",1,nil,{[1]=true}),"taken back"); assert(kuba.last():find("Ola is working on actors"),kuba.last())
assert(#kuba.editor.m.objectives == 2 and kuba.editor.m.peds[1].spawn == 2)
-- changes wait until the form is closed
local redraws = ola.editor.redraws
kuba.editor.m.objectives[1].text = "later"; kuba.D.changed(); run()
assert(ola.editor.redraws == redraws and ola.editor.m.objectives[1].text ~= "later","not under an open form")
ola.editor.m.peds[2].name = "Chief"; ola.D.changed(); ola.editor.busy = false; agree("after the form")
assert(kuba.editor.m.peds[2].name == "Chief" and ola.editor.m.objectives[1].text == "later")

-- both at the same moment: one is refused and both end up with the same mission
ola.editor.m.peds[1].spawn = 1; kuba.editor.m.peds[1].name = "Kuba's"
ola.D.commit(); kuba.D.commit(); agree("a race")
assert(kuba.editor.m.peds[1].spawn == 1 and kuba.editor.m.peds[1].name == "Guard")
-- a form opened just as the change came in closes
kuba.editor.m.peds[1].name = "Changed"; kuba.D.commit(); ola.editor.busy = true; run(1)
assert(ola.editor.closed == 1 and ola.last():find("start again"),ola.last()); agree("closed form")

-- undo takes back one's own change only
ola.editor.m.peds[2].name = "Undo me"; ola.D.changed(); run()
kuba.editor.m.objectives[1].text = "mine"; kuba.D.changed(); run()
ola.D.history(true); agree("undo")
assert(kuba.editor.m.peds[2].name == "Chief" and kuba.editor.m.objectives[1].text == "mine","the other one's work stays")
ola.D.history(false); agree("redo"); assert(kuba.editor.m.peds[2].name == "Undo me")
ola.D.history(true); ola.D.history(false); ola.D.history(true); agree("undo again"); assert(kuba.editor.m.peds[2].name == "Chief")
ola.editor.m.peds[2].name = "Mine"; ola.D.changed(); run(); page(ola,"vehicles")
kuba.editor.m.peds[2].name = "Theirs"; kuba.D.changed(); run()
ola.D.history(true); agree("no undo over the other one"); assert(ola.editor.m.peds[2].name == "Theirs" and ola.last():find("Your change stays"))

-- settings, the player and placed objects
page(ola,"mission"); ola.editor.m.weather = 8; ola.editor.m.player.skin = 23; ola.editor.m.start = {x=1,y=2,z=3,rot=0,int=0}; ola.D.changed(); agree("settings")
assert(kuba.editor.m.weather == 8 and kuba.editor.m.player.skin == 23 and kuba.editor.m.start.y == 2 and kuba.editor.meta)
page(ola,"objects"); ola.editor.m.player.mapObjects = "1225,1,2,3"; ola.D.changed(); agree("objects")
assert(kuba.editor.m.player.mapObjects == "1225,1,2,3" and kuba.editor.m.player.skin == 23)

-- a page left alone is given up, and a test does not hold one either
page(kuba,"peds"); kuba.editor.testing = true; run(); page(ola,"peds"); assert(not ola.blocked); kuba.editor.testing = false
page(ola,nil); page(kuba,"peds"); clock = clock+70000; run(); page(ola,"peds"); assert(not ola.blocked,"idle for a minute")
kuba.editor.page,ola.editor.page = nil,nil

-- the host is the author: the guest's Save asks the host's game
ola.D.requestSave(); run(); assert(kuba.editor.saves == 1 and not ola.editor.saves)
send(ola,"dyom:save",kuba.editor.m,1)
assert(kuba.editor.active)

-- someone who is not in the session cannot touch it, and nonsense is ignored
send(eve,"dyom:designChange",1,{peds={base="start",version="x",count=0,rows={}}})
send(ola,"dyom:designChange",99,{peds={base="start",version="x",count=0,rows={}}})
send(ola,"dyom:designChange",98,{cash={base="start",version="x",count=0,rows={}}})
send(ola,"dyom:designChange",97,{peds={base="start",version="x",count=1e9,rows={}}})
send(ola,"dyom:designClaim","cash",true)
agree("refused"); assert(#kuba.editor.m.peds == 2)

-- random work from both sides always ends in one mission
math.randomseed(7)
for round = 1,400 do
    local p = math.random(2) == 1 and kuba or ola
    local e,groups = p.editor,{"objectives","peds","vehicles","pickups","mission"}
    local what = math.random(6)
    if what == 1 then e.page = groups[math.random(#groups)]
    elseif what == 2 then e.busy = math.random(3) == 1
    elseif what == 3 and e.page and e.page ~= "mission" and not e.busy then
        p.splice(e.page,math.random(#e.m[e.page]+1),{{name="n"..round,spawn=0,hide=0,type="message",model=400}})
    elseif what == 4 and e.page and e.page ~= "mission" and not e.busy and #e.m[e.page] > 0 then
        p.splice(e.page,1,nil,{[math.random(#e.m[e.page])]=true})
    elseif what == 5 and e.page == "peds" and p.D.ready("peds") and e.m.peds[1] then
        e.m.peds[1].spawn = math.random(0,#e.m.objectives); p.D.changed()
    elseif what == 6 and not e.busy then p.D.history(math.random(2) == 1) end
    if math.random(2) == 1 then run(1) end
end
kuba.editor.busy,ola.editor.busy = false,false
agree("after 400 random steps")

-- the guest leaves: the host goes on alone, in the same world, and can invite again later
local dim = kuba.dim
ola.editor.active = false; send(ola,"dyom:editor",false); run()
assert(not ola.D.active() and ola.editor.reset and ola.screen == "menu" and ola.dim == 0,"the guest keeps nothing of it")
assert(not kuba.D.active() and kuba.editor.active and kuba.dim == dim)
DyomGame.playing(kuba); DyomGame.finished(kuba); assert(kuba.dim == dim,"still there after a test")
send(kuba,"dyom:world",false); assert(kuba.dim == 99,"back to the others when asked")
assert(kuba.splice("peds",1,{{name="alone",model=7}}))
-- Invite directly from the editor, keeping the host's unsaved mission.
send(kuba,"dyom:invite",DyomCore.LIVE_KEY,ola)
send(ola,"dyom:answerInvite",ola.invited,true); run()
assert(ola.D.active() and ola.editor.m.peds[1].name=="alone")
agree("in-progress mission")
ola.editor.active=false; send(ola,"dyom:editor",false); run()
assert(kuba.editor.m.peds[1].name=="alone" and not kuba.D.active())
-- An accepted invitation waits until the run actually releases its host.
DyomCore.running[kuba]={}
DyomGame.playing(kuba)
send(kuba,"dyom:invite",DyomCore.LIVE_KEY,ola)
send(ola,"dyom:answerInvite",ola.invited,true)
assert(not DyomDesign.session(kuba) and DyomCore.lobby(kuba).members[ola].accepted)
DyomCore.running[kuba]=nil
DyomGame.finished(kuba); run()
assert(ola.D.active() and ola.editor.m.peds[1].name=="alone")
ola.editor.active=false; send(ola,"dyom:editor",false); run()
-- the host leaves: the guest goes back to the menu, without a local draft
kuba.editor.active = false; send(kuba,"dyom:editor",false); send(eve,"dyom:editor",false)
send(kuba,"dyom:invite",DyomCore.DESIGN_KEY,ola); send(ola,"dyom:answerInvite",ola.invited,true); send(kuba,"dyom:designStart"); run()
assert(ola.D.active() and #ola.editor.m.peds == 0)
ola.editor.busy = true; kuba.editor.active = false; send(kuba,"dyom:editor",false); run()
assert(not ola.D.active() and not ola.editor.active and ola.screen == "menu" and ola.baseline == "snapshot")
-- an existing mission: the host's game loads it, and a disconnect ends the session for the other one
DyomCore.openMission = function(p,key) triggerClientEvent(p,"dyom:missionData",resourceRoot,
    {name="Heist",player={skin=1,mapObjects=""},peds={{name="A"}},vehicles={},pickups={},objectives={}},key); return true end
local design = {key="Kuba/heist"}
send(kuba,"dyom:invite",DyomCore.DESIGN_KEY,ola); send(ola,"dyom:answerInvite",ola.invited,true)
DyomCore.lobby(kuba).key = design.key
send(kuba,"dyom:designStart"); run()
assert(ola.editor.m.name == "Heist" and ola.editor.m.peds[1].name == "A"); agree("a saved mission")
source = kuba; DyomDesign.left(kuba); deliver(); kuba.emit = nil; players[1].tick = noop; run()
assert(not ola.D.active() and ola.screen == "menu","the host is gone")
print("Shared world, design lobby, queue, renumbering, races, undo, saving and leaving passed.")
