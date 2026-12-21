local vehicle, commands, sent, keyHandler, command, cancelled, contact, attached = {}, {enter_passenger=""}, {}
local function no() return false end
isPedInVehicle,isPedDead,isCursorShowing,dyomObjectEditorBusy,dyomCarrecBusy,dyomCameraBusy=no,no,no,no,no,no
isChatBoxInputActive,isMTAWindowActive,guiGetInputEnabled,dyomInputUses=no,no,no,no
function getPedContactElement() return contact end
function isElement(v) return v==vehicle end
function getElementType() return "vehicle" end
function isElementAttached() return attached end
function getElementPosition() return 0,0,0 end
processLineOfSight=no
function addCommandHandler(name,fn) assert(name=="dyomglue"); command=fn end
function bindKey(key,state,name)
    assert(key=="g" and state=="down" and name=="dyomglue")
    commands[name]=""
end
function getCommandsBoundToKey() return commands end
function addEventHandler(name,_,fn) assert(name=="onClientKey"); keyHandler=fn end
function cancelEvent() cancelled=true end
function triggerServerEvent(name,_,v)
    assert(name=="dyom:vehicleGlue")
    table.insert(sent,v)
end
dofile("client/vehicle_glue.lua")
local function press(key)
    cancelled=false
    keyHandler(key,true)
    if not cancelled and key=="g" and commands.dyomglue then command() end
    keyHandler(key,false)
    return cancelled
end
assert(not press("g") and #sent==0)
contact=vehicle
assert(not press("j") and #sent==0)
assert(press("g") and #sent==1 and sent[1]==vehicle)
attached,contact=true,nil
assert(press("g") and #sent==2 and sent[2]==false)
commands.dyomglue=nil
assert(not press("g") and #sent==2)
print("Vehicle glue and passenger bind passed.")
