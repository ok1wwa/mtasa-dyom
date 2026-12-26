local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
local function noop() end
local function no() return false end
local D=DyomOptions
local function start(o,second,coop)
    local host,guest={name="host"},{name="guest"}
    local m={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,armour=0,weapon=0,weapons=""},
      peds={},pickups={},vehicles={},objectives={o,second or {type="countdown",timeLimit=0,seconds=60}}}
    assert(D.checkMission(m))
    DyomCore.start(host,m,false,coop and {guest})
    local s=DyomCore.running[host]
    tm[1200]()
    return s,host,guest
end
local s,h,g=start({type="playerRoute",speed="walk",path="30,0,0;1,0,0",waitForRoute=true,timeLimit=0,timeout=0})
assert(s.idx==1 and not s.routeArrived)
tm[150]()
assert(s.idx==1)
s,h,g=start({type="playerRoute",path="30,0,0",waitForRoute=true,timeLimit=0,timeout=0},
    {type="checkpoint",x=80,y=0,z=0,interior=0,marker="invisible",size=2,pickups="",timeLimit=0},true)
assert(g.parent==h and not g.control)
client,source=h,resourceRoot
ev["dyom:playerRouteArrived"](1,s.lastObjective.ticket-1)
tm[150]()
assert(s.idx==1 and not s.routeArrived,"A delayed arrival from an earlier run must be ignored")
ev["dyom:playerRouteArrived"](1,s.lastObjective.ticket)
tm[150]()
assert(s.idx==2 and not g.parent and g.control)
source=g
ev.onPlayerQuit("Timed out")
local back={name=g.name}
cmd.dyomrejoin(back)
assert(not back.parent and getElementAlpha(back)==255 and back.control~=false)

local host={name="X"}
function getElementsByType(name) if name=="player" then return {host} else return {} end end
local r=assert(DyomCarrec.encode({{0,0,0,0},{5000,10,0,0},{10000,20,0,0}}))
local function make(m)
    local clean,err=DyomCore.clean(m)
    assert(clean,err)
    clean.player.skin=7
    return clean
end

local m=make({name="Teleport",start={},vehicles={{model=411,x=100}},objectives={
    {type="teleport",x=0,y=0,z=0,rot=0},{type="warp",target=1,warpPlayer=2,seat=0,stay=true},{type="countdown",seconds=120}}})
local guest={name="Y"}
DyomCore.start(host,m,false,{guest})
local s=DyomCore.running[host]
tm[1200]()
clock.now=clock.now+150
tm[150]()
clock.now=clock.now+150
tm[150]()
assert(s.idx==3 and guest.car==s.vehs[1])
clock.now=clock.now+300
tm[450]()
assert(guest.car==s.vehs[1] and getElementPosition(guest)==100)
local h2,g2={name="Z"},{name="W"}
m=make({name="Rescue",start={},vehicles={{model=411,x=100}},objectives={
    {type="countdown",seconds=45},{type="warp",target=1,warpPlayer=2,seat=0},{type="countdown",seconds=120}}})
DyomCore.start(h2,m,false,{g2})
s=DyomCore.running[h2]
tm[1200]()
source=g2
ev.onPlayerWasted()
clock.now=clock.now+25000
tm[25000]()
clock.now=clock.now+20000
tm[45000]()
for i=1,400 do clock.now=clock.now+150; tm[150]() end
assert(s.downed[g2] and not s.rescues[g2].deadline and s.idx==3 and not s.failed)
dofile("server/server_race.lua")
setMarkerTarget,setMarkerIcon=noop,noop
local h3={name="P"}
m=make({name="Race",start={},vehicles={{model=411}},objectives={
    {type="race",rivals="",raceCountdown=0,size=3,routeRec=r,raceSpacing=60},{type="countdown",seconds=20}}})
DyomCore.start(h3,m,false)
s=DyomCore.running[h3]
tm[1200]()
local v=s.vehs[1]
warpPedIntoVehicle(h3,v,0)
v.x=16
tm[200]()
clock.now=clock.now+200
v.x=24
tm[200]()
assert(s.idx==2,"A pass through the finish at 144 km/h should count.")

-- Replay the actual HUD messages sent to a rejoining guest, then press E.
local host,guest,back={name="X"},{name="Y"},{name="Y"}
local o={type="parallel"}
assert(D.apply(D.objective("parallel"),{taskA="Use object",taskB="Checkpoint",refA=1,xB=50},o))
local inter={kind="object"}
function DyomObjects.runEntry() return {el=inter} end
local m={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,armour=0,weapon=0,weapons=""},
      peds={},pickups={},vehicles={},objectives={o,{type="countdown",timeLimit=0,seconds=60}}}
local recv,init,received=0,0,{}
function triggerClientEvent(to,event,_,...)
    if event=="dyom:parallelStatus" then init=init+1 end
    if to==back or type(to)=="table" and (to[1]==back or to[2]==back) then
        received[#received+1]={event,...}
    end
end
DyomCore.start(host,m,false,{guest})
tm[1200]()
assert(init==1)
function DyomObjects.syncPlayer(_,p)
    triggerClientEvent(p,"dyom:objObjective",resourceRoot,"touchObject")
end
source=guest
ev.onPlayerQuit("Timed out")
cmd.dyomrejoin(back)
localPlayer=back
local events={}
function guiGetScreenSize() return 1280,720 end
function addEventHandler(n,_,f) events[n]=f end
function triggerServerEvent(n) if n=="dyom:interactMission" then recv=recv+1 end end
isCursorShowing,isMTAWindowActive,guiGetInputEnabled=no,no,no
function dxGetTextWidth(t) return #t*7 end
function dxGetFontHeight() return 16 end
dofile("client/textcolors.lua")
dofile("client/hud.lua")
local order={}
for i,e in ipairs(received) do
    order[e[1]]=i
    if events[e[1]] and e[1]~="dyom:env" then events[e[1]](unpack(e,2)) end
end
assert(order["dyom:objective"]<order["dyom:objObjective"])
assert(order["dyom:objective"]<order["dyom:parallelStatus"] and order["dyom:inventory"])
events.onClientKey("e",true)
assert(init==2 and recv==1)
print("Co-op rejoin, controls, warp, rescue, player routes and race finish passed.")
