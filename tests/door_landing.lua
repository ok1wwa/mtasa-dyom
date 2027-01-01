local events,timer,now,loaded,used={},nil,0,false,false
root,resourceRoot,localPlayer={},{},{x=1554.5,y=-1675.55,z=15.328}
DyomView={}
local arrow={x=localPlayer.x,y=localPlayer.y,z=16.2+1.25}
function getElementPosition(p) return p.x,p.y,p.z end
function setElementPosition(p,x,y,z) p.x,p.y,p.z=x,y,z; return true end
function getElementDimension() return 7 end
function getElementInterior() return 0 end
function getElementData() return "enter" end
local streamed=true
function getElementsByType(kind,owner,onlyStreamed)
    assert(kind=="marker" and owner==resourceRoot and onlyStreamed)
    return streamed and {arrow} or {}
end
function guiGetScreenSize() return 1280,720 end
function getTickCount() return now end
function isElement(e) return e~=nil end
function addEventHandler(name,_,fn) events[name]=fn end
function setTimer(fn) timer=fn end
local function no() return false end
addEvent,setElementVelocity,cancelEvent=no,no,no
isPedDead,isPedInVehicle,isCursorShowing,isMTAWindowActive,guiGetInputEnabled=no,no,no,no,no
function processLineOfSight(x,y,z,_,_,bottom)
    if loaded and z>15.24 and bottom<15.24 then return true,x,y,15.24 end
    return false
end
local probe=processLineOfSight
function triggerServerEvent(event,_,marker) used=event=="dyom:enexUse" and marker==arrow end
dofile("client/enex.lua")
local function land() events["dyom:doorLanding"](1554.5,-1675.55,15.328,0,7) end
land()
timer()
assert(localPlayer.z==15.328)
loaded=true
timer()
assert(localPlayer.z==15.24+1 and arrow.z==15.24+2.1)
local rest=arrow.z
for _,t in ipairs({600,1800,3000}) do
    now=t
    events.onClientPreRender()
    assert(math.abs(arrow.z-rest-(t==1800 and -0.08 or 0.08))<0.00001)
    timer()
end
localPlayer.z=15.24+1-1.48 -- still inside while the arrow is at its highest
events.onClientKey("e",true)
assert(used)
localPlayer.x=1600 -- still streamed at 45.5 m
used=false
timer()
now=4200
events.onClientPreRender()
events.onClientKey("e",true)
assert(not used and math.abs(arrow.z-rest+0.08)<0.00001)
streamed=false
timer()
assert(arrow.z==rest)
streamed=true -- first seen from a distance, without a floor probe
function processLineOfSight() error("distant marker requested collision") end
timer()
now=5400
events.onClientPreRender()
assert(math.abs(arrow.z-rest-0.08)<0.00001)
processLineOfSight=probe
localPlayer.x=1554.5
now=0
localPlayer.z=16.2
land()
timer()
assert(localPlayer.z==16.2)
localPlayer.z=15.328
land()
localPlayer.x=1551
timer()
assert(localPlayer.z==15.328)
now=3000
localPlayer.x=1554.5
timer()
assert(localPlayer.z==15.328)
land()
events["dyom:ended"]()
timer()
assert(localPlayer.z==15.328)
-- a movement key held through the doorway: the player stays on the landing until the floor is there
now,loaded,streamed=10000,false,false
localPlayer.x,localPlayer.y,localPlayer.z=1400,-1600,15 -- the event may come before the move
land()
assert(dyomDoorHold()); events.onClientPreRender()
assert(localPlayer.x==1400,"never pulled back before the move")
localPlayer.x,localPlayer.y,localPlayer.z=1554.5,-1675.55,15.328
for _=1,20 do
    now=now+20
    localPlayer.x,localPlayer.z=localPlayer.x+0.1,localPlayer.z-0.1
    events.onClientPreRender()
    assert(localPlayer.x==1554.5 and localPlayer.z==15.328)
end
loaded=true
events.onClientPreRender(); assert(dyomDoorHold())
now=now+200; events.onClientPreRender(); assert(not dyomDoorHold())
localPlayer.x=1554.6; events.onClientPreRender(); assert(localPlayer.x==1554.6,"free to walk")
-- moved elsewhere meanwhile, or no floor at all: released
loaded=false; land(); localPlayer.x=1554.5; events.onClientPreRender(); localPlayer.x=1600
events.onClientPreRender(); assert(not dyomDoorHold() and localPlayer.x==1600)
localPlayer.x=1554.5; land(); now=now+2600; events.onClientPreRender(); assert(not dyomDoorHold())
print("Doorway floor alignment, delayed collision, interaction and cancellation passed.")
