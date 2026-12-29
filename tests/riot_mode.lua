-- Lua 5.1: riot mode. The mission setting and the objectives decide it (server), pedestrians join in or calm down, and fighters go for people
-- close by (client).
local events,timers = {},{}
root,resourceRoot = {},{}
function addEvent() end
function addCommandHandler() end
function addEventHandler(name,_,fn) events[name]=fn end
function setTimer(fn,ms) timers[ms]=fn end
local now=5000
function getTickCount() return now end
function isElement(e) return type(e)=="table" and not e.destroyed and e.kind~=nil end
function destroyElement(e) e.destroyed=true end
function getElementType(e) return e.kind end
function getElementDimension() return 101 end
function getElementInterior() return 0 end
function getElementAlpha() return 255 end
function getElementData(e,k) return e[k] end
function setElementData(e,k,v) e[k]=v end
function removeElementData(e,k) e[k]=nil end
function isPedDead(p) return p.dead==true end
function getResourceFromName() return false end
function getElementPosition(e) return e.x or 0,e.y or 0,e.z or 0 end
function getDistanceBetweenPoints3D(a,b,c,x,y,z) return math.sqrt((a-x)^2+(b-y)^2+(c-z)^2) end
function getZoneName() return "Ganton" end
local requests={}
function triggerClientEvent(_,event,_,id,kind) if event=="dyom:trafficFindSpawn" then requests[kind]=id end end
function createPed(model,x,y,z) return {kind="ped",model=model,x=x,y=y,z=z} end
function setElementInterior() end
function setElementDimension() end
function setElementSyncer() end
function giveWeapon(p,id) p.weapon=id end
function takeAllWeapons(p) p.weapon=nil end
dofile("modules/traffic.lua")
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_traffic.lua")
local T=DyomTraffic

-- the state at each objective
local m={riotMode=false,objectives={{type="wait"},{type="setRiot",riotEnabled=true},{type="wait"},
    {type="setTraffic",trafficEnabled=true,carDensity=1,pedDensity=0.5,riot="unchanged"},
    {type="setTraffic",trafficEnabled=true,carDensity=1,pedDensity=0.5,riot="off"},{type="setRiot",riotEnabled=false}}}
for i,expected in ipairs({false,true,true,true,false,false}) do
    assert(T.riotStateAt(m,i)==expected,"objective "..i)
end
m.riotMode=true
assert(T.riotStateAt(m,1)==true,"the mission setting counts from the start")
assert(T.riotStateAt({objectives={}},0)==false)
m.riotMode=false

-- people already on the street join in, and calm down when it is over
local host={kind="player"}
local finished
DyomCore={running={[host]={m=m,idx=0}},finishStage=function(_,i) finished=i end}
triggerClientEvent(host,"dyom:started",resourceRoot,host,{})
local run=DyomCore.running[host]
local function objective(i) run.idx=i; triggerClientEvent(host,"dyom:objective",resourceRoot,"",0,i) end
local peds={}
local rawCreate=createPed
function createPed(...) local p=rawCreate(...); peds[#peds+1]=p; return p end
local function fill()
    for _=1,40 do
        now=now+1000
        requests.ped=nil
        timers[900]()
        if requests.ped then
            source,client=resourceRoot,host
            events["dyom:trafficSpawnPoint"](requests.ped,5,5,13,0,1,2,0)
        end
    end
end
objective(1)
fill()
assert(#peds==5 and not peds[1]["dyom:traffic"].riot,"normal pedestrians: "..#peds)
objective(2)
assert(finished==2,"the objective ends at once")
local roles={}
for _,p in ipairs(peds) do roles[p["dyom:traffic"].riot or "none"]=true end
assert(not roles.none and (roles.fight or roles.run),"everyone there takes part")
fill()
assert(#peds==10,"more people are on the streets: "..#peds)
-- a victim lies there for a while instead of vanishing
peds[1].dead=true
now=now+1000; timers[900]()
assert(not peds[1].destroyed)
now=now+T.RIOT.corpseMs; timers[900]()
assert(peds[1].destroyed)
objective(5)
for _,p in ipairs(peds) do
    if not p.destroyed then assert(not p["dyom:traffic"].riot and not p.weapon,"it is over: everyone calms down") end
end
print("Riot mode follows the mission setting and the objectives; pedestrians join in and calm down.")

-- the client: a fighter runs up to somebody and hits them; mission actors are left alone
root=resourceRoot
local people={}
function getElementsByType(kind) local l={}; for _,e in ipairs(people) do if e.kind==kind then l[#l+1]=e end end; return l end
function getPedOccupiedVehicle(p) return p.car end
function setElementRotation(p,_,_,r) p.rot=r end
function setPedControlState(p,key,on) p.keys=p.keys or {}; p.keys[key]=on end
DyomPaths={}
localPlayer={kind="player",x=500}
dofile("client/traffic_ai.lua")
local fight=DyomTrafficRiot.fight
local rioter={kind="ped",x=0,["dyom:traffic"]={kind="ped",riot="fight"}}
local other={kind="ped",x=8,["dyom:traffic"]={kind="ped"}}
local actor={kind="ped",x=2,["dyom:ai"]={}}
people={rioter,other,actor,localPlayer}
local st={brave=false}
assert(fight(rioter,st,now,101) and st.victim==other,"the nearest pedestrian, not the mission actor")
assert(rioter.keys.forwards and rioter.keys.sprint and not rioter.keys.fire,"runs up first")
rioter.x=7
assert(fight(rioter,st,now+100,101) and rioter.keys.fire and not rioter.keys.forwards,"then hits")
assert(fight(rioter,st,now+200,101) and not rioter.keys.fire,"one blow at a time")
other.dead=true
assert(not fight(rioter,st,now+300,101) and not st.victim,"done when they are down")
st={brave=true}
localPlayer.x=12
assert(fight(rioter,st,now+2000,101) and st.victim==localPlayer,"the brave ones also go for a player")
dyomCutsceneActive=true
assert(not fight(rioter,st,now+2100,101) and not st.victim,"no fighting in a cutscene")
print("Rioters run up to people close by and hit them; mission actors are left alone.")
