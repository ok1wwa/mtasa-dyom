-- Exercise the actual 350 ms follower poll with three Legacy allies.
local events,_,timers=dofile("tests/support/coop_server.lua")
dofile("vehicles/vehicle_doors.lua")
function setPedAnimation() return true end
dofile("server/server_ped_sync.lua")
dofile("server/server_vehicle_exit.lua")
local host,car,now={},{},1000
local s={dim=0,assignedCars={},player=host,followBoard={},followPassengers={},actorActions={},peds={},m={peds={}}}
DyomCore.running[host]=s
function getTickCount() return now end
function getElementData(e,k) return e[k] end
function setElementData(e,k,v) e[k]=v end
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
car.speed=0.1
poll()
assert(not seats[2]["dyom:anim"])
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
