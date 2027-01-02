-- Run from the repository root. The failsafe key: who may use it, what happens to the rest of the mission, and the hold.
local now,handlers,sent,given,killed,advanced,timers=100000,{},{},{},{},0,{}
resourceRoot,root={},{}
function addEvent() end
function addEventHandler(name,_,fn) handlers[name]=handlers[name] or {}; table.insert(handlers[name],fn) end
local function emit(name,...) for _,fn in ipairs(handlers[name] or {}) do fn(...) end end
DyomGame={on=function(name,_,fn) addEventHandler(name,nil,fn) end}
function getTickCount() return now end
function isElement(e) return e~=nil and e~=false end
function isPedDead(e) return e.dead==true end
function killPed(p) p.dead=true; killed[#killed+1]=p end
function giveWeapon(p,w,a) given[#given+1]={p,w,a} end
function triggerClientEvent(p,name,_,code) sent[#sent+1]={p,name,code} end
DyomOptions={ids=function(text) local r={}; for n in tostring(text or ""):gmatch("%d+") do r[#r+1]=tonumber(n) end; return r end}
local host,guest={},{}
DyomCore={running={},active=function() return true end,after=function(_,_,fn) timers[#timers+1]=fn end,
    collectEffect=function() given[#given+1]="effect" end,reportInventory=function() sent[#sent+1]="inventory" end}
DyomCore.advance=function(p) advanced=advanced+1; DyomCore.running[p].idx=DyomCore.running[p].idx+1 end
dofile("server/server_failsafe.lua")
local function run() local list=timers; timers={}; for _,fn in ipairs(list) do fn() end end
local function press(p,index) client,source=p,resourceRoot; emit("dyom:failsafe",index) end
local function last() return sent[#sent][3] end
local s={player=host,members={guest},idx=1,objectiveAt=now-1000,pays=true,items={},collected={},playerNumbers={[host]=1,[guest]=2},
    peds={{},{},{}},targets={1,2},objTimers={},m={
    peds={{survive=0},{survive=0,mustSurvive=true},{survive=0}},
    pickups={{kind="weapon",weapon=30,ammo=90},{kind="object"}},
    objectives={{type="kill"},{type="collectSet",pickups="1,2"},{type="missionItemCollect",itemId="key",itemName="Key",itemModel=1},{type="cutscene"}}}}
DyomCore.running[host]=s
press({},1); assert(last()=="idle")
press(guest,1); assert(last()=="host")
press(host,1); assert(last()=="early" and s.pays,"not right after an objective starts")
s.objectiveAt=now-6000
press(host,2); assert(last()=="early","an old request does not pass the next objective")
press(host,1)
assert(last()=="passed" and not s.pays and s.m.skipped and s.m.unpaid)
assert(#killed==1 and killed[1]==s.peds[1],"who must survive stays alive")
assert(advanced==0); run(); assert(s.idx==2 and advanced==1)
press(host,2)
assert(s.collected[1]==true and s.collected[2]==true and #given==2 and given[1][2]==30)
s.idx=3; run(); assert(s.idx==3,"an objective that passed by itself is not passed twice")
press(host,3); assert(s.items.key.carrier==host); run()
press(host,4); assert(last()=="cutscene" and s.idx==4)
s.idx,s.personalPickups,s.collected=2,true,{}
press(host,2); assert(s.collected[1][1]==true and s.collected[1][2]==true)

-- the player's side: let go early and nothing is sent
local held,server=true,{}
handlers={}
function guiGetScreenSize() return 1920,1080 end
function getKeyState() return held end
function isMTAWindowActive() return false end
function isChatBoxInputActive() return false end
function triggerServerEvent(name,_,index) server[#server+1]={name,index} end
function tocolor() return 0 end
function dxGetTextWidth() return 100 end
function dxDrawRectangle() end
local texts={}
function dxDrawText(text) texts[text]=true end
dofile("client/failsafe.lua")
DyomFailsafe.press("F6"); now=now+2000; emit("onClientRender"); assert(#server==0,"no mission, nothing to pass")
emit("dyom:objective",nil,nil,3)
DyomFailsafe.press("F6"); now=now+500; emit("onClientRender"); assert(texts["Hold to pass this objective"])
held=false; emit("onClientRender"); held=true; now=now+2000; emit("onClientRender"); assert(#server==0)
DyomFailsafe.press("F6"); now=now+1600; emit("onClientRender"); assert(#server==1 and server[1][2]==3)
emit("onClientRender"); assert(#server==1)
emit("dyom:failsafe","host"); emit("onClientRender"); assert(texts["Only the host can pass an objective."])
print("Failsafe key: rights, stuck targets, pick-ups, items, no reward and the hold passed.")
