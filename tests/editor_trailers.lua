-- Lua 5.1. Run the editor's real preview, inspector and Move handlers with local MTA doubles.
dofile("modules/options.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")

local function noop() end
local events={}
root,resourceRoot,localPlayer={},{},{}
DyomLayout={actors=1,vehicles=2,pickups=3,objects=4,objectives=5,setVisible=noop}
DyomObjectsEditor={rows=function() return {} end}
DyomAssetPreview={isOpen=noop}
DyomMissionModels={id=function(_,model) return model end}
DyomTools={cleanView=function() return true end}
function guiGetScreenSize() return 1920,1080 end
function guiGridListGetSelectedItem() return 0 end
function getValidPedModels() return {} end
function addEventHandler(name,_,fn) events[name]=fn end
addEvent,addCommandHandler,bindKey,setTimer,guiSetInputMode=noop,noop,noop,noop,noop
fileExists,guiGetInputMode,showCursor,guiGetVisible=noop,noop,noop,noop
dyomCameraBusy,dyomVehicleWorkshopOpen,isMTAWindowActive,isCursorShowing,getKeyState=noop,noop,noop,noop,noop
setElementFrozen,setElementCollisionsEnabled,setElementAlpha,cancelEvent=noop,noop,noop,noop
function isElement(e) return type(e)=="table" and not e.destroyed end
function destroyElement(e) e.destroyed=true end
function getElementPosition(e) return e.x,e.y,e.z end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function getElementRotation(e) return 0,0,e.rot or 0 end
function setElementRotation(e,_,_,angle) e.rot=angle end
function getElementInterior(e) return e.int or 0 end
function getElementDimension(e) return e.dim or 17 end
function setElementInterior(e,i) e.int=i end
function setElementDimension(e,d) e.dim=d end
function getElementType() return "vehicle" end
function getVehicleType() return "Automobile" end
function getVehicleNameFromModel(model) return tostring(model) end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 1 end
function getVehicleColor() return 1,2,3 end
setVehicleColor,DyomOptions.applyVehiclePaint,DyomOptions.applyVehicleParts=noop,noop,noop
function createVehicle(model,x,y,z,_,_,rot) return {model=model,x=x,y=y,z=z,rot=rot} end
function setElementModel(e,model) e.model=model; return true end
function createBlip() return {} end
function attachElements(blip,vehicle) vehicle.blip=blip end
function attachTrailerToVehicle(truck,trailer)
    assert(not truck.trailer and not trailer.truck and truck.dim==trailer.dim)
    assert(trailer.rot==truck.rot)
    local x,y,z=getElementPosition(truck)
    local rad=math.rad(truck.rot)
    -- GTA corrects the rough spawn offset to the actual tow bar.
    assert(math.abs(trailer.x-x-9*math.sin(rad))<0.001)
    assert(math.abs(trailer.y-y+9*math.cos(rad))<0.001)
    setElementPosition(trailer,x+8*math.sin(rad),y-8*math.cos(rad),z+0.25)
    truck.trailer,trailer.truck=trailer,truck
    return true
end
function detachTrailerFromVehicle(truck,trailer)
    assert(truck.trailer==trailer and trailer.truck==truck)
    truck.trailer,trailer.truck=nil,nil
end
local cx,cy=100,200
function getCameraMatrix() return 1,2,3 end
function getWorldFromScreenPosition() return cx,cy,30 end
function processLineOfSight() return true,cx,cy,30 end

local code=assert(io.open("client/editor.lua")):read("*a")
local editor,gui,rows,preview,rebuild,edit,move=assert(loadstring(code..[[
editor.active=true
refresh=rebuildPreview
return editor,gui,M.vehicles,function(i) return previewElements.vehicles[i] end,rebuildPreview,editEntity,beginEntityMove
]]))()
local function pose(e,x,y,z,rot)
    assert(math.abs(e.x-x)<0.001 and math.abs(e.y-y)<0.001 and math.abs(e.z-z)<0.001 and e.rot==rot)
end
rows[1]={model=584,x=-800,y=-20,z=2,rot=40,trailerAttach=0}
rows[2]={model=515,x=10,y=20,z=5,rot=0}
rows[3]={model=514,x=40,y=50,z=6,rot=90}
rebuild()
local panel={vehicle=rows[1],dirty=true,draft=setmetatable({trailerAttach=2},{__index=rows[1]})}
gui.vehiclePanel=panel
gui.previewVehicleField("trailerAttach",2,panel.draft)
assert(preview(1).truck==preview(2) and preview(1).blip)
pose(preview(1),10,12,5.25,0)
panel.draft.trailerAttach=3
gui.previewVehicleField("trailerAttach",3,panel.draft)
assert(not preview(2).trailer and preview(1).truck==preview(3))
pose(preview(1),48,50,6.25,90)
panel.draft.model=411
gui.previewVehicleField("model",411,panel.draft)
assert(not preview(1).truck)
pose(preview(1),-800,-20,2,40)
panel.draft.model=584
gui.previewVehicleField("model",584,panel.draft)
assert(preview(1).truck==preview(3))
rebuild() -- model reload during a draft, trailer listed before the truck
assert(preview(1).truck==preview(3) and rows[1].trailerAttach==0)
panel.dirty=false
rebuild() -- Cancel
pose(preview(1),-800,-20,2,40)
rows[1].trailerAttach=2
rebuild() -- Apply / load
assert(preview(1).truck==preview(2))

local rotate,cancel,change
function dyomOpenInspector(_,_,_,_,onRotate,onCancel,_,onChange)
    rotate,cancel,change=onRotate,onCancel,onChange
end
edit("vehicles",1,"Trailer")
change("trailerAttach",0)
pose(preview(1),-800,-20,2,40)
change("trailerAttach",3)
assert(preview(1).truck==preview(3))
cancel()
assert(preview(1).truck==preview(2))
edit("vehicles",2,"Truck")
change("x","60")
rotate(90)
pose(preview(1),68,20,5.25,90)
cancel()
pose(preview(1),10,12,5.25,0)

assert(not move("vehicles",1))
assert(move("vehicles",2))
events.onClientRender()
local ghost=editor.placementTrailer
pose(ghost,100,192,31.25,0)
cx,cy=300,400
for i=1,18 do events.onClientKey("mouse_wheel_up",true) end
events.onClientRender()
pose(ghost,308,400,31.25,90)
pose(preview(1),10,12,5.25,0)
events.onClientKey("mouse2",true)
events.onClientPreRender()
assert(ghost.destroyed and rows[2].x==10)
assert(move("vehicles",2))
events.onClientRender()
events.onClientKey("mouse1",true)
events.onClientPreRender()
pose(rows[2],300,400,31,0)
pose(preview(1),300,392,31.25,0)
pose(rows[1],-800,-20,2,40)
assert(rows[1].trailerAttach==2 and not editor.placementTrailer)
-- Two non-overlapping mission stages can use the same truck.
rows[1].hide=1
rows[4]={model=435,x=0,y=0,z=2,rot=40,trailerAttach=2,spawn=2}
panel.vehicle=rows[4]
rebuild()
assert(preview(4).truck==preview(2) and not preview(1).truck)
pose(preview(1),-800,-20,2,40)
print("Live trailer selection, reassignment, cancel, rotation and Move passed.")
