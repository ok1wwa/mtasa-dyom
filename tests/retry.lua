dofile("server/server_data.lua")
dofile("server/server_retry.lua")
local R=DyomRetry
local steps={{kind="move"},{kind="animation",seconds=8}}
local live={steps=steps,current=steps[1],index=1,points={{1},{2},{3}},point=2,deadline=9000}
local saved=R.captureAction(live,5000)
live.point=3
local a=R.resumeAction(saved,11000)
assert(a.point==2 and a.deadline==15000 and not a.sentPoint)
a.point=3
assert(R.resumeAction(saved,20000).point==2)
local clip=R.captureAction({steps=steps,current=steps[2],index=2,deadline=8000},5500)
local b=R.resumeAction(clip,12000)
assert(b.index==1 and b.steps[2].seconds==2.5 and steps[2].seconds==8)
local old,p,q={},{},{}
local point={players={[old]={health=75}},items={{carrier=old}},collected={{[old]=true},true}}
local s={guestSkins={},collected={{[old]=true}},retryPoint=point}
R.rebind(s,old,p)
R.rebind(s,p,q)
assert(point.players[q].health==75 and not point.players[p] and not point.players[old])
assert(point.items[1].carrier==q and point.collected[1][q] and s.collected[1][q])
print("Repeated checkpoints, timed actions and reconnects passed.")

-- Drive Set respawn through the real mission timers for both co-op players.
local host, guest = {name="Host"}, {name="Guest"}
local notices, sounds = 0, 0
function triggerClientEvent(target,event)
    if event == "dyom:respawnSound" then sounds = sounds + 1 end
    if event == "dyom:checkpointSet" then
        local saved = DyomCore.running[host].retryPoint
        assert(saved.players[host] and saved.players[guest])
        assert(target[1] == host and target[2] == guest and #target == 2)
        notices = notices + 1
    end
end
local events,commands,timers = dofile("tests/support/coop_server.lua")
DyomObjects.captureRunState = function() return {} end
source,client = resourceRoot,host
events["dyom:invite"](DyomCore.RANDOM_KEY, guest)
commands.dyomjoin(guest)
DyomCore.startForLobby(host, {
    start={x=0,y=0,z=0,rot=0,int=0}, player={skin=7,health=100,weapon=0,weapons=""},
    vehicles={},peds={},pickups={},objectives={
        {type="retryPoint",retryName="Garage",timeLimit=0},
        {type="countdown",timeLimit=0,seconds=10}
    }
},false)
assert(notices == 0)
timers[1200]()
assert(notices == 1 and DyomCore.running[host].retryPoint.name == "Garage")
timers[100]()
assert(notices == 1 and sounds == 1 and DyomCore.running[host].idx == 2)
print("Set respawn notified both players once after saving.")
