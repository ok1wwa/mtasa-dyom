-- Lua 5.1. Host authority, independent targets, visibility and delayed boarding.
local now,timers,events=10000,{},{}
local host,guest={x=35},{x=1}
local enemy={x=0,kind="ped",["dyom:group"]="enemy"}
local cop={x=0,kind="ped",["dyom:police"]={}}
local friend={x=0,kind="ped",["dyom:group"]="friend"}
local walker={x=0,kind="ped",["dyom:traffic"]={kind="ped"}}
local taxi={x=0,kind="vehicle",["dyom:traffic"]=true}
local driver={x=0,kind="ped",["dyom:traffic"]={kind="driver"},car=taxi}
taxi.driver=driver
local mission={player=host,members={guest},dim=5}
root,resourceRoot={},{}
DyomCore={running={[host]=mission}}
DyomOptions={enemy=function(g) return g=="enemy" end}
function getTickCount() return now end
function addEvent() end
function addEventHandler(name,_,fn) events[name]=fn end
function setTimer(fn,ms) timers[ms]=fn end
function isElement(e) return type(e)=="table" end
function getElementsByType() return {enemy,cop,friend,walker,driver} end
function getPedOccupiedVehicle(e) return e.car end
function getVehicleController(v) return v.driver end
function getVehicleOccupant(v,seat) if seat == 0 then return v.driver end end
local relayed
function triggerClientEvent(_,name,_,owner,tick,list) relayed={name=name,list=list} end
function getElementType(e) return e.kind or "player" end
function getElementDimension() return 5 end
function getElementInterior(e) return e.int or 0 end
function getElementAlpha() return 255 end
function getElementPosition(e) return e.x,0,0 end
function getDistanceBetweenPoints3D(x,_,_,a) return math.abs(x-a) end
function getElementData(e,k) return e[k] or false end
function setElementData(e,k,v) e[k]=v end
function removeElementData(e,k) e[k]=nil end
function getElementSyncer(e) return e.owner end
function setElementSyncer(e,p,persistent) e.owner,e.persistent=p,persistent end
function isPedDead() return false end
isPedInVehicle,isElementAttached=isPedDead,isPedDead
function isElementFrozen(e) return e.frozen end
function setElementFrozen(e,v) e.frozen=v end
function setPedAnimation() return true end
function getVehicleType() return "Automobile" end
function getElementRotation() return 0,0,0 end
function setElementRotation() end
function getVehicleDoorState() return 0 end
function getVehicleDoorOpenRatio() return 0 end
function setVehicleDoorOpenRatio(car,door,ratio) car[door]=ratio end
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_ped_sync.lua")
DyomPedSync.initial(enemy,mission)
assert(enemy.owner==host)
DyomPedSync.addThreat(enemy,guest,100)
DyomPedSync.addThreat(cop,guest,100)
enemy.owner=guest
timers[500]()
assert(enemy.owner==host and cop.owner==host and friend.owner==host)
assert(enemy["dyom:target"]==guest and cop["dyom:target"]==host)
host["dyom:incapacitated"]=true
timers[500]()
assert(cop["dyom:target"]==guest and cop.owner==host)
host["dyom:incapacitated"]=nil
host.x=160
timers[500]()
assert(enemy.frozen and enemy.owner==host)
host.x=40
timers[500]()
assert(not enemy.frozen and cop["dyom:target"]==host)
function getElementVelocity(e) return e.vx or 0,0,0 end
function isVehicleBlown() return false end
local car={x=0}
assert(not DyomPedSync.readyToBoard(friend,car,1))
assert(car[3]>0 and friend["dyom:anim"].a=="CAR_open_RHS")
now=now+650
assert(car[3]>0 and not DyomPedSync.readyToBoard(friend,car,1))
assert(friend["dyom:anim"].a=="CAR_getin_RHS")
now=now+849
assert(not DyomPedSync.readyToBoard(friend,car,1))
now=now+1
assert(DyomPedSync.readyToBoard(friend,car,1) and friend["dyom:anim"].f)
function warpPedIntoVehicle(p,v,seat) p.car=v; return true end
assert(DyomPedSync.boardActor(friend,car,1))
assert(friend["dyom:anim"].a=="CAR_closedoor_RHS" and car[3]>0)
timers[180]()
assert(car[3]==0)
timers[550]()
friend.car=nil
assert(not DyomPedSync.readyToBoard(friend,car,0))
setPedAnimation(friend,"ped","wave")
now=now+550
assert(not DyomPedSync.readyToBoard(friend,car,0))
timers[3000]()
assert(friend["dyom:anim"].a=="wave")
-- the car moves off while the actor climbs in: the entry goes on, and the actor is put in the seat at its end
-- (instead of being left in the sitting pose on the road)
local van={x=0}
friend.car=nil
assert(not DyomPedSync.readyToBoard(friend,van,1) and friend["dyom:anim"].a=="CAR_open_RHS")
now=now+500
assert(not DyomPedSync.readyToBoard(friend,van,1) and friend["dyom:anim"].a=="CAR_getin_RHS")
van.vx,van.x=0.4,6
assert(DyomPedSync.atDoor(friend,van,1),"an actor climbing in is not stopped by the car moving")
now=now+849
assert(not DyomPedSync.readyToBoard(friend,van,1))
now=now+1
assert(DyomPedSync.atDoor(friend,van,1) and DyomPedSync.readyToBoard(friend,van,1),"the entry has played out")
assert(DyomPedSync.boardActor(friend,van,1) and friend.car==van,"into the seat of the moving car")
for _,ms in ipairs({180,550}) do if timers[ms] then timers[ms]() end end
-- it drives off while the door is still opening: no climbing in on the road, straight into the seat
local cab={x=0}
friend.car=nil
assert(not DyomPedSync.readyToBoard(friend,cab,1) and friend["dyom:anim"].a=="CAR_open_RHS")
cab.vx,cab.x=0.3,5
assert(DyomPedSync.atDoor(friend,cab,1))
now=now+500
assert(DyomPedSync.readyToBoard(friend,cab,1) and friend["dyom:anim"].a=="CAR_open_RHS","no CAR_getin on the road")
assert(DyomPedSync.boardActor(friend,cab,1) and friend.car==cab)
for _,ms in ipairs({180,550}) do if timers[ms] then timers[ms]() end end
-- a car that drives off before the actor has begun: it is not boarded
local bus={x=0,vx=0.5}
function getElementMatrix() end
friend.car=nil
assert(not DyomPedSync.atDoor(friend,bus,1),"nothing started yet: the moving car is not boarded")
print("An actor that has begun to get in ends up in the seat, also when the car moves off.")
-- traffic: the host runs pedestrians, drivers and their cars; nobody else keeps an actor (onElementStartSync)
walker.owner,driver.owner,taxi.owner=guest,guest,guest
enemy.owner=host
timers[500]()
assert(walker.owner==host and driver.owner==host)
source=enemy; enemy.owner=guest; events.onElementStartSync(guest)
assert(enemy.owner==host)
source=taxi; taxi.owner=guest; events.onElementStartSync(guest)
assert(taxi.owner==host)
local mine={kind="vehicle",driver=guest}
source=mine; mine.owner=guest; events.onElementStartSync(guest)
assert(mine.owner==guest,"a car a player drives stays with that player")
-- the owner's actor positions go to the partners, a far-off one is dropped
client,source=host,resourceRoot
enemy.owner,walker.owner=host,host
events["dyom:pedActs"](1,{enemy,{1,0,0,0,0,false,false,false,0,0,2,0,0,90},walker,{1,0,0,0,0,false,false,false,0,0,80,0,0,0}})
assert(relayed and relayed.name=="dyom:pedActs" and #relayed.list==4)
assert(relayed.list[2][11]==2 and relayed.list[4][11]==nil)
-- a mission car the host's game kept (an actor drove it): a partner at the wheel gets it, and it is no longer kept
local missionCar={kind="vehicle",owner=host,persistent=true}
source=missionCar
events.onVehicleEnter(guest,0)
assert(missionCar.owner==guest and missionCar.persistent==false)
missionCar.owner,missionCar.persistent=host,true
events.onVehicleEnter(guest,1)
assert(missionCar.owner==host,"a passenger does not take the car")
-- and the host's claim on new syncs leaves a car with a player at the wheel alone
missionCar.driver=guest; missionCar.owner=guest
source=missionCar
events.onElementStartSync(guest)
assert(missionCar.owner==guest)
-- a cone-of-vision enemy that has not noticed anyone is not handed a close player as its target (through a wall or
-- behind it); once it has noticed someone (the server's "alerted"), closeness counts again
do
    local watcher={x=0,kind="ped",["dyom:group"]="enemy",["dyom:ai"]={sightMode="cone",attackRadius=40}}
    guest.x,host.x=5,200
    mission.alerted={}
    getElementsByType=function() return {watcher} end
    for _=1,4 do timers[500]() end
    assert(not watcher["dyom:target"],"unaware: a player close by is not its target")
    mission.alerted[watcher]=true
    for _=1,4 do timers[500]() end
    assert(watcher["dyom:target"]==guest,"alerted: the close player is")
end
print("Host ownership, guest threat, police priority, wake and car boarding passed.")

-- A full lobby still has exactly one authority for all 30 combatants.
host.x,guest.x=0,4
mission.members={guest,{x=8},{x=12}}
local squad={}
for i=1,30 do squad[i]={kind="ped",x=i%12,owner=guest,["dyom:group"]="enemy"} end
getElementsByType=function() return squad end
for _=1,3 do now=now+500; timers[500]() end
local counts={}
for _,p in ipairs(squad) do
    assert(p.owner==host and p.persistent)
    local target=assert(p["dyom:target"])
    counts[target]=(counts[target] or 0)+1
end
for _,player in ipairs({host,guest,mission.members[2],mission.members[3]}) do
    assert(counts[player]>=7 and counts[player]<=8)
end
table.remove(mission.members,1)
timers[500]()
for _,p in ipairs(squad) do assert(p.owner==host) end
print("30 actors, four players, balanced assignments and guest disconnect passed.")

-- A partner that used to own a ped cannot queue delayed sightings or
-- handovers. Out of proximity range, only the host's reports create a target.
local scout={x=35,kind="ped",owner=host,["dyom:group"]="enemy",["dyom:ai"]={attackRadius=40}}
getElementsByType=function() return {scout} end
client,source=guest,resourceRoot
events["dyom:pedSaw"]({scout,host})
events["dyom:pedHandover"](scout,host)
timers[500]()
assert(not scout["dyom:target"])
client=host
events["dyom:pedSaw"]({scout,host})
timers[500]()
assert(scout["dyom:target"]==host)
print("Late sightings and handovers from a non-owner are ignored.")
