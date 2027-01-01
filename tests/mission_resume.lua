-- Exercise the full retry path rather than just copying checkpoint tables.
local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
local function noop() end
local function no() return false end
local D=DyomOptions
local update=tm[150]
DyomPedSync.isExiting,DyomPedSync.animateExit,getElementMatrix=no,noop,no
dofile("server/server_carrec.lua")
local function retry(s)
    clock.now=clock.now+5000
    DyomCore.fail(s,"test")
    client,source=s.player,resourceRoot
    ev["dyom:retryDecision"](s.retryTicket,true,false)
    clock.now=clock.now+100
    tm[100]()
    return DyomCore.running[s.player]
end

local events,offset=0
function triggerClientEvent(_,event,_,car,_,state)
    if event=="dyom:carrecStart" then events,offset=events+1,state.elapsed end
end
local host={name="X"}
function getElementsByType(name) if name=="player" then return {host} else return {} end end
local r=assert(DyomCarrec.encode({{0,0,0,0},{5000,10,0,0},{10000,20,0,0}}))
local v={model=411}
local function make(m)
    local clean,err=DyomCore.clean(m)
    assert(clean,err)
    clean.player.skin=7
    return clean
end
local m=make({name="Carrec",start={},vehicles={v},peds={{model=7,vehicle=1,seat=0}},objectives={{type="vehicleRoute",routeAction="drive",target=1,routeRec=r,drivePath=DyomCarrec.summaryWaypoints(r),waitForRoute=false},{type="retryPoint"},{type="countdown",seconds=60}}})
DyomCore.start(host,m,false)
clock.now=2200
tm[1200]()
local s=DyomCore.running[host]
local car=s.vehs[1]
assert(events==1 and offset==0)
clock.now=2350
tm[150]()
assert(s.retryPoint.vehicles[1].route.recording.elapsed==150)
s=retry(s)
car=s.vehs[1]
assert(events==2 and offset==150 and s.idx==3)
clock.now=clock.now+9900
tm[250]()
assert(not s.vehicleRoutes[car] and not DyomCarrec.capturePlayback(car))

local function mdata(o,car,actor)
   return {name="Test",start={},vehicles=car and {car} or {},peds=actor and {actor} or {},objectives=o}
end
host={name="Y"}
local m=make(mdata({{type="board",target=1,vehicle=1,seat=0,entrySpeed="walk",waitForBoarding=false},
    {type="retryPoint"},{type="vehicleRoute",routeAction="drive",target=1,drivePath="30,0,0",waitForRoute=true}},v,{model=7,x=20,survive=1}))
m.peds[1].model=7
DyomCore.start(host,m,false)
tm[1200]()
local s=DyomCore.running[host]
local ped=s.peds[1]
assert(s.idx==2 and s.pendingBoard[ped] and not ped["dyom:guarded"])
tm[100]()
assert(s.idx==3 and s.pendingBoard[ped].route)
s=retry(s)
ped=s.peds[1]
assert(s.idx==3 and s.pendingBoard[ped].route and not s.routeDrivers[s.vehs[1]])
assert(not ped["dyom:guarded"])

for _,target in ipairs({{type="enter",target=1},{type="parallel",taskA="Enter vehicle",refA=1,taskB="Checkpoint"}}) do
    for _,initial in ipairs({true,false}) do
        local change={type="modifyVehicle",lockState=initial and "unlocked" or "locked",target=1}
        local draft=mdata({change,target},{model=411,locked=initial})
        local clean,reason=DyomCore.clean(draft)
        if initial then assert(clean,reason) else assert(not clean and reason:find("locked"),reason) end
    end
end
local pk=mdata({{type="collectSet",pickups="1,2",needed=1},{type="collectSet",pickups="1",needed=1}})
pk.pickups={{model=1210,hide=1},{model=1210,hide=1}}
assert(not DyomCore.clean(pk))
pk.objectives[2].pickups="1,2"
assert(DyomCore.clean(pk))
pk.objectives[1].needed,pk.objectives[2].pickups=2,"1"
assert(DyomCore.clean(pk))
pk.pickups[1].hide,pk.pickups[2].hide=2,2
pk.objectives[1].needed=1
pk.objectives[2].pickups,pk.objectives[2].needed="1,2",2
pk.objectives[3]={type="collectSet",pickups="1,2",needed=2}
assert(DyomCore.clean(pk))

local function newMission(actions)
    local p={model=7}
    assert(D.apply(D.peds,{model=7,group="neutral"},p))
    p.actions=assert(D.readActorActions(actions))
    return {start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,armour=0,weapon=0,weapons=""},
      peds={p},pickups={},vehicles={},objectives={{type="countdown",timeLimit=0,seconds=12},{type="retryPoint",timeLimit=0,retryName="X"},{type="countdown",timeLimit=0,seconds=60}}}
end
local host={name="X"}
local m=newMission({{kind="move",path="10,0,0;20,0,0;30,0,0",speed="walk",timeout=0}})
assert(D.checkMission(m))
clock.now=40000
DyomCore.start(host,m,false)
tm[1200]()
local s=DyomCore.running[host]
local ped=s.peds[1]
update()
ped.x,clock.now=10,47500
update()
ped.x,clock.now=14,51000
update()
local old=ped["dyom:actionStep"]
assert(old.passed==1 and old.id)
tm[12000]()
s=retry(s)
update()
ped=s.peds[1]
local resumed=ped["dyom:actionStep"]
assert(s.actorActions[ped].point==2 and resumed.passed==1 and resumed.id and old.id~=resumed.id)
local h2={name="Y"}
local m2=newMission({{kind="group",group="friend",objective=1,seconds=0},{kind="exitVehicle",objective=1,seconds=0}})
DyomCore.start(h2,m2,false)
local u=DyomCore.running[h2]
local actor=u.peds[1]
warpPedIntoVehicle(actor,{},1)
tm[1200]()
for i=1,40 do clock.now=clock.now+150; update() end
assert(actor["dyom:group"]=="friend" and not actor.car)
local m3=newMission({{kind="group",group="enemy1",objective=1,seconds=0}})
m3.objectives[3]={type="kill",timeLimit=0,target=0,enemyGroup="all",actors=""}
assert(D.checkMission(m3))
m3.peds[1].actions[1].objective=4
assert(not D.checkMission(m3))
-- The group change can begin on the same stage as Kill all.
m3.peds[1].actions[1].objective=1
m3.peds[1].actions[1].seconds=2
m3.objectives={m3.objectives[3],m3.objectives[1]}
assert(D.checkMission(m3))
local enemyHost={name="Enemy"}
DyomCore.start(enemyHost,m3,false)
tm[1200]()
local enemyRun=DyomCore.running[enemyHost]
update()
tm[150]()
assert(enemyRun.idx==1 and #enemyRun.targets==0)
clock.now=clock.now+2100
update()
tm[150]()
assert(enemyRun.idx==1 and enemyRun.targets[1]==1)
print("Restored vehicle recordings, assigned drivers, actor steps and stage dependencies passed.")
