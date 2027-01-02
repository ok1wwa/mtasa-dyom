-- Run from the repository root. Drawing a vehicle route: a point between two others, height and travel time, walls in the way.
math.atan2=math.atan2 or function(y,x) return math.atan(y,x) end
unpack=unpack or table.unpack
local session,finish,texts,chat={},nil,{},{}
localPlayer={}
function guiGetScreenSize() return 1920,1080 end
function tocolor() return 0 end
function outputChatBox(text) chat[#chat+1]=text end
function dxDrawLine3D() end
function dxDrawText(text) texts[#texts+1]=text end
function getScreenFromWorldPosition() return 100,100 end
function getKeyState() return false end
function isElement(e) return e~=nil and e~=false and not e.gone end
function destroyElement(e) e.gone=true end
function createVehicle() return {} end
for _,name in ipairs({"setElementAlpha","setElementCollisionsEnabled","setElementFrozen","setElementInterior","setElementDimension",
    "setElementPosition","setElementRotation"}) do _G[name]=function() end end
function getElementInterior() return 0 end
function getElementDimension() return 0 end
function getElementBoundingBox() return -1,-2,-0.5,1,2,0.8 end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.5 end
local loaded=true
function getGroundPosition() return loaded and 9 or 0 end
-- a wall at x=50, and an object of the mission at x=130
local wall,fence=50,nil
function processLineOfSight(ax,_,_,bx,_,_,buildings)
    if buildings then
        if wall and ax<wall and bx>=wall then return true,wall,0,0,nil,-1,0,0 end
        return false
    end
    if fence and ax<fence.x and bx>=fence.x then return true,0,0,0,fence end
    return false
end
function dyomStartFreeCam(_,_,done,_,s) session,finish=s,done; return true end
DyomObjects={MAX_ROUTE_POINTS=20}
dofile("modules/carrec.lua")
dofile("modules/carrec_build.lua")
dofile("client/object_route.lua")
local R,C=DyomObjectRoute,DyomCarrec
-- the builder tells when each point is reached
local start={x=0,y=0,z=10,rz=270}
local _,duration,_,arrivals=C.buildRoute(start,{{40,0,10},{40,0,10},{100,0,10}},{speed=10})
assert(#arrivals==3 and arrivals[1]>0 and arrivals[1]==arrivals[2] and arrivals[3]==duration)
local saved
local function begin(points)
    saved=nil
    assert(R.start({model=411,x=0,y=0,z=10,rz=270},points,{mode="once",speedKmh=36},function(out) saved=out end,
        {vehicle=true,builder=function(p,mv) return C.buildRoute(start,p,{speed=mv.speedKmh/3.6,loop=mv.mode~="once"}) end}))
end
local function camera(x,y,z,tx,ty,tz)
    local dx,dy,dz=tx-x,ty-y,tz-z
    local l=math.sqrt(dx*dx+dy*dy+dz*dz)
    return {x=x,y=y,z=z,dir={dx/l,dy/l,dz/l}}
end
local function shown(pattern) for _,text in ipairs(texts) do if text:find(pattern) then return text end end end
begin({{100,0,10},{160,0,10}})
-- looking at the line between points 1 and 2
local f=camera(130,-30,20,130,0,10)
for _=1,80 do session.onFrame(f,0.016) end
session.onRender(f)
assert(shown("T: new point here") and shown("Travel time: 0:%d%d") and shown("0.%d m high  0:%d%d"))
assert(shown("The route goes through a wall between the start and point 1%."))
session.onKey("t",f)
finish(true)
assert(#saved==3 and math.abs(saved[2][1]-130)<1.5 and saved[2][3]==10,"the new point lies between the two")
assert(chat[#chat]:find("Warning: the route goes through a wall between the start and point 1%."))
-- away from any line: after the nearest point, as before
begin({{100,0,10},{160,0,10}})
session.onKey("t",camera(100,-10,10,100.5,0,12)); finish(true)
assert(#saved==3 and saved[2][1]<102)
-- an object of the mission counts; a lamp post (no element) does not
wall,fence=nil,{x=130}
begin({{100,0,10},{160,0,10}})
for _=1,80 do session.onFrame(f,0.016) end
texts={}; session.onRender(f); assert(shown("a wall between points 1 and 2"))
finish(true); chat={}
fence=nil
begin({{100,0,10},{160,0,10}})
for _=1,80 do session.onFrame(f,0.016) end
texts={}; session.onRender(f); assert(shown("No walls in the way"))
finish(true); assert(#chat==0)
-- a part of the map that is not loaded is not called clear
loaded=false
begin({{100,0,10},{160,0,10}})
for _=1,80 do session.onFrame(f,0.016) end
texts={}; session.onRender(f); assert(shown("Checked for walls: 0%%"))
finish(false); assert(not saved)
print("Points between points, height, travel time and walls on a vehicle route passed.")
