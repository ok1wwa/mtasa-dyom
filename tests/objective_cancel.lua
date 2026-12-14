-- Run from the repository root with Lua 5.1.
dofile("options.lua")
dofile("vehicle_customization.lua")
dofile("objects.lua")
dofile("client/editor_workflow.lua")
local function noop() end
local selected = 1
DyomWanted,DyomTraffic={},{}
DyomLayout = {actors=1,vehicles=2,pickups=3,objects=4,objectives=5,setVisible=noop,selectRows=function(_,_,index) selected=index end}
DyomObjectsEditor = {rows=function() return {} end,commit=noop}
guiGetInputMode = noop
guiGetScreenSize = function() return 1920,1080 end
getValidPedModels = function() return {} end
guiGridListGetSelectedItem = function() return (selected or 0)-1 end
addEventHandler,addEvent,addCommandHandler,bindKey,setTimer,guiSetInputMode=noop,noop,noop,noop,noop,noop
fileExists,isElement = function() return false end,function() return false end
outputChatBox = error
local apply,cancel,change
function dyomOpenInspector(_,_,_,save,_,close,_,changed)
    apply,cancel,change=save,close,changed
end
local first,last={type="wait"},{type="wait"}
local mission={objectives={first,last},peds={{spawn=2}},vehicles={},pickups={}}
local history={}
local function snapshot() history[#history+1]=#mission.objectives end
local source=assert(io.open("client/editor.lua")):read("*a")
local add,edit=assert(loadstring(source..[[
M,record=...
refresh=function(skipHistory) if not skipHistory then record() end end
return addObjective,editObjective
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
