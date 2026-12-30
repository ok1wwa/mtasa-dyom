-- Glue position: the character moves live with the gizmo, and is gone when the tool closes.
-- The stand-in for MTA keeps a frozen character where he was put, even when he is attached.
-- Run: texlua tests/glue_editor.lua
local function noop() end
local held,session,finished,lines = {},nil,nil,0
local alive = {}
local function new(kind,x,y,z,r) local e={kind=kind,x=x,y=y,z=z,r=r or 0}; alive[e]=true; return e end
function guiGetScreenSize() return 1280,720 end
function getKeyState(key) return held[key]==true end
function tocolor(...) return {...} end
function isElement(e) return alive[e]==true end
function createVehicle(_,x,y,z,_,_,r) return new("vehicle",x,y,z,r) end
function createPed(model,x,y,z) local e=new("ped",x,y,z); e.model=model; return e end
function createObject(_,x,y,z) return new("object",x,y,z) end
function destroyElement(e) alive[e]=nil end
function getElementMatrix(e)
    local c,s=math.cos(math.rad(e.r)),math.sin(math.rad(e.r))
    return {{c,s,0,0},{-s,c,0,0},{0,0,1,0},{e.x,e.y,e.z,1}}
end
function setElementPosition(e,x,y,z,warp)
    if e.kind=="ped" then assert(warp==false,"a warp would restart the animation") end
    e.x,e.y,e.z=x,y,z
end
function setElementRotation(e,_,_,r) e.r=r end
function getElementRotation(e) return 0,0,e.r end
function setElementFrozen(e,on) e.frozen=on end
function isElementAttached(e) return e.to~=nil end
function attachElements(e,to,x,y,z,rx,ry,rz) e.to,e.off=to,{x,y,z,rx,ry,rz}; return true end
function setElementAttachedOffsets(e,x,y,z,rx,ry,rz) e.off={x,y,z,rx,ry,rz} end
function detachElements(e) e.to,e.off=nil,nil end
function getElementPosition(e)
    if e.to and not e.frozen then
        local m=getElementMatrix(e.to)
        return m[4][1]+e.off[1]*m[1][1]+e.off[2]*m[2][1],m[4][2]+e.off[1]*m[1][2]+e.off[2]*m[2][2],m[4][3]+e.off[3]
    end
    return e.x,e.y,e.z
end
function getElementInterior() return 0 end
getElementDimension=getElementInterior
setElementInterior,setElementDimension,setElementCollisionsEnabled,setObjectScale,dxDrawText=noop,noop,noop,noop,noop
function dxDrawLine3D() lines=lines+1 end
function getScreenFromWorldPosition() return 640,360 end
local aim
function processLineOfSight() if aim then return true,aim[1],aim[2],aim[3],aim[4] end end
DyomMissionModels={id=function(_,model) return model end}
function dyomCameraBusy() return false end
function dyomStartFreeCam(_,_,done,_,spec) session,finished=spec,done; return true end
function dyomFreeCamFinish(ok) finished(ok) end
DyomLayout={classic=false}
localPlayer=new("player",0,0,0)
dofile("client/glue_editor.lua")

local eye={x=0,y=0,z=0,dir={0,1,0}}
local function near(a,b) return math.abs(a-b)<0.01 end
local function character() for e in pairs(alive) do if e.kind=="ped" then return e end end end
local function vehicle() for e in pairs(alive) do if e.kind=="vehicle" then return e end end end
local function frame(n) for _=1,n or 1 do session.onFrame(eye,0.02); session.onRender(eye) end end
local car={model=567,x=100,y=200,z=10,rot=90}
local dressed,result
local function open(values,options) result=nil; assert(DyomGlueEditor.start("Glue",car,7,values or {},options,function(out) result=out or false end)) end

for _,classic in ipairs({false,true}) do
    DyomLayout.classic=classic
    open({x=0,y=0,z=1},{dress=function(ped) dressed=ped end})
    local ped=character(); assert(dressed==ped and ped.model==7)
    local x,y,z=getElementPosition(ped); assert(near(x,100) and near(y,200) and near(z,11),"on the car at once")
    -- the car faces 90 degrees: its front is towards -x, its right side towards +y
    held={arrow_u=true}; frame(25); held={}
    x,y=getElementPosition(ped); assert(x<99.5 and near(y,200),"moves with the arrow keys: "..x..","..y)
    held={arrow_r=true}; frame(25); held={}
    local _,y2=getElementPosition(ped); assert(y2>200.5)
    held={e=true}; frame(25); held={}
    assert(near(ped.r,125),"turns: "..ped.r)
    -- click and drag
    aim={101,201,10.5,vehicle()}; held={mouse1=true}; session.onClick(eye)
    x,y,z=getElementPosition(ped); assert(near(x,101) and near(y,201) and near(z,11.5),"placed where the author clicked")
    aim={102,199,10.5,vehicle()}; frame(); x,y=getElementPosition(ped); assert(near(x,102) and near(y,199),"follows while held")
    held={}; frame(); aim={103,198,10.5,vehicle()}; frame(); x=getElementPosition(ped); assert(near(x,102),"stays when released"); aim=nil
    -- tilting needs an attached character, who still follows
    held={x=true}; frame(10); held={arrow_u=true}; local before=getElementPosition(ped); frame(10); held={}
    assert(ped.to and not ped.frozen and getElementPosition(ped)<before-0.1,"tilted and moving")
    session.onKey("backspace"); frame()
    x,y,z=getElementPosition(ped); assert(not ped.to and near(x,100) and near(y,200) and near(z,11) and near(ped.r,90),"reset")
    assert(lines>0)
    held={arrow_u=true}; frame(5); held={}
    if classic then
        session.onKey("space"); assert(result and result.y>0)
    else
        assert(not session.onKey("space") and result==nil,"Space flies up in the normal style")
        session.onKey("enter"); assert(result and result.y>0)
    end
    assert(not character() and not vehicle(),"the double is gone")
    open(); held={space=true}; frame(); if classic then session.onKey("space"); assert(result==nil,"not the press from the menu") end
    held={}; session.onKey("delete"); assert(result==false and not character(),"gone after cancelling too")
end

-- the vehicle can be made by the caller (paint and parts); objects stay attached
open({},{vehicle=function() return new("vehicle",0,0,0) end}); assert(vehicle().x==100 and vehicle().r==90); session.onKey("delete")
open({z=1},{model=1225}); held={r=true}; frame(10); held={}
for e in pairs(alive) do if e.kind=="object" then assert(e.to and e.off[3]>1.1) end end
session.onKey("delete")
print("Glue position: live movement, dragging, tilt, saving and cleaning up passed.")
