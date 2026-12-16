local function noop() end
local function zero() return 0 end
guiGetScreenSize=zero
addEvent,addEventHandler,triggerServerEvent=noop,noop,noop
function setTimer(fn) fn() end
function isElement(el) return type(el)=="table" and not el.dead end
function destroyElement(el) el.dead=true end
getElementDimension,getElementInterior=zero,zero
setElementInterior,setElementDimension,setElementDoubleSided,setObjectScale=noop,noop,noop,noop
function createObject() return {} end
createBlip=noop
function setElementFrozen(e,v) e.frozen=v end
function setElementCollisionsEnabled(e,v) e.solid=v end
DyomObjects={decode=function() return {{},{collisions=false},{collisions=true},{camera=true},{sound=true},{effect=true}} end}
dofile("client/objects_editor.lua")
local E=DyomObjectsEditor
E.sync({player={mapObjects="sample"}})
triggerServerEvent("dyom:editor",{},true)
local previews={}
E.visitPreviews(function(_,i,e) previews[i]=e end)
assert(#previews==6)
for i,e in ipairs(previews) do assert(e.frozen and e.solid==(i==1 or i==3)) end
triggerServerEvent("dyom:editor",{},false)
for _,e in ipairs(previews) do assert(e.dead) end
print("Editor collision flags, special objects and teardown passed.")
