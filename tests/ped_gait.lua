-- Run from the repository root with Lua 5.1: a partner's copy walks without its animation snapping.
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
function getElementData() return false end
function setPedControlState() end
function isPedDucked() return false end
function setPedAimTarget() end
function setElementPosition() end
function setElementRotation() end
local ped,calls,current,speeds={}, {}, nil, {}
function getPedAnimation() if current then return "ped",current end return false end
function setPedAnimation(_,block,anim,time,loop,update,interrupt,freeze,blend)
    calls[#calls+1]={anim=anim,interrupt=interrupt,blend=blend}
    current = anim and anim:lower() or nil
    return true
end
function setPedAnimationSpeed(_,anim,rate) speeds[#speeds+1]={anim,rate} end
dofile("client/ped_acts.lua")
local owner={}
local tick=0
local function walk(gait,x)
    tick=tick+125; now=now+125
    handlers["dyom:pedActs"](owner,tick,{ped,{gait,0,0,0,0,false,false,false,0,0,x,0,10,0}})
    handlers.onClientPreRender()
end
for i=1,8 do walk(1,i*0.175) end           -- 1.4 m/s
assert(#calls==1 and calls[1].anim=="walk_civi" and calls[1].interrupt==false and calls[1].blend==200,
    "the walk starts once, blended, and nothing interrupts it")
assert(speeds[#speeds][1]=="walk_civi" and math.abs(speeds[#speeds][2]-1) < 0.06)
-- the owner's controls pause for one update: the copy keeps walking
walk(0,1.4); walk(1,1.575)
assert(#calls==1)
-- GTA dropped the animation: it comes back blended, not from a hard cut
current=nil
walk(1,1.75)
assert(#calls==2 and calls[2].blend==200)
-- a real stop: after 300 ms it blends into standing, then lets go
walk(0,1.75); walk(0,1.75); walk(0,1.75)
assert(#calls==2, "250 ms is still a pause")
walk(0,1.75)
assert(calls[3].anim=="idle_stance" and calls[3].blend==200, calls[3] and calls[3].anim)
walk(0,1.75); walk(0,1.75); walk(0,1.75)
assert(#calls==4 and calls[4].anim==nil and current==nil)
-- running starts the run, sped to the real pace
for i=1,4 do walk(2,1.75+i*0.6) end
assert(calls[5].anim=="run_civi" and math.abs(speeds[#speeds][2]-1.2) < 0.06)
print("Partner copies walk, pause and stop without their animation snapping.")
