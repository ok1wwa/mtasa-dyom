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
solo.car=car
timers[150]()
assert(s.idx==1 and status[1]:find("Done") and not status[2]:find("Done"))
solo.car,solo.x=nil,70
timers[150]()
assert(s.idx==2)
print("Checkpoint combined with vehicle entry passed.")
