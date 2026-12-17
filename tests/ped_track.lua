-- Run from the repository root with Lua 5.1: a partner's copy of an actor glides along the owner's positions.
local now,handlers=1000,{}
resourceRoot,root,localPlayer={},{},{}
function getTickCount() return now end
function setTimer() end
function addEvent() end
function addEventHandler(name,_,fn) handlers[name]=fn end
function isElement(e) return type(e)=="table" end
function isElementSyncer(e) return e.mine end
function isPedDead() return false end
function isElementStreamedIn() return true end
function isPedInVehicle(e) return e.seated end
function isElementAttached() return false end
function getElementData() return false end
function getPedAnimation() return false end
function setPedAnimation() return true end
function setPedControlState() end
function isPedDucked() return false end
function setPedAimTarget() end
function setElementPosition(e,x,y,z,warp) assert(warp==false); e.x,e.y,e.z=x,y,z end
function setElementRotation(e,_,_,r) e.rot=r end
dofile("client/ped_acts.lua")
local owner,actor={}, {}
local function entry(x,y,rot) return {1,0,0,0,0,false,false,false,0,0,x,y,10,rot} end
-- the owner's clock runs 5000 ms behind this game's; its messages take 40-120 ms
local function send(ownerTick,delay,x,y,rot)
    now = ownerTick + 5000 + delay
    handlers["dyom:pedActs"](owner,ownerTick,{actor,entry(x,y,rot)})
end
send(0,40,0,0,350)
send(125,120,1,0,10)    -- a slow message does not move the clock
send(250,40,2,0,10)
send(375,40,3,0,10)
-- shown 220 ms behind the owner's game: at owner tick 375+40-220-40 = 155 -> between 125 and 250
now = 375+5000+40
handlers.onClientPreRender()
assert(math.abs(actor.x-1.24) < 1e-6 and actor.z==10, actor.x)
assert(math.abs(actor.rot-10) < 1e-6)
-- a frame later it is further on, never back
now = now+60
handlers.onClientPreRender()
assert(actor.x > 1.24 and actor.x < 2)
-- turns take the short way round 0 degrees
assert(select(4,DyomPedTrack({{0,0,0,0,350},{100,1,0,0,10}},50)) == 0)
-- past the last point it waits there instead of running ahead
now = 375+5000+40+1000
handlers.onClientPreRender()   -- older than the expiry: MTA's own sync again, nothing set
assert(actor.x < 3)
send(500,40,3,0,10)
now = now
handlers.onClientPreRender()
assert(actor.x <= 3)
-- a real teleport is not drawn as a slide
local x = DyomPedTrack({{0,0,0,0,0},{100,50,0,0,0}},10)
assert(x == 50)
-- the game that runs the actor leaves it alone
actor.mine=true
actor.x=-5
handlers.onClientPreRender()
assert(actor.x==-5)
print("Partner copies follow the owner's positions smoothly.")
