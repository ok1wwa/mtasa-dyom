-- Lua 5.1. Run the server lobby, mission and objective timers with mock MTA seats.
local lobby,blocked
local function noop() end
local function no() return false end
local function zero() return 0 end
function triggerClientEvent(_,name,_,rows) if name=="dyom:lobby" then lobby=rows end end
function cancelEvent() blocked=true end
function getElementData() return false end
local events,commands,timers=dofile("tests/support/coop_server.lua")
local D=DyomOptions
local function warp(mode,vehicle,seat)
    local o={type="warp"}
    assert(D.apply(D.objective("warp"),{warpPlayer=mode,target=vehicle,seat=seat},o))
    return o
end
assert(warp(nil,1,1).warpPlayer==0)
assert(not D.apply(D.objective("warp"),{warpPlayer=5},{}))
local split=warp("separate",1,0)
split.warpVehicle2,split.warpVehicle3,split.warpVehicle4=2,3,4
split.stay,split.driveby=true,true
local data={vehicles={},peds={},pickups={},objectives={split}}
for i=1,4 do data.vehicles[i]={spawn=0,hide=0,model=411} end
assert(D.checkMission(data))
split.warpVehicle4=2
assert(not D.checkMission(data))
split.warpVehicle4=4
data.vehicles[4].model,split.seat=481,1
assert(not D.checkMission(data))
split.seat=0
data.vehicles[4].hide=1
assert(not D.checkMission(data))

local function mission(...)
    local objectives={...}
    objectives[#objectives+1]={type="countdown",timeLimit=0,seconds=10}
    return {start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapon=0,weapons=""},
        vehicles={},peds={},pickups={},objectives=objectives}
end
local function start(host,m,cars)
    DyomCore.startForLobby(host,m,false)
    local s=DyomCore.running[host]
    s.vehs=cars
    timers[1200]()
    return s
end
local function invite(host,...)
    local guests={...}
    for _,guest in ipairs(guests) do
        source,client=resourceRoot,host
        events["dyom:invite"](DyomCore.RANDOM_KEY,guest)
    end
    for i=#guests,1,-1 do commands.dyomjoin(guests[i]) end
    for i,guest in ipairs(guests) do assert(lobby[i].name==guest.name and lobby[i].number==i+1) end
end
local host,b,c,d={name="Host"},{name="Z"},{name="B"},{name="A"}
local cars={{},{},{},{}}
invite(host,b,c,d)
local s=start(host,mission(split,warp(3,1,1),warp(2,3,2),warp(4,4,0)),cars)
-- Exchange two drivers and keep one in place.
warpPedIntoVehicle(host,cars[2],0)
warpPedIntoVehicle(b,cars[1],0)
warpPedIntoVehicle(c,cars[3],0)
s.downed[d]=true
timers[150]()
assert(s.idx==1 and host.car==cars[2])
s.downed[d]=nil
timers[150]()
assert(s.idx==2)
for i,p in ipairs({host,b,c,d}) do
    assert(cars[i][0]==p and p.driveby)
    source,blocked=cars[i],false
    events.onVehicleStartExit(p)
    assert(blocked)
end
source=b
s.collected[1]={[b]=true}
events.onPlayerQuit("Timed out")
assert(not b.driveby and host.driveby)
timers[150]()
assert(cars[1][1]==c and cars[1][0]==host and cars[4][0]==d and not host.driveby)
local back={name=b.name}
commands.dyomrejoin(back)
assert(s.collected[1][back] and not s.collected[1][b])
timers[150]()
assert(cars[3][2]==back and s.playerNumbers[back]==2)
timers[150]()
assert(s.idx==5 and d.car==cars[4])

local solo={name="Solo"}
local car={}
s=start(solo,mission(warp(4,9,0),warp(1,1,1)),{car})
timers[150]()
assert(s.idx==2 and not solo.car)
local npc={}
warpPedIntoVehicle(npc,car,0)
timers[150]()
assert(car[0]==npc and car[1]==solo)

local leader,guest={name="Leader"},{name="Guest"}
invite(leader,guest)
car={}
s=start(leader,mission(warp(nil,1,1),warp(2,1,0)),{car})
warpPedIntoVehicle(guest,car,1)
warpPedIntoVehicle({},car,0)
timers[150]()
assert(car[1]==leader and car[2]==guest and s.idx==2)
timers[150]()
assert(s.failed and car[1]==leader and car[2]==guest and car[0]~=guest)

local h,g={name="H"},{name="G"}
invite(h,g)
car={}
s=start(h,mission(warp(2,1,0),warp(nil,1,1)),{car})
timers[150]()
assert(car[0]==g and not h.car)
timers[150]()
assert(car[1]==h and car[2]==g and not car[0],"driver's seat must remain available to an NPC")

-- A restart must not renumber the guest who came back last.
local old=DyomCore.running[host]
DyomCore.start(host,old.m,false,old.members)
s=DyomCore.running[host]
assert(s.playerNumbers[back]==2 and s.playerNumbers[c]==3 and s.playerNumbers[d]==4)

-- The camera temporarily moves guests out of their cars. Return them to their own seats.
getElementVelocity,getElementAngularVelocity=getElementPosition,getElementPosition
getElementAlpha,isPlayerNametagShowing=zero,no
setElementCollisionsEnabled,setElementAlpha,setPlayerNametagShowing=noop,noop,noop
function getVehicleController(vehicle) return vehicle[0] end
local driver,rider={name="Driver"},{name="Rider"}
invite(driver,rider)
local two=warp("separate",2,0)
two.warpVehicle2=1
local shot={type="cutscene",mode="player third person",seconds=3,timeLimit=0}
cars={{},{}}
s=start(driver,mission(two,shot),cars)
timers[150]()
assert(s.idx==2 and not rider.car and driver.car==cars[2])
timers[3000]()
assert(s.idx==3 and cars[1][0]==rider and not cars[2][1])
print("Co-op numbering, individual seats, team priority, separate vehicles and rejoin passed.")

-- Imported .dat missions cannot be configured in the editor. Exercise both
-- the Telecar objective and the nearest-car player action with the real boarding timer.
dofile("server/server_legacy.lua")
DyomLegacy.playRandom=noop
DyomPedSync={boardActor=warpPedIntoVehicle,atDoor=function() return true end,readyToBoard=function() return true end,cancelBoard=noop}
local routed
DyomCore.setVehicleRoute=function(_,vehicle) routed=vehicle end
local owner,partner={name="Owner"},{name="Partner"}
invite(owner,partner)
local legacy=mission(warp(nil,1,0))
legacy.legacy=true
legacy.legacyInfo={routes={{path="test"}},chase={},enter={}}
local target,other={},{}
s=start(owner,legacy,{target,other})
local chauffeur,passenger={},{}
s.legacyPending={{ped=chauffeur,veh=1,seat=0,deadline=30000},{ped=passenger,veh=1,seat=2,deadline=30000}}
warpPedIntoVehicle(partner,other,0)
timers[150]()
assert(target[1]==owner and not target[3] and partner.car==other and not target[0] and not target[2])
timers[250]()
assert(target[0]==chauffeur and target[2]==passenger and routed==target)
assert(legacy.objectives[1].seat==0,"must not mutate cached missions")
function getElementInterior(e) return e.int or 0 end
function getElementPosition(e) return e.x or 0,0,0 end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.abs(x-a) end
other.dim,target.dim=s.dim,s.dim
other.int,target.x=1,2
removePedFromVehicle(chauffeur)
removePedFromVehicle(owner)
warpPedIntoVehicle(owner,target,0)
DyomLegacy.objective.legacySeat(s,{seatAction=1,seat=3},owner)
assert(target[3]==owner and not target[1] and partner.car==other and not target[0] and not other[3])
s.legacyPending={{ped=chauffeur,veh=1,seat=0,deadline=30000}}
DyomLegacy.objective.legacySeat(s,{seatAction=1,seat=0},owner)
assert(target[1]==owner and not target[3] and partner.car==other and not target[0])
timers[250]()
assert(target[0]==chauffeur)
DyomLegacy.objective.legacySeat(s,{seatAction=1,seat=0},owner)
assert(target[0]==chauffeur and target[1]==owner)
-- A failed passenger warp must skip seats reserved for another actor.
removePedFromVehicle(passenger)
removePedFromVehicle(owner)
local first,second={},{}
s.legacyPending={{ped=first,veh=1,seat=1,deadline=30000},{ped=second,veh=1,seat=2,deadline=30000}}
DyomPedSync.boardActor=function(p,car,seat)
    if p==second and seat==2 then return false end
    return warpPedIntoVehicle(p,car,seat)
end
timers[250]()
assert(target[1]==first and target[3]==second and partner.car==other)
-- Solo play, all passenger seats taken. Do not steal the approaching driver's seat.
local single={name="Solo legacy"}
local full={}
s=start(single,legacy,{full})
for i=1,3 do warpPedIntoVehicle({},full,i) end
local npcDriver={}
s.legacyPending={{ped=npcDriver,veh=1,seat=0,deadline=30000}}
timers[150]()
assert(s.idx==1 and not single.car and not full[0])
timers[250]()
assert(full[0]==npcDriver and routed==full)
removePedFromVehicle(full[3])
timers[150]()
assert(s.idx==2 and full[3]==single and full[0]==npcDriver)
print("Legacy Telecar, nearest-car seating, NPC reservations and route start passed.")

-- Leave only affects the host, and must retry a transient exit failure.
do
    local host,guest={name="Exit host"},{name="Exit guest"}
    invite(host,guest)
    local m=mission(warp(nil,1,0),{type="legacySeat",seatAction=0,timeLimit=0})
    m.legacy,m.legacyInfo=true,{routes={},chase={},enter={}}
    local car={}
    local run=start(host,m,{car})
    warpPedIntoVehicle(guest,car,1)
    local remove=removePedFromVehicle
    function removePedFromVehicle(player)
        if player==host then return false end
        return remove(player)
    end
    timers[150]()
    assert(run.idx==2 and host.car==car and guest.car==car)
    local check=timers[150]
    check()
    assert(run.idx==2,"advanced before the host left")
    removePedFromVehicle=remove
    check()
    assert(run.idx==3 and guest.car==car and not host.car)
    check()
    assert(run.idx==3,"stale exit check advanced twice")
end
print("Legacy Leave car retries the host exit and preserves guest seats.")

-- Wait for the correct participants in this run, even on stale, duplicate or
-- out-of-order acknowledgements.
local leader,guest={name="Leader"},{name="Guest"}
local sent,models,now,notifications={},{},0,{}
function getTickCount() return now end
local tickets={}
function DyomPackages.sendRunAssets(s,p,wait)
    assert(wait.last==now)
    sent[p],tickets[p]=s.assetRun,wait.ticket
end
function triggerClientEvent(target,event,_,id,data)
    notifications[event]={target=target,id=id,data=data}
end
function setElementData(p,key,value) if key=="dyom:missionModel" then models[p]=value end end
function removeElementData(p,key) if key=="dyom:missionModel" then models[p]=nil end end
local test=mission()
test.player.customModel="guard"
local package={used={{}},visuals={actors={guard={}},vehicles={red={bases={["411"]=true}},blue={bases={["411"]=true}}}}}
DyomCore.start(leader,test,false,{guest},false,nil,nil,package)
local session=DyomCore.running[leader]
local run=session.assetRun
local red,blue="vehicles:411:red","vehicles:411:blue"
assert(sent[leader]==run and sent[guest]==run and not leader.dim and not guest.dim)
local function ack(id,failed,ticket)
    events["dyom:runAssetsReady"](id,failed,ticket or tickets[client])
end
source,client=resourceRoot,leader
ack(run+1)
assert(session.pendingAssets[leader])
ack(run,{[red]=true,unknown=true})
ack(run,{[blue]=true})
timers[250]()
assert(not leader.dim and session.pendingAssets[guest])
now=301000
session.pendingAssets[guest].last=now-2000
timers[250]()
assert(DyomCore.running[leader]==session and not leader.dim,"a slow but active download was terminated")
client=guest
ack(run,{})
timers[250]()
assert(leader.dim==session.dim and guest.dim==session.dim and not session.pendingAssets)
assert(models[leader][2]=="guard" and models[guest][2]=="guard")
local agreed=notifications["dyom:assetsReady"]
assert(agreed.id==run and agreed.data[red] and not agreed.data[blue] and not agreed.data.unknown)
assert(notifications["dyom:playStarted"])
print("Co-op readiness, idle timeout, per-variant fallback and shared player model passed.")

source=guest
events.onPlayerQuit("Timed out")
local returned={name=guest.name}
notifications={}
commands.dyomrejoin(returned)
assert(sent[returned]==run and not returned.dim and not DyomCore.active(session,returned))
assert(#session.members==0 and not notifications["dyom:partnerJoined"])
source,client=resourceRoot,returned
ack(run+1,{[blue]=true})
assert(not returned.dim and not session.fallbacks[blue])
ack(run,{[blue]=true})
assert(DyomCore.active(session,returned) and session.playerNumbers[returned]==2)
assert(#session.members==1 and notifications["dyom:partnerJoined"])
assert(notifications["dyom:modelFallbacks"].target==leader and notifications["dyom:modelFallbacks"].data[blue])
assert(notifications["dyom:assetsReady"].target==returned and notifications["dyom:assetsReady"].data[red])
ack(run,{})
assert(#session.members==1)
events["dyom:modelFailed"](run,"actors:7:guard")
assert(session.fallbacks["actors:7:guard"])

source=returned
events.onPlayerQuit("Timed out")
local retry={name=guest.name}
commands.dyomrejoin(retry)
now=now+300001
timers[5000]()
assert(#session.members==0 and DyomCore.running[leader]==session)
source,client=resourceRoot,retry
ack(run,{})
assert(not retry.dim)
commands.dyomrejoin(retry)
local cancelled=tickets[retry]
events["dyom:stop"]()
ack(run,{})
assert(not retry.dim and #session.members==0)
commands.dyomrejoin(retry)
ack(run,{},cancelled)
assert(not retry.dim,"stale readiness from the cancelled rejoin")
source=retry
events.onPlayerQuit("Timed out")
assert(session.dropped[guest.name] and not session.dropped[guest.name].loading)
print("Rejoin waits for assets, preserves seats and handles cancellations and timeouts.")

-- A fresh run reuses the same dimension, but never the old readiness ticket.
DyomCore.start(leader,test,false,{},false,nil,nil,package)
local fresh=DyomCore.running[leader]
assert(fresh.dim==session.dim and fresh.assetRun~=run)
source,client=resourceRoot,leader
ack(run,{[red]=true})
assert(fresh.pendingAssets[leader] and not fresh.fallbacks[red])
ack(fresh.assetRun,{})
timers[250]()
assert(not fresh.pendingAssets)
local point={teleportSkin=7,index=0,collected={},vehicles={},peds={},players={},items={},env={}}
DyomCore.start(leader,test,false,{},false,point,nil,package)
fresh=DyomCore.running[leader]
ack(fresh.assetRun,{})
timers[250]()
assert(fresh.teleportSkin==7 and not models[leader],"retry restored the initial custom skin")
print("Dimension reuse and standard-skin checkpoint restore passed.")
