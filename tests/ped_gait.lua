-- Run from the repository root with Lua 5.1: a partner's copy walks with GTA's own walking while its position
-- comes from the owner, through short pauses, and stops after a real stop.
local now,handlers=1000,{}
resourceRoot,root,localPlayer={},{},{}
function getTickCount() return now end
function setTimer() end
function addCommandHandler() end
function addEvent() end
function addEventHandler(name,_,fn) handlers[name]=fn end
function isElement(e) return type(e)=="table" end
function isElementSyncer() return false end
function isPedDead() return false end
function isElementStreamedIn() return true end
function isPedInVehicle() return false end
function isElementAttached() return false end
local data={}
function getElementData(_,k) return data[k] or false end
function isPedDucked() return false end
function setPedAimTarget() end
function setElementPosition() end
function setElementRotation() end
local animations=0
function setPedAnimation() animations=animations+1; return true end
function getPedAnimation() return false end
local ped,controls={}, {}
function setPedControlState(_,name,on) assert(type(on)=="boolean",name); controls[name]=on end
dofile("client/ped_acts.lua")
local owner,tick={},0
local function send(gait,strafe,x,withPosition)
    tick=tick+125; now=now+125
    local e={gait,strafe,0,0,0,false,false,false,0,0}
    if withPosition ~= false then e[11],e[12],e[13],e[14]=x,0,10,0 end
    handlers["dyom:pedActs"](owner,tick,{ped,e})
    handlers.onClientPreRender()
end
-- no position from the owner yet: the copy does not walk by itself
send(1,0,nil,false)
assert(not controls.forwards)
for i=1,4 do send(1,0,i*0.175) end
assert(controls.forwards and controls.walk and not controls.sprint, "GTA's own walk")
assert(animations==0, "no played animations that GTA could cancel and restart")
send(3,0,1)
assert(controls.forwards and controls.sprint and not controls.walk)
send(2,0,1.5)
assert(controls.forwards and not controls.sprint and not controls.walk, "run")
-- a pause in the owner's controls shorter than 300 ms: still walking
send(0,0,1.5); send(0,0,1.5)
assert(controls.forwards)
send(1,0,1.7)
-- a real stop
send(0,0,1.7); send(0,0,1.7); send(0,0,1.7)
assert(controls.forwards)
send(0,0,1.7)
assert(not controls.forwards and not controls.walk)
-- strafing while aiming
send(0,2,1.7)
assert(controls.right and not controls.forwards)
-- a mission animation on the actor: no walking
data["dyom:anim"]={b="ped",a="wave"}
send(1,0,2)
assert(not controls.forwards and not controls.right)
print("Partner copies walk with GTA's own walking and stop cleanly.")
