-- 30 enemies can see up to 120 player targets in a single four-player sweep.
local W=dofile("tests/support/combat_world.lua")
local guests={}
for i=1,3 do guests[i]={kind="player",x=i,y=1,z=1} end
localPlayer.x=0
W.emit("dyom:started",resourceRoot,localPlayer,guests)
local pairsSent=0
function triggerServerEvent(name,_,list)
    if name=="dyom:pedSaw" then
        assert(#list<=120 and #list%2==0)
        pairsSent=pairsSent+#list/2
    end
end
for i=1,30 do W.ped("enemy1",i,1,24,"GUARD") end
W.tick()
W.report()
assert(pairsSent==120)

-- Always moving: a fixed first packet would starve all later actors.
local send
function setTimer(fn,ms) if ms==125 then send=fn end end
function getElementsByType(t) return t=="player" and guests or W.peds end
function getPedControlState(e,key) return e[key] end
local sent={}
function triggerServerEvent(name,_,tick,list)
    assert(name=="dyom:pedActs" and #list<=96)
    for i=1,#list,2 do sent[list[i]]=true end
end
dofile("client/ped_acts.lua")
for i=31,100 do W.ped("enemy1",i,1,24) end
for i=1,3 do
    W.now=W.now+125
    for _,ped in ipairs(W.peds) do ped.x=ped.x+1 end
    send()
end
for _,ped in ipairs(W.peds) do assert(sent[ped]) end
print("Four-player sighting packets and fair movement updates across 100 actors passed.")
