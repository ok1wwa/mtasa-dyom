-- Lua 5.1. Run the server lobby, mission and objective timers with mock MTA seats.
root,resourceRoot = {},{}
local events,commands,timers,lobby = {},{},{},{}
local function noop() end
local function no() return false end
local function zero() return 0 end
local function empty() return {} end
function addEventHandler(name,element,fn) events[name]=fn end
function addCommandHandler(name,fn) commands[name]=fn end
function setTimer(fn,ms) timers[ms]=fn; return fn end
function triggerClientEvent(_,name,_,rows) if name=="dyom:lobby" then lobby=rows end end
function getElementPosition() return 0,0,0 end
getElementRotation=getElementPosition
function isElement(e) return type(e)=="table" end
function getElementType() return "player" end
function getElementDimension(p) return p.dim or 0 end
function getElementModel() return 7 end
function getPlayerName(p) return p.name end
getPlayerSerial=getPlayerName
function spawnPlayer(p,x,y,z,rot,skin,int,dim,team) p.dim=dim; return true end
function getPedOccupiedVehicle(p) return p.car end
function getPedOccupiedVehicleSeat(p) return p.seat end
function isPedInVehicle(p) return p.car~=nil end
function getVehicleOccupant(car,seat) return car[seat] end
function getVehicleMaxPassengers(car) return car==481 and 0 or 3 end
function isVehicleBlown(car) return car.blown end
function removePedFromVehicle(p)
    local old=source
    source=p.car
    p.car[p.seat]=nil
    p.car,p.seat=nil,nil
    events.onVehicleExit(p)
    source=old
end
function warpPedIntoVehicle(p,car,seat)
    assert(not p.car and not car[seat])
    p.car,p.seat,car[seat]=car,seat,p
    return true
end
function setPedDoingGangDriveby(p,on) p.driveby=on end
local blocked
function cancelEvent() blocked=true end
getPedArmor,getPedStat,getPedWeaponSlot,getPedTotalAmmo,getPedWeapon=zero,zero,zero,zero,zero
getPedRotation,getElementInterior,getPedWalkingStyle,getElementHealth,getTickCount=zero,zero,zero,zero,zero
getValidPedModels,getElementsByType=empty,empty
isPedDead,isElementFrozen,isPedWearingJetpack,isTimer,getPlayerTeam=no,no,no,no,no
addEvent,getResourceInfo,getThisResource,outputChatBox,getCameraTarget=noop,noop,noop,noop,noop
setElementData,removeElementData,setElementFrozen,setElementHealth=noop,noop,noop,noop
setPedWearingJetpack,setPedArmor,setPedStat,setPedWalkingStyle,setPedWeaponSlot=noop,noop,noop,noop,noop
takeAllWeapons,fadeCamera,setCameraTarget,setElementInterior,setElementDimension=noop,noop,noop,noop,noop
setElementPosition,setElementRotation=noop,noop
DyomPackages={clear=noop,subtitle=noop}
DyomObjects={prepareRun=noop}
DyomPictures={prefetch=noop}
DyomTrunk={closeMission=noop}
DyomLegacy={playRandom=noop}
DyomCameras={stop=noop}
dofile("options.lua")
dofile("server_library.lua")
dofile("server_retry.lua")
dofile("server.lua")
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
dofile("server_legacy.lua")
DyomLegacy.playRandom=noop
DyomPedSync={readyToBoard=function() return true end}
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
warpPedIntoVehicle(partner,target,0)
timers[150]()
assert(target[1]==owner and target[3]==partner and not target[0] and not target[2])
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
assert(target[3]==owner and target[1]==partner and not target[0] and not other[3])
s.legacyPending={{ped=chauffeur,veh=1,seat=0,deadline=30000}}
DyomLegacy.objective.legacySeat(s,{seatAction=1,seat=0},owner)
assert(target[1]==owner and target[3]==partner and not target[0])
timers[250]()
assert(target[0]==chauffeur)
DyomLegacy.objective.legacySeat(s,{seatAction=1,seat=0},owner)
assert(target[0]==chauffeur and target[1]==owner)
-- Solo play, all passenger seats taken. Do not steal the approaching driver's seat.
local single={name="Solo legacy"}
local full={}
s=start(single,legacy,{full})
for i=1,3 do warpPedIntoVehicle({},full,i) end
local npcDriver={}
s.legacyPending={{ped=npcDriver,veh=1,seat=0,deadline=30000}}
timers[150]()
assert(s.idx==2 and not single.car and not full[0])
timers[250]()
assert(full[0]==npcDriver and routed==full)
print("Legacy Telecar, nearest-car seating, NPC reservations and route start passed.")

-- Wait for the correct participants in this run, even on stale, duplicate or
-- out-of-order acknowledgements.
local leader,guest={name="Leader"},{name="Guest"}
local sent,models={},{}
function DyomPackages.sendRunAssets(s,p,wait) assert(wait); sent[p]=s.dim end
function setElementData(p,key,value) if key=="dyom:missionModel" then models[p]=value end end
local test=mission()
test.player.customModel="guard"
DyomCore.start(leader,test,false,{guest},false,nil,nil,{used={{}}})
local session=DyomCore.running[leader]
assert(sent[leader]==session.dim and sent[guest]==session.dim and not leader.dim and not guest.dim)
local ack=events["dyom:runAssetsReady"]
source,client=resourceRoot,leader
ack(session.dim+1)
assert(session.pendingAssets[leader])
ack(session.dim)
ack(session.dim)
timers[250]()
assert(not leader.dim and session.pendingAssets[guest])
client=guest
ack(session.dim)
timers[250]()
assert(leader.dim==session.dim and guest.dim==session.dim and not session.pendingAssets)
assert(models[leader][2]=="guard" and models[guest][2]=="guard")
print("Co-op package readiness and shared player model passed.")
