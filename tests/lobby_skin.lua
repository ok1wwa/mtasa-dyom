-- Lua 5.1. Co-op partners pick their own skin in the lobby; the run gives it to them.
local lobby
function triggerClientEvent(_,name,_,rows) if name=="dyom:lobby" then lobby=rows end end
local events,commands,timers=dofile("tests/support/coop_server.lua")
function getValidPedModels() return {0,7,102,105} end
local function mission()
    return {start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,weapon=0,weapons=""},
        vehicles={},peds={},pickups={},objectives={{type="countdown",timeLimit=0,seconds=10}}}
end
local host,a,b={name="Host"},{name="A"},{name="B"}
for _,guest in ipairs({a,b}) do
    source,client=resourceRoot,host
    events["dyom:invite"](DyomCore.RANDOM_KEY,guest)
end
-- not joined yet: no pick
source,client=resourceRoot,a
events["dyom:lobbySkin"](102)
assert(not lobby[1].skin,"only a partner who joined picks a skin")
commands.dyomjoin(a); commands.dyomjoin(b)
source,client=resourceRoot,a
events["dyom:lobbySkin"](102)
assert(lobby[1].player==a and lobby[1].skin==102,"the lobby shows A's pick")
events["dyom:lobbySkin"](999)
assert(lobby[1].skin==102,"not a skin: ignored")
source,client=resourceRoot,host
events["dyom:lobbySkin"](105)
assert(lobby[1].skin==102 and not lobby[2].skin,"the host does not pick here")
source,client=resourceRoot,b
events["dyom:lobbySkin"](105)
events["dyom:lobbySkin"](false)
assert(not lobby[2].skin,"back to the mission's choice")
-- A plays in the pick; B left it to the mission (its skin, 7)
DyomCore.startForLobby(host,mission(),false)
local s=DyomCore.running[host]
assert(s.guestSkins[a]==102,"A plays in the skin they picked")
assert(s.guestSkins[b]==nil,"B: the mission decides")
print("Lobby skin picks: only joined partners, valid skins, kept for the run.")
