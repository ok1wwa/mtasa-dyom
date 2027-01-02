-- Run from the repository root. Pointing at actors, vehicles and objects in the world to edit them.
local events={}
root,resourceRoot,localPlayer={},{},{}
function addEventHandler(name,_,fn) events[name]=fn end
function guiGetScreenSize() return 1000,1000 end
function tocolor() return 0 end
local drawn={}
function dxDrawText(text) drawn[text]=true end
function isElement(e) return type(e)=="table" end
function isMTAWindowActive() return false end
local now=1000
function getTickCount() return now end
local cursor,cx,cy,ctrl=true,0.5,0.5,false
function isCursorShowing() return cursor end
function getCursorPosition() return cx,cy end
function getKeyState() return ctrl end
function getElementRadius(e) return e.radius or 1 end
function getElementInterior(e) return e.interior or 0 end
function getElementDimension() return 5 end
function getElementPosition(e) return e.x,e.y,e.z end
function getDistanceBetweenPoints3D(a,b,c,d,e,f) return math.sqrt((a-d)^2+(b-e)^2+(c-f)^2) end
-- a camera at the origin that looks along Y: 1 unit beside at 10 m is 100 px
function getCameraMatrix() return 0,0,0 end
function getScreenFromWorldPosition(x,y,z) if y<=0 then return false end return 500+x/y*1000,500-z/y*1000 end
function getWorldFromScreenPosition(x,y,range) return (x-500)/1000*range,range,(500-y)/1000*range end
local hit
function processLineOfSight() if hit then return true,hit.x,hit.y,hit.z,hit.element end return false end
local car,ped,pickup,inside={x=3,y=10,z=0,radius=3},{x=0,y=10,z=0},{x=-3,y=10,z=0,radius=0.5},{x=-3,y=10,z=2,interior=1}
local menu,covered,opened,added="open",false,nil,nil
DyomPickHost={ready=function() return true end,menu=function() return menu end,listMenu=function() return false end,
    covers=function() return covered end,name=function(group,id) return group..id end,
    visit=function(visit) visit("vehicles",1,car); visit("peds",2,ped); visit("pickups",3,pickup); visit("objects",4,inside) end,
    open=function(group,id) opened=group..id end,add=function(group,id) added=group..id end}
dofile("client/editor_pick.lua")
local function frame() now=now+100; events.onClientRender() end
local function click() opened,added=nil,nil; events.onClientClick("left","down") end
frame(); click(); assert(opened=="peds2" and drawn.peds2)
cx=0.2; click(); assert(opened=="pickups3","a pick-up has nothing to hit, the nearest to the mouse counts")
cx=0.72; hit={x=2,y=9,z=0,element=car}; click(); assert(opened=="vehicles1")
ctrl=true; click(); assert(added=="vehicles1" and not opened); ctrl=false
-- behind a wall, over the menu, or in another interior: nothing
hit={x=0,y=4,z=0}; cx=0.5; click(); assert(not opened)
hit,covered=nil,true; click(); assert(not opened); covered=false
cx,cy=0.2,0.3; click(); assert(not opened)
cx,cy=0.5,0.9; click(); assert(not opened)
-- menu closed: the middle of the screen, with E
menu,cursor="closed",false
frame(); local aimed=assert(DyomWorldPick.aimed()); assert(aimed.group=="peds" and aimed.index==2 and drawn["E: edit peds2"])
click(); assert(not opened)
menu=nil; frame(); assert(not DyomWorldPick.aimed())
print("Pointing at things in the world, with the mouse and the crosshair, passed.")
