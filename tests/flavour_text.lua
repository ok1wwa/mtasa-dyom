-- Lua 5.1: an actor's flavour text shows close by, fades out further away and is gone after its objective.
root,resourceRoot={},{}
local handlers,now={},1000
function addEvent() end
function addEventHandler(name,_,fn) handlers[name]=handlers[name] or {}; table.insert(handlers[name],fn) end
local function fire(name,...) for _,fn in ipairs(handlers[name] or {}) do fn(...) end end
function getTickCount() return now end
function isElement(e) return type(e)=="table" end
function isPedDead(p) return p.dead==true end
localPlayer={x=0}
local actor={x=20,["dyom:flavour"]={"Nice weather, huh?",8,3}}
function getElementsByType() return {actor} end
function getElementData(e,k) return e[k] end
function getElementPosition(e) return e.x,0,0 end
function getElementInterior() return 0 end
function getElementDimension() return 100 end
function getDistanceBetweenPoints3D(a,b,c,x,y,z) return math.sqrt((a-x)^2+(b-y)^2+(c-z)^2) end
function getCameraMatrix() return 0,-3,1 end
function getPedBonePosition(p) return p.x,0,0.7 end
function getScreenFromWorldPosition() return 400,300 end
local wall=false
function isLineOfSightClear() return not wall end
function tocolor(_,_,_,a) return a end
local drawn
function dxDrawRectangle() end
DyomText={clean=function(t) return t end,captionLayout=function(t) return {body=t,h=20,scale=1,font="default"} end,
    draw=function(text,_,_,_,_,alpha) drawn={text,alpha} end}
dofile("client/flavour_text.lua")
local function frame(ms) now=now+(ms or 16); drawn=nil; fire("onClientRender") end
fire("dyom:started"); fire("dyom:objective","",0,1)
for _=1,40 do frame() end
assert(not drawn,"too far away")
actor.x=7
frame()
assert(drawn and drawn[2]<40,"fades in")
for _=1,30 do frame() end
assert(drawn[1]=="Nice weather, huh?" and drawn[2]==255)
wall=true; frame(); assert(not drawn,"not through a wall"); wall=false
actor.x=9
frame(); assert(drawn and drawn[2]<255,"fades out")
frame(400); assert(not drawn)
actor.x=2
frame(400); assert(drawn)
fire("dyom:actorDialogue",actor,"Line",2)
frame(400); assert(not drawn,"its Dialogue objective speaks instead")
frame(2000); assert(drawn)
fire("dyom:objective","",0,3); frame(400); assert(drawn,"objective 3 is still running")
fire("dyom:objective","",0,4); frame(400); frame(400); assert(not drawn,"gone after objective 3")
fire("dyom:objective","",0,2); frame(400); assert(drawn,"back after a retry from objective 2")
actor.dead=true; frame(400); assert(not drawn)
actor.dead=nil; frame(400); fire("dyom:banner"); frame(400); assert(not drawn)
print("Flavour text shows close by and goes after its objective.")
