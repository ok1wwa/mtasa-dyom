-- Run from the repository root with Lua 5.1: the police on the host's game. Drivers are driven every frame by
-- the pursuit driver, officers on foot walk to the driver's door of a car that stands still and ask the server
-- to pull the driver out, and police helicopters fire at the player only above 3 stars.
local function noop() end
resourceRoot,root,localPlayer={},{},{kind="player",x=0,y=0,z=10,vel={0,0,0}}
DyomCombat={}
function guiGetScreenSize() return 1920,1080 end
local handlers,timers={},{}
addEvent,addCommandHandler=noop,noop
function addEventHandler(name,_,fn) handlers[name]=handlers[name] or {}; table.insert(handlers[name],fn) end
function setTimer(fn,ms,times) if times==0 then timers[#timers+1]={fn=fn,ms=ms} end return {} end
local function fire(name,src,...) source=src; for _,fn in ipairs(handlers[name] or {}) do fn(...) end end
local function tick(ms) for _,t in ipairs(timers) do if t.ms==ms then t.fn() end end end
local now=10000
function getTickCount() return now end
dofile("modules/options.lua")
dofile("modules/wanted.lua")
dofile("vehicles/vehicle_doors.lua")
dofile("client/wanted_ai.lua")

local elements={[localPlayer]=true}
function isElement(e) return elements[e]==true end
function getDistanceBetweenPoints3D(a,b,c,x,y,z) return math.sqrt((a-x)^2+(b-y)^2+(c-z)^2) end
function getElementType(e) return e.kind or "vehicle" end
function getElementPosition(e) return e.x,e.y,e.z end
function getElementVelocity(e) return unpack(e.vel or {0,0,0}) end
function setElementVelocity(e,x,y,z) e.vel={x,y,z} end
function getElementData(e,k) return e[k] end
function setElementData(e,k,v) e[k]=v end
function getElementDimension() return 5 end
function getElementInterior() return 0 end
function getPedOccupiedVehicle(p) return p.car end
function getPedOccupiedVehicleSeat(p) return p.seat end
function getVehicleOccupant(v,seat) return v[seat] end
function getVehicleType() return "Automobile" end
function getVehicleMaxPassengers() return 3 end
function isPedInVehicle(p) return p.car~=nil end
setPedDoingGangDriveby,setPedAimTarget=function() end,function() end
function isPedDead() return false end
function isVehicleBlown() return false end
function getElementHealth() return 1000 end
function isElementSyncer() return true end
function isElementStreamedIn() return true end
function getElementAlpha() return 255 end
function isLineOfSightClear() return true end
function getElementsByType() return {localPlayer} end
function getElementMatrix(e) return {{1,0,0},{0,1,0},{0,0,1},{e.x,e.y,e.z}} end
function getElementBoundingBox() return -1,-2.4,-0.5,1,2.4,1 end
function getPedWeapon() return 22 end
function getPedTotalAmmo() return 50 end
setPedControlState,setPedAnalogControlState,setElementRotation,attachElements=noop,noop,noop,noop
setElementInterior,setElementDimension,setElementAlpha=noop,noop,noop
local served={}
function triggerServerEvent(name,_,a,b) served[#served+1]={name,a,b} end
local moved
DyomCombat.isGun=function() return true end
DyomCombat.gunfight=noop
DyomCombat.melee=noop
DyomCombat.moveTo=function(ped,st,x,y,tx,ty) moved={tx,ty} end
local function add(e) elements[e]=true; return e end

fire("dyom:started",resourceRoot)
local function stars(n) fire("dyom:wantedSync",resourceRoot,n,false,false,0) end

-- 1. a police car: registered for the per-frame pursuit driver, which drives it
stars(2)
local cop=add({kind="ped",x=0,y=-80,z=10,["dyom:police"]={tier=2,accuracy=30}})
local car=add({x=0,y=-80,z=10,vel={0,0,0}})
cop.car,cop.seat,car[0]=car,0,cop
localPlayer.x,localPlayer.y=0,0
local myCar=add({x=0,y=0,z=10,vel={0.3,0,0}})
localPlayer.car,localPlayer.seat,myCar[0]=myCar,0,localPlayer
fire("onClientElementStreamIn",cop)
assert(DyomPoliceAI.cops[cop],"the officer is tracked once streamed in")
local driven={}
local realDrive=dyomPursuitDrive
function dyomPursuitDrive(ped,veh,target,dist,mode) driven[#driven+1]={ped,veh,target,mode} end
tick(200)
fire("onClientPreRender",root,16)
fire("onClientPreRender",root,16)
assert(#driven==2 and driven[1][1]==cop and driven[1][2]==car and driven[1][3]==localPlayer and driven[1][4]=="ram",
    "the police car is driven every frame by the pursuit driver")
now=now+600
fire("onClientPreRender",root,16)
assert(#driven==2,"a driver the 200 ms loop stopped refreshing is let go")
print("Police drivers use the mission chasers' pursuit driver every frame.")

-- 2. an officer on foot pulls the driver out of a car that stands still
dyomPursuitDrive=realDrive
fire("onClientElementStreamOut",cop)
local foot=add({kind="ped",x=-12,y=0,z=10,["dyom:police"]={tier=2,accuracy=30,foot=true}})
fire("onClientElementDataChange",foot,"dyom:police")
assert(DyomPoliceAI.cops[foot])
myCar.vel={0,0,0}
tick(200)                 -- the car starts standing still
now=now+1500
tick(200)
assert(moved and moved[1]<0,"the officer walks to the driver's (left) door")
assert(#served==0 or served[#served][1]~="dyom:copDrag","no drag from 12 m away")
foot.x,foot.y=-2,0
tick(200)
assert(served[#served][1]=="dyom:copDrag" and served[#served][2]==foot and served[#served][3]==localPlayer,
    "at the door the officer asks the server to pull the driver out")
local asked=#served
stars(5)
now=now+5000
moved=nil
tick(200)
assert(#served==asked or served[#served][1]~="dyom:copDrag","not above 4 stars")
print("Officers on foot go to the driver's door of a standing car and pull the driver out, up to 4 stars.")

-- 3. police helicopters fire only above 3 stars
local weapons={}
function createWeapon(kind) local w=add({kind="weapon",model=kind}); weapons[#weapons+1]=w; return w end
local state
function setWeaponState(w,s) state=s end
function setWeaponTarget(w,t) w.target=t end
setWeaponProperty,setWeaponFlags=noop,noop
function destroyElement(e) elements[e]=nil end
function getElementType(e) return e.kind or "vehicle" end
local pilot=add({kind="ped",x=0,y=20,z=40,["dyom:police"]={tier=3,isHeli=true}})
local heli=add({x=0,y=20,z=40,model=497})
pilot.car,pilot.seat,heli[0]=heli,0,pilot
fire("onClientElementStreamIn",pilot)
localPlayer.car=nil
stars(3)
tick(200)
assert(#weapons==0,"no gunfire at 3 stars")
stars(4)
tick(200)
assert(#weapons==1 and weapons[1].target==localPlayer and weapons[1]["dyom:heliGun"],"a gun under the helicopter at 4 stars")
local fired=false
for i=1,40 do now=now+200; tick(200); if state=="firing" then fired=true end end
assert(fired,"it fires in bursts")
stars(3)
tick(200)
assert(not isElement(weapons[1]),"the gun goes when the level drops to 3")
print("Police helicopters shoot at players above 3 stars.")
