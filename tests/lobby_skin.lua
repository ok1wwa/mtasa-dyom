-- Lua 5.1. Co-op partners pick their own skin in the lobby; the run gives it to them.
local lobby,info
function triggerClientEvent(_,name,_,rows,state)
    if name=="dyom:lobby" then lobby,info=rows,state end
end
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
-- the skins the mission gives players 2 and 3 count when nobody chose in the lobby
do
    local h,g,k={name="H2"},{name="G2"},{name="K2"}
    for _,guest in ipairs({g,k}) do source,client=resourceRoot,h; events["dyom:invite"](DyomCore.RANDOM_KEY,guest) end
    commands.dyomjoin(g); commands.dyomjoin(k)
    source,client=resourceRoot,g
    events["dyom:lobbySkin"](102)
    local m=mission()
    m.player.coopPlayers="2::::::105:|3::::::105:"
    DyomCore.startForLobby(h,m,false)
    local run=DyomCore.running[h]
    assert(run.guestSkins[g]==102 and run.guestSkins[k]==105,"the lobby first, then the mission")
end
print("Lobby skin picks: only joined partners, valid skins, kept for the run.")

local function emit(p,event,...)
    source,client=resourceRoot,p
    events["dyom:"..event](...)
end
function getValidPedModels() return {0,7,102,105,106} end
local function group(assignments)
    local host,x,y,z={name="Leader"},{name="X"},{name="Y"},{name="Z"}
    for _,p in ipairs({x,y,z}) do emit(host,"invite",DyomCore.RANDOM_KEY,p,false,assignments) end
    commands.dyomjoin(y)
    assert(lobby[2].number==2)
    commands.dyomjoin(x)
    commands.dyomjoin(z)
    assert(lobby[1].number==2 and lobby[2].number==3 and lobby[3].number==4)
    return host,x,y,z
end

local leader,x,y,z=group({[1]=7,[2]="random",[3]=105,[4]=999})
assert(not info.assignments[1] and info.assignments[2]=="random" and info.assignments[3]==105 and not info.assignments[4])
emit(y,"lobbySkin",102)
emit(y,"assignLobbySkin",3,102)
emit(leader,"assignLobbySkin",1,105)
emit(leader,"assignLobbySkin",3,{customModel="missing"})
assert(not lobby[2].skin and info.assignments[3]==105 and not info.assignments[1])
emit(z,"lobbySkin",102)
emit(leader,"randomGuestSkins",true)
emit(z,"lobbySkin",106)
emit(leader,"assignLobbySkin",3,106)
emit(leader,"randomGuestSkins",false)
assert(lobby[3].skin==102 and info.assignments[3]==105)
DyomCore.startForLobby(leader,mission(),false)
local run=DyomCore.running[leader]
assert(run.guestSkins[x]==106 and run.guestSkins[y]==105 and run.guestSkins[z]==102)
assert(not run.guestSkins[leader])
DyomCore.start(leader,run.m,false,run.members)
assert(DyomCore.running[leader].guestSkins[x]==106)

leader,x,y,z=group({[2]=0,[3]="random"})
emit(z,"lobbySkin",0)
emit(leader,"assignLobbySkin","reset")
assert(not next(info.assignments) and not lobby[3].skin and not info.randomSkins)
for _,p in ipairs({x,y,z}) do emit(p,"lobbySkin",0) end
emit(leader,"randomGuestSkins",true)
DyomCore.startForLobby(leader,mission(),false)
local used={[0]=true,[7]=true}
for _,p in ipairs({x,y,z}) do
    local id=DyomCore.running[leader].guestSkins[p]
    assert(id and not used[id])
    used[id]=true
end
print("Host overrides, guest locks, random pools, defaults and retries passed.")
