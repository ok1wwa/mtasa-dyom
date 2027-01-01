-- Run from the repository root with Lua 5.1: placing and moving from the keyboard in the classic style - first the
-- movement itself (client/classic_placement.lua), then the editor's real handlers.
math.atan2=math.atan2 or function(y,x) return math.atan(y,x) end
unpack=unpack or table.unpack
local now,held,level=0,{},function() return 5 end
localPlayer={kind="player",x=0,y=0,z=6}
function getTickCount() return now end
function getKeyState(key) return held[key]==true end
function getElementPosition(e) return e.x,e.y,e.z end
function getElementType(e) return e.kind end
function getVehicleType(e) return type(e)=="table" and e.boat and "Boat" or "Automobile" end
function getDistanceBetweenPoints3D(a,b,c,x,y,z) return math.sqrt((a-x)^2+(b-y)^2+(c-z)^2) end
function getGroundPosition() return 0 end
function getWaterLevel() return 8 end
function isMTAWindowActive() return false end
local camera={0,-5,8,0,5,6}
function getCameraMatrix() return unpack(camera) end
function processLineOfSight(x,y,z,tx,ty,tz)
    if x~=tx or y~=ty then return false end
    local ground=level(x,y)
    if ground<=z and ground>=tz then return true,x,y,ground end
    return false
end
dofile("client/classic_placement.lua")
local K=DyomClassicPlacement
local ped={kind="ped"}
local rot=0
local function frames(count,element,start)
    local x,y,z
    for _=1,count do now=now+20; x,y,z,rot=K.update(element or ped,start,rot) end
    return x,y,z
end
local function near(a,b) return math.abs(a-b)<0.011 end

held.space=true
local x,y,z=frames(1)
assert(x==0 and y==3 and z==5,"a new one stands in front of the player, on the ground")
assert(K.key("space")=="used","the Space that chose the menu item does not place")
held.space=nil; frames(1)
assert(K.key("space")=="confirm" and K.key("f")=="cancel" and K.key("arrow_u")=="used" and K.key("w")==nil and K.key("backspace")==nil)
-- a tap is one step, away from the camera and to its right
held.arrow_u=true; x,y=frames(5); held.arrow_u=nil; x,y=frames(1)
assert(near(y,3.25) and near(x,0),y)
held.arrow_r=true; frames(2); held.arrow_r=nil; x,y=frames(1)
assert(near(x,0.25) and near(y,3.25))
camera={5,0,8,-5,0,6}       -- the camera looks along -x now
held.arrow_u=true; frames(1); held.arrow_u=nil; x,y=frames(1)
assert(near(x,0) and near(y,3.25))
camera={0,-5,8,0,5,6}
held.lalt=true; held.arrow_d=true; frames(1); held={}; x,y=frames(1); assert(near(y,3.2),"Alt is exact")
-- held, it glides, faster with Shift
held.arrow_u=true; x,y=frames(75); held={}; frames(1)
local slow=y-3.2
assert(slow>3.5 and slow<7,slow)
held.arrow_u,held.lshift=true,true; local _,far=frames(75); held={}; frames(1)
assert(far-y>slow*2.5,"Shift is faster")
-- it follows the ground, and stairs under a roof do not lift it onto the roof
level=function(_,y) return y>30 and 5+(y-30)*0.5 or 5 end
held.arrow_u,held.lshift=true,true; x,y,z=frames(100); held={}
assert(y>35 and near(z,level(x,y)),"up the slope")
held.pgup=true; frames(1); held={}; local _,_,up=frames(1); assert(near(up,z+0.1))
held.e=true; frames(1); held={}; frames(1); assert(rot==5)
held.q=true; frames(3); held={}; frames(1); assert(rot==0)
held.q=true; frames(60); held={}; assert(rot>250 and rot<300,rot)
-- moving something: it starts where it is, on a roof too, unless it is far away
K.reset(); level=function() return 5 end
x,y,z=frames(1,ped,{x=20,y=10,z=9}); assert(x==20 and y==10 and near(z,9))
K.reset(); x,y=frames(1,ped,{x=900,y=10,z=9}); assert(x==0 and y==3)
K.reset(); x,y,z=frames(1,{kind="vehicle"}); assert(y==7 and z==5)
K.reset(); level=function() return 5 end; x,y,z=frames(1,{kind="vehicle",boat=true}); assert(z==8,"boats float")
K.reset()
assert(not K.hint(false,"place"):find("rotate") and K.hint(true,"place","more"):find("Q / E"))
print("Keyboard placement: steps, gliding, ground, height, rotation and starting points passed.")

-- spots chosen with the free camera (co-op players, gunner, lowrider cars)
do
    local session,result,finished
    function dyomCameraBusy() return false end
    function guiGetScreenSize() return 1280,720 end
    function createPed(_,x,y,z) return {kind="ped",x=x,y=y,z=z} end
    function isElement(e) return type(e)=="table" end
    function getElementInterior() return 0 end
    getElementDimension=getElementInterior
    for _,name in ipairs({"setElementFrozen","setElementInterior","setElementDimension","setElementAlpha","setPedRotation","destroyElement","addEventHandler","addEvent"}) do _G[name]=function() end end
    function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
    function dyomStartFreeCam(_,_,done,_,spec) session,finished=spec,done; return true end
    function dyomFreeCamFinish(ok) finished(ok) end
    DyomLayout={classic=true}
    dofile("client/glue_editor.lua")
    local eye={x=0,y=0,z=9,dir={0,1,-0.2}}
    assert(DyomGlueEditor.startGround("Player 2",0,{},function(out) result=out end,{look={10,20,6},what="player 2"}))
    held.space=true; session.onFrame(eye,0.02); assert(session.onKey("space",eye) and not result,"not the press from the menu")
    held={}; session.onFrame(eye,0.02)
    held.arrow_u=true; for _=1,25 do session.onFrame(eye,0.02) end
    held={}; session.onKey("space",eye)
    assert(near(result.x,12) and near(result.y,22) and result.z==5,"pushed along the ground, saved with Space")
    DyomLayout.classic=false
    result=nil
    assert(DyomGlueEditor.startGround("Player 2",0,{},function(out) result=out end,{look={10,20,6}}))
    session.onFrame(eye,0.02)
    assert(not session.onKey("space",eye) and not result,"Space still flies up in the normal style")
    session.onKey("delete",eye)
end

-- the editor's own handlers
dofile("modules/options.lua"); dofile("vehicles/vehicle_customization.lua"); dofile("modules/objects.lua")
dofile("client/editor_workflow.lua"); dofile("client/editor_coop.lua"); dofile("modules/wanted.lua"); dofile("modules/traffic.lua")
local function noop() end
local events,visible,cursor={},true,true
root,resourceRoot={},{}
localPlayer.x,localPlayer.y,localPlayer.z=0,0,6
DyomLayout={actors=1,vehicles=2,pickups=3,objects=4,objectives=5,classic=true,setVisible=function(v) visible=v end,
    rowSelection=function() return {} end,selectRows=noop,selectedPage=function() return 5 end,covers=noop,blocked=noop}
DyomObjectsEditor={rows=function() return {} end,commit=noop}
DyomPicker={isOpen=noop}
DyomMissionPackageEditor={isOpen=noop}
DyomAssetPreview={isOpen=noop,lightPed=noop}
DyomPlayerPreview={style=noop}
DyomMissionModels={id=function(_,id) return id end,previewWeapon=noop}
DyomTools={cleanView=function() return false end,labels=function() return false end}
DyomHome={inMenu=noop,legacyOpen=noop,reviewing=noop}
function guiGetScreenSize() return 1920,1080 end
function addEventHandler(name,_,fn) events[name]=events[name] or {}; table.insert(events[name],fn) end
for _,name in ipairs({"addEvent","addCommandHandler","bindKey","setTimer","guiSetInputMode","guiGetInputMode","setElementFrozen","setElementCollisionsEnabled",
    "setElementAlpha","setElementDimension","setElementInterior","givePedWeapon","outputChatBox","setCursorPosition","setElementRotation","dxDrawLine3D",
    "getScreenFromWorldPosition","dyomVehicleWorkshopOpen","dyomInspectorOpen","guiGetInputEnabled","dyomPreviewActorAnimation","dyomFreeCamActive","dyomCameraBusy","guiSetVisible","triggerServerEvent"}) do _G[name]=noop end
function fileExists() return false end
function getValidPedModels() return {} end
function guiGridListGetSelectedItem() return -1 end
function isElement(e) return type(e)=="table" and not e.gone end
function destroyElement(e) e.gone=true end
function guiGetVisible() return visible end
function showCursor(v) cursor=v end
function isCursorShowing() return cursor end
function getElementRotation() return 0,0,0 end
function getElementInterior() return 0 end
function getElementDimension() return 0 end
function tocolor() return 0 end
local texts={}
function dxDrawText(text) texts[text]=true end
function createPed(_,x,y,z) return {kind="ped",x=x,y=y,z=z} end
function createMarker(x,y,z) return {kind="marker",x=x,y=y,z=z} end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
local cancelled
function cancelEvent() cancelled=true end
local opened
function dyomOpenInspector(_,_,row) opened=row end
local mission={objectives={},peds={{name="A",x=10,y=10,z=6,rot=90,interior=0,spawn=0}},vehicles={},pickups={},
    player={skin=0,weapon=0,ammo=0,weapons="",clothes=""}}
local source=assert(io.open("client/editor.lua")):read("*a")
events={}
local editor,add,tool,move,waypoints=assert((loadstring or load)(source..[[
M=...
refresh=function() end
record=function() end
showEditor=function() layout.setVisible(true); showCursor(true) end
gui.window={}
gui.pAmmo={}
fieldNum=function(_,value) return value end
editor.active=true
return editor,addObjective,setTool,beginEntityMove,beginWaypoints
]]))(mission)
local function frame(count)
    for _=1,count or 1 do
        now=now+20
        for _,fn in ipairs(events.onClientPreRender or {}) do pcall(fn,20) end
        events.onClientRender[1]()
    end
end
local function key(name)
    held[name],cancelled=true,false
    for _,fn in ipairs(events.onClientKey) do fn(name,true) end
    frame()
    held[name]=nil
    frame()
end
add("checkpoint")
assert(not visible and editor.tool=="checkpoint")
frame(2)
assert(next(texts)); local hint; for text in pairs(texts) do if text:find("SPACE") then hint=text end end
assert(hint and not hint:find("rotate") and not texts["+"],"the keys are on the screen, without a crosshair")
key("arrow_u"); assert(cancelled)
key("space")
assert(cancelled and opened==mission.objectives[1] and near(opened.y,3.25) and near(opened.z,6),"Space places the objective")
visible,cursor=true,true; frame()
tool("start"); frame(2)
key("e"); key("arrow_r"); key("space")
assert(mission.start and near(mission.start.x,0.25) and mission.start.rot==5 and near(mission.start.z,6) and visible,"the start, and back in the menu")
tool("start"); frame(2); key("f"); assert(visible and not editor.tool)
-- moving an actor: from its place, saved when Space is released, or left alone with F
assert(move("peds",1)); frame(2)
key("arrow_u"); key("q"); key("space"); frame()
local actor=mission.peds[1]
assert(near(actor.x,10) and near(actor.y,10.25) and near(actor.z,6) and actor.rot==85 and visible and not editor.entityMove)
assert(move("peds",1)); frame(2); key("arrow_u"); key("f"); frame()
assert(near(actor.y,10.25) and visible and not editor.entityMove,"F leaves it where it was")
-- waypoints: one after another
waypoints(actor,"patrolPath",actor); frame(2)
key("space"); key("arrow_u"); key("space")
local points=DyomOptions.waypoints(actor.patrolPath)
assert(#points==2 and near(points[2][2]-points[1][2],0.25) and not visible)
-- a walk of the player starts in whichever interior its first point is placed (after a teleport, for example)
local home=getElementInterior
function getElementInterior(e) return e==localPlayer and 5 or home(e) end
mission.start.int=0
local route={type="playerRoute",path="",pathInterior=-1}
mission.objectives[#mission.objectives+1]=route
waypoints(route,"path","player"); frame(2)
key("space"); key("arrow_u"); key("space")
assert(#DyomOptions.waypoints(route.path)==2 and route.pathInterior==5 and editor.walkInterior(route)==5)
getElementInterior=home
assert(editor.routeInterior()==5); frame(2)
local before=route.path; key("space"); assert(route.path==before,"not from another interior")
route.path=""; assert(editor.routeInterior()==0,"without points it starts anywhere")
assert(editor.walkInterior({path="1,2,3",pathInterior=-1})==0 and editor.walkInterior({path="1,2,3"})==0,"older missions: the mission start")
-- the normal style still aims with the crosshair
DyomLayout.classic=false
print("Classic style in the editor: objectives, start, moving, waypoints and going back passed.")
