-- Run from the repository root with Lua 5.1.
dofile("modules/options.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")
dofile("client/editor_coop.lua")
local function noop() end
local selected = 1
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")
local visible,cursor,shift
function showCursor(show) cursor=show end
DyomLayout = {actors=1,vehicles=2,pickups=3,objects=4,objectives=5,setVisible=function(show) visible=show end,rowSelection=function() return {} end,selectRows=function(_,_,index) selected=index end}
DyomObjectsEditor = {rows=function() return {} end,commit=noop}
guiGetInputMode = noop
guiGetScreenSize = function() return 1920,1080 end
getValidPedModels = function() return {} end
guiGridListGetSelectedItem = function() return (selected or 0)-1 end
addEventHandler,addEvent,addCommandHandler,bindKey,setTimer,guiSetInputMode=noop,noop,noop,noop,noop,noop
fileExists,isElement = function() return false end,function() return false end
outputChatBox = error
local apply,cancel,change,opened
function dyomOpenInspector(_,_,row,save,_,close,_,changed)
    opened=row
    apply,cancel,change=save,close,changed
end
local first,last={type="wait"},{type="wait"}
local mission={objectives={first,last},peds={{spawn=2}},vehicles={},pickups={}}
local history={}
local function snapshot() history[#history+1]=#mission.objectives end
local source=assert(io.open("client/editor.lua")):read("*a")
local frame
function addEventHandler(event,_,fn) if event=="onClientPreRender" then frame=fn end end
local add,edit,editor,place,finish,move=assert(loadstring(source..[[
M,record=...
refresh=function(skipHistory) if not skipHistory then record() end end
gui.window={}
editor.active=true
return addObjective,editObjective,editor,function()
    assert(mousePlacement[editor.tool])
    placementVehicle={}
    placeObject()
end,finishPlacement,beginEntityMove
]]))(mission,snapshot)

add("wait")
assert(selected==2 and mission.peds[1].spawn==3)
cancel()
assert(selected==1 and mission.peds[1].spawn==2)
assert(#mission.objectives==2 and mission.objectives[1]==first and mission.objectives[2]==last)
assert(#history==1 and history[1]==2)
add("wait")
local row=mission.objectives[2]
local original=row.seconds
change("seconds",original+1)
change("seconds",original)
cancel()
assert(mission.objectives[2]==row and row.seconds==original and history[2]==3)
edit(2)
cancel()
assert(mission.objectives[2]==row)
add("wait")
apply({seconds=42})
assert(mission.objectives[3].seconds==42 and history[3]==4)
print("Objective cancellation, history and reference restoration passed.")

local function no() return false end
function isElement(e) return type(e)=="table" end
function guiGetVisible() return visible end
function getElementPosition() return 100,200,30 end
function getElementRotation() return 0,0,180 end
function getElementInterior() return 5 end
function getKeyState(key) return shift and key=="lshift" end
dyomFreeCamActive,dyomCameraBusy,dyomVehicleWorkshopOpen,isMTAWindowActive=no,no,no,no
destroyElement,outputChatBox=noop,noop
mission.vehicles={{name="Van"}}
selected=1
local count=#mission.objectives
for kind in pairs(DyomOptions.positions) do
    opened=nil
    add(kind)
    assert(editor.tool==kind and not visible and not cursor and #mission.objectives==count)
    finish()
    assert(visible and cursor and not editor.tool and #mission.objectives==count)
    add(kind)
    place()
    local o=mission.objectives[2]
    -- (a teleport opens with a draft: its co-op players are chosen in a window of their own)
    assert(visible and cursor and not editor.tool and selected==2 and (opened==o or kind=="teleport" and opened.x==o.x),kind)
    assert(o.x==100 and o.y==200 and o.interior==5)
    if kind=="teleport" then assert(o.z==30 and o.rot==180) else assert(o.z==31) end
    cancel()
    assert(#mission.objectives==count and selected==1)
end
for _,kind in ipairs({"clearWantedLevel","disableWantedLevel"}) do
    opened=nil
    add(kind)
    assert(opened==mission.objectives[2] and opened.type==kind)
    cancel()
    assert(#mission.objectives==count and selected==1)
end
opened=nil
add("deliver")
shift=true
place()
assert(not visible and not opened and selected==2)
shift=false
place()
assert(opened==mission.objectives[3] and opened~=mission.objectives[2] and visible)
assert(apply({target=2})==false and opened.target==1)
apply({target=1,size=7})
assert(mission.objectives[3].size==7 and mission.objectives[2].size==3)
print("All spatial objectives, repeated delivery, wanted forms and placement cancellation passed.")

local held,centered=true,false
function getKeyState(key) return held and key=="mouse1" end
function isCursorShowing() return cursor end
function setCursorPosition(x,y) centered=x==960 and y==540 end
assert(move("peds",1))
place()
frame()
assert(editor.entityMove and not visible and not cursor and not centered and not mission.peds[1].x)
held=false
frame()
assert(not editor.entityMove and visible and cursor and centered and mission.peds[1].x==100)
print("Actor move waits for mouse release and recentres the cursor.")

-- Glue player to vehicle / mounted gunner: a double dressed like the player, on a car painted like the real one
do
    local action,options,result
    function dyomOpenInspector(_,_,_,_,_,_,extra) action=extra end
    local painted
    DyomMissionModels={id=function(_,model) return model end}
    DyomGlueEditor={start=function(_,_,_,_,o,done) options,result=o,done; return true end,
        startGround=function(_,_,_,done,o) options,result=o,done; return true end}
    mission.player={skin=0,clothes="vest",fat=3,muscle=4}
    mission.vehicles={{name="Van",model=440}}
    mission.objectives={{type="glue",target=1,glueX=0,glueY=0,glueZ=1,block="PED",anim="SIT"},{type="gunner",target=1,gunnerAnchor="ground"}}
    edit(1)
    local ok,_,go=action.run(mission.objectives[1]); assert(ok); go()
    assert(options.dress and options.vehicle and not visible)
    editor.createPlacementVehicle=function(model,row) painted=row; return {} end
    options.vehicle(); assert(painted==mission.vehicles[1])
    result({x=1,y=2,z=3,rx=0,ry=0,rz=0}); assert(visible)
    edit(2); ok,_,go=action.run(mission.objectives[2]); assert(ok); go()
    assert(options.dress and not options.vehicle); result(nil)
end
print("Glue and gunner placement use the player's double.")
