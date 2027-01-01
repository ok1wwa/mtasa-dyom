-- Lua 5.1. Exercise actual placement, inspector and freecam callbacks.
local function noop() end
local function no() return false end
local function zero() return 0 end
root,resourceRoot,localPlayer={},{},{}
local handlers={}
function addEventHandler(name,el,fn)
    handlers[name]=handlers[name] or {}
    table.insert(handlers[name],fn)
end
local function fire(name,...)
    for _,fn in ipairs(handlers[name] or {}) do fn(...) end
end
addEvent,triggerServerEvent,outputChatBox,cancelEvent=noop,noop,noop,noop
function guiGetScreenSize() return 1280,720 end
function isElement(el) return type(el)=="table" and not el.removed end
function destroyElement(el) el.removed=true end
function getCameraMatrix() return 0,0,10,0,1,10 end
function getElementBoundingBox() return -1,-3,-1,1,4,1 end
function getObjectScale(e) return e.scale,e.scale,e.scale end
function setObjectScale(e,v) e.scale=v end
function getElementMatrix() return {{1,0,0},{0,0,1},{0,-1,0}} end
function processLineOfSight() return true,0,0,3 end
function dyomEditorMenuKey() return "u" end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function setElementRotation(e,x,y,z) e.rx,e.ry,e.rz=x,y,z end
local ghost
function createObject() ghost={}; return ghost end
getElementDimension,getElementInterior=zero,zero
setElementInterior,setElementDimension,setElementFrozen,setElementAlpha=noop,noop,noop,noop
setElementCollisionsEnabled,setElementDoubleSided,setCameraTarget,setCursorPosition=noop,noop,noop,noop
isPlayerHudComponentVisible,setPlayerHudComponentVisible,toggleAllControls,showCursor=no,noop,noop,noop
isElementFrozen,isCursorShowing,isMTAWindowActive,guiGetInputEnabled,getKeyState=no,no,no,no,no
DyomLayout={classic=true,window={},objects={},onTabSelected=noop,createRightList=noop,setVisible=noop}
DyomItemPanel={create=noop}
dofile("modules/options.lua")
dofile("modules/objects.lua")
dofile("client/objects_editor.lua")
dofile("client/object_route.lua")
fire("onClientResourceStart")
local O,E,R=DyomObjects,DyomObjectsEditor,DyomObjectRoute
local obj=O.defaultObject(1225,0,0,10,90,0,0)
obj.name=string.rep("x",39).."Łódź"
obj.scale=2
local raw=assert(O.encode({obj}))
local row=O.decode(raw)[1]
assert(row.name==string.rep("x",39),"A UTF-8 code point was split")
assert(not O.encode({obj,{model=1},obj}),"Object IDs cannot shift on invalid input")
-- double-sided by default, also in missions saved before; switched off, it stays off
assert(row.doublesided and O.defaultObject(1225,0,0,0).doublesided)
obj.doublesided=false
local single=assert(O.encode({obj})); assert(not O.decode(single)[1].doublesided)
obj.doublesided=true
local fields={}; for value in (raw:sub(5)..","):gmatch("([^,]*),") do fields[#fields+1]=value end
fields[12]="20"; assert(O.decode("mo1|"..table.concat(fields,","))[1].doublesided)
local excess={}
for i=1,O.MAX_OBJECTS+1 do excess[i]=obj end
assert(not O.encode(excess))
local m={player={mapObjects=raw},peds={},pickups={},vehicles={},objectives={{type="touchObject",target=1}}}
assert(DyomOptions.checkMission(m))
local parallel={type="parallel",taskA="Use object",refA=1,taskB="Checkpoint"}
for _,kind in ipairs({"camera","effect","sound"}) do
    local special=O.defaultObject(1225,0,0,0)
    special[kind]={}
    m.player.mapObjects=assert(O.encode({special}))
    for _,o in ipairs({{type="touchObject",target=1},parallel}) do
        m.objectives[1]=o
        assert(not DyomOptions.checkMission(m),"Invisible "..kind.." cannot be a mission target")
    end
end
local attached=O.normalize(obj)
attached.car=1
m.vehicles[1]={model=411,spawn=0,hide=1}
m.player.mapObjects=assert(O.encode({attached}))
m.objectives={{type="touchObject",target=1},{type="countdown",seconds=5}}
assert(DyomOptions.checkMission(m))
m.objectives[2]=parallel
assert(not DyomOptions.checkMission(m),"Vehicle is no longer available on stage 2")
m.player.mapObjects=raw
E.sync(m)
local records=0
E.recordMission=function() records=records+1 end
local function key(button) fire("onClientKey",button,true) end
E.move(1)
key("t")
assert(ghost.z==9,"A tilted object rests on scaled local Y, not local Z")
local limit=O.MAX_STRING_LEN
O.MAX_STRING_LEN=5
key("enter")
fire("onClientPreRender",16)
assert(dyomObjectEditorBusy() and E.rows()[1].z==10 and records==0 and m.player.mapObjects==raw)
O.MAX_STRING_LEN=limit
key("enter")
fire("onClientPreRender",16)
assert(not dyomObjectEditorBusy() and E.rows()[1].z==9 and records==1)
assert(O.decode(m.player.mapObjects)[1].z==9)

-- Classic style: E / Q rotate, arrows move, Space confirms (not the press that chose the menu item), F goes back.
do
    local held,plain={},getKeyState
    setCameraMatrix=noop
    getWorldFromScreenPosition=noop
    function getKeyState(name) return held[name]==true end
    local count=#E.rows()
    held.space=true
    E.move(1); key("space"); fire("onClientPreRender",16)
    assert(dyomObjectEditorBusy(),"still open")
    held={e=true}; for _=1,10 do fire("onClientPreRender",50) end
    assert(math.abs(ghost.rz-45)<0.01,ghost.rz)
    held={q=true}; for _=1,10 do fire("onClientPreRender",50) end
    held={arrow_u=true}; local y=ghost.y; fire("onClientPreRender",50); held={}
    assert(ghost.y~=y)
    key("f"); assert(not dyomObjectEditorBusy() and E.rows()[1].y==0,"F leaves it alone")
    E.placeNew("object",1225,0,0); fire("onClientPreRender",16)
    key("space"); assert(#E.rows()==count+1 and not dyomObjectEditorBusy(),"placed, and back in the menu")
    E.placeNew("object",1225,0,0); fire("onClientPreRender",16)
    held.lshift=true; key("space"); held={}
    assert(#E.rows()==count+2 and dyomObjectEditorBusy(),"Shift: another one")
    key("f")
    m.player.mapObjects=raw; E.sync(m); records=1
    getKeyState=plain
end

local view,finish
function dyomStartFreeCam(_,_,done,_,session)
    view,finish=session,done
    return true
end
function dyomFreeCamFinish(ok) finish(ok) end
local pos={x=0,y=0,z=0,dir={0,1,0}}
local moved
local pt={0,5,0,11,22,33}
assert(R.start(obj,{pt},{},function(out) moved=out end))
view.onKey("e",pos)
view.onFrame(pos,0.2)
view.onKey(".",pos)
view.onClick(pos)
view.onRightClick()
assert(moved[1][2]==12 and moved[1][4]==11 and moved[1][5]==22 and moved[1][6]==48)
assert(pt[2]==5 and pt[6]==33)
local settings={mode="once",speedKmh=40}
assert(R.start(obj,{pt},settings,noop,{vehicle=true}))
view.onKey("=",pos)
view.onKey("l",pos)
view.onKey("delete",pos)
assert(settings.speedKmh==40 and settings.mode=="once")
assert(R.start(obj,{},{spin=15},noop))
view.onFrame(pos,1)
assert(ghost.rx==90 and ghost.rz==15)
view.onKey("delete",pos)

-- Opening a tool from the Classic form must not itself apply pending edits.
local draft,tools,apply
function dyomOpenInspector(_,_,data,save,_,_,actions)
    draft,tools,apply=data,actions,save
end
E.edit(1)
draft.name="Draft"
local ok,_,run=tools.run(draft)
assert(ok and run)
run()
view.onKey("delete",pos)
assert(draft.name=="Draft" and E.rows()[1].name==row.name and records==1)
assert(apply(draft) and E.rows()[1].name=="Draft" and records==2)
-- Moving a vehicle attachment must change the offsets used in the mission.
m.player.mapObjects=O.encode({attached})
E.sync(m)
local place
DyomGlueEditor={start=function(_,car,_,offsets,options,done)
    assert(car==m.vehicles[1] and offsets.x==0 and options.model==attached.model)
    place=done
    return true
end}
E.move(1)
place(nil)
assert(records==2 and E.rows()[1].ax==0)
E.move(1)
place({x=2,y=3,z=4,rx=0,ry=0,rz=-10,wx=12,wy=13,wz=14})
local saved=O.decode(m.player.mapObjects)[1]
assert(records==3 and saved.car==1 and saved.ax==2 and saved.arz==350 and saved.x==12)
print("Object placement, rollback, physical targets, UTF-8, rotation and freecam drafts passed.")
