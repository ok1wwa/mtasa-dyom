-- Police rules on the server: mild stars for killing mission actors, the wanted state is only sent when it
-- changes, and an officer on foot can pull a still-standing driver out of the car.
local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
local function no() return false end
local function noop() end
local D=DyomOptions
function setPlayerWantedLevel(p,n) p.stars=n end
local syncs,spawnAsks=0,{}
function triggerClientEvent(to,event,_,a)
    if event=="dyom:wantedSync" then syncs=syncs+1 end
    if event=="dyom:wantedFindSpawn" then spawnAsks[#spawnAsks+1]=a end
end
getResourceFromName=no
giveWeapon,setElementRotation=noop,noop
local anims={}
function setPedAnimation(p,block,name) anims[p]=name end
local locked
function setVehicleLocked(_,on) locked=on end
function getElementSyncer(p) return p.syncer end
function setElementSyncer(p,who) p.syncer=who end
function getElementMatrix(e) return {{1,0,0},{0,1,0},{0,0,1},{e.x or 0,e.y or 0,e.z or 0}} end
function getElementVelocity(e) return e.vx or 0,0,0 end
dofile("modules/objects.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")
dofile("server/server_objects.lua")
setVehicleSirensOn,setVehicleOverrideLights,setPedArmor=noop,noop,noop
dofile("server/server_wanted.lua")
local director=tm[1000]
dofile("server/server_traffic.lua")
local W=DyomWanted

local h={name="H",x=0,y=0,z=0}
local m={start={x=0,y=0,z=0,rot=0,int=0},player={skin=7,health=100,armour=0,weapon=0,weapons=""},
  peds={},pickups={},vehicles={},objectives={{type="countdown",timeLimit=0,seconds=600}}}
source,client=resourceRoot,h
assert(D.checkMission(m))
DyomCore.start(h,m,false)
tm[1200]()
tm[150]()
tm[100]()
local dim=getElementDimension(h)
local function kill(group)
    source={kind="ped",dim=dim,["dyom:group"]=group}
    ev.onPedWasted(0,h)
    source=resourceRoot
end

-- enemies: about 8 kills for one star, and never past 2 stars by themselves
for i=1,7 do kill("enemy"); clock.now=clock.now+500 end
assert((h.stars or 0)==0,"seven enemy kills stay below one star")
kill("enemy")
assert(h.stars==1,"the eighth enemy kill gives one star")
for i=1,80 do clock.now=clock.now+16000; kill("enemy") end
assert(h.stars==2,"enemy kills alone stop at two stars: "..tostring(h.stars))
-- friends cost more and can go further
for i=1,10 do clock.now=clock.now+16000; kill("friend") end
assert(h.stars>=3,"killing friends keeps raising the level")
print("Killing mission actors gives a few stars: enemy kills alone stop at two.")

-- the director loop runs every second but only sends changes
local before=syncs
director()
local after=syncs
director()
assert(syncs==after,"no resend when nothing changed")
assert(after-before<=1)
print("The wanted level is only sent to players when it changes.")

-- a foot officer from a client-checked spawn point
local made={}
local oldCreate=createPed
createPed=function(...) local p=oldCreate(...); made[#made+1]=p; return p end
local cop
for i=1,4 do
    spawnAsks={}
    clock.now=clock.now+5000
    director()
    client=h
    for _,id in ipairs(spawnAsks) do ev["dyom:wantedSpawnPoint"](id,3,0,0,0) end
end
for _,p in ipairs(made) do
    local info=p["dyom:police"]
    if type(info)=="table" and info.foot then cop=p end
end
assert(cop,"a foot officer spawned")
-- stars above the drag limit: nothing happens
local car={kind="vehicle",x=2,y=0,z=0,model=400}
warpPedIntoVehicle(h,car,0)
h.x,h.y,h.z=2,0,0
cop.x,cop.y,cop.z=0.5,0,0
local function drag() client=h; ev["dyom:copDrag"](cop,h) end
assert(W.COP_DRAG.maxStars==4)
local function setStars(n)
    W.applyObjective(h,{type="setWantedLevel",stars=n,maxStars=6})
end
setStars(5)
drag()
assert(getPedOccupiedVehicle(h)==car,"no dragging out above 4 stars")
setStars(3)
car.vx=0.2   -- 10 m/s: moving
drag()
assert(getPedOccupiedVehicle(h)==car,"not while the car moves")
car.vx=0
cop.syncer={name="other"}
drag()
assert(getPedOccupiedVehicle(h)==car,"only the officer's own game may ask")
cop.syncer=h
drag()
assert(getPedOccupiedVehicle(h)==nil,"the driver is pulled out")
assert(anims[h]=="CAR_jackedLHS" and anims[cop]=="CAR_pullout_LHS" and locked==true)
assert(h.x<2,"placed beside the driver's door")
warpPedIntoVehicle(h,car,0)
drag()
assert(getPedOccupiedVehicle(h)==car,"one drag per 8 seconds")
print("Officers on foot pull a standing driver out of the car, up to 4 stars and only when it stands still.")
