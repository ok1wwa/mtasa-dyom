-- Lua 5.1. Test from a later objective with the actual object and police listeners.
local _,_,tm=dofile("tests/support/mission_sim.lua")
local function noop() end
function getResourceFromName() return false end
function setPlayerWantedLevel(p,n) p.stars=n end
function setVehicleLocked(v,locked) v.locked=locked end
function setVehicleEngineState(v,on) v.engine=on end
function createObject(model,x,y,z) return {kind="object",model=model,x=x,y=y,z=z} end
setObjectScale,setElementDoubleSided=noop,noop
dofile("modules/objects.lua")
dofile("modules/wanted.lua")
dofile("server/server_objects.lua")
dofile("server/server_wanted.lua")
local function start(m,index)
    m.name,m.start="Selected",{}
    local clean,err=DyomCore.clean(m)
    assert(clean,err)
    clean.player.skin=7
    local h={name="tester"}
    DyomCore.start(h,clean,false,nil,nil,nil,index,nil,true)
    tm[1200]()
    return DyomCore.running[h],h
end
local s,h=start({vehicles={{model=411,locked=true}},objectives={
    {type="modifyVehicle",target=1,lockState="unlocked",engine="on"},
    {type="changeEnvironment",hour=22,minute=16},
    {type="setWantedLevel",stars=3,lockWanted=true},
    {type="missionItemCollect",itemId=2,itemName="Pass",x=5},
    {type="missionItemDeliver",itemId=2,consumeItem=true,x=100},
    {type="enter",target=1}}},5)
assert(s.idx==5 and not s.failed)
assert(s.vehs[1].locked==false and s.vehs[1].engine==true)
assert(s.env.hour==22 and s.env.minute==16)
assert(h.stars==3 and DyomWanted.capture(h).locked)
assert(s.items[2].carrier==h and s.items[2].name=="Pass")
h.x=100
tm[150]()
assert(s.idx==6 and not s.items[2])

s,h=start({pickups={{spawn=0,hide=1},{spawn=2}},objectives={
    {type="collectSet",pickups="1,2",needed=1},
    {type="checkpoint",pickups="1",x=5},
    {type="countdown",seconds=5}}},2)
h.x=5
tm[150]()
assert(s.idx==3 and not s.collected[2],"A prior pick-up must remain credited after it disappears")
local objects={{spawn=1,hide=0,model=1225},{spawn=1,hide=2,model=1225}}
function DyomObjects.getMissionObjects() return objects end
s,h=start({objectives={{type="message",text="first"},{type="message",text="second"},
    {type="countdown",seconds=5}}},3)
assert(isElement(DyomObjects.runEntry(h,1).el) and not DyomObjects.runEntry(h,2))
print("Play from selected rebuilds persistent prerequisites without executing previous objectives.")
