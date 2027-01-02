-- Run from the repository root. Friends and the people the mission needs: tougher must-survive actors, friends
-- that fight near the player and live longer, weaker drive-bys, and walkers that hop over or go round obstacles.
resourceRoot,root,localPlayer = {},{},{kind="player",x=0,y=0,z=1}
local now = 1000
function getTickCount() return now end
local handlers = {}
function addEvent() end
function addEventHandler(name,_,fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name],fn) end
local timers = {}
function setTimer(fn) timers[#timers+1] = fn end
function isElement(e) return type(e) == "table" end
function getElementType(e) return e.kind end
function getElementData(e,k) return e[k] end
function getElementPosition(e) return e.x,e.y,e.z end
function getElementHealth(e) return e.hp end
function setElementHealth(e,v) e.hp = v end
function isPedDead(e) return (e.hp or 1) <= 0 end
function isElementSyncer() return true end
function getVehicleController(v) return v.driver end
function getElementDimension() return 0 end
function getElementInterior() return 0 end
function getDistanceBetweenPoints2D(a,b,c,d) return math.sqrt((a-c)^2+(b-d)^2) end
function getDistanceBetweenPoints3D(a,b,c,d,e,f) return math.sqrt((a-d)^2+(b-e)^2+(c-f)^2) end
local cancelled
function cancelEvent() cancelled = true end
function wasEventCancelled() return cancelled end
local function damage(victim,attacker,loss,bodypart)
    cancelled = false
    source = victim
    for _,fn in ipairs(handlers.onClientPedDamage) do fn(attacker,31,bodypart or 3,loss) end
    return cancelled
end

-- 1. must-survive actors take a third of what actors deal; players and killing blows are GTA's
dofile("client/actor_flags.lua")
local enemy = {kind="ped"}
local ally = {kind="ped",hp=100,["dyom:guarded"]=true}
assert(damage(ally,enemy,30) and math.abs(ally.hp-89.5) < 0.01,"an enemy's 30 damage takes 10.5")
local car = {kind="vehicle",driver=enemy}
assert(damage(ally,car,20) and math.abs(ally.hp-82.5) < 0.01,"run over by an enemy's car: reduced too")
assert(not damage(ally,localPlayer,30),"players hurt it fully")
ally.hp = 5
assert(not damage(ally,enemy,30),"a killing blow stays GTA's")
local other = {kind="ped",hp=100}
assert(not damage(other,enemy,30),"other actors take full damage")

-- 2. walking: hop over a low obstacle, go round a wall or a car
dofile("client/combat_tactics.lua")
local C = DyomCombat
local controls = {}
function setPedControlState(p,c,v) assert(type(v) == "boolean",c); controls[c] = v end
local heading
function setElementRotation(_,_,_,h) heading = h end
function isPedDucked() return false end
local world -- function(z offset, end x, end y) -> hit, element
function processLineOfSight(x,y,z,ex,ey,ez)
    if not world then return false end
    local hit,element = world(z,ex,ey)
    return hit,ex,ey,z,element -- MTA: hit, x, y, z, element
end
local walker = {kind="ped",x=0,y=0,z=1}
local st = {}
world = function(z,ex,ey) return z < 0.8 and ey > 0.5 and math.abs(ex) < 0.3 end -- a knee-high wall ahead (north)
C.moveTo(walker,st,0,0,0,20,false,false)
assert(controls.jump,"hops over a low obstacle")
controls.jump = false
local wall = {kind="object"}
local blocked = function(z,ex,ey) return ey > 0.5 and math.abs(ex) < 1.2, wall end
world = blocked
now = now + 2000
C.moveTo(walker,{},0,0,0,20,false,false)
assert(heading and math.abs((heading+180)%360-180) >= 30,"turns away from a wall to go round it")
local parked = {kind="vehicle"}
world = function(z,ex,ey) return z < 1.6 and ey > 0.5 and math.abs(ex) < 1.2, parked end
controls.jump = false
now = now + 2000
C.moveTo(walker,{},0,0,0,20,false,false)
assert(not controls.jump and math.abs((heading+180)%360-180) >= 30,"walks round a car instead of climbing it")
world = nil

-- 3. friends: careful when hurt or needed, regroup with the player, only close in on enemies near the player
localPlayer.x,localPlayer.y = 0,0
function getElementsByType() return {} end
dofile("modules/options.lua")
local aiTick
function setTimer(fn,ms) if ms==200 then aiTick=fn end end
dofile("client/actors.lua")
local friend = {kind="ped",hp=100,x=20,y=0,z=1,["dyom:followPlayer"]=localPlayer}
local o = {approach=true}
assert(dyomFriendOptions(friend,20,0,1,40,0,1,o,true) == true,"20 m from the player with the enemy far: regroup")
assert(o.home and o.home[1] == 0 and o.radius == 9,"cover around the player")
assert(o.approach == false,"no closing in on an enemy 40 m from the player")
assert(o.rush and o.rushOpen > 0.03 and o.coverChance >= 0.6,"healthy: more cover, sometimes a charge")
friend.hp = 40
o = {approach=true}
dyomFriendOptions(friend,5,0,1,12,0,1,o,true)
assert(o.coverChance == 1 and not o.rush and not o.approach,"hurt: cover, no charge")
friend.hp = 100; friend["dyom:guarded"] = true
o = {}
dyomFriendOptions(friend,5,0,1,12,0,1,o,false)
assert(o.coverChance == 1 and not o.rush and not o.home,"must survive: careful; not a follower: no regrouping")

-- 4. drive-by: a moment before the first shot, bursts with pauses, spread
local shooter = {kind="ped",["dyom:accuracy"]=50}
local vehicle = {kind="vehicle"}
function getElementVelocity() return 0.3,0,0 end -- 15 m/s
local target = {kind="player"}
local fired,shots,aims = 0,0,{}
for i = 1,100 do -- 20 s
    local aim = dyomDrivebyAim(shooter,vehicle,target,20,0,0,20,0,1)
    if aim.fire then shots = shots + 1 end
    if i <= 4 then assert(not aim.fire,"leans out and aims before shooting") end
    aims[#aims+1] = aim.x
    now = now + 200
end
assert(shots > 10 and shots < 60,("fires in bursts, not all the time (%d of 100 ticks)"):format(shots))
local lo,hi = math.huge,-math.huge
for _,x in ipairs(aims) do lo,hi = math.min(lo,x),math.max(hi,x) end
assert(hi-lo > 1.5,"from a moving car the aim wanders")
assert(not dyomDrivebyAim(shooter,vehicle,target,50,0,0,50,0,1).fire,"no shooting from beyond 45 m")


-- A server assignment shares players among enemies but cannot hide a closer ally.
local gunman={kind="ped",x=20,y=0,z=1,["dyom:group"]="enemy1",["dyom:target"]=localPlayer}
friend["dyom:group"],friend.x="friend",15
function getElementsByType() return {gunman,friend} end
function isElementSyncer(p) return p==gunman end
function getPedOccupiedVehicle() return false end
function isPedInVehicle() return false end
function isElementAttached() return false end
function isElementFrozen() return false end
function getPedWeapon() return 31 end
function getPedTotalAmmo() return 100 end
function getPedAmmoInClip() return 30 end
function triggerServerEvent() end
local aimedAt
C.gunfight=function(_,_,victim) aimedAt=victim end
C.lineOfFire=function() return true end
aiTick()
assert(aimedAt==friend)
friend.x=50
aiTick()
assert(aimedAt==localPlayer)
localPlayer.x,friend.x=200,15
gunman["dyom:ai"]={routeFirst=true,routeSight=true}
aiTick()
assert(aimedAt==friend)
print("Friendly AI damage, movement, drive-by bursts and enemy target selection passed.")

-- A native chase must respect the same wait as a scripted vehicle route.
local chaseCar={kind="vehicle",x=20,y=0,z=1,["dyom:boarding"]=true}
gunman["dyom:ai"]={driveMode="attack player"}
function getPedOccupiedVehicle(p) if p==gunman then return chaseCar end end
function isPedInVehicle(p) return p==gunman end
function isElementSyncer(e) return e==gunman or e==chaseCar end
function getVehicleOccupant() return gunman end
function setPedDoingGangDriveby() end
function setPedAnalogControlState(_,key,value) controls[key]=value end
local drives,mode,distance=0
function dyomPursuitDrive(_,_,_,_,m,_,gap) drives,mode,distance=drives+1,m,gap end
local frame=handlers.onClientPreRender[#handlers.onClientPreRender]
aiTick()
frame(16)
assert(drives==0 and controls.handbrake and controls.accelerate==0)
chaseCar["dyom:boarding"]=nil
aiTick()
frame(16)
assert(drives==1)
chaseCar["dyom:boarding"]=true
frame(16)
assert(drives==1 and controls.handbrake)
print("Chase driver waits for boarding passengers and resumes pursuit.")
chaseCar["dyom:boarding"]=nil
localPlayer.x=50
gunman["dyom:ai"]={driveMode="follow player",followDistance=7.5}
aiTick()
frame(16)
assert(mode=="follow" and distance==7.5)
gunman["dyom:task"]={mode="drive follow player",followDistance=14}
aiTick()
frame(16)
assert(distance==14)
gunman["dyom:task"]=nil
aiTick()
frame(16)
assert(distance==7.5)

-- Tail vehicles can be outside the player's 100 m radius while still close
-- to their predecessor. An isolated car beyond the convoy stays put.
local drivers,seen={},{}
for i,x in ipairs({320,180,120,60}) do
    local v={kind="vehicle",x=x,y=0,z=1}
    local p={kind="ped",x=x,y=0,z=1,car=v,["dyom:group"]="friend",
        ["dyom:ai"]={driveMode="follow player",actorId=10+i,followDistance=50}}
    drivers[i],v.driver=p,p
end
localPlayer.x=0
function getElementsByType() return drivers end
function getVehicleOccupant(v) return v.driver end
function getPedOccupiedVehicle(p) return p.car end
function isPedInVehicle(p) return p.car~=nil end
function isElementSyncer(e) return e.driver or e.car end
function dyomPursuitDrive(p,_,_,_,m,_,gap,id)
    assert(id==p["dyom:ai"].actorId and gap==50 and m=="follow")
    seen[p]=true
end
aiTick()
frame(16)
assert(not seen[drivers[1]] and seen[drivers[2]] and seen[drivers[3]] and seen[drivers[4]])
