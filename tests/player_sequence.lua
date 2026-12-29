-- Lua 5.1: the player's sequence (Player tab). Each step plays once its objective has begun; steps of the same
-- objective follow one another; a step still playing when its objective ends finishes before the next
-- objective's steps; a walk waits for the player's game to report the last point; a retry plays the steps again.
resourceRoot,root = {},{}
local handlers,timers,sent,anims = {},{},{},{}
function addEvent() end
function addEventHandler() end
DyomGame = {on=function(name,_,fn) handlers[name]=fn end}
function setTimer(fn,ms) timers[#timers+1]={fn=fn,ms=ms} end
function isElement(e) return type(e)=="table" end
function isPedDead() return false end
function isPedInVehicle(p) return p.inCar end
function setPedAnimation(p,block,anim)
    p.anim = block and (block.."/"..anim) or nil
    if block then anims[#anims+1]=anim end
    return true
end
function triggerClientEvent(p,name,_,data) sent[#sent+1]={p=p,name=name,data=data} end
function getElementData() end
function isElementFrozen(p) return p.frozen end
function setElementFrozen(p,v) p.frozen=v end
dofile("modules/options.lua")
local D = DyomOptions

-- the mission data: steps the editor saved, read as the server reads them
local steps,err = D.readActorActions({
    {kind="animation",block="PED",anim="wave",seconds=2,loop=false,objective=1},
    {kind="move",path="1,0,0;2,0,0",speed="run",timeout=0,objective=1},
    {kind="jump",forward=true,objective=2},
    {kind="animation",block="PED",anim="point",seconds=1,loop=true,objective=3},
},D.playerActionFields)
assert(steps,err)
assert(not D.readActorActions({{kind="group",group="enemy1",objective=1}},D.playerActionFields),"actor-only steps are refused")
assert(not D.readActorActions({{kind="move",speed="walk",timeout=0,objective=1}},D.playerActionFields),"a walk needs waypoints")
local zero = D.readActorActions({{kind="jump",forward=false,objective=0}},D.playerActionFields)
assert(not zero,"every step is tied to an objective")

local host = {}
local s = {player=host,m={player={actions=steps},objectives={{type="wait"},{type="wait"},{type="wait"},{type="wait"}}},idx=0}
DyomCore = {
    running={[host]=s},
    activePlayers=function() return {host} end,
    after=function(_,ms,fn) setTimer(fn,ms) end,
}
dofile("server/server_player_sequence.lua")
local PS = DyomPlayerSequence
local function fire(ms)
    for i,t in ipairs(timers) do
        if t.ms==ms then table.remove(timers,i); return t.fn() end
    end
    error("no timer of "..ms.." ms")
end

DyomCore.releaseCutsceneMotion=function(m) m.released=(m.released or 0)+1 end
DyomCore.returnHost=function(m) m.hostPark=nil; m.returned=true end
s.idx=1; PS.objective(s)
assert(host.anim=="PED/wave","the first step of objective 1 plays at once")
assert(PS.playing(s) and PS.moving(s),"a walk waits: a cutscene now must neither freeze nor park the host")
assert(#sent==0,"the walk waits for the animation")
s.idx=2; PS.objective(s)
assert(host.anim=="PED/wave","objective 2 began: the animation still finishes")
-- a cutscene froze the host and parked them at the camera meanwhile: the walk lets them go first
host.frozen,s.hostPark=true,{}
fire(2000)
assert(s.returned and s.released and not host.frozen,"the host can move for the walk (no walking on the spot)")
assert(host.anim==nil and sent[1].name=="dyom:playerRoute" and sent[1].data.sequence and sent[1].data.speed=="run",
    "then the walk of objective 1")
assert(#timers==0,"a walk without a timeout has no timer")
assert(#sent==1,"the jump of objective 2 waits for the walk")

-- a report with another ticket (a player route objective) does not end the step
client=host
handlers["dyom:playerRouteArrived"](2,"route7")
assert(#sent==1)
handlers["dyom:playerRouteArrived"](1,sent[1].data.ticket)
assert(sent[2].name=="dyom:playerJump" and sent[2].data==true,"the walk arrived: the jump forward follows")
fire(PS.JUMP_MS)
assert(not PS.playing(s),"nothing more until objective 3")
s.idx=3; PS.objective(s)
assert(host.anim=="PED/point","objective 3: its animation")
assert(PS.playing(s) and not PS.moving(s),"only an animation: a cutscene may hold the player still")

-- a retry from objective 1: the steps play again, and the old animation's timer does nothing
s.idx=1; PS.objective(s)
assert(host.anim=="PED/wave","a retry plays the steps again")
fire(1000)
assert(host.anim=="PED/wave","the old step's timer is ignored")
print("The player's sequence plays each step at its objective, one after another.")

-- a player in a vehicle sits through an animation; a walk that times out gives the controls back
host.inCar=true
timers,sent={},{}
local t2 = D.readActorActions({{kind="animation",block="PED",anim="wave",seconds=1,loop=false,objective=1},
    {kind="move",path="1,0,0",speed="walk",timeout=5,objective=1}},D.playerActionFields)
local s2 = {player=host,m={player={actions=t2},objectives={{type="wait"}}},idx=1}
PS.objective(s2)
host.anim=nil
fire(1000)
assert(host.anim==nil and #sent==0,"in a vehicle: no animation, no walk")
host.inCar=false
local t3 = D.readActorActions({{kind="move",path="1,0,0",speed="walk",timeout=5,objective=1}},D.playerActionFields)
local s3 = {player=host,m={player={actions=t3},objectives={{type="wait"}}},idx=1}
PS.objective(s3)
local ticket = sent[1].data.ticket
fire(5000)
assert(sent[2].name=="dyom:playerRoute" and sent[2].data.stop==ticket,"the timed-out walk is stopped by its ticket")
print("A timed-out walk ends; a player in a vehicle skips the on-foot steps.")
