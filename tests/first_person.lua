-- Exercise the real render and input handlers with deterministic MTA frames.
localPlayer,root,resourceRoot = {},{},{}
local handlers,enabled,headless = {},true,false
local model,bones,position = 7,{}, {1,2,3}
local controls,weapon = {},0
local target,matrix = localPlayer,{1,-2,4,1,2,4}
local restores,frames = 0,0
local dead,frozen,down,cursor,busy,wall = false,false,false,false,false,nil

function addEventHandler(name,_,fn) handlers[name]=fn end
function guiGetScreenSize() return 1600,900 end
local clip=0.9
function getNearClipDistance() return clip end
function setNearClipDistance(distance) clip=distance; return true end
function getCameraTarget() return target end
function getCameraMatrix() return unpack(matrix) end
function setCameraMatrix(...)
    frames,target,matrix = frames+1,false,{...}
    return true
end
function setCameraTarget(p,y,z)
    if type(p)=="number" then assert(target==localPlayer and y and z); return true end
    assert(p==localPlayer)
    restores,target = restores+1,p
    return true
end
function getElementPosition() return unpack(position) end
function getElementModel() return model end
function getPedBonePosition(p,bone)
    assert(p==localPlayer)
    if bones[bone] then return unpack(bones[bone]) end
    return false
end
function isPedHeadless() return headless end
function setPedHeadless(p,b) assert(p==localPlayer); headless=b; return true end
function isPedDead() return dead end
function isElementFrozen() return frozen end
function isElementAttached() return false end
function getElementData(_,key) assert(key=="dyom:incapacitated"); return down end
function isCursorShowing() return cursor end
function isMTAWindowActive() return false end
function isPlayerMapVisible() return false end
local trunk,route,walk,command
function dyomTrunkCameraBusy() return trunk end
function dyomPlayerRouteActive() return route end
function dyomLegacyWalkActive() return walk end
function isPedWearingJetpack() return false end
function getPedAnimation() return false end
function addCommandHandler(name,fn) assert(name=="fpp"); command=fn end
function outputChatBox() end
function dyomCameraBusy() return busy end
function dyomVehicleWorkshopOpen() return false end
local car,seat,task,driveby,toggle
function getPedTask() return task end
function isPedInVehicle() return car~=nil end
function getPedOccupiedVehicle() return car or false end
function getPedOccupiedVehicleSeat() return seat end
function getVehicleType(v) return v.kind end
function getElementMatrix(v) return v.m end
function getElementBoundingBox() return -1,-2,-1,1,2,1 end
function isPedDoingGangDriveby() return driveby end
function setPedDoingGangDriveby(_,on) driveby=on; return true end
function getVehicleOccupant() return localPlayer end
function getPedWeaponSlot() return 4 end
function getPedTotalAmmo() return 80 end
function setPedWeaponSlot() end
function bindKey(_,_,fn) toggle=fn end
function setTimer() end
dofile("vehicles/vehicle_doors.lua")
function getPedWeapon() return weapon end
function getPedControlState(_,key) return controls[key] end
local cover
function processLineOfSight(x,y,z,tx,ty,tz,_,_,_,_,_,_,_,_,ignored)
    assert(ignored==(car or localPlayer))
    if cover and z==3.35 and ty>3 then return true,x,3,z end
    if wall and y<wall and ty>=wall then
        local t=(wall-y)/(ty-y)
        return true,x+t*(tx-x),wall,z+t*(tz-z)
    end
    return false
end
dofile("client/view_settings.lua")
function DyomView.firstPerson(on) if on~=nil then enabled=on end; return enabled end
function DyomView.fov() return 96 end
dofile("client/first_person.lua")
local render,mouse = handlers.onClientPreRender,handlers.onClientCursorMove
local function near(a,b) assert(math.abs(a-b)<0.0001,a.." ~= "..b) end
local function skin(id,height,size)
    model = id
    bones[8],bones[5] = {1,2,3+height},{1,2,3+height-size}
end

render(16)
assert(frames==0 and not headless)
handlers["dyom:started"]()
render(16)
assert(frames==0) -- waiting for a skeleton
bones[8]={1,2,3} -- MTA's invalid bone fallback
render(16)
assert(frames==0)
bones[4]={1,2,3.2} -- upper torso must not be mistaken for the neck
skin(7,0.65,0.20)
render(16)
assert(frames==1 and headless and matrix[8]==96 and clip==0.1)
near(matrix[2],2.17)
near(matrix[3],3.694)
-- Live custom skin change and crouching. No stale calibration from skin 7.
skin(20007,0.92,0.25)
render(16)
near(matrix[3],3.975)
near(matrix[2],2.2125)
skin(20007,0.30,0.25)
render(16)
assert(matrix[3]<3.975 and matrix[3]>3.355)
render(500)
near(matrix[3],3.355)
wall=2.18
render(16)
near(matrix[2],2.08)
wall=2.02
render(16)
assert(target==localPlayer and not headless)
wall=nil
render(16)
mouse(nil,nil,1350,450) -- discard first delta
render(16)
near(matrix[1],1)
for i=1,2 do mouse(nil,nil,800+math.pi/4/0.0018,450) end
render(33)
near(matrix[4]-matrix[1],10)
mouse(nil,nil,800,-1000)
render(16)
near(matrix[6]-matrix[3],10*math.sin(math.rad(80)))
position={100,250,3}
render(16)
assert(target==localPlayer and not headless and clip==0.9) -- stale skeleton after teleport
position={1,2,3}
headless=true
render(16)
enabled=false
render(16)
assert(target==localPlayer and headless) -- preserve a pre-existing headless skin
headless,enabled=false,true
render(16)
handlers["dyom:ended"]()
assert(not headless and target==localPlayer)
-- Missions and rejoin, cutscene chains, trunk close, scripted walks.
handlers["dyom:started"]()
render(16)
busy=true
render(16)
assert(not headless and target==localPlayer)
local before=frames
for i=1,2 do render(16) end
busy,trunk=false,true
render(16)
trunk,walk=false,true
render(16)
walk,route=false,true
render(16)
route,dyomGunnerActive=false,true
render(16)
assert(frames==before)
dyomGunnerActive=false
render(16)
assert(headless)
-- A server spectate target and an unrelated script's matrix win immediately.
local partner={}
local previous=restores
target,down,clip=partner,true,0.5
render(16)
assert(not headless and restores==previous and target==partner and clip==0.5)
down=false
render(16)
assert(target==partner)
target=localPlayer
render(16)
assert(headless)
matrix[1]=matrix[1]+1
render(16)
assert(not headless and not target and previous==restores)
target=localPlayer
render(16)
cursor=true
render(16)
command()
cursor=false
render(16)
assert(not enabled and not headless and target==localPlayer)
command()
render(16)
assert(headless)
handlers["dyom:banner"]()
handlers["dyom:ended"]()
render(16)
assert(target==localPlayer and not headless)
handlers["dyom:started"]()
render(16)
assert(headless)
handlers.onClientResourceStop()
assert(not headless and target==localPlayer)
-- A seat is measured from live bones, including after a 90 degree turn.
dofile("client/driveby.lua")
handlers["dyom:started"]()
task="TASK_COMPLEX_ENTER_CAR_AS_DRIVER"
render(16)
assert(not headless)
task=nil
car,seat = {kind="Automobile",m={{1,0,0},{0,1,0},{0,0,1},{1.4,2,3}}},0
target=car
skin(10,0.8,0.20)
render(16)
near(matrix[1],1)
near(matrix[2],2.14)
near(matrix[3],3.84)
near(matrix[5]-matrix[2],10)
car.m={{0,-1,0},{1,0,0},{0,0,1},{20,10,3}}
position={20,10.4,3}
bones[8],bones[5]={20,10.4,3.8},{20,10.4,3.6}
render(16)
near(matrix[1],20.14)
near(matrix[2],10.4)
near(matrix[4]-matrix[1],10)
controls.vehicle_look_left=true
render(16)
near(matrix[5]-matrix[2],10)
controls.vehicle_look_left=false
mouse(nil,nil,1000,450)
mouse(nil,nil,1200,450)
render(16)
assert(matrix[5]<matrix[2]-5)
render(4000)
near(matrix[5],matrix[2])
weapon=29
toggle()
assert(driveby and target==localPlayer and not headless)
render(16)
assert(not headless)
toggle()
render(16)
assert(headless)
seat=1
render(16)
assert(target==localPlayer and not headless)
bones[8],bones[5]={20,9.6,3.98},{20,9.6,3.78}
render(16)
near(matrix[2],9.6)
near(matrix[3],3.91) -- roof clearance
mouse(nil,nil,800,450)
mouse(nil,nil,1200,450)
render(4000)
assert(matrix[5]<matrix[2]-5) -- passenger keeps looking to the side
car.m[3][3]=-1
render(16)
assert(not headless)
car.m[3][3],car.kind=1,"Bike"
render(16)
assert(not headless)
car,seat,weapon=nil,nil,0
position={1,2,3}
skin(13,0.65,0.18)
render(16)
assert(headless)
handlers["dyom:ended"]()
-- Firearms use the native aim ray, not a second damage or shooting system.
local function releaseKeys()
    controls.aim_weapon,controls.fire=false,false
    render(16)
    assert(headless and not target)
end
local hud,draws,projected,ex,offscreen=true,0,nil,1,false
function getPedWeaponMuzzlePosition() return 1,2.6,3.35 end
function getPedTargetStart() return 1,2.6,3.65 end
function getPedTargetEnd() return ex,52,3.65 end
function isPlayerHudComponentVisible(key) assert(key=="crosshair"); return hud end
function setPlayerHudComponentVisible(key,on) assert(key=="crosshair"); hud=on; return true end
function getScreenFromWorldPosition(x,y,z)
    projected={x,y,z}
    if not offscreen then return 842,412 end
end
function tocolor() return 123 end
function dxDrawRectangle(x,y,w,h)
    assert(x+w/2==842 and y+h/2==412)
    draws=draws+1
end
matrix={1,-2,4,1,2,4}
handlers["dyom:started"]()
weapon=22
render(16)
assert(headless and hud)
controls.aim_weapon=true
render(16)
handlers.onClientRender()
assert(headless and not hud and draws==2 and projected[2]==52)
controls.fire=true
for id=22,33 do
    weapon=id
    render(16)
    handlers.onClientPlayerWeaponFire(id,29,6,1,52,3.65,false,1,2.6,3.35)
    assert(headless and not hud)
end
wall=4
render(16)
handlers.onClientRender()
assert(projected[2]==4 and not hud)
wall=nil
releaseKeys()
assert(hud)
-- The eye clears the wall but the muzzle does not.
controls.aim_weapon=true
cover=true
render(16)
assert(target==localPlayer and not headless and hud)
cover=false
render(16)
assert(target==localPlayer)
releaseKeys()
-- Missing or divergent native rays must not leave a false sight.
controls.aim_weapon,ex=true,100
render(16)
assert(target==localPlayer and hud)
ex=1
releaseKeys()
controls.aim_weapon,offscreen=true,true
render(16)
handlers.onClientRender()
assert(target==localPlayer and hud)
offscreen=false
releaseKeys()
controls.aim_weapon=true
render(16)
handlers.onClientPlayerWeaponFire(33,29,6,40,3,3.65,false,1,2.6,3.35)
assert(target==localPlayer and hud)
releaseKeys()
controls.fire=true
render(16)
assert(target==localPlayer and not headless)
releaseKeys()
for _,id in ipairs({0,4,16,34,35,36,43}) do
    weapon,controls.aim_weapon=id,true
    render(16)
    assert(target==localPlayer and hud and not headless)
    releaseKeys()
end
hud,weapon,controls.aim_weapon=false,31,true
render(16)
handlers["dyom:ended"]()
assert(not hud and not headless)
hud=true
handlers["dyom:started"]()
releaseKeys()
controls.aim_weapon=true
render(16)
assert(not hud and headless)
handlers.onClientResourceStop()
assert(hud and not headless and target==localPlayer)

print("First-person camera passed.")

-- Use the actual trunk handlers. Its camera remains busy for 250 ms after
-- closing, even though the cursor and interaction keys are already free.
local fp=handlers
handlers={}
local sedan={m={{1,0,0},{0,1,0},{0,0,1},{1,5.3,3}}}
local now,requested=0,false
function getTickCount() return now end
function isElement(v) return v==sedan or v==localPlayer end
function getElementModel(v) return v==sedan and 405 or model end
function isElementStreamedIn() return true end
function getElementDimension() return 1 end
function getElementInterior() return 0 end
function getElementData(v,k) if v==sedan and k=="dyom:trunk" then return {} end return false end
function getElementsByType() return {sedan} end
function getElementVelocity() return 0,0,0 end
function isVehicleBlown() return false end
function getVehicleDoorState() return 0 end
function getVehicleComponentPosition() return 0,-2,0.7 end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
function isLineOfSightClear() return true end
function guiGetInputEnabled() return false end
function addEvent() end
function getWeaponNameFromID() return "weapon" end
function showCursor(on) cursor=on end
function cancelEvent() end
function isControlEnabled() return true end
function toggleControl() end
function triggerServerEvent(name,_,v)
    assert(name=="dyom:interactMission" and v==sedan and target==localPlayer and not headless)
    requested=true
end
dofile("modules/options.lua")
dofile("vehicles/vehicle_trunk.lua")
dofile("client/vehicle_trunk.lua")
fp["dyom:started"]()
handlers["dyom:started"]()
releaseKeys()
handlers.onClientKey("e",true)
assert(requested and dyomTrunkCameraBusy())
render(16)
assert(not headless)
handlers["dyom:trunkRejected"]()
render(16)
assert(headless)
handlers.onClientKey("e",true)
handlers["dyom:trunkOpened"](sedan,42)
now=300
handlers.onClientRender()
assert(cursor and not target and not headless)
handlers["dyom:trunkClosed"](42,true)
assert(not cursor and dyomTrunkCameraBusy() and not dyomTrunkCapturesInteract())
function dyomInputUses() return true end
now=549
handlers.onClientRender()
render(16)
assert(not headless and dyomTrunkCameraBusy())
now=550
handlers.onClientRender()
assert(target==localPlayer and not dyomTrunkCameraBusy())
render(16)
assert(headless and clip==0.1)
fp["dyom:ended"]()
assert(clip==0.5 and not headless)
print("Trunk rejection, live transition and return to FPP passed.")

-- Co-op spectating can start during a close animation.
dyomInputUses=nil
fp["dyom:started"]()
render(16)
handlers.onClientKey("e",true)
handlers["dyom:trunkOpened"](sedan,43)
now=850
handlers.onClientRender()
handlers["dyom:trunkClosed"](43,true)
target,down=partner,true
handlers.onClientRender()
render(16)
assert(target==partner and not headless,"trunk close replaced spectate target")
fp["dyom:ended"]()
