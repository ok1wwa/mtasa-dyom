-- Simulate Enter near a vehicle while saving an editor route.
root,resourceRoot,localPlayer={},{},{}
local events,vehicle={},{}
local held,now,enabled,cancelled=nil,0,true,false
local function noop() end
addEvent,triggerServerEvent,outputChatBox=noop,noop,noop
function addEventHandler(name,_,fn) events[name]=fn end
function guiGetScreenSize() return 1280,720 end
function dyomEditorMenuKey() return "u" end
function isControlEnabled(key) assert(key=="enter_exit"); return enabled end
function toggleControl(key,value)
    assert(key=="enter_exit" and not (held and value))
    enabled=value
end
function cancelEvent() cancelled=true end
function getKeyState(key) return key==held end
function getTickCount() return now end
function getVehicleType() return "Automobile" end
function isElement(e) return e==vehicle end
function getPedOccupiedVehicle() return vehicle end
function getElementPosition() return now/100,0,10 end
function getElementRotation() return 0,0,0 end
getElementVelocity=getElementRotation
getPedAnalogControlState,getPedControlState=noop,noop
isMTAWindowActive,guiGetInputEnabled=noop,noop

dofile("modules/carrec.lua")
dofile("client/vehicle_recorder.lua")
for _,key in ipairs({"enter","num_enter"}) do
    local saved
    assert(dyomStartVehicleRecord({model=400},{},function(route)
        assert(not held and not saved)
        saved=assert(DyomCarrec.decode(route))
    end))
    assert(not enabled)
    events["dyom:recReady"](vehicle)
    events.onClientKey("r",true)
    now=now+500
    cancelled,held=false,key
    events.onClientKey(key,true)
    assert(cancelled)
    now=now+1000
    events.onClientPreRender()
    assert(dyomCarrecBusy() and not enabled and not saved)
    held=nil
    events.onClientKey(key,false)
    events.onClientPreRender()
    assert(enabled and not dyomCarrecBusy() and saved.duration==500)
    cancelled=false
    events.onClientKey(key,true)
    assert(not cancelled)
end
enabled=false
assert(dyomStartVehicleRecord({model=400}))
dyomStopVehicleRecord()
assert(not enabled)
print("Recorder saves at key-down and restores vehicle controls only after release.")
