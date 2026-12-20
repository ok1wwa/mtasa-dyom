-- Lua 5.1. Drive the real recorder and player with a deterministic clock.
dofile("client/replay/data.lua")
local R = DyomReplay
R.saveClip=function() return 1 end
local clip,track = R.newClip(),{}
R.append(clip,track,{t=50,x=0,y=0,z=0})
R.append(clip,track,{t=1050,x=0,y=0,z=0})
R.append(clip,track,{t=1150,x=5,y=0,z=0})
R.append(clip,track,{t=1250,removed=true})
R.append(clip,track,{t=1500,x=90,y=0,z=0})
assert(clip.count==4 and not R.at(track,49))
assert(select(3,R.at(track,900))==0 and select(3,R.at(track,1100))==0.5)
assert(not R.at(track,1250) and R.at(track,1500).x==90 and R.at(track,1200).x==5)
assert(R.angle(350,10,0.5)==360)

local handlers,now,live = {},0,0
root,resourceRoot,localPlayer = {},{},{x=1}
local car = {x=2}
local world = {vehicle={car},ped={},object={},player={localPlayer}}
local function noop() end
addCommandHandler=noop
function addEventHandler(name,target,fn) handlers[name]=fn end
function removeEventHandler(name,target,fn) assert(handlers[name]==fn); handlers[name]=nil end
function getTickCount() return now end
function getElementsByType(kind) return world[kind] end
function isElement(e) return type(e)=="table" and not e.deleted end
function getElementPosition(e) return e.x,0,0 end
function getElementRotation() return 0,0,0 end
function getElementAlpha() return 255 end
function getElementModel(e) return e==localPlayer and 0 or 400 end
localPlayer.top,localPlayer.fat = "shirt",600
function getPedStat(e,stat) if e~=localPlayer then return e[stat] end; return stat==21 and e.fat or 300 end
function setPedStat(e,stat,value) e[stat]=value end
function getPedClothes(e,slot)
    if slot==0 and e.top then return e.top,"torso" end
end
function addPedClothes(e,texture) e.top=texture end
function removePedClothes(e) e.top=nil end
function getPedWeapon(e) return e.item or 0 end
function givePedWeapon(e,item) e.item=item end
function setPedWeaponSlot(e) e.item=0 end
function setPedAnimation(e,block,anim) e.anim=anim; return true end
function setPedAnimationProgress(e,anim,phase) e.phase=phase end
function dxCreateShader() live=live+1; return {kind="shader"} end
function engineApplyShaderToWorldTexture(shader,_,ped) ped.shader=shader end
local cx,cy=100,200
function guiGetScreenSize() return 1000,600 end
function getCursorPosition() return cx/1000,cy/600 end
function setCursorPosition(x,y) cx,cy=x,y end
function getElementDimension() return 1 end
getElementInterior,getCameraInterior,getVehicleOverrideLights = getElementDimension,getElementDimension,getElementDimension
function getVehicleDoorOpenRatio(e,door) return e[door] or 0 end
function setVehicleDoorOpenRatio(e,door,ratio) e[door]=ratio end
function getVehicleColor() return 1,2,3,4 end
function getPedOccupiedVehicle(e) return e.car end
function getPedOccupiedVehicleSeat(e) return e.car and 0 end
function warpPedIntoVehicle(e,v) e.car=v end
function removePedFromVehicle(e) e.car=nil end
function createPed(_,x) live=live+1; return {kind="ped",x=x} end
function createVehicle(model) live=live+1; return {kind="vehicle",model=model} end
function getElementType(e) return e.kind end
function destroyElement(e) live=live-1; e.deleted=true end
function setElementPosition(e,x) e.x=x end
function getCameraMatrix() return 1,2,3,4,5,6 end
for name in ([[
    engineRemoveShaderFromWorldTexture isPedDead getPedMoveState getPedAnimation isVehicleBlown getVehicleEngineState
    setElementAlpha setElementInterior setElementDimension setElementCollisionsEnabled
    setElementFrozen setElementRotation setPedAnimationSpeed getPedControlState getKeyState setVehicleColor setVehicleDamageProof
    setVehiclePanelState setVehicleOverrideLights setVehicleEngineState setCameraInterior
    getCameraTarget setCameraMatrix getCursorAlpha setCursorAlpha dyomCameraBusy
    cancelEvent isMTAWindowActive isChatBoxInputActive
]]):gmatch("%S+") do _G[name]=noop end
local chat,hud=true,{money=false,radar=true,clock=true,weapon=true}
function isChatVisible() return chat end
function showChat(visible) chat=visible end
function isPlayerHudComponentVisible(name) return hud[name]~=false end
function setPlayerHudComponentVisible(name,value) hud[name]=value end
function getVehicleType(vehicle)
    local model=type(vehicle)=="table" and getElementModel(vehicle) or vehicle
    return model==487 and "Helicopter" or "Automobile"
end
function getElementVelocity() return 0,0,0 end
local lastEffect
function createEffect(kind)
    live=live+1
    lastEffect={kind=kind}
    return lastEffect
end
function setEffectSpeed(e,speed) e.speed=speed end
DyomLayout = {setVisible=function() error("Replay must not open the editor") end}
DyomObjectsEditor = {refreshPreviews=noop}
for _,file in ipairs({"camera","skeleton","audio","effects","player","gui","recorder"}) do dofile("client/replay/"..file..".lua") end
local function startRecording(...)
    handlers["dyom:started"](...)
    assert(not handlers.onClientPedsProcessed,"the loading screen must not be recorded")
    handlers["dyom:playStarted"](...)
end
assert(R.enabled == false)
startRecording()
assert(not handlers.onClientPedsProcessed, "missions must not record by default")
handlers["dyom:ended"]()
R.browser = {rows={}, index=1}
R.choose("record")
R.browser = nil
assert(R.enabled)
startRecording()
now,localPlayer.car = 100,car
handlers.onClientPedsProcessed()
handlers["dyom:objective"]("",0,3)
localPlayer.top,localPlayer.fat = nil,100
now,world.vehicle,localPlayer.car = 200,{},nil
handlers.onClientPedsProcessed()
source=localPlayer
now=220
handlers.onClientPlayerDamage(nil,0)
now=250
handlers.onClientPedsProcessed()
now=600
localPlayer.item=24
handlers.onClientPlayerWeaponFire()
handlers.onClientPedsProcessed()
now=850
localPlayer.item=0
handlers.onClientPedDamage(localPlayer,0)
handlers.onClientPedsProcessed()
now=900
handlers["dyom:ended"]()
assert(not handlers.onClientPedsProcessed and R.clip.duration==900 and R.clip.events[1].t==100)
assert(R.clip.tracks[1][2].vehicle==2)
R.play()
local draw = handlers.onClientPreRender
draw(100)
local p = R.playing
assert(p.elements[1].car==p.elements[2] and live==3)
local actor = p.elements[1]
assert(actor.top=="shirt" and actor[21]==600 and actor[23]==300 and actor.shader==p.light)
assert(R.clip.tracks[1][1].look==R.clip.tracks[1][2].look)
R.key("h",true)
assert(p.hidden and not chat and not hud.radar and not hud.weapon and not hud.clock)
handlers.onClientRender()
R.key("h",true)
assert(not p.hidden and chat and hud.radar and hud.weapon and hud.clock and not hud.money)
R.key("space",true)
draw(100)
assert(p.time==100)
R.seek(250)
draw(0)
assert(not p.elements[1].car and live==2)
assert(actor.top==nil and actor[21]==100 and actor.anim=="HIT_front")
R.seek(610)
draw(0)
assert(actor.item==24 and actor.anim=="colt45_fire" and actor.phase>0)
R.seek(870)
draw(0)
assert(actor.item==0 and actor.anim=="FightA_1")
R.seek(100)
draw(0)
assert(p.elements[1].car==p.elements[2] and live==3)
assert(actor.top=="shirt" and actor[21]==600)
R.key("c",true)
draw(0)
local yaw,pitch=p.yaw,p.pitch
cx,cy=540,350
draw(16)
assert(p.yaw<yaw and p.pitch<pitch and cx==500 and cy==300)
for i=1,40 do R.key("mouse_wheel_up",true) end
assert(p.fov==15)
for i=1,40 do R.key("mouse_wheel_down",true) end
assert(p.fov==100)
R.key("home",true)
R.key("=",true)
draw(25)
assert(p.time==50 and not p.elements[1].car)
R.key("backspace",true)
assert(cx==100 and cy==200)
assert(live==0 and not handlers.onClientPreRender and not handlers.onClientRender and not handlers.onClientKey)
local remote={{t=0,hold=100,x=0,y=0,z=0},{t=150,x=3,y=0,z=0}}
assert(select(3,R.at(remote,75))==0.5)
print("Replay outfits, actions, HUD, mouse, FOV, sampling, interpolation, seeking, seats, speed and cleanup passed.")

-- A filmed walk must not leak into the preceding objective or a short local stop.
now,localPlayer.x=1000,1
startRecording()
now,localPlayer.x=1050,5
handlers["dyom:cutscene"]({objective=2})
now=1100
handlers.onClientPedsProcessed()
now,localPlayer.x=1150,6
handlers.onClientPedsProcessed()
handlers["dyom:ended"]()
local filmed=R.clip.tracks[1]
assert(R.clip.events[1].t==50 and R.clip.events[1].label=="Cutscene 2")
assert(select(3,R.at(filmed,49))==0 and R.at(filmed,50).x==5)
assert(select(3,R.at(filmed,75))==0 and select(3,R.at(filmed,125))==0.5)

local played,updated=0,0
function playSound3D(path)
    assert(io.open(path,"rb")):close()
    played=played+1
    return {}
end
function stopSound(e) e.deleted=true end
setSoundPaused,setSoundSpeed,setSoundVolume,setSoundMaxDistance=noop,noop,noop,noop
function blowVehicle(e,explode) assert(not explode); e.wreck=true end
function getElementBoneQuaternion() return 0,0,0,now==2000 and 1 or -1 end
function setElementBoneQuaternion(e,bone,x,y,z,w) assert(math.abs(w)==1) end
function updateElementRpHAnim() updated=updated+1 end
function getPedMoveState() return "walk" end
world.vehicle={car}
now=2000
startRecording()
now,localPlayer.x=2050,7
handlers.onClientPedsProcessed()
now,source=2100,car
handlers.onClientVehicleExplode()
handlers.onClientExplosion(2,0,0)
now=2300
handlers["dyom:ended"]()
R.play()
local frame=handlers.onClientPreRender
frame(25)
handlers.onClientPedsProcessed()
assert(updated==1 and R.playing.elements[1].x==6.5)
frame(90)
assert(played==2 and R.playing.elements[2].wreck)
assert(#R.clip.effects==1 and lastEffect.kind=="explosion_fuel_car")
R.key("space",true)
frame(15)
assert(lastEffect.speed==0)
R.key("space",true)
R.seek(25)
frame(0)
assert(not R.playing.elements[2].wreck and played==2 and lastEffect.deleted)
R.seek(150)
frame(0)
assert(R.playing.elements[2].wreck and played==2)
chat=false
R.key("h",true)
R.stop()
assert(not chat and hud.radar and not hud.money)
assert(not handlers.onClientPedsProcessed and live==0)
print("Replay skeletal interpolation, sound timing and reversible wrecks passed.")

-- The engine's underlying walk can shift the rendered skeleton independently
-- of the ped origin. Simulate this drift plus a crouch with unchanged origin Z.
local hips,drift,rendered=0,0,{}
function getElementBonePosition(e,bone)
    if e==localPlayer then
        local lean=bone==5 and hips<0 and 0.18 or 0
        return e.x+lean,0,hips+(bone==1 and 0 or 0.3)
    end
    return e.x+drift,0,bone==1 and 0 or 0.3
end
function setElementBonePosition(e,bone,x,y,z) rendered[bone]={x,z} end
now,localPlayer.x=3000,0
startRecording()
now,localPlayer.x,hips=3050,0.1,-0.5
handlers.onClientPedsProcessed()
now,localPlayer.x=3100,0.2
handlers.onClientPedsProcessed()
now,localPlayer.x,hips=3150,0.3,0
handlers.onClientPedsProcessed()
now=3200
handlers["dyom:ended"]()
R.play()
local function check(t,x,z)
    R.seek(t)
    handlers.onClientPreRender(0)
    drift=-drift+0.12
    handlers.onClientPedsProcessed()
    assert(not R.playing.elements[1].anim)
    assert(math.abs(rendered[1][1]-x)<0.00001 and rendered[1][2]==z)
    assert(math.abs(rendered[5][2]-z-0.3)<0.00001)
end
check(0,0,0)
for i=1,10 do
    handlers.onClientPreRender(10)
    drift=0.15*(-1)^i
    handlers.onClientPedsProcessed()
    assert(math.abs(rendered[1][1]-i*0.02)<0.00001)
end
check(25,0.05,-0.25)
check(75,0.15,-0.5)
assert(math.abs(rendered[5][1]-0.33)<0.00001)
check(150,0.3,0)
assert(rendered[5][1]==rendered[1][1])
check(25,0.05,-0.25)
R.stop()
print("Replay pelvis height, gait drift and reverse seeking passed.")

local flashes=0
function getPedWeaponMuzzlePosition() return 1,2,3 end
function fxAddGunshot(x,y,z,dx,dy,dz)
    assert(x==1 and y==2 and z==3 and dx==1 and dy==0 and dz==0)
    flashes=flashes+1
end
function getElementVelocity() return 0,0.3,0 end
function isElementInWater() return false end
function getVehicleComponentPosition() return 1,2,3 end
function processLineOfSight() return true,1,2,2.6,nil,0,0,1,28 end
now=4000
startRecording()
now,source=4020,localPlayer
handlers.onClientPlayerWeaponFire(24,0,0,5,2,3)
now=4050
handlers.onClientPedWeaponFire(24,7,5,5,2,3)
now=4300
handlers["dyom:ended"]()
assert(#R.clip.effects==4 and R.clip.effects[4].dx==1)
R.play()
handlers.onClientPreRender(40)
assert(flashes==1 and lastEffect.kind=="prt_sand")
R.seek(100)
handlers.onClientPreRender(10)
assert(flashes==1)
R.stop()
assert(live==0)
print("Native particle events and HUD state restoration passed.")

-- One clock for the host, a guest, an actor and a moving vehicle.
local guest,npc={x=10},{x=20,item=24}
localPlayer.x,car.x=0,30
world.player,world.ped={localPlayer,guest},{npc}
function getElementVelocity() return 0,0,0 end
function getElementBonePosition(e,bone) return e.x,0,bone==1 and 0 or 0.3 end
function setElementBonePosition(e,bone,x)
    if bone==1 then e.pelvis=x end
end
function getPedOccupiedVehicleSeat(e) return e.seat end
function warpPedIntoVehicle(e,v,seat)
    v.seats=v.seats or {}
    assert(not v.seats[seat],"seat still occupied")
    v.seats[seat],e.car,e.seat=e,v,seat
end
function removePedFromVehicle(e)
    e.car.seats[e.seat]=nil
    e.car,e.seat=nil,nil
end
function isPedDoingGangDriveby(e) return e.driveby end
function setPedDoingGangDriveby(e,value) e.driveby=value end
local native
function playSFX3D(archive,bank,index)
    native={archive,bank,index}
    return {}
end
now=5000
startRecording(localPlayer,{guest})
now,source=5020,npc
npc.x=20.4
handlers.onClientPedWeaponFire(24,7,5,5,2,3)
now=5050
localPlayer.x,guest.x,npc.x,car.x=1,11,21,31
handlers.onClientPedsProcessed()
now=5100
guest.driveby=true
guest.car,guest.seat,localPlayer.car,localPlayer.seat=car,1,car,0
handlers.onClientPedsProcessed()
now=5150
guest.driveby=false
guest.seat,localPlayer.seat=0,1
handlers.onClientPedsProcessed()
now=5200
guest.car,guest.seat,guest.x=nil,nil,12
handlers.onClientPedsProcessed()
now=5250
handlers["dyom:ended"]()
local c=R.clip
assert(c.tracks[3][2].actionStart==20 and c.sounds[1].t==20 and c.effects[1].t==20)
R.play()
local function scene(ms)
    handlers.onClientPreRender(ms)
    handlers.onClientPedsProcessed()
end
scene(25)
local copies=R.playing.elements
assert(copies[1].pelvis==0.5 and copies[4].pelvis==10.5)
assert(copies[2].x==30.5 and copies[3].pelvis==20.5 and not copies[3].anim)
assert(native[1]=="genrl" and native[2]==136 and native[3]==6)
playSFX3D=nil
scene(75)
assert(copies[1].seat==0 and copies[4].seat==1 and R.playing.poses[1] and copies[4].driveby)
scene(50)
assert(copies[1].seat==1 and copies[4].seat==0 and not copies[4].driveby)
scene(50)
assert(not copies[4].car and copies[4].pelvis==12)
R.seek(100)
scene(0)
assert(copies[4].driveby and copies[4].seat==1)
R.key("space",true)
R.seek(25)
scene(50)
assert(copies[1].pelvis==0.5 and copies[4].pelvis==10.5 and copies[3].pelvis==20.5)
R.stop()
assert(live==0)
print("Shared pose, action and vehicle clock and same-frame seat swaps passed.")

-- Curved local paths between the regular 50 ms samples, door timing and scale.
local prop={x=30}
function getObjectScale() return 0.4,0.6,0.8 end
function setObjectScale(e,x,y,z) e.scale={x,y,z} end
function createObject() live=live+1; return {kind="object"} end
function getElementPosition(e) return e.x,e.y or 0,0 end
function setElementPosition(e,x,y,z) e.x,e.y=x,y end
function getElementVelocity() return 0,0,0 end
world.object,world.player,world.ped={prop},{localPlayer},{}
localPlayer.car,localPlayer.seat,localPlayer.x=nil,nil,0
car.x,car.y=0,0
now=6000
startRecording()
now,localPlayer.y=6025,0.15
handlers.onClientPedsProcessed()
now,localPlayer.x,car[2]=6050,0.15,1
handlers.onClientPedsProcessed()
now,localPlayer.car,localPlayer.seat=6100,car,0
handlers.onClientPedsProcessed()
now,car.y,car[2]=6125,0.5,0.5
handlers.onClientPedsProcessed()
now,car.x,car[2]=6150,0.5,0
handlers.onClientPedsProcessed()
now,car.x,car[5]=6200,12,1
handlers.onClientPedsProcessed()
now=6300
handlers["dyom:ended"]()
R.play()
local p=R.playing
R.key("space",true)
local function at(t)
    R.seek(t)
    handlers.onClientPreRender(0)
    return p.elements[2]
end
local v=at(25)
assert(p.elements[1].y==0.15 and p.elements[1].x==0)
assert(p.elements[3].scale[1]==0.4 and p.elements[3].scale[3]==0.8)
assert(v[2]==0.5 and at(100)[2]==1 and p.elements[1].car==v)
at(125)
assert(v[2]==0.5 and v.x==0 and v.y==0.5)
assert(at(175).x==0.5 and at(200).x==12 and v[5]==1)
at(25)
assert(v[2]==0.5 and v[5]==0)
R.key("c",true)
local moving=true
function getKeyState(key) return moving and (key=="e" or key=="arrow_l") end
local z,yaw=p.z,p.yaw
R.key("b",true)
R.camera(p,0.1)
assert(math.abs(p.z-z-0.2)<1e-6 and math.abs(p.yaw-yaw-0.04)<1e-6)
R.key("m",true)
z=p.z
R.camera(p,0.1)
assert(p.z>z and p.z<z+0.2)
moving=false
z=p.z
R.camera(p,0.1)
assert(p.z>z and p.time==25 and p.rate==1)
R.key("m",true)
z=p.z
R.camera(p,0.1)
assert(p.z==z)
R.stop()
assert(live==0)
print("Local paths, door ratios, object scale and independent slow/smooth camera passed.")

-- The lid and visible tray props follow the vehicle and reconstruct on seek.
local prop={x=2,y=0}
function getObjectScale() return 0.5,0.5,0.5 end
function getElementAttachedTo(e) return e.parent end
function attachElements(e,parent,x,y,z) e.parent,e.offset=parent,{x,y,z}; return true end
local showProp=false
DyomTrunk={visitVisibleProps=function(visit)
    if showProp then visit(prop,car,0,-1,0.5,0,0,0) end
end}
world.vehicle,world.object={car},{}
car[1]=0
local hour,minute,weather,minuteDuration=19,20,4,1250
function getTime() return hour,minute end
function getWeather() return weather end
function getMinuteDuration() return minuteDuration end
function setTime(h,m) hour,minute=h,m end
function setWeather(w) weather=w end
function setMinuteDuration(d) minuteDuration=d end
now=7000
startRecording()
now=7010
handlers["dyom:env"](8,8,15)
now,car[1],showProp=7050,1,true
handlers.onClientPedsProcessed()
now=7100
handlers["dyom:env"](12,-1,0)
now,car[1],showProp=7150,0,false
handlers.onClientPedsProcessed()
now=7200
handlers["dyom:ended"]()
R.play()
assert(hour==8 and minute==15 and weather==8)
R.key("space",true)
local function at(t)
    R.seek(t)
    handlers.onClientPreRender(0)
end
at(25)
assert(R.playing.elements[2][1]==0.5 and not R.playing.elements[3])
at(75)
assert(R.playing.elements[3].parent==R.playing.elements[2] and R.playing.elements[3].offset[2]==-1)
at(160)
assert(weather==12 and hour==8 and R.playing.elements[2][1]==0 and not R.playing.elements[3])
at(75)
assert(weather==8 and R.playing.elements[3].parent==R.playing.elements[2])
R.stop()
assert(hour==19 and minute==20 and weather==4 and minuteDuration==1250 and live==0)
print("Replay trunk lid, contents and the mission environment survive seeking.")

-- Native projectile samples become render-only objects, including after seek.
local rocket={x=0,y=0}
function getProjectileType(e) assert(e==rocket); return 19 end
now=8000
startRecording()
now,source=8010,rocket
handlers.onClientProjectileCreation(localPlayer)
now,rocket.x=8030,4
handlers.onClientPedsProcessed()
now,rocket.x=8050,8
handlers.onClientPedsProcessed()
now,rocket.deleted=8070,true
handlers.onClientPedsProcessed()
now=8100
handlers["dyom:ended"]()
local rocketId=#R.clip.tracks
assert(R.clip.tracks[rocketId].kind=="rocket")
assert(R.clip.tracks[rocketId][1].rz==-90 and R.clip.tracks[rocketId][2].rx==0)
R.play()
R.key("space",true)
local function rocketAt(t)
    R.seek(t)
    handlers.onClientPreRender(0)
    return R.playing.elements[rocketId]
end
assert(not rocketAt(0))
assert(rocketAt(20).x==2 and rocketAt(40).x==6)
assert(not rocketAt(70))
assert(rocketAt(30).x==4)
R.stop()
assert(live==0)
print("Replay rocket flight interpolates and disappears on the recording timeline.")

-- Shared and personal weapon pickups use the same timeline as engine starts.
local shared,personal,health={x=4,model=348},{x=8,model=355},{x=12,model=1240}
local previousGetModel=getElementModel
function getElementModel(e) return e.model or previousGetModel(e) end
function setElementRotation(e,_,_,rz) e.rz=rz end
function getVehicleEngineState(e) return e.engine or false end
function dyomVisitPersonalPickups(visit)
    if not personal.deleted then visit(personal) end
end
car.engine=false
world.pickup={}
now=9000
startRecording()
now,world.pickup,car.engine=9050,{shared,health},true
handlers.onClientPedsProcessed()
now,world.pickup,personal.deleted=9100,{},true
handlers.onClientPedsProcessed()
now=9200
handlers["dyom:ended"]()
local starts=0
for _,cue in ipairs(R.clip.sounds) do
    if cue.name=="engine_start" then
        starts=starts+1
        assert(cue.t==50)
    end
end
assert(starts==1)
R.play()
local p=R.playing
local function pickups(t)
    R.seek(t)
    handlers.onClientPreRender(0)
    local models={}
    for id,track in ipairs(R.clip.tracks) do
        if track.kind=="pickup" and p.elements[id] then models[track[1].model]=p.elements[id].rz end
    end
    return models
end
local angle=75*360/2048
local visible=pickups(75)
assert(visible[348]==angle and visible[355]==angle and visible[1240]==angle)
R.key("space",true)
handlers.onClientPreRender(50)
assert(p.time==75 and p.elements[3].rz==angle)
R.key("space",true)
R.key("-",true)
handlers.onClientPreRender(20)
assert(p.time==85 and p.elements[3].rz==85*360/2048)
assert(not next(pickups(125)))
assert(pickups(75)[348]==angle)
R.stop()
assert(live==0)
print("Replay weapon pickups and single engine start timing passed.")

-- Reload is edge-triggered and the running engine remains spatial on playback.
world.vehicle,world.pickup={car},{}
function isPedReloadingWeapon(e) return e.reloading end
function getElementVelocity(e) return e==car and 0.45 or 0,0,0 end
localPlayer.item,localPlayer.reloading,car.engine=24,false,true
now=10000
startRecording()
now,localPlayer.reloading=10050,true
handlers.onClientPedsProcessed()
now=10100
handlers.onClientPedsProcessed()
now,localPlayer.reloading=10150,false
handlers.onClientPedsProcessed()
now=10200
handlers["dyom:ended"]()
local reloads=0
for _,cue in ipairs(R.clip.sounds) do
    if cue.name=="reload" then reloads=reloads+1; assert(cue.t==50) end
end
assert(reloads==1)
local loop,heardReload
function playSound3D(path,x,y,z,repeatSound)
    assert(io.open(path,"rb")):close()
    local sound={}
    if path:find("engine_loop",1,true) then
        assert(repeatSound)
        loop=sound
    elseif path:find("reload",1,true) then heardReload=true end
    return sound
end
function setSoundPaused(sound,paused) sound.paused=paused end
function setSoundSpeed(sound,speed) sound.rate=speed end
R.play()
handlers.onClientPreRender(75)
assert(heardReload and loop and loop.rate>1 and not loop.paused)
R.key("space",true)
handlers.onClientPreRender(0)
assert(loop.paused)
R.seek(100)
assert(loop.deleted)
R.stop()
assert(live==0)
print("Replay reload timing and spatial engine loop pause and cleanup passed.")

-- Keep the native helicopter engine, without car sounds even in older clips.
local heli={x=2,model=487,engine=false}
world.vehicle={heli}
now=10500
startRecording()
now,heli.engine=10550,true
handlers.onClientPedsProcessed()
now=10700
handlers["dyom:ended"]()
for _,cue in ipairs(R.clip.sounds) do assert(cue.name~="engine_start") end
local frame=R.at(R.clip.tracks[2],50)
assert(frame.model==487 and frame.engine and frame.driveSpeed)
R.clip.sounds={{name="engine_start",t=50,x=frame.x,y=frame.y,z=frame.z,interior=frame.interior}}
loop=nil
R.play()
handlers.onClientPreRender(75)
assert(not loop and not next(R.playing.sounds) and not next(R.playing.engines))
R.stop()
world.vehicle={car}
assert(live==0)
print("Replay helicopter skips car ignition and engine loop.")

-- A tank's visual proxy must never become a second vehicle track.
local proxy={x=3,model=22001}
world.vehicle={car,proxy}
DyomRhino={isVisual=function(e) return e==proxy end, originalAlpha=getElementAlpha}
local variant="red"
DyomOptions={dualStats={}}
local released=false
DyomMissionModels={
    base=function(e) return e==car and 411 or getElementModel(e) end,
    captureModel=function(_,e) if e==car then return variant end end,
    replayModel=function(p,_,dir,key)
        p.modelSlots=p.modelSlots or {}
        return {id=key=="red" and 25001 or 25002}
    end,
    releaseReplay=function() released=true end
}
now=10800
startRecording()
now,variant=10850,"blue"
handlers.onClientPedsProcessed()
now=10950
handlers["dyom:ended"]()
local recorded=R.clip.tracks[2]
assert(#R.clip.tracks==2 and recorded[1].model==411 and recorded[1].variant=="red")
assert(recorded[2].variant=="blue" and select(3,R.at(recorded,25))==0)
R.play()
handlers.onClientPreRender(10)
local firstCar=R.playing.elements[2]
assert(firstCar.model==25001)
handlers.onClientPreRender(60)
assert(firstCar.deleted and R.playing.elements[2].model==25002)
R.seek(0)
handlers.onClientPreRender(0)
assert(R.playing.elements[2].model==25001)
R.stop()
assert(released and live==0)
world.vehicle,DyomMissionModels,DyomRhino={car},nil,nil
print("Replay records only logical cars and recreates variants after a seek.")

-- Record two custom peds, a weapon on the ground and the temporary
-- right/left props. Only the ground object should get its own track.
do
    local actor={x=3,item=22,[69]=1000}
    local pickup={x=2,model=346}
    local right,left={},{}
    local previousPed,previousObject,previousSet=createPed,createObject,setElementModel
    function setElementModel(e,id) e.model=id; return true end
    function createPed(model,x)
        local e=previousPed(model,x)
        e.model=model
        return e
    end
    function createObject(model)
        local e=previousObject(model)
        e.model=model
        return e
    end
    world.vehicle,world.ped,world.object={},{actor},{pickup,right,left}
    localPlayer.item=22
    local chosen="red"
    local ids={hero=24001,guard=24002,red=24003,blue=24004}
    DyomOptions={dualStats={[22]=69},weaponModel=function(item) assert(item==22); return 346 end}
    DyomWeaponVariants={
        isHandProp=function(e) return e==right or e==left end,
        bind=function(e,slot) e.held=slot and slot.id end,
    }
    DyomMissionModels={
        base=function(e) return e==pickup and 346 or 7 end,
        captureModel=function(_,e,weapon)
            if weapon then
                if e==actor then return "blue" end
                return chosen
            end
            return e==actor and "guard" or e==localPlayer and "hero" or "red"
        end,
        replayModel=function(p,_,dir,key,base)
            assert(dir=="actors" and base==7 or dir=="weapons" and base==346)
            p.modelSlots=p.modelSlots or {}
            return {id=assert(ids[key])}
        end,
        releaseReplay=noop
    }
    now=10950
    startRecording()
    now,chosen=11000,"blue"
    handlers.onClientPedsProcessed()
    now,chosen=11050,nil
    handlers.onClientPedsProcessed()
    now=11100
    handlers["dyom:ended"]()
    assert(#R.clip.tracks==3 and R.clip.tracks[1][1].weaponVariant=="red")
    R.play()
    handlers.onClientPreRender(5)
    local hero,guard,ground=unpack(R.playing.elements)
    assert(hero.model==ids.hero and guard.model==ids.guard and ground.model==ids.red)
    assert(hero.held==ids.red and guard.held==ids.blue and guard[69]==1000)
    handlers.onClientPreRender(50)
    assert(hero.held==ids.blue and not hero.deleted)
    handlers.onClientPreRender(50)
    assert(not hero.held and hero.item==22)
    R.seek(0)
    handlers.onClientPreRender(0)
    assert(hero.held==ids.red)
    R.stop()
    assert(live==0)
    createPed,createObject,setElementModel=previousPed,previousObject,previousSet
    DyomOptions,DyomMissionModels,DyomWeaponVariants=nil,nil,nil
    world.vehicle,world.ped,world.object={car},{},{}
    localPlayer.item=24
    print("Replay skins, hand prop exclusion, dual skill, weapon switches and rewind passed.")
end

-- Record both perspectives, including the guest returning under a new handle.
do
    local oldPed,oldSet=createPed,setElementModel
    local mate,back={x=6,item=24},{x=8,item=24}
    local skins={ [localPlayer]=24101,[mate]=24102,[back]=24102 }
    local guns={ [localPlayer]=24201,[mate]=24202,[back]=24203 }
    world.vehicle,world.player={},{localPlayer,mate}
    DyomOptions={dualStats={},weaponModel=function() return 348 end}
    DyomWeaponVariants={bind=function(e,slot) e.held=slot and slot.id end}
    DyomMissionModels={
        base=function() return 7 end,
        captureModel=function(_,e,weapon)
            if weapon then return guns[e] end
            return skins[e],7
        end,
        replayModel=function(_,_,dir,key,base)
            assert(dir=="actors" and base==7 or dir=="weapons" and base==348)
            return {id=key}
        end
    }
    function createPed(model,x)
        -- One custom ID is rejected and the other silently returns a base ped.
        if model==skins[mate] then return false end
        local e=oldPed(model,x)
        e.model=7
        return e
    end
    function setElementModel(e,model)
        e.model,e.item,e.held=model,nil,nil
        return true
    end
    for _,asHost in ipairs({true,false}) do
        world.player={localPlayer,mate}
        now=12000
        startRecording(asHost and localPlayer or mate,{asHost and mate or localPlayer})
        now=12050
        handlers["dyom:partnerLeft"](mate)
        handlers.onClientPedsProcessed()
        world.player={localPlayer,back}
        now=12100
        handlers["dyom:partnerJoined"](back)
        handlers.onClientPedsProcessed()
        now=12200
        handlers["dyom:ended"]()
        assert(#R.clip.tracks==3)
        R.play()
        handlers.onClientPreRender(5)
        local me,other=unpack(R.playing.elements)
        assert(me.model==skins[localPlayer] and me.held==guns[localPlayer])
        assert(other.model==skins[mate] and other.held==guns[mate])
        other.model,other.item,other.held=7,nil,nil
        handlers.onClientPreRender(0)
        assert(other.model==skins[mate] and other.item==24 and other.held==guns[mate])
        handlers.onClientPreRender(55)
        assert(other.deleted and not R.playing.elements[2])
        handlers.onClientPreRender(60)
        local joined=R.playing.elements[3]
        assert(joined.model==skins[back] and joined.held==guns[back])
        R.seek(0)
        handlers.onClientPreRender(0)
        assert(joined.deleted and R.playing.elements[2].held==guns[mate])
        R.stop()
        assert(live==0)
    end
    createPed,setElementModel=oldPed,oldSet
    DyomOptions,DyomMissionModels,DyomWeaponVariants=nil,nil,nil
    world.vehicle,world.player={car},{localPlayer}
    print("Both co-op perspectives restore partner skins and weapons across reset, rejoin and rewind.")
end

-- Mission tracks restore their offset on seek, independently of other replay sounds.
DyomAudio={isYoutube=function(url) return url:find("youtube",1,true)~=nil end}
local audio={url="mission_asset_cache/abcd.ogg",sound={},loop=true}
function getSoundPosition() return 1.5 end
function getSoundLength() return 8 end
function setSoundPosition(e,position) e.position=position end
local soundtrack
function playSound(url,loop)
    assert(url==audio.url and loop)
    soundtrack={}
    return soundtrack
end
car.engine=false
now=11000
startRecording()
now=11100
R.missionSoundChanged(audio,0.5)
R.missionSoundChanged(audio,0.5)
now=11300
R.missionSoundChanged(audio,0)
now=11400
handlers["dyom:ended"]()
assert(#R.clip.missionAudio==1 and R.clip.missionAudio[1].untilTime==300)
R.play()
handlers.onClientPreRender(150)
assert(math.abs(soundtrack.position-1.55)<1e-8)
R.key("n",true)
assert(soundtrack.deleted and R.missionAudioMuted)
R.seek(200)
handlers.onClientPreRender(20)
assert(soundtrack.deleted)
R.key("n",true)
handlers.onClientPreRender(10)
assert(not soundtrack.deleted and math.abs(soundtrack.position-1.63)<1e-8)
handlers.onClientPreRender(80)
assert(soundtrack.deleted)
R.stop()
assert(live==0)
print("Replay mission audio records once, seeks to the correct offset and mutes independently.")

-- Exercise the separate object editor and its delayed post-mission rebuild.
local pending
function setTimer(fn) pending=fn end
addEvent,triggerServerEvent,bindKey=noop,noop,noop
setObjectScale,setElementDoubleSided=noop,noop
function createObject(model) live=live+1; return {model=model} end
function createBlip() live=live+1; return {} end
DyomObjects={}
dofile("client/objects_editor.lua")
local editor=DyomObjectsEditor
editor.rows()[1]={model=1318,sound={},x=0,y=0,z=0}
triggerServerEvent("dyom:editor",resourceRoot,true)
pending()
assert(live==2)
startRecording()
handlers["dyom:ended"]()
pending()
assert(live==2)
R.clip=R.newClip()
R.clip.duration=100
R.clip.tracks[1]={kind="object",{t=0,model=1318,x=1,y=2,z=3,rx=0,ry=0,rz=0,alpha=255,interior=0}}
R.play()
pending()
assert(live==1) -- only the replay shader
handlers.onClientPreRender(10)
assert(live==2 and R.playing.elements[1].model==1318)
R.stop()
assert(live==2)
triggerServerEvent("dyom:editor",resourceRoot,false)
assert(live==0)
print("Editor sound markers and blips stay hidden during replay. Real arrow props survive.")

local changes={}
R.append(clip,changes,{t=0,x=0,y=0,z=0,mount=1})
R.append(clip,changes,{t=100,x=0,y=0,z=0})
R.append(clip,changes,{t=200,x=1,y=0,z=0,broken=true})
R.append(clip,changes,{t=300,x=2,y=0,z=0,broken=true,interior=1})
assert(#changes==4 and not R.at(changes,100).mount)
for _,time in ipairs({50,150,250}) do assert(select(3,R.at(changes,time))==0) end
