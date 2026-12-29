root,resourceRoot={},{}
local function noop() end
setTimer,addEventHandler,addEvent,addCommandHandler,outputServerLog=noop,noop,noop,noop,noop
function getTickCount() return 100 end
function hash(_,s) return s end
function getWeaponNameFromID(w) return "w"..w end
DyomCore={running={},clean=function(m) return m end}
dofile("modules/options.lua"); dofile("legacy/legacy_data.lua"); dofile("modules/carrec.lua"); dofile("modules/carrec_build.lua")
dofile("modules/objects.lua"); dofile("modules/enex_data.lua"); dofile("modules/cameras.lua"); dofile("vehicles/vehicle_colors.lua")
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_legacy.lua")

local function actor(gang,accuracy)
    return {gang=gang,accuracy=accuracy,model=7,weapon=22,ammo=100,health=100,x=0,y=0,z=3,a=0,
        interior=0,props=0,anim=0,distInt=0,spawnWith=0,hideWith=1000,mustLive=0}
end
local target=actor(4,75)
target.type,target.data,target.timeLimit=5,22,0
local mission=DyomLegacy.translate({
    name="Accuracy",intro={},weather=0,timeOfDay=12,timeLimit=0,properties=0,minWanted=0,maxWanted=0,
    player=actor(4,50),cars={},objects={},points={},pickups={},objectives={target},
    actors={actor(24,50),actor(26,50),actor(25,50),actor(4,50),actor(24,150),actor(25,-1)}
},"Accuracy")
local p=mission.peds
assert(p[1].accuracy==30 and p[2].accuracy==30)
assert(p[3].accuracy==40 and p[4].accuracy==40)
assert(p[5].accuracy==60 and p[6].accuracy==0)
assert(p[mission.objectives[1].target].accuracy==45)
-- riot mode: the mission's property and the "peds / cars behaviour" objective
do
    local function behaviour(d) return {type=13,data=d,text="",timeLimit=0,x=0,y=0,z=0,a=0,interior=0,model=0,ammo=0,color=0,distInt=0,anim=0,props=0,health=0,accuracy=0} end
    local function riot(properties)
        return DyomLegacy.translate({name="Riot",intro={},weather=0,timeOfDay=12,timeLimit=0,properties=properties,
            minWanted=0,maxWanted=0,player=actor(4,50),cars={},objects={},points={},pickups={},actors={},
            objectives={behaviour(1),behaviour(0),behaviour(2)}},"Riot")
    end
    local m,skipped=riot(0)
    assert(m.riotMode==false and m.objectives[1].riot=="on" and m.objectives[1].pedDensity==0.5
        and m.objectives[2].riot=="off" and m.objectives[3].carDensity==0)
    for _,line in ipairs(skipped) do assert(not line:lower():find("riot"),line) end
    assert(riot(2).riotMode==true and riot(4).riotMode==false)
end
print("Legacy riot mode passed.")
print("Legacy actor and kill target accuracy passed.")
