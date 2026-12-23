-- Lua 5.1. Run real server stages, actor death and collection with mock MTA elements.
local events,_,timers=dofile("tests/support/coop_server.lua")
local D=DyomOptions
local function noop() end
DyomPedSync={initial=noop}
DyomObjects.captureRunState=function() return {} end
triggerClientEvent,attachElements,setElementModel,setPedAnimation=noop,noop,noop,noop
function isElement(e) return type(e)=="table" and not e.removed end
function destroyElement(e) e.removed=true end
function getElementType(e) return e.kind or "player" end
function getElementPosition(e) return e.x or 0,e.y or 0,e.z or 0 end
function getElementInterior(e) return e.int or 0 end
function setElementInterior(e,int) e.int=int end
function setElementDimension(e,dim) e.dim=dim end
function getElementData(e,key) return e[key] end
function setElementData(e,key,value) e[key]=value end
function setElementVisibleTo(e,p,v) e[p]=v end
function isPedDead(e) return e.dead end
function killPed(e) e.dead=true; events.onPedWasted() end
function createPed() return {kind="ped"} end
function createMarker() return {kind="marker"} end
function createBlip() return {kind="blip"} end
createBlipAttachedTo=createBlip
function createColSphere(x,y,z) return {kind="colshape",x=x,y=y,z=z} end
function createPickup(x,y,z,kind,model)
    assert(kind==3 and model==1210)
    return {kind="pickup",x=x,y=y,z=z}
end
function getElementColShape() return {} end
function isElementAttached() return false end

local actor,pk={},{}
assert(D.apply(D.peds,{dropPickup=1,model=7},actor))
assert(D.apply(D.pickups,{model=1210,arrow=true},pk))
local collect={type="collectSet",pickups="1",timeLimit=0}
local last={type="countdown",timeLimit=0,seconds=10}
local m={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapon=0,weapons=""},
    peds={actor},pickups={pk},vehicles={},objectives={collect,last}}
assert(D.checkMission(m))
actor.dropPickup=2
assert(not D.checkMission(m))
actor.dropPickup=1
m.peds[2]=actor
assert(not D.checkMission(m))
m.peds[2]=nil
actor.survive=1
assert(not D.checkMission(m))
actor.survive=0
local function start(host,guest)
    DyomCore.start(host,m,false,guest and {guest})
    local s=DyomCore.running[host]
    assert(not s.pickups[1] and not s.marks.pickups[1])
    timers[1200]()
    assert(not s.pickups[1] and not s.marks.pickups[1])
    local ped=s.peds[1]
    local ai=assert(ped["dyom:ai"])
    assert(ai.combatMode==(m.combatMode or "Enhanced") and ai.meleeLimit==(m.meleeLimit or 0))
    assert(ai.combatStyle==actor.combatStyle and ai.health==actor.health)
    ped.x,ped.y,ped.z,ped.int=10,20,30,4
    killPed(ped)
    return s
end
local function check(s)
    local item=s.pickups[1]
    assert(item.x==10 and item.y==20 and item.z==30 and item.int==4 and item.dim==s.dim)
    assert(pk.x~=10 and isElement(s.marks.pickups[1]))
    assert(#s.pickupPointers[item]==2)
    return item
end
for _,coop in ipairs({false,true}) do
    local host,guest={name="Host",int=4},coop and {name="Guest",int=4}
    if coop then m.combatMode,m.meleeLimit,actor.combatStyle="Classic",2,"defensive" end
    local s=start(host,guest)
    local item=check(s)
    events.onPedWasted()
    assert(s.pickups[1]==item)
    if coop then
        events.onColShapeHit(host,true)
        timers[150]()
        assert(s.idx==1 and s.collected[1][host] and not s.collected[1][guest])
        assert(s.pickupPointers[item][1][host]==false and s.pickupPointers[item][1][guest])
        events.onColShapeHit(guest,true)
    else
        events.onPickupHit(host)
        assert(s.collected[1] and not s.pickupPointers[item])
    end
    timers[150]()
    assert(s.idx==2)
end

-- Delay the drop until after a photo, and retry after the carrier has disappeared.
local host={name="Solo"}
pk.spawn,actor.hide=3,1
m.objectives={{type="photoDeadActor",target=1,maximum=35,timeLimit=0},
    {type="retryPoint",retryName="Photo",timeLimit=0},collect,last}
assert(D.checkMission(m))
local s=start(host)
assert(not s.pickups[1])
s.photoTaken=1
timers[150]()
assert(s.idx==2 and not s.pickups[1] and s.retryPoint and not isElement(s.peds[1]))
timers[100]()
check(s)
DyomCore.start(host,m,false,nil,false,s.retryPoint)
s=DyomCore.running[host]
assert(not s.pickups[1])
timers[100]()
check(s)
-- A retry with a dead actor and a live pick-up must only recreate the saved drop.
pk.spawn,actor.hide=0,0
m.objectives={{type="retryPoint",retryName="Drop",timeLimit=0},collect,last}
host={name="Retry"}
DyomCore.start(host,m,false)
s=DyomCore.running[host]
local ped=s.peds[1]
ped.x,ped.y,ped.z,ped.int=10,20,30,4
killPed(ped)
timers[1200]()
assert(s.retryPoint.pickups[1])
DyomCore.start(host,m,false,nil,false,s.retryPoint)
s=DyomCore.running[host]
timers[100]()
check(s)
local count=0
for _,el in ipairs(s.all) do if el.kind=="pickup" then count=count+1 end end
assert(count==1 and s.peds[1].dead)
print("Actor pick-up drops, objective markers, co-op and retries passed.")
