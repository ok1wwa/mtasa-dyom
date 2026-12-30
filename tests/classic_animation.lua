-- Classic menu: the animation under the cursor plays on the actor, or on a double when he cannot be seen.
-- Run: texlua tests/classic_animation.lua
math.atan2 = math.atan2 or function(y,x) return math.atan(y,x) end
function guiGetScreenSize() return 1280,720 end
localPlayer = {x=0,y=0,z=10}
local elements,played = {},{}
local screenX,clearSight,streamed = 900,true,true
function isElement(e) return type(e)=="table" and not e.dead end
function isElementStreamedIn() return streamed end
function getPedOccupiedVehicle(e) return e.car end
function getElementPosition(e) return e.x,e.y,e.z end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function setElementRotation(e,_,_,r) e.rot=r end
function getScreenFromWorldPosition() return screenX,300 end
function getCameraMatrix() return 0,-5,11,0,0,11 end
function getDistanceBetweenPoints3D(a,b,c,x,y,z) return math.sqrt((a-x)^2+(b-y)^2+(c-z)^2) end
function isLineOfSightClear() return clearSight end
function processLineOfSight(x,y) return true,x,y,8.5 end
function createPed(model,x,y,z) local e={model=model,x=x,y=y,z=z,double=true}; elements[#elements+1]=e; return e end
function destroyElement(e) e.dead=true end
function getElementModel(e) return e.model end
function getElementInterior() return 0 end
getElementDimension=getElementInterior
for _,name in ipairs({"setElementInterior","setElementDimension","setElementFrozen","setElementCollisionsEnabled"}) do _G[name]=function() end end
function getPedClothes(e,slot) if slot==0 then return "vest","vest" end end
function addPedClothes(e,texture) e.wears=texture end
DyomPlayerPreview={style=function(e) e.styled=true end}
DyomOptions={defaultCJ=""}
DyomAssetPreview={lightPed=function() end}
function dyomPreviewActorAnimation(ped,row) played[#played+1]={ped,row.block,row.anim} end
local function last() return table.unpack(played[#played] or {}) end

dofile("client/classic_animation.lua")
local A=DyomClassicAnimation
local actor={x=0,y=3,z=10,model=7}
local restored=0
local source={ped=function() return actor end,restore=function(ped) assert(ped==actor); restored=restored+1 end}

A.play(source,"CAR","Sit_relaxed")
local ped,block,clip=last(); assert(ped==actor and block=="CAR" and clip=="Sit_relaxed","the actor himself")
A.play(source,"CAR","Sit_relaxed"); assert(#played==1,"started once, not every frame")
A.play(source,"PED","IDLE_CHAT"); assert(#played==2 and #elements==0)
A.play(source,"",""); assert(#played==3 and select(2,last())=="","No Animation: he stands")
A.stop(); assert(restored==1); A.stop(); assert(restored==1)

-- behind a wall, under the menu, far away or in a car: a double beside the author
for _,hide in ipairs({function() clearSight=false end,function() screenX=100 end,function() actor.y=500 end,function() actor.car={} end}) do
    clearSight,screenX,actor.y,actor.car=true,900,3,nil
    hide()
    A.play(source,"PED","IDLE_CHAT")
    local double=last()
    assert(double.double and double.model==7 and double~=actor and double.z==9.5,"on the ground")
    clearSight,screenX,actor.y,actor.car=true,900,3,nil
    A.stop(); assert(double.dead,"gone with the browser")
end
assert(restored==1,"the actor was not touched")

-- the same double plays the next clips; the actor takes over when he comes into view
actor.car={}; local count=#elements
A.play(source,"PED","A"); local double=last(); A.play(source,"PED","B")
assert(#elements==count+1 and last()==double)
assert(math.abs((double.rot or 0)-180)<40,"faces the camera: "..tostring(double.rot))
actor.car=nil; A.play(source,"PED","C"); assert(last()==actor and double.dead)

-- a rebuilt actor plays on, and a player in CJ's clothes gets a dressed double
actor.dead=true; actor={x=0,y=3,z=10,model=0}; source.restore=nil
A.play(source,"PED","C"); assert(last()==actor,"rebuilt")
actor.car={}; A.play(source,"PED","D"); assert(last().wears=="vest"); A.stop()
A.play({skin=function() return 0 end},"PED","D"); assert(last().styled,"no actor at all"); A.stop()
local pedless=createPed; createPed=function() return false end
A.play({},"PED","D"); A.play({},"PED","D"); createPed=pedless; A.stop()
print("Classic animation preview: actor, double, restoring and rebuilding passed.")
