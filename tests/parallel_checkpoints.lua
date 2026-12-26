-- Integrate the server's objective timer, marker tracking and co-op membership.
local status
function triggerClientEvent(_,event,_,rows)
    if event=="dyom:parallelStatus" then status=rows end
end
local events,commands,timers=dofile("tests/support/coop_server.lua")
local D=DyomOptions
local markers={}
function createMarker(x,y,z,kind,size)
    local marker={x=x,kind="marker",size=size}
    markers[#markers+1]=marker
    return marker
end
function createBlip(x) return {kind="blip",x=x} end
function setElementVisibleTo(e,p) e.guest=p end
function getElementType(e) return e.kind or "player" end
function setElementInterior(e,int) e.int=int end
function setElementDimension(e,dim) e.dim=dim end
function getElementInterior(e) return e.int or 0 end
function getElementPosition(e) return e.x or 0,0,0 end
function getDistanceBetweenPoints2D(x,y,a,b) return math.abs(x-a) end
function destroyElement(e) assert(not e.gone); e.gone=true end
function isElement(e) return type(e)=="table" and not e.gone end
local o={type="parallel"}
assert(D.apply(D.objective("parallel"),{taskA="Checkpoint",taskB="Checkpoint",xA=10,xB=10},o))
local m={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapon=0,weapons=""},
    vehicles={},peds={},pickups={},objectives={o,{type="countdown",timeLimit=0,seconds=10}}}
assert(not D.checkMission(m))
o.xB,o.interiorB,o.refB=25,3,1
assert(D.checkMission(m))
local host,guest={name="Host"},{name="Guest"}
source,client=resourceRoot,host
events["dyom:invite"](DyomCore.RANDOM_KEY,guest)
commands.dyomjoin(guest)
DyomCore.startForLobby(host,m,false)
local s=DyomCore.running[host]
timers[1200]()
assert(#markers==2 and markers[2].guest==guest and markers[2].int==3 and markers[1].dim==s.dim)
guest.x=25
timers[150]()
assert(not markers[2].gone)
guest.int=3
timers[150]()
assert(markers[2].gone and not markers[1].gone and status[2]=="[Done]  Checkpoint B" and s.idx==1)
host.car={dim=s.dim,x=10}
timers[150]()
assert(markers[1].gone and s.idx==2)
print("Parallel checkpoints, duplicate detection, interiors, co-op and vehicle arrival passed.")

-- One location and one vehicle. Neither task may finish the stage on its own.
function createBlipAttachedTo(e) return createBlip(e.x) end
function attachElements() end
local solo={name="Solo"}
local mixed={type="parallel"}
assert(D.apply(D.objective("parallel"),{taskA="Enter vehicle",taskB="Checkpoint",xB=70},mixed))
m.objectives={mixed,m.objectives[2]}
DyomCore.startForLobby(solo,m,false)
s=DyomCore.running[solo]
local car={dim=s.dim,x=20}
s.vehs[1]=car
timers[1200]()
solo.car,solo.seat,car[1]=car,1,solo
timers[150]()
assert(not status[1]:find("Done"))
source=car
events.onVehicleEnter(solo,1)
timers[150]()
assert(s.idx==1 and status[1]:find("Done") and not status[2]:find("Done"))
removePedFromVehicle(solo)
solo.x=70
timers[150]()
assert(s.idx==2)
print("Checkpoint combined with vehicle entry passed.")

-- Legacy accepts confirmed passenger entry. Native missions still require the driver.
function getVehicleController(vehicle) return vehicle[0] end
function getElementData() return false end
function getMarkerType() return "arrow" end
for _,legacy in ipairs({false,true}) do
    local player={name=legacy and "Legacy" or "Native"}
    m.legacy=legacy
    m.objectives={{type="enter",target=1,timeLimit=0,stay=true,driveby=true},
        {type="deliver",target=1,timeLimit=0,marker="invisible",x=20,y=0,z=0,size=3,interior=0},
        {type="countdown",timeLimit=0,seconds=10}}
    DyomCore.startForLobby(player,m,false)
    s=DyomCore.running[player]
    local target={dim=s.dim,x=20}
    s.vehs[1]=target
    timers[1200]()
    source=target
    warpPedIntoVehicle(player,target,1)
    events.onVehicleEnter(player,1)
    timers[150]()
    if legacy then
        assert(s.idx==2,"Legacy passenger did not complete entry")
        removePedFromVehicle(player)
        DyomCore.start(player,m,false)
        s=DyomCore.running[player]
        target={dim=s.dim,x=20}
        s.vehs[1]=target
        timers[1200]()
        source=target
    else
        assert(s.idx==1,"passenger counted as driver")
    end
    if player.car then removePedFromVehicle(player) end
    for attempt=1,2 do
        -- MTA already reports the controller and seat while opening the door.
        player.car,player.seat,target[0]=target,0,player
        events.onVehicleStartEnter(player,0)
        timers[150]()
        assert(s.idx==1 and not player.driveby and not s.vehicleRules)
        if attempt==1 then
            player.car,player.seat,target[0]=nil,nil,nil
            timers[150]()
            assert(s.idx==1,"cancelled entry advanced the mission")
        end
    end
    events.onVehicleEnter(player,0)
    timers[150]()
    assert(s.idx==2 and player.driveby and s.vehicleRules[player].stay)
    timers[150]()
    assert(s.idx==3,"confirmed driver lost across objectives")
end
print("Native and Legacy driver entry, cancellation and vehicle rules passed.")
