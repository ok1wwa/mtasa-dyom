-- Exercise the real render and input handlers with deterministic MTA frames.
localPlayer,root,resourceRoot = {},{},{}
local handlers,enabled,masked = {},true,false
local model,bones,position = 7,{}, {1,2,3}
local controls,weapon = {},0
local target,matrix = localPlayer,{1,-2,4,1,2,4}
local restores,frames = 0,0
local orbitYaw,orbitPitch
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
    if type(p)=="number" then
        -- MTA's coordinate overload turns around the player pivot. Unlike
        -- the element overload it must not take ownership of the camera.
        local dx,dy,dz=p-position[1],y-position[2],z-position[3]-0.6
        orbitYaw=math.atan2(dx,dy)
        orbitPitch=math.atan2(dz,math.sqrt(dx*dx+dy*dy))
        return true
    end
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
-- GTA's headless flag triggers bloody effects, even if changed only locally.
local externalHeadless,collapsed,missingBone=false,{},nil
function isPedHeadless(p) assert(p==localPlayer); return externalHeadless end
function setPedHeadless() error("FPP must not remove body parts") end
function getElementBoneMatrix(p,bone)
    assert(p==localPlayer and bone>=5 and bone<=8 and not collapsed[bone])
    if bone==missingBone then return false end
    return {{0,1,0,0},{-1,0,0,0},{0,0,1,0},{bone,model,3,1}}
end
function setElementBoneMatrix(p,bone,ax,ay,az,bx,by,bz,cx,cy,cz,x,y,z)
    assert(p==localPlayer and not externalHeadless)
    assert(x==bone and y==model and z==3,"moved a bone or restored a previous skin")
    assert(ax==0 and az==0 and by==0 and bz==0 and cx==0 and cy==0)
    if collapsed[bone] then
        assert(ay==1 and bx==-1 and cz==1,"did not restore the animated pose")
        collapsed[bone]=nil
    else
        assert(ay==0 and bx==0 and cz==0,"head was not hidden")
        collapsed[bone]=true
    end
    masked=collapsed[8] or false
    return true
end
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
local car,seat,task,driveby,toggle,physicalSeat,subtask
function getPedTask() return task,subtask end
function isPedInVehicle() if physicalSeat~=nil then return physicalSeat end; return car~=nil end
function isElement(v) return v and not v.deleted end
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
    assert(ignored==(car or localPlayer) or ignored==source)
    if cover and z==3.35 and ty>3 then return true,x,3,z end
    if wall and y<wall and ty>=wall then
        local t=(wall-y)/(ty-y)
        return true,x+t*(tx-x),wall,z+t*(tz-z)
    end
    return false
end
dofile("client/view_settings.lua")
function getWeaponProperty() return 75 end
dofile("client/fpp_shots.lua")
function DyomView.drawHeading() end
function DyomView.firstPerson(on) if on~=nil then enabled=on end; return enabled end
function DyomView.firstPersonFov() return 96 end
dofile("client/first_person.lua")
local pre,mouse = handlers.onClientPreRender,handlers.onClientCursorMove
local drawBones,hudPass = handlers.onClientPedsProcessed,handlers.onClientHUDRender
-- Inspect the character during world rendering, then finish the HUD pass
-- before the following frame. Some tests interrupt a frame before the HUD.
local function render(ms)
    hudPass()
    assert(not next(collapsed))
    pre(ms)
    drawBones()
end
local function near(a,b) assert(math.abs(a-b)<0.0001,a.." ~= "..b) end
local function skin(id,height,size)
    if model~=id then collapsed,masked={},false end
    model = id
    bones[8],bones[5] = {1,2,3+height},{1,2,3+height-size}
end

render(16)
assert(frames==0 and not masked)
handlers["dyom:started"]()
render(16)
assert(frames==0) -- waiting for a skeleton
bones[8]={1,2,3} -- MTA's invalid bone fallback
render(16)
assert(frames==0)
bones[4]={1,2,3.2} -- upper torso must not be mistaken for the neck
skin(7,0.65,0.20)
render(16)
assert(frames==1 and masked and matrix[8]==96 and clip==0.1)
near(matrix[2],2.17)
near(matrix[3],3.694)
for bone=5,8 do assert(collapsed[bone]) end
drawBones() -- never save the collapsed pose
hudPass()
assert(not next(collapsed))
render(16)
pre(16) -- HUD pass skipped
assert(not next(collapsed))
drawBones()
-- Live custom skin change and crouching. No stale calibration from skin 7.
skin(20007,0.92,0.25)
missingBone=6
render(16)
assert(not collapsed[6] and masked)
missingBone=nil
near(matrix[3],3.975)
near(matrix[2],2.2125)
skin(20007,0.30,0.25)
render(16)
assert(matrix[3]<3.975 and matrix[3]>3.355)
render(500)
near(matrix[3],3.355)
-- Smooth side-to-side head animation, but keep up with player movement.
bones[8][1],bones[5][1]=1.1,1.1
render(16)
near(matrix[1],1+.1*(1-math.exp(-16/45)))
position[1],bones[8][1],bones[5][1]=2,2.1,2.1
render(16)
near(matrix[1],2+.1*(1-math.exp(-32/45)))
position[1],bones[8][1],bones[5][1]=1,1,1
render(500)
wall=2.18
render(16)
near(matrix[2],2.08)
wall=2.02
render(16)
assert(target==localPlayer and not masked)
wall=nil
render(16)
mouse(nil,nil,1350,450) -- discard first delta
render(16)
near(matrix[1],1)
-- A cumulative burst followed by a recenter and a second burst.
for i=1,2 do
    mouse(nil,nil,820,450)
    mouse(nil,nil,860,450)
    mouse(nil,nil,800+math.pi/4/0.0018,450)
    mouse(nil,nil,800,450)
end
render(16)
near(matrix[4]-matrix[1],10*math.sin(math.pi/2*(1-math.exp(-16/20))))
render(16)
near(matrix[4]-matrix[1],10*math.sin(math.pi/2*(1-math.exp(-32/20))))
render(220)
near(matrix[4]-matrix[1],10)
mouse(nil,nil,800-math.pi/2/0.0018,450)
render(32)
near(matrix[4]-matrix[1],10*math.sin(math.pi/2*math.exp(-32/20)))
mouse(nil,nil,800+math.pi/2/0.0018,450)
local beforeReverse=matrix[4]-matrix[1]
render(8)
assert(matrix[4]-matrix[1]>beforeReverse)
mouse(nil,nil,800,-1000)
render(240)
near(matrix[6]-matrix[3],10*math.sin(math.rad(80)))
position={100,250,3}
render(16)
assert(target==localPlayer and not masked and clip==0.9) -- stale skeleton after teleport
position={1,2,3}
externalHeadless=true
render(16)
enabled=false
render(16)
assert(target==localPlayer and externalHeadless and not masked)
externalHeadless,enabled=false,true
render(16)
handlers["dyom:ended"]()
assert(not masked and target==localPlayer)
-- Missions and rejoin, cutscene chains, trunk close, scripted walks.
handlers["dyom:started"]()
render(16)
busy=true
render(16)
assert(not masked and target==localPlayer)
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
assert(masked)
-- A server spectate target and an unrelated script's matrix win immediately.
local partner={}
local previous=restores
target,down,clip=partner,true,0.5
render(16)
assert(not masked and restores==previous and target==partner and clip==0.5)
down=false
render(16)
assert(target==partner)
target=localPlayer
render(16)
assert(masked)
matrix[1]=matrix[1]+1
render(16)
assert(not masked and not target and previous==restores)
target=localPlayer
render(16)
cursor=true
render(16)
command()
cursor=false
render(16)
assert(not enabled and not masked and target==localPlayer)
command()
render(16)
assert(masked)
handlers["dyom:banner"]()
handlers["dyom:ended"]()
render(16)
assert(target==localPlayer and not masked)
handlers["dyom:started"]()
render(16)
assert(masked)
handlers.onClientResourceStop()
assert(not masked and target==localPlayer)
-- A mission override survives suspension and /fpp without modifying preferences.
enabled=false
handlers["dyom:started"](partner,{},"Forced",false,true)
render(16)
assert(masked and matrix[8]==96 and not enabled)
command()
render(16)
assert(masked and not enabled)
busy=true
render(16)
assert(not masked and target==localPlayer)
busy=false
render(16)
assert(masked)
handlers["dyom:banner"]()
assert(not masked and target==localPlayer)
handlers["dyom:started"]()
render(16)
assert(not masked and not enabled)
enabled=true
handlers["dyom:started"](partner,{},"Forced",false,true)
command()
assert(enabled)
handlers["dyom:ended"]()
-- A seat is measured from live bones, including after a 90 degree turn.
dofile("client/driveby.lua")
handlers["dyom:started"]()
task="TASK_COMPLEX_ENTER_CAR_AS_DRIVER"
render(16)
assert(not masked)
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
render(32)
assert(matrix[5]<matrix[2]-5)
render(4000)
near(matrix[5],matrix[2])
weapon=29
toggle()
assert(driveby and target==localPlayer and not masked)
render(16)
assert(not masked)
toggle()
render(16)
assert(masked)
seat=1
render(16)
assert(target==localPlayer and not masked)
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
assert(not masked)
car.m[3][3],car.kind=1,"Boat"
render(16)
assert(not masked)
car,seat,weapon=nil,nil,0
position={1,2,3}
skin(13,0.65,0.18)
render(16)
assert(masked)
handlers["dyom:ended"]()
-- A real GTA task moves the skeleton between a standing and a seated pose.
-- Network occupancy changes a frame later. Never release the camera in between.
do
    local function moveHead(x,z)
        position={x,2,3}
        bones[8],bones[5]={x,2,z},{x,2,z-0.2}
    end
    local function transfer(kind,id,side)
        local vehicle={kind=kind,m={{1,0,0},{0,1,0},{0,0,1},{1,2,3}}}
        source=vehicle
        local outside=1+side*1.35
        local inside=kind=="Automobile" and 1+side*.4 or 1
        local height=kind=="Automobile" and 3.55 or 4.35
        moveHead(outside,3.8)
        matrix={1,-2,4,1,2,4}
        handlers["dyom:started"]()
        local count=restores
        local function step(ms)
            render(ms)
            assert(masked and not target and clip==0.1 and restores==count,kind)
        end
        step(16)
        controls.enter_exit=true
        step(16)
        handlers.onClientVehicleStartEnter(partner,id)
        handlers.onClientVehicleStartEnter(localPlayer,id)
        step(100)
        near(matrix[1],outside) -- no turn while waiting for the server
        controls.enter_exit=false
        task=id==0 and "TASK_COMPLEX_ENTER_CAR_AS_DRIVER" or "TASK_COMPLEX_ENTER_CAR_AS_PASSENGER"
        step(16)
        local firstTurn=(matrix[4]-matrix[1])*side
        assert(firstTurn<0 and firstTurn>-1)
        moveHead(1+side*.95,3.51)
        step(110)
        assert((matrix[4]-matrix[1])*side<firstTurn and matrix[3]<3.6)
        moveHead(inside,height)
        physicalSeat=true
        step(16)
        subtask="TASK_SIMPLE_CAR_DRIVE_TIMED"
        step(16)
        car,seat=vehicle,id
        step(16)
        assert(math.abs(matrix[4]-matrix[1])>0.01)
        task,subtask,physicalSeat=nil,nil,nil
        step(300)
        near(matrix[1],inside)
        near(matrix[3],height+.04)
        near(matrix[5]-matrix[2],10)
        handlers.onClientVehicleStartExit(localPlayer,id)
        task="TASK_COMPLEX_LEAVE_CAR"
        step(50)
        moveHead(outside,3.8)
        physicalSeat=false
        step(90)
        assert((matrix[4]-matrix[1])*side>0)
        task=nil
        step(16)
        car,seat,physicalSeat=nil,nil,nil
        step(16)
        step(350)
        near(matrix[3],3.844)
        near(matrix[6]-matrix[3],0)
        handlers["dyom:ended"]()
        assert(not masked and target==localPlayer and clip==0.5)
    end
    transfer("Automobile",0,-1)
    transfer("Automobile",3,1)
    transfer("Bike",0,-1)
    transfer("BMX",0,-1)
    transfer("Quad",0,-1)
    moveHead(1,3.65)
    matrix={1,-2,4,1,2,4}
    handlers["dyom:started"]()
    render(16)
    local count=restores
    handlers.onClientVehicleStartEnter(localPlayer,0)
    render(2100) -- denied
    assert(masked and restores==count)
    handlers.onClientVehicleStartEnter(localPlayer,0)
    task="TASK_COMPLEX_ENTER_CAR_AS_DRIVER"
    render(80)
    task=nil -- cancelled
    render(16)
    render(300)
    near(matrix[5]-matrix[2],10)
    assert(masked and restores==count)
    handlers.onClientVehicleStartEnter(localPlayer,0)
    task="TASK_COMPLEX_ENTER_CAR_AS_DRIVER"
    render(16)
    source.deleted=true
    render(16)
    assert(not masked and target==localPlayer and clip==0.5)
    task,source=nil,nil
    handlers["dyom:ended"]()
    skin(13,0.65,0.18)
end
print("First-person vehicle transitions, riders, passengers and cancellations passed.")
-- Firearms use the native aim ray, not a second damage or shooting system.
local function releaseKeys()
    controls.aim_weapon,controls.fire=false,false
    render(16)
    assert(masked and not target)
end
local hud,draws,projected,ex=true,{},nil,1
local offscreen,noRay,noMuzzle,rotation,heading,reloading
function isPedReloadingWeapon(p) assert(p==localPlayer); return reloading end
function setPedRotation(p,value) assert(p==localPlayer); heading=value end
local shotTime,impactX=1000,764
-- Low-memory fallback retains the native aim point without a screen copy.
function dxCreateScreenSource() return false end
function dxGetStatus() return {SettingAspectRatio="auto"} end
function getTickCount() return shotTime end
function getPedWeaponMuzzlePosition() if not noMuzzle then return 1,2.6,3.35 end end
function getPedTargetStart() if not noRay then return 1,2.6,3.65 end end
function getPedTargetEnd() return ex,52,3.65 end
function setPedCameraRotation(p,angle) assert(p==localPlayer); rotation=angle; return true end
function isPlayerHudComponentVisible(key) assert(key=="crosshair"); return hud end
function setPlayerHudComponentVisible(key,on) assert(key=="crosshair"); hud=on; return true end
function getScreenFromWorldPosition(x,y,z)
    projected={x,y,z}
    if x==7 and y==18 and z==1 then return impactX,460 end
    if not offscreen then return 842,412 end
end
function tocolor(_,g) return g end
function dxDrawRectangle(x,y,w,h,color)
    draws[#draws+1]={x=x+w/2,y=y+h/2,color=color}
end
local function checkSight(x,y,warning,shotX)
    draws,projected={},nil
    hudPass()
    handlers.onClientRender()
    assert(not target and not hud and #draws==(warning and 4 or 8)+(shotX and 2 or 0))
    assert((draws[2].x+draws[4].x)/2==x and draws[2].y==y)
    assert(draws[2].color==(warning and 185 or 255))
    if not warning then
        assert(draws[6].x==x and (draws[6].y+draws[8].y)/2==y)
    end
    if shotX then
        local dot=draws[#draws]
        assert(dot.color==225 and dot.x==shotX and dot.y==460)
    end
end
matrix={1,-2,4,1,2,4}
handlers["dyom:started"]()
-- Start with both buttons held. Missing shot data must never latch third person.
local beforeBurst=restores
weapon,controls.aim_weapon,controls.fire,noRay=31,true,true,true
render(16)
assert(masked and not hud)
checkSight(800,450,true)
assert(not projected)
noRay,noMuzzle=false,true
render(16)
checkSight(842,412)
assert(projected[2]==52)
noMuzzle=false
for _,id in ipairs({22,23,24,25,26,27,28,29,30,31,32,33,38}) do
    weapon=id
    render(16)
    assert(masked and not hud and not target)
    checkSight(842,412)
end
weapon=31
wall=4
render(16)
checkSight(842,412)
assert(projected[2]==4)
wall=nil
-- The eye clears the wall but the muzzle does not.
cover=true
render(16)
checkSight(842,412,true)
cover=false
render(16)
checkSight(842,412)
-- A sharp turn, a lost projection and a reload, all within the same burst.
ex,offscreen=100,true
render(16)
checkSight(800,450,true)
ex,offscreen,controls.fire=1,false,false
mouse(nil,nil,800,450)
mouse(nil,nil,800+math.pi/2/0.0018,450)
render(240)
near(rotation,-90)
checkSight(842,412)
-- The rooftop shot: look down, then up. GTA must get the same pitch
-- and yaw as the view even with a nonzero offset from the head bone.
near(orbitYaw,math.pi/2)
near(orbitPitch,0)
mouse(nil,nil,800,450+math.rad(24)/0.0018)
render(240)
near(orbitPitch,math.rad(-24))
near(matrix[6]-matrix[3],10*math.sin(orbitPitch))
near(orbitYaw,math.pi/2)
controls.fire=true
local shot=handlers.onClientPlayerWeaponFire
shot(30,60,30,7,18,1) -- different weapon
checkSight(842,412)
noMuzzle=true -- preserve reported impact when barrel data is unavailable
shot(31,60,30,7,18,1)
noMuzzle=false
checkSight(842,412,false,764)
shotTime,impactX=1149,700
mouse(nil,nil,800,450-math.rad(40)/0.0018)
render(240)
near(orbitPitch,math.rad(16))
checkSight(842,412,false,700)
shotTime=1150
checkSight(842,412)
shot(31,59,29,7,18,1)
weapon=30
render(16)
checkSight(842,412)
weapon=31
render(16)
shot(31,58,28,7,18,1)
controls.aim_weapon,controls.fire=false,true
render(16)
assert(not target and masked and hud and restores==beforeBurst)
-- Repeated RMB taps while firing the M4 must never restore the chase camera.
for i=1,3 do
    controls.aim_weapon=true
    render(16)
    checkSight(842,412)
    controls.aim_weapon=false
    render(16)
    assert(not target and masked and hud and restores==beforeBurst)
end
releaseKeys()
for _,id in ipairs({0,4,16}) do
    weapon,controls.aim_weapon=id,true
    render(16)
    assert(not target and hud and masked)
    releaseKeys()
end
for _,id in ipairs({34,35,36,43}) do
    weapon,controls.aim_weapon=id,true
    render(16)
    assert(target==localPlayer and hud and not masked)
    weapon=31 -- resume FPP even if aim is still held
    render(16)
    assert(not target and not hud and masked)
    releaseKeys()
end
hud,weapon,controls.aim_weapon=false,31,true
render(16)
draws={}
handlers.onClientRender()
assert(#draws==0 and not target)
handlers["dyom:ended"]()
assert(not hud and not masked)
hud=true
handlers["dyom:started"]()
releaseKeys()
controls.aim_weapon=true
render(16)
assert(not hud and masked)
handlers.onClientResourceStop()
assert(hud and not masked and target==localPlayer)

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
    assert(name=="dyom:interactMission" and v==sedan and target==localPlayer and not masked)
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
assert(not masked)
handlers["dyom:trunkRejected"]()
render(16)
assert(masked)
handlers.onClientKey("e",true)
handlers["dyom:trunkOpened"](sedan,42)
now=300
handlers.onClientRender()
assert(cursor and not target and not masked)
handlers["dyom:trunkClosed"](42,true)
assert(not cursor and dyomTrunkCameraBusy() and not dyomTrunkCapturesInteract())
function dyomInputUses() return true end
now=549
handlers.onClientRender()
render(16)
assert(not masked and dyomTrunkCameraBusy())
now=550
handlers.onClientRender()
assert(target==localPlayer and not dyomTrunkCameraBusy())
render(16)
assert(masked and clip==0.1)
fp["dyom:ended"]()
assert(clip==0.5 and not masked)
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
assert(target==partner and not masked,"trunk close replaced spectate target")
fp["dyom:ended"]()

-- Simulate GTA's offset gun ray independently of the camera controller.
-- Verify both the world-space direction and the pixel after the HUD pass.
function dyomTrunkCameraBusy() return false end
local function checkCenteredAim(width,height,fov,aspect)
    local ratio=aspect and 16/9 or width/height
    local slope
    local surface,failed,section
    function guiGetScreenSize() return width,height end
    function DyomView.firstPersonFov() return fov end
    function dxGetStatus() return {SettingAspectRatio=aspect or "auto"} end
    local shader,viewport
    function dxCreateShader(path)
        assert(path=="client/ui/fpp_aim.fx")
        if width~=2560 then return false end
        shader={}
        return shader
    end
    function dxSetShaderValue(fx,key,a,b,c)
        assert(fx==shader)
        if key=="scene" then assert(a==surface)
        elseif key=="pixel" then assert(a==1/width and b==1/height)
        else
            assert(key=="viewport")
            viewport={a*width,b*height,c*width,c*height}
        end
        return true
    end
    function dxDrawImage(x,y,w,h,fx)
        assert(fx==shader and x==0 and y==0 and w==width and h==height)
        section=viewport
        return true
    end
    function dxCreateScreenSource(w,h)
        assert(not surface and w==width and h==height)
        surface={}
        return surface
    end
    function dxUpdateScreenSource(s,now) assert(s==surface and now); return not failed end
    function dxDrawImageSection(x,y,w,h,u,v,cw,ch,s)
        assert(s==surface and x==0 and y==0 and w==width and h==height)
        assert(u>=0 and v>=0 and u+cw<=width and v+ch<=height)
        section={u,v,cw,ch}
        return true
    end
    function destroyElement(s)
        if s==shader then shader=nil else assert(s==surface); surface=nil end
    end
    local front,right,up
    local function ray(range)
        local result={}
        for i=1,3 do
            result[i]=matrix[i]+range*(front[i]+slope*(.06*right[i]+.20*up[i]/ratio))
        end
        return unpack(result)
    end
    function getPedTargetStart() return ray(.4) end
    function getPedTargetEnd() return ray(75) end
    function getScreenFromWorldPosition(x,y,z)
        local function dot(axis)
            return (x-matrix[1])*axis[1]+(y-matrix[2])*axis[2]+(z-matrix[3])*axis[3]
        end
        local depth=dot(front)
        return width*.5*(1+dot(right)/(slope*depth)),height*.5*(1-dot(up)*ratio/(slope*depth)),depth
    end
    handlers,controls,weapon,target,matrix={}, {},30,localPlayer,{1,-2,4,1,2,4}
    dofile("client/first_person.lua")
    handlers["dyom:started"]()
    handlers.onClientPreRender(16)
    local move=handlers.onClientCursorMove
    move(nil,nil,width/2,height/2)
    local prevYaw,prevPitch=0,0
    for _,angle in ipairs({-45,-24,0,20,60}) do
        local yaw,pitch=math.rad(angle+40),math.rad(angle)
        move(nil,nil,width/2+(yaw-prevYaw)/.0018,height/2-(pitch-prevPitch)/.0018)
        prevYaw,prevPitch=yaw,pitch
        controls.aim_weapon=false
        handlers.onClientPreRender(240)
        local resting=matrix
        handlers.onClientHUDRender()
        assert(DyomView.aimCrop and hud)
        local centre={math.sin(yaw)*math.cos(pitch),math.cos(yaw)*math.cos(pitch),math.sin(pitch)}
        controls.aim_weapon,controls.fire=true,true
        handlers.onClientPreRender(16)
        slope=math.tan(math.rad(matrix[8])*0.5)
        near(rotation,-math.deg(orbitYaw))
        -- Quick aim pitch and player heading are distinct from the
        -- off-axis GPU projection. Neither should jump on a button press.
        for i=1,8 do near(matrix[i],resting[i]) end
        near(orbitYaw,yaw)
        near(heading,(-math.deg(yaw))%360)
        near(orbitPitch+math.atan(.20*slope/ratio),pitch)
        local cameraYaw=math.atan2(matrix[4]-matrix[1],matrix[5]-matrix[2])
        local cameraPitch=math.asin((matrix[6]-matrix[3])/10)
        local sy,cy=math.sin(cameraYaw),math.cos(cameraYaw)
        local sp,cp=math.sin(cameraPitch),math.cos(cameraPitch)
        front,right,up={sy*cp,cy*cp,sp},{cy,-sy,0},{-sy*sp,-cy*sp,cp}
        local endPoint={ray(10)}
        local len=math.sqrt(1+slope^2*(.06^2+(.20/ratio)^2))
        for i=1,3 do
            near(front[i],(matrix[i+3]-matrix[i])/10)
            near(centre[i],(endPoint[i]-matrix[i])/(10*len))
        end
        draws,section={},nil
        handlers.onClientHUDRender()
        local x,y=getScreenFromWorldPosition(unpack(endPoint))
        near(slope*section[3]/width,math.tan(math.rad(fov)*0.5))
        near((x-section[1])/section[3],.5)
        near((y-section[2])/section[4],.5)
        if angle~=0 then
            -- A horizontal discharge in fixed camera mode must resolve
            -- against the actual centre even at ultrawide FOV.
            handlers.onClientPlayerWeaponFire(30,60,30,1+50*math.sin(yaw),2+50*math.cos(yaw),3.35)
            local hit=assert(DyomView.correctedShot)
            assert((hit.z-matrix[3])*pitch>0)
        else
            handlers.onClientPlayerWeaponFire(30,60,30,unpack(endPoint))
            assert(not DyomView.correctedShot)
        end
        handlers.onClientRender()
        assert(not target and not hud and #draws==10 and draws[2].color==255)
        near((draws[2].x+draws[4].x)/2,width/2)
        near((draws[6].y+draws[8].y)/2,height/2)
        near(draws[10].x,width/2)
        near(draws[10].y,height/2)
    end
    move(nil,nil,width/2-prevYaw/.0018,height/2+prevPitch/.0018)
    handlers.onClientPreRender(240)
    local forward=matrix[2]
    -- The right hand sits right of and below the eye. Converge on a
    -- surface 5 m away, without deflecting the rendered view.
    local previousMuzzle=getPedWeaponMuzzlePosition
    function getPedWeaponMuzzlePosition() return 1.24,2.6,3.35 end
    wall=7.6
    handlers.onClientPreRender(16)
    near(orbitYaw,math.atan2(-.24,5))
    near(orbitPitch+math.atan(.20*slope/ratio),math.atan2(matrix[3]-3.35,math.sqrt(25+.24^2)))
    near(heading,-math.deg(orbitYaw))
    wall=3.7
    handlers.onClientPreRender(16)
    near(orbitYaw,-math.rad(6))
    near(orbitPitch+math.atan(.20*slope/ratio),math.rad(6))
    wall=2.8
    handlers.onClientPreRender(16)
    near(orbitYaw,0)
    wall=nil
    getPedWeaponMuzzlePosition=previousMuzzle
    -- During reload the camera pulls back smoothly and the crosshair
    -- and old impact disappear until the weapon is ready.
    reloading,draws,heading=true,{},nil
    handlers.onClientPreRender(16)
    local start=matrix[2]
    assert(start<forward and start>position[2] and not heading)
    handlers.onClientHUDRender()
    handlers.onClientRender()
    assert(#draws==0 and not target)
    handlers.onClientPreRender(250)
    assert(matrix[2]<start and matrix[2]>=position[2])
    reloading=false
    handlers.onClientPreRender(550)
    near(matrix[2],forward)
    move(nil,nil,width/2+100,height/2)
    handlers.onClientPreRender(10)
    near(orbitYaw,.18*(1-math.exp(-10/18)))
    -- At maximum downward input never invert the camera or aim below
    -- the lowest possible visible ray, even on a narrow monitor.
    move(nil,nil,width/2,height/2+1000)
    handlers.onClientPreRender(240)
    local downPitch=math.asin((matrix[6]-matrix[3])/10)
    local rayZ=(math.sin(downPitch)+.20*slope/ratio*math.cos(downPitch))
        /math.sqrt(1+slope^2*(.06^2+(.20/ratio)^2))
    near(math.asin(rayZ),orbitPitch+math.atan(.20*slope/ratio))
    failed=true
    handlers.onClientPreRender(16)
    handlers.onClientHUDRender()
    assert(not DyomView.aimCrop and not surface and not shader)
    handlers.onClientResourceStop()
    assert(hud and target==localPlayer)
end
for _,fov in ipairs({70,96,120}) do
    checkCenteredAim(2560,1080,fov)
    checkCenteredAim(1920,1080,fov)
    checkCenteredAim(1024,768,fov)
    checkCenteredAim(2560,1080,fov,"16:9")
end
print("Centred FPP aiming at different pitches, aspect ratios and FOVs passed.")
