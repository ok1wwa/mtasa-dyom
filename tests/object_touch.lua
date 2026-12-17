-- Run from the repository root with Lua 5.1: a "touch object" objective notices the player against the object.
local handlers,sent={}, {}
resourceRoot,root,localPlayer={},{},{kind="player"}
DyomObjects={}
function guiGetScreenSize() return 1920,1080 end
function addEvent() end
function addEventHandler(name,_,fn) handlers[name]=handlers[name] or fn end
function getTickCount() return 1000 end
function setTimer() end
function addCommandHandler() end
function isElement(e) return type(e)=="table" end
function isElementStreamedIn() return true end
function getElementInterior() return 3 end
function getPedOccupiedVehicle() return nil end
function getPedContactElement() return nil end
function triggerServerEvent(name,_,el) sent[#sent+1]={name,el} end
-- a door: 1.4 m wide (x), 0.1 m thick (y), 2.2 m tall, its origin at the hinge at floor level, turned 90 degrees
local door={}
function getElementBoundingBox() return 0,-0.05,0,1.4,0.05,2.2 end
function getElementMatrix() return {{0,1,0},{-1,0,0},{0,0,1},{10,20,5}} end
local px,py,pz
function getElementPosition(e) if e==localPlayer then return px,py,pz end return 10,20,5 end
dofile("client/objects.lua")
-- in the door's own axes: the door runs along +y in the world from (10,20) to (10,21.4)
assert(math.abs(dyomDistanceToObjectBox(door,10,20.7,6)) < 1e-9, "inside the door")
assert(math.abs(dyomDistanceToObjectBox(door,10.45,20.7,6)-0.4) < 1e-9, "0.4 m in front of it")
assert(math.abs(dyomDistanceToObjectBox(door,10,23.4,6)-2) < 1e-9, "2 m past its far edge")
handlers["dyom:started"]()
handlers["dyom:objObjective"]("touchObject",door,14,{radius=2})
px,py,pz = 10.5,20.7,6      -- pressed against the middle of the door: 1.5 m from its hinge, 1 m above it
handlers.onClientPreRender()
assert(#sent==1 and sent[1][1]=="dyom:objTouched" and sent[1][2]==door)
-- DYOM mission doors swing (are let go) when they are GTA swing doors; other objects stay frozen
function engineGetModelPhysicalPropertiesGroup(model) return model == 1492 and 12 or (model == 1220 and 30 or -1) end
function engineGetObjectGroupPhysicalProperty(group) return group == 12 and "swingdoor" or "small_box" end
function getElementType(e) return e.kind end
function getElementModel(e) return e.model end
function getElementData(e,k) return e[k] or false end
function isElementFrozen(e) return e.frozen end
function setElementFrozen(e,v) e.frozen=v end
local legacyDoor={kind="object",model=1492,frozen=true,["dyom:mapObj"]={door=true}}
local editorDoor={kind="object",model=1492,frozen=true,["dyom:mapObj"]={}}
local box={kind="object",model=1220,frozen=true,["dyom:mapObj"]={door=true}}
for _,obj in ipairs({legacyDoor,editorDoor,box}) do source=obj; handlers.onClientElementStreamIn() end
assert(legacyDoor.frozen==false and editorDoor.frozen and box.frozen)
print("Touch objects notice a player against them; DYOM doors swing.")
