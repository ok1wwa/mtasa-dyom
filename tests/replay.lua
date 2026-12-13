-- Lua 5.1. Drive the real recorder and player with a deterministic clock.
dofile("client/replay/data.lua")
local R = DyomReplay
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
function addEventHandler(name,target,fn) handlers[name]=fn end
function removeEventHandler(name,target,fn) assert(handlers[name]==fn); handlers[name]=nil end
function getTickCount() return now end
function setTimer(fn) handlers.sample=fn; return fn end
function isTimer(t) return t==handlers.sample end
function killTimer() handlers.sample=nil end
function getElementsByType(kind) return world[kind] end
function isElement(e) return type(e)=="table" and not e.deleted end
function getElementPosition(e) return e.x,0,0 end
function getElementRotation() return 0,0,0 end
function getElementAlpha() return 255 end
function getElementModel() return 400 end
function getElementDimension() return 1 end
getElementInterior,getCameraInterior,getVehicleOverrideLights = getElementDimension,getElementDimension,getElementDimension
function getVehicleColor() return 1,2,3,4 end
function getPedOccupiedVehicle(e) return e.car end
function getPedOccupiedVehicleSeat(e) return e.car and 0 end
function warpPedIntoVehicle(e,v) e.car=v end
function removePedFromVehicle(e) e.car=nil end
function createPed(_,x) live=live+1; return {kind="ped",x=x} end
function createVehicle() live=live+1; return {kind="vehicle"} end
function getElementType(e) return e.kind end
function destroyElement(e) live=live-1; e.deleted=true end
function setElementPosition(e,x) e.x=x end
function getCameraMatrix() return 1,2,3,4,5,6 end
for name in ([[
    isPedDead getPedMoveState getPedAnimation isVehicleBlown getVehicleEngineState
    setElementAlpha setElementInterior setElementDimension setElementCollisionsEnabled
    setElementFrozen setElementRotation setPedAnimation setVehicleColor setVehicleDamageProof
    setVehiclePanelState setVehicleOverrideLights setVehicleEngineState setCameraInterior
    getCameraTarget setCameraMatrix getCursorAlpha setCursorAlpha dyomCameraBusy
    cancelEvent isMTAWindowActive isChatBoxInputActive
]]):gmatch("%S+") do _G[name]=noop end
DyomLayout = {setVisible=noop}
R.clearPreview,R.restorePreview = noop,noop
for _,file in ipairs({"camera","player","gui","recorder"}) do dofile("client/replay/"..file..".lua") end
handlers["dyom:started"]()
now,localPlayer.car = 100,car
handlers.sample()
handlers["dyom:objective"]("",0,3)
now,world.vehicle,localPlayer.car = 200,{},nil
handlers.sample()
now=300
handlers["dyom:ended"]()
assert(not handlers.sample and R.clip.duration==300 and R.clip.events[1].t==100)
assert(R.clip.tracks[1][2].vehicle==2)
R.play()
local draw = handlers.onClientPreRender
draw(100)
local p = R.playing
assert(p.elements[1].car==p.elements[2] and live==2)
R.key("space",true)
draw(100)
assert(p.time==100)
R.seek(250)
draw(0)
assert(not p.elements[1].car and live==1)
R.seek(100)
draw(0)
assert(p.elements[1].car==p.elements[2] and live==2)
R.key("home",true)
R.key("=",true)
draw(25)
assert(p.time==50 and not p.elements[1].car)
R.key("backspace",true)
assert(live==0 and not handlers.onClientPreRender and not handlers.onClientRender and not handlers.onClientKey)
print("Replay sampling, interpolation, seeking, seats, speed and cleanup passed.")
