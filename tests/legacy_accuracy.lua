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
print("Legacy actor and kill target accuracy passed.")
