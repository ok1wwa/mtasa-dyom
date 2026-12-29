-- Exercise the actual 350 ms follower poll with three Legacy allies.
local events,_,timers=dofile("tests/support/coop_server.lua")
dofile("vehicles/vehicle_doors.lua")
function setPedAnimation() return true end
dofile("server/server_ped_sync.lua")
dofile("server/server_vehicle_exit.lua")
local host,car,now={},{},1000
local s={dim=0,enteredVehicles={},assignedCars={},player=host,followBoard={},followPassengers={},actorActions={},peds={},m={peds={}}}
DyomCore.running[host]=s
function getTickCount() return now end
function getElementData(e,k) return e[k] end
function setElementData(e,k,v) e[k]=v; return true end
function removeElementData(e,k) e[k]=nil end
function getElementPosition(e) return e.x or 0,e.y or 0,0 end
function setElementPosition(e,x,y) e.x,e.y=x,y end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
function getElementMatrix() return {{1,0,0},{0,1,0},{0,0,1},{0,0,0}} end
function getElementVelocity() return car.speed or 0,0,0 end
function getVehicleType() return "Automobile" end
local states={[3]=3}
function getVehicleDoorState(_,door) return states[door] or 0 end
function setVehicleDoorState(_,door,v) states[door]=v end
local ratios={[3]=1}
function getVehicleDoorOpenRatio(_,door) return ratios[door] or 0 end
function setVehicleDoorOpenRatio(_,door,value) ratios[door]=value end
function getElementSyncer() return host end
function triggerClientEvent() end
for i=1,3 do
    s.peds[i]={x=-1.55,y=0.25}
    s.m.peds[i]={group="friend",behaviour="ALLY_FOLLOW"}
end
local poll=assert(timers[350])
warpPedIntoVehicle(host,car,0)
poll()
local seats={}
for _,ped in ipairs(s.peds) do
    local seat=ped["dyom:followBoard"].seat
    assert(not seats[seat] and not ped["dyom:anim"])
    seats[seat]=ped
    ped.x,ped.y=DyomDoors.offset(seat,"Automobile")
end
local m=getElementMatrix()
local x,y=DyomDoors.approach(m,1,-1.55,0.25,-2.5,2.5,1)
assert(x<0 and y>2.5)
x,y=DyomDoors.approach(m,1,x,y,-2.5,2.5,1)
assert(x>0 and y>2.5)
x,y=DyomDoors.approach(m,1,x,y,-2.5,2.5,1)
assert(x==seats[1].x and y==seats[1].y)
poll()
assert(seats[1]["dyom:anim"].a=="CAR_getin_RHS") -- already open
assert(seats[2]["dyom:anim"].a=="CAR_open_LHS")
assert(seats[3]["dyom:anim"].a=="CAR_open_RHS")
-- the car rolls while the doors open: the entries that have begun go on (they are not dropped on the road)
car.speed=0.1
poll()
assert(seats[2]["dyom:anim"].a=="CAR_open_LHS","an entry that has begun goes on")
car.speed=0
poll()
local guest={}
warpPedIntoVehicle(guest,car,1)
now=now+350
poll()
assert(seats[2]["dyom:anim"].a=="CAR_open_LHS")
now=now+350
poll()
assert(seats[2]["dyom:anim"].a=="CAR_getin_LHS" and not car[2])
-- Only the active entry may cross the sill, on its own side.
seats[2].x=-0.48
assert(DyomPedSync.atDoor(seats[2],car,2))
assert(not DyomPedSync.atDoor({x=-0.48,y=seats[2].y},car,2))
now=now+700
poll()
assert(not car[2] and not car[3])
now=now+350
poll()
assert(car[1]==guest and not seats[1]["dyom:followBoard"] and not seats[1]["dyom:anim"])
assert(car[2]==seats[2] and car[3]==seats[3])
removePedFromVehicle(guest)
poll()
now=now+700
poll()
now=now+1050
poll()
assert(car[1]==seats[1] and seats[1]["dyom:anim"].a=="CAR_closedoor_RHS")
timers[180]()
timers[300]()
assert(ratios[3]==0 and states[3]==2)
-- The timer fixture retains only the last close callback per duration.
ratios[4],ratios[5]=0,0
local delayed={}
local originalTimer=setTimer
function setTimer(fn,ms,...)
    if ms==400 then delayed[#delayed+1]=fn end
    return originalTimer(fn,ms,...)
end
local function finishOpening()
    for _,fn in ipairs(delayed) do fn() end
    delayed={}
end
removePedFromVehicle(host)
poll()
client=host
warpPedIntoVehicle(host,car,0)
finishOpening()
events["dyom:doorSpot"](seats[1],1.55,0.25,0,0)
assert(car[1]==seats[1] and seats[1]["dyom:anim"].a=="CAR_closedoor_RHS")
timers[180]()
timers[300]()
assert(ratios[3]==0 and states[3]==2)
removePedFromVehicle(host)
poll()
assert(#delayed==3)
for seat,ped in ipairs(seats) do
    assert(ped.car==car and ratios[seat+2]>0)
end
finishOpening()
setTimer=originalTimer
for seat,ped in ipairs(seats) do
    local dx,dy=DyomDoors.offset(seat,"Automobile")
    events["dyom:doorSpot"](ped,dx,dy,0,0)
    assert(not ped.car and ped.x==dx and ped.y==dy)
    assert(ped["dyom:anim"].a==(seat==2 and "CAR_getout_LHS" or "CAR_getout_RHS"))
    assert(math.abs(dx+ped["dyom:anim"].exitOffset[1]-(seat==2 and -0.48 or 0.48))<0.001)
    timers[850]()
    assert(ped["dyom:anim"].a==(seat==2 and "CAR_close_LHS" or "CAR_close_RHS"))
    assert(ped["dyom:anim"].exitOffset[1]==0)
    assert(DyomPedSync.isExiting(ped) and ratios[seat+2]>0)
    timers[180]()
    assert(ratios[seat+2]==0)
    timers[550]()
    assert(not DyomPedSync.isExiting(ped))
end
print("Follower vehicle seats, approach, interruption and exit passed.")

-- Legacy's scripted "enter car" takes priority over auto-follow, including
-- when the target moves away from its original parking spot.
dofile("server/server_legacy.lua")
local actor=seats[1]
s.legacy,s.vehs,s.legacyPending=true,{car},{{ped=actor,veh=1,seat=2,deadline=now+12000}}
s.peds={actor,seats[2],seats[3]}
warpPedIntoVehicle(host,car,0)
actor.x,actor.y=0,2.4
poll()
assert(not actor["dyom:followBoard"] and seats[2]["dyom:followBoard"].seat~=2)
timers[250]()
assert(actor["dyom:board"].seat==2 and actor["dyom:board"].vehicle==car and not actor.car)
car.x=6
function getElementMatrix() return {{0,1,0},{-1,0,0},{0,0,1},{car.x,0,0}} end
actor.x,actor.y=6.7,-1.55
timers[250]()
assert(actor["dyom:anim"].a=="CAR_open_LHS" and not actor.car)
now=now+500
timers[250]()
assert(actor["dyom:anim"].a=="CAR_getin_LHS" and not actor.car)
now=now+750
timers[250]()
assert(not actor.car)
now=now+250
timers[250]()
assert(actor.car==car and actor.seat==2 and not actor["dyom:board"] and actor["dyom:anim"].a=="CAR_closedoor_LHS")
print("Legacy dynamic door and reserved seat passed.")

-- Both enemy gangs approach on foot. Only Sit in Car spawns seated.
dofile("legacy/legacy_data.lua")
dofile("vehicles/vehicle_colors.lua")
local function enemy(gang,anim,seat)
    return {gang=gang,anim=anim,distInt=seat,spawnWith=0,hideWith=99,props=0,mustLive=0,
        x=0,y=0,z=0,a=0,interior=0,model=7,health=100,weapon=0,ammo=0,accuracy=50}
end
local imported,_,info=DyomLegacy.translate({
    name="Boarding",intro={},weather=0,timeOfDay=12,timeLimit=0,properties=0,minWanted=0,maxWanted=0,
    player=enemy(4,0,0),objectives={},pickups={},objects={},points={},
    actors={enemy(24,-4,-4),enemy(26,-4,1),enemy(24,-6,2)},
    cars={{model=411,x=0,y=0,z=0,a=0,interior=0,spawnWith=0,hideWith=99,props=0,
        health=1000,color1=1,color2=2,mustLive=0}}
},"Boarding")
assert(imported.peds[1].combatStyle=="balanced" and info.damageScale==0.25)
assert(imported.peds[1].vehicle==0 and info.enter[1].seat==0 and info.chase[1].native)
assert(imported.peds[2].vehicle==0 and info.enter[2].seat==1)
assert(imported.peds[3].vehicle==1 and imported.peds[3].seat==2 and not info.enter[3])
local convoy,_,tow=DyomLegacy.translate({
    name="Convoy",intro={},weather=0,timeOfDay=12,timeLimit=0,properties=0,minWanted=0,maxWanted=0,
    player=enemy(4,0,0),objectives={},pickups={},objects={},points={},actors={enemy(24,-6,-5)},
    cars={{model=515,x=0,y=0,z=0,a=0,interior=0,spawnWith=0,hideWith=99,props=0,health=1000,color1=1,color2=2,mustLive=0},
          {model=584,x=0,y=-9,z=0,a=0,interior=0,spawnWith=0,hideWith=99,props=0,health=1000,color1=1,color2=2,mustLive=0}}
},"Convoy")
local driver={}
assert(tow.tow[2]==1 and tow.chase[1].native)
assert(DyomOptions.apply(DyomOptions.peds,convoy.peds[1],driver))
assert(driver.driveMode=="follow player" and driver.followDistance==2)
function getElementMatrix() return {{1,0,0},{0,1,0},{0,0,1},{0,0,0}} end
function setElementSyncer() end
function setVehicleEngineState(v,on) v.engine=on end
function getElementType(e) return e.kind or "player" end
local function atSeat(seat)
    local x,y=DyomDoors.offset(seat,"Automobile")
    return {kind="ped",x=x,y=y}
end
local function checkEntry(tick,vehicle,ped,seat,side)
    tick()
    assert(ped["dyom:anim"].a=="CAR_open_"..side and not ped.car)
    now=now+500
    tick()
    assert(ped["dyom:anim"].a=="CAR_getin_"..side and not ped.car)
    now=now+1000
    tick()
    assert(vehicle[seat]==ped and ped["dyom:anim"].a=="CAR_closedoor_"..side)
end
local driver,passenger=atSeat(0),atSeat(1)
car,ratios,states={},{},{}
s.vehs,s.peds,s.m={car},{driver,passenger},imported
imported.legacyInfo=info
DyomLegacy.stageBuilt(s,0)
assert(not car.engine and #s.legacyPending==2)
passenger.x=12
checkEntry(timers[250],car,driver,0,"LHS")
assert(car["dyom:boarding"] and not car.engine and not passenger.car)
passenger.x,passenger.y=DyomDoors.offset(1,"Automobile")
checkEntry(timers[250],car,passenger,1,"RHS")
assert(not car["dyom:boarding"])
assert(car.engine and car[1]==passenger and passenger["dyom:anim"].a=="CAR_closedoor_RHS")

-- A seated driver waits too. An invalid passenger releases only that car.
function setElementVelocity(v,x,y,z) v.stopped=x==0 and y==0 end
local parked,other={},{}
local seated,late=atSeat(0),atSeat(1)
warpPedIntoVehicle(seated,parked,0)
s.vehs,s.peds={parked,other},{seated,late}
imported.peds[1].vehicle=1
info.enter[1]=nil
DyomLegacy.stageBuilt(s,0)
assert(parked.stopped and parked["dyom:boarding"] and not parked.engine and not other["dyom:boarding"])
local alive=isPedDead
function isPedDead(p) return p==late or alive(p) end
timers[250]()
assert(parked.engine and not parked["dyom:boarding"])
isPedDead=alive

-- Standard actor Enter vehicle uses the same clips with the default approach.
local board={type="board"}
assert(DyomOptions.apply(DyomOptions.objective("board"),{target=1,vehicle=1,seat=1},board))
assert(board.entrySpeed=="walk")
local owner={name="Editor"}
local mission={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapon=0,weapons=""},
    vehicles={},peds={},pickups={},objectives={{type="board",target=2,vehicle=1,seat=0,entrySpeed="run",timeLimit=0},board,{type="countdown",timeLimit=0,seconds=10}}}
DyomCore.start(owner,mission,false,{})
local run=DyomCore.running[owner]
car,ratios,states={},{},{}
local npc=atSeat(1)
npc["dyom:group"]="enemy1"
local pilot=atSeat(0)
run.vehs,run.peds={car},{npc,pilot}
timers[1200]()
assert(car["dyom:boarding"])
checkEntry(timers[150],car,pilot,0,"LHS")
assert(run.idx==2 and car["dyom:boarding"] and npc["dyom:board"].speed=="walk")
checkEntry(timers[150],car,npc,1,"RHS")
assert(run.idx==3 and not car["dyom:boarding"])
print("Enemy boarding in Legacy and standard missions passed.")

-- A background driver keeps the seat even when Drive route starts immediately.
assert(board.waitForBoarding==true)
local async={type="board"}
assert(DyomOptions.apply(DyomOptions.objective("board"),
    {target=1,vehicle=1,seat=0,entrySpeed="sprint",waitForBoarding=false},async))
assert(async.waitForBoarding==false)
mission.objectives[4]=async
mission.objectives[5]={type="vehicleRoute",target=1,routeAction="drive",drivePath="10,0,0;20,0,0",routeSpeed=30,timeLimit=0}
mission.objectives[6]={type="countdown",timeLimit=0,seconds=10}
car,ratios,states={},{},{}
local runner=atSeat(0)
run.vehs,run.peds={car},{runner}
DyomCore.advance(owner)
assert(run.idx==5 and not car[0] and runner["dyom:board"].speed=="sprint")
assert(car["dyom:boarding"] and not run.vehicleRoutes[car])
timers[150]()
assert(run.idx==6)
checkEntry(poll,car,runner,0,"LHS")
assert(run.idx==6 and not runner["dyom:board"] and not car["dyom:boarding"])
assert(run.vehicleRoutes[car] and not run.routeDrivers[car])
print("Background boarding and deferred route driver passed.")

-- Waiting starts before the background driver boards, and ends only at the finish.
local drive={type="vehicleRoute"}
assert(DyomOptions.apply(DyomOptions.objective("vehicleRoute"),mission.objectives[5],drive))
assert(drive.waitForRoute==false)
drive.waitForRoute=true
mission.objectives[7],mission.objectives[8]=async,drive
mission.objectives[9]={type="vehicleRoute",routeAction="drive",target=1,routeLoop=true,
    waitForRoute=true,drivePath=drive.drivePath,routeSpeed=30,timeLimit=0}
mission.objectives[10]={type="vehicleRoute",routeAction="stop",target=1,waitForRoute=true,timeLimit=0}
mission.objectives[11]={type="countdown",timeLimit=0,seconds=10}
car,ratios,states={},{},{}
runner=atSeat(0)
run.vehs,run.peds={car},{runner}
DyomCore.advance(owner)
local wait=timers[150]
wait()
assert(run.idx==8 and not run.vehicleRoutes[car])
checkEntry(poll,car,runner,0,"LHS")
wait()
assert(run.idx==8 and run.vehicleRoutes[car])
client,source=owner,resourceRoot
events["dyom:robotFinished"](car,run.vehicleRoutes[car].startedAt)
wait()
assert(run.idx==8)
car.x=20
timers[100]()
wait()
assert(run.idx==9 and run.vehicleRoutes[car].reportLap)
local lap=timers[150]
events["dyom:robotFinished"](car,now-1)
lap()
assert(run.idx==9)
events["dyom:robotFinished"](car,run.vehicleRoutes[car].startedAt)
lap()
assert(run.idx==10 and not run.vehicleRoutes[car])
timers[150]()
assert(run.idx==11)
print("Drive route wait, first lap and explicit stop passed.")

-- Replay the same recording once and then loop it at a different speed.
dofile("modules/carrec.lua")
dofile("server/server_carrec.lua")
local encoded="cr1|0,10,20,30,0,0,90,0,0,0,0,0;1000,11,20,30,0,0,90,0,0,0,0,0"
for i=12,13 do
    mission.objectives[i]={type="vehicleRoute",routeAction="drive",target=1,routeLoop=i==13,
        waitForRoute=true,drivePath=DyomCarrec.summaryWaypoints(encoded),routeRec=encoded,
        routeScale=i==12 and 100 or 200,routeSpeed=30,timeLimit=0}
end
mission.objectives[14]={type="countdown",timeLimit=0,seconds=10}
car.kind="vehicle"
local setData=setElementData
function setElementData(e,key,value,...)
    local result=setData(e,key,value,...)
    if key=="dyom:vehiclePath" then
        source=e
        events.onElementDataChange(key,nil,value)
    end
    return result
end
DyomCore.advance(owner)
now=now+999
timers[150]()
assert(run.idx==12)
now=now+1
timers[250]()
timers[150]()
assert(run.idx==13)
now=now+499
timers[150]()
assert(run.idx==13)
now=now+1
timers[150]()
assert(run.idx==14 and run.vehicleRoutes[car] and car[0]==runner)
print("Recorded Drive route waits for the full recording or one scaled lap.")
