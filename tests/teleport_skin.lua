-- Exercise the server's objective timers, save validation and checkpoint restore.
local events,commands,timers,clock=dofile("tests/support/mission_sim.lua")
local spawn=spawnPlayer
function spawnPlayer(p,x,y,z,rot,skin,...)
    p.model=skin
    return spawn(p,x,y,z,rot,skin,...)
end
function setElementModel(p,id) p.model=id end
local function step(ms)
    clock.now=clock.now+ms
    timers[ms]()
end
local mission={name="Disguises",start={},player={skin=7},objectives={
    {type="teleport",skin=23},
    {type="teleport",customModel="Guard"},
    {type="teleport",skin=-1},
    {type="retryPoint"},
    {type="teleport",customModel="Pilot",skin=7},
    {type="teleport",skin=7},
    {type="countdown",seconds=60}
}}
local clean=assert(DyomCore.clean(mission))
clean=assert(DyomCore.clean(clean))
assert(clean.objectives[2].skin==7 and clean.objectives[2].customModel=="guard")
mission.objectives[2].customModel="../invalid"
assert(not DyomCore.clean(mission))
local host,guest={name="host"},{name="guest"}
DyomCore.start(host,clean,false,{guest})
local function check(id,custom)
    for _,player in ipairs({host,guest}) do
        assert(player.model==id)
        local tag=player["dyom:missionModel"]
        if custom then
            assert(tag[1]==player.dim and tag[2]==custom and tag[3]==id)
        else
            assert(not tag)
        end
    end
end
step(1200)
step(150)
check(23)
step(150)
check(7,"guard")
step(150)
check(7,"guard")
step(100)
source=guest
events.onPlayerQuit("Timed out")
guest={name=guest.name}
commands.dyomrejoin(guest)
check(7,"guard")
step(150)
check(7,"pilot")
step(150)
check(7)
local s=DyomCore.running[host]
DyomCore.fail(s,"test")
client,source=host,resourceRoot
events["dyom:retryDecision"](s.retryTicket,true,false)
step(100)
check(7,"guard")
events["dyom:stop"]()
assert(not host["dyom:missionModel"] and not guest["dyom:missionModel"])
print("Teleport skin validation, team changes, rejoin, retry and cleanup passed.")
