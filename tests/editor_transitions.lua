-- Lua 5.1. Exercise actual editor commands and callbacks across document changes.
dofile("modules/options.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/objects.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")
dofile("client/editor_workflow.lua")
dofile("client/editor_drafts.lua")
local function noop() end
local function no() return false end
local events,binds,selected,visible,cursor,modifiers={}, {},1,true,true,{}
local resets,cancelled,sent=0,0,{}
root,resourceRoot,localPlayer={},{},{}
function addEventHandler(event,_,fn)
    events[event]=events[event] or {}
    table.insert(events[event],fn)
end
local function emit(event,...)
    for _,handler in ipairs(events[event]) do handler(...) end
end
function cancelEvent() cancelled=cancelled+1 end
function triggerServerEvent(event) sent[#sent+1]=event end
function bindKey(key,_,fn) binds[key]=fn end
addEvent,addCommandHandler,setTimer,guiSetInputMode,guiGetInputMode,outputChatBox,dyomPlayEffect=noop,noop,noop,noop,noop,noop,noop
guiGetInputEnabled,isMTAWindowActive,dyomCameraBusy,dyomInspectorOpen,fileExists,getPedOccupiedVehicle=no,no,no,no,no,no
function getKeyState(key) return modifiers[key] end
function getValidPedModels() return {} end
function isElement(v) return type(v)=="table" end
function getElementType(v) return v.kind end
function guiGetScreenSize() return 1920,1080 end
function guiGetVisible() return visible end
function isCursorShowing() return cursor end
function showCursor(v) cursor=v end
function guiGridListGetSelectedItem() return (selected or 0)-1 end
function getElementPosition() return 100,200,30 end
function getElementRotation() return 0,0,180 end
function getElementInterior() return 0 end
local L={actors=1,vehicles=2,pickups=3,objects=4,objectives=5,rowMenuOpen=no}
DyomLayout=L
function L.rowSelection() return {selected} end
function L.selectRows(_,_,index) selected=index end
function L.selectedPage() return L.objectives end
function L.hoveredRow() return selected end
function L.setVisible(show) visible=show end
function L.resetRightLists() resets=resets+1; selected=nil end
local objectDirty=false
DyomObjectsEditor={rows=function() return {} end,commit=noop,dirty=function() return objectDirty end}
local packageKey
DyomMissionPackageEditor={setMission=function(key) packageKey=key end}
local opened,save,cancel,callback
function dyomOpenInspector(_,_,row,apply,_,close) opened,save,cancel=row,apply,close end
DyomCarrec={canRecordModel=function(model) return model==411 end}
function dyomStartVehicleRecord(_,_,done) callback=done; return true end

-- Model stable serialization within a document, with a different key order
-- and a UI default added once on restore.
local snapshots,sequence={},0
function toJSON(m)
    local key=(m.order or "A").."|"..m.name.."|"..tostring(m.reward).."|"..#m.objectives
    snapshots[key]=DyomEditorWorkflow.copy(m)
    return key
end
function fromJSON(key)
    local m=DyomEditorWorkflow.copy(snapshots[key])
    sequence=sequence+1
    m.order=tostring(sequence)
    return m
end
DyomDrafts.write=function() return true end
local file=assert(io.open("client/editor.lua"))
local code=file:read("*a")
file:close()
local t=assert(loadstring(code..[[
editor.active,gui.window=true,{}
syncMeta=function() end
refresh=function(skip) if not skip then record() end end
applyMissionToGui=function() M.reward=M.reward or 0; refresh() end
return {editor=editor, gui=gui, state=function() return M,clipboard end, move=moveObjective, add=addObjective,
    test=testMission, save=saveMission, history=history, reset=startNewMission, record=record, waypoints=beginWaypoints,
    copy=copyRows}
]]))()
L.blocked=no
visible=true
local m=t.state()
local first,second,third={type="wait"},{type="wait"},{type="wait"}
m.objectives={first,second,third}
m.peds={{spawn=2,actions={{objective=1}}}}
m.musicMuteFrom,m.musicMuteTo=2,3
t.move(1)
assert(selected==2 and m.objectives[2]==first and m.peds[1].spawn==1)
assert(m.peds[1].actions[1].objective==2 and m.musicMuteFrom==1)
t.move(-1)
assert(selected==1 and m.objectives[2]==second and m.peds[1].spawn==2 and m.musicMuteFrom==2)
t.move(-1)
assert(m.objectives[1]==first)

t.add("race")
assert(callback and not opened and not visible and #m.objectives==3)
callback(nil)
assert(visible and cursor and not opened and #m.objectives==3 and m.peds[1].spawn==2)
t.add("race")
callback("recording")
assert(opened==m.objectives[2] and opened.routeRec=="recording" and #m.objectives==4)
cancel()
assert(#m.objectives==3 and selected==1 and m.musicMuteFrom==2 and m.peds[1].spawn==2)
t.add("race")
callback("recording")
save({rivals=""})
assert(#m.objectives==4 and m.objectives[2].routeRec=="recording" and m.musicMuteFrom==3)
t.waypoints({routeRec="recording"},"drivePath")
assert(not t.editor.tool and visible)

-- A field retains keyboard ownership even when the pointer is over the list.
source={kind="gui-edit"}
emit("onClientGUIFocus")
modifiers.lctrl=true
for _,key in ipairs({"x","c","v","a","z","y"}) do emit("onClientKey",key,true) end
modifiers.lctrl=nil
emit("onClientKey","arrow_d",true)
binds.delete()
assert(cancelled==0 and #m.objectives==4 and not select(2,t.state()))
emit("onClientGUIBlur")
modifiers.rctrl,modifiers.ralt=true,true
emit("onClientKey","c",true)
assert(cancelled==0)
modifiers.ralt=nil
emit("onClientKey","c",true)
assert(cancelled==1 and select(2,t.state()).rows[1].type=="race")
modifiers.rctrl=nil

for _,panel in ipairs({"pickups","objects"}) do
    t.gui.pickupForm={dirty=panel=="pickups"}
    objectDirty=panel=="objects"
    assert(not t.editor.guard("close",true))
    t.test()
    assert(not t.save())
    binds.delete()
    t.history(true)
    assert(#sent==0 and #m.objectives==4 and t.state()==m)
end
objectDirty=false
t.test()
assert(sent[1]=="dyom:test")
assert(t.save())
local stale=DyomDrafts.saveId
t.reset()
assert(not select(2,t.state()) and resets==1 and not selected)
emit("dyom:missionPackageSaved","old","folder",stale)
assert(not packageKey)
m=t.state()
m.reward=nil
t.editor.resetHistory()
m.name="Edited"
t.record()
t.history(true)
assert(t.state().name~="Edited" and t.state().reward==0 and DyomDrafts.saved==toJSON(t.state()))
t.history(false)
assert(t.state().name=="Edited")
assert(t.save())
emit("dyom:missionPackageSaved","current","folder",DyomDrafts.saveId)
assert(packageKey=="current")
emit("dyom:missionPackageSaved",false,false)
assert(not packageKey)
print("Editor transitions, race cancellation, focus, panels, history and late saves passed.")
