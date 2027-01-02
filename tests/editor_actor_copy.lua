-- Lua 5.1. Use the editor's actual clipboard, splice and preview creation with mocked MTA peds.
dofile("modules/options.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")
dofile("client/editor_actor_panel.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")

local function noop() end
local events,timers={},{}
root,resourceRoot,localPlayer={},{},{}
DyomLayout={actors=1,vehicles=2,pickups=3,objects=4,objectives=5,setVisible=noop,selectRows=noop}
DyomObjectsEditor={rows=function() return {} end,sync=noop}
local selected
function DyomLayout.selectRows(page,ids) if page==DyomLayout.actors then selected=ids[1] end end
DyomLayout.restoreRows,DyomLayout.setPickups=noop,noop
guiGridListClear,guiGridListAddRow,guiGridListSetItemText=noop,noop,noop
DyomAssetPreview={lightPed=noop}
DyomMissionModels={id=function(_,model) return model end,previewWeapon=noop}
function guiGetScreenSize() return 1920,1080 end
function getValidPedModels() return {} end
function fileExists() return false end
function addEventHandler(event,_,fn) events[event]=fn end
function setTimer(fn,ms) timers[ms]=fn end
guiGetInputMode,guiSetInputMode,showCursor=noop,noop,noop
addEvent,addCommandHandler,bindKey,outputChatBox=noop,noop,noop,noop
function isElement(e) return type(e)=="table" and not e.destroyed end
function destroyElement(e) e.destroyed=true end
function createPed() return {kind="ped",streamed=true} end
function createBlip() return {} end
function getElementType(e) return e.kind end
function getElementData(e,key) return e[key] end
function setElementData(e,key,value,sync) assert(sync==false); e[key]=value end
function isElementStreamedIn(e) return e.streamed end
function isPedDead() return false end
function getElementHealth() return 100 end
function isPedInVehicle() return false end
function isElementSyncer() return true end
function getElementInterior() return 0 end
function getElementDimension() return 1 end
setElementInterior,setElementDimension,setElementFrozen,setElementCollisionsEnabled=noop,noop,noop,noop
function setPedAnimation(ped,block,anim)
    ped.block,ped.anim=block,anim
    ped.plays=(ped.plays or 0)+1
    return true
end
function getPedAnimation(ped) return ped.block,ped.anim end

local file=assert(io.open("client/editor.lua"))
local code=file:read("*a")
file:close()
local gui,rows,copy,paste,duplicate,preview,move,place,stage,objectives,routeEditor,vehicles=assert(loadstring(code..[[
editor.active=true
syncMeta,record,refreshStats,updatePlayerPortrait=function() end,function() recorded=(recorded or 0)+1 end,function() end,function() end
DyomEditorUnderTest=editor
return gui,M.peds,copyRows,pasteRows,duplicateRows,function(i) return previewActors[i] end,beginEntityMove,placeObject,stepValue,M.objectives,function(car) refresh=function() end; M.vehicles[1]=car; editObjective(1) end,M.vehicles
]]))()
dofile("client/anim_sync.lua")
local actor={name="Dancer",model=7,weapon=0,x=1,y=2,z=3,rot=90,block="PED",anim="IDLE"}
rows[1]=actor
local draft=setmetatable({block="DANCING",anim="dance_loop"},{__index=actor})
gui.actorPanel={actor=actor,dirty=true,draft=draft}
copy("peds",{1})
draft.anim="dnce_M_a"
paste("peds",1)
assert(rows[2].block=="DANCING" and rows[2].anim=="dance_loop","clipboard lost the visible animation")
assert(rows[2].name==actor.name and rows[2].x==1 and rows[2].rot==90)
assert(actor.block=="PED" and actor.anim=="IDLE" and gui.actorPanel.dirty)
duplicate("peds",{1},"Duplicated")
assert(rows[2].anim=="dnce_M_a" and rows[3].anim=="dance_loop")
draft.block,draft.anim="",""
duplicate("peds",{1},"Duplicated")
assert(rows[2].anim=="" and rows[2].block=="" and not preview(2).anim)
draft.block="DANCING"
duplicate("peds",{1},"Duplicated")
assert(#rows==4,"incomplete draft became a broken copy")
paste("peds",0)
assert(selected==2 and rows[selected]==actor and rows[1].anim=="dance_loop")
table.remove(rows,1)
gui.actorPanel=nil
local queued={x=4,y=5,z=6,model=7,weapon=0,block="PED",anim="IDLE",actions={{kind="animation",block="DANCING",anim="dance_loop"}}}
rows[5]=queued
queued.dropPickup=1
duplicate("peds",{1,5},"Cloned")
assert(queued.dropPickup==1 and rows[7].dropPickup==0)
assert(rows[6].block=="PED" and rows[6].anim=="IDLE" and preview(6).anim=="IDLE")
assert(rows[7].actions[1].anim=="dance_loop" and not preview(7).anim)
rows[7].actions[1].anim="other"
assert(queued.actions[1].anim=="dance_loop")

-- Simulate streaming out and back in, then a local reset of an already visible copy.
source=preview(6)
source.block,source.anim=nil,nil
events.onClientElementStreamIn()
assert(source.anim=="IDLE","animation missing after stream-in")
function getElementsByType() return {source} end
local plays=source.plays
timers[1000]()
assert(source.plays==plays,"healthy clip restarted")
source.anim=nil
timers[1000]()
assert(source.anim=="IDLE")
dyomPreviewActorAnimation(source,{block="",anim=""})
assert(not source.anim and not source["dyom:anim"])
timers[1000]()
assert(not source.anim,"cleared animation restored")
source.streamed=false
dyomPreviewActorAnimation(source,actor)
assert(not source.anim)
source.streamed=true
events.onClientElementStreamIn()
assert(source.anim=="IDLE")

-- The Move tool creates a separate ped, then rebuilds all previews after placement.
local ghost
dyomCameraBusy,dyomVehicleWorkshopOpen,guiGetVisible,DyomAssetPreview.isOpen=noop,noop,noop,noop
isMTAWindowActive,isCursorShowing,getKeyState=noop,noop,noop
setElementRotation,setElementAlpha,dxDrawText,tocolor=noop,noop,noop,noop
function getElementRotation() return 0,0,0 end
function getElementPosition(ped) return ped.x or 0,ped.y or 0,ped.z or 0 end
function getDistanceBetweenPoints3D() return 200 end
function getCameraMatrix() return 1,2,3 end
function getWorldFromScreenPosition() return 10,20,30 end
function processLineOfSight() return true,10,20,30 end
function setElementPosition(ped,x,y,z,warp)
    assert(warp==false)
    ghost=ped
    ghost.x,ghost.y,ghost.z=x,y,z
end
assert(move("peds",6))
events.onClientRender()
events.onClientRender()
assert(ghost.anim=="IDLE" and ghost.plays==1)
place()
events.onClientPreRender()
assert(ghost.destroyed and rows[6].x==10 and rows[6].anim=="IDLE" and preview(6).anim=="IDLE")
assert(rows[1].x==1)
print("Actor copy, paste, duplicate, queue isolation, movement and preview animations passed.")

local field,initial,apply
function dyomOpenInspector(_,fields,row,submit)
    field,initial,apply=fields[1],row,submit
end
objectives[1]={type="enter",target=1}
objectives[2]={type="kill",target=3}
rows[1].spawn,rows[2].spawn=2,0
stage("peds",{1},"spawn")
assert(initial.spawn==2 and field.values[1]==0 and field.optionLabel(0)=="Mission start")
assert(field.optionLabel(1)=="1: Enter Vehicle ID 1" and field.optionLabel(2)=="2: Kill actor ID 3")
stage("peds",{1,2},"spawn")
assert(initial.spawn==nil and DyomOptions.read(field,nil)==nil)
assert(apply({spawn=DyomOptions.read(field,1)}))
assert(rows[1].spawn==1 and rows[2].spawn==1)
stage("peds",{1,2},"hide")
assert(field.optionLabel(0)=="Never" and initial.hide==0)
rows[2].actionStart=2
assert(not apply({hide=1}) and rows[1].hide==nil and rows[2].hide==nil)
rows[2].actionStart=0
assert(apply({hide=1}))
stage("peds",{1,2},"spawn")
assert(not apply({spawn=2}) and rows[1].spawn==1 and rows[2].spawn==1)
assert(apply({spawn=0}) and rows[1].spawn==0 and rows[2].spawn==0)
print("Context menu objective choices and multi-selection passed.")

-- Drive route keeps the recording in its draft until Apply, independently of the vehicle.
-- the actor form: a chosen animation plays on the placed actor, and cancelling brings the old one back
do
    local keep,change,cancel,preview2=dyomOpenInspector,nil,nil,nil
    function dyomOpenInspector(_,_,_,_,_,close,_,changed,_,options) cancel,change,preview2=close,changed,options end
    gui.actorPanel=nil
    local row,rotation=rows[1],setElementRotation
    setElementRotation=noop
    row.block,row.anim,row.actions,row.vehicle="PED","IDLE",nil,nil
    DyomLayout.clearSearch=DyomLayout.clearSearch or noop
    DyomEditorApi.edit("peds",1)
    local ped=preview2.animation.ped()
    assert(ped and ped==preview(1))
    change("block","CAR"); assert(ped.anim~="IDLE" or ped.block~="CAR","half a choice is not played")
    change("anim","Sit_relaxed"); assert(ped.block=="CAR" and ped.anim=="Sit_relaxed")
    dyomPreviewActorAnimation(ped,{block="PED",anim="looked at"}); preview2.animation.restore(ped)
    assert(ped.anim=="Sit_relaxed","back to the chosen one")
    assert(row.anim=="IDLE","not applied yet")
    cancel(); assert(ped.block=="PED" and ped.anim=="IDLE","cancelled")
    dyomOpenInspector,setElementRotation=keep,rotation
end
dofile("modules/carrec.lua")
dofile("client/inspector.lua")
local actions,complete
function getVehicleType() return "Automobile" end
function getVehicleNameFromModel() return "Linerunner" end
function dyomCameraBusy() return false end
function dyomOpenInspector(_,_,draft,submit,_,_,extra)
    actions,initial,apply=extra,draft,submit
end
local car={model=403,x=10,y=20,z=30,rot=90}
function dyomStartVehicleRecord(spec,options,callback)
    assert(spec.model==403 and spec.x==10 and options.owner==car)
    complete=callback
    return true
end
local route={type="vehicleRoute",routeAction="drive",target=1,routePoints="old"}
objectives[1]=route
routeEditor(car)
assert(actions.label=="Draw route (free camera)" and actions.second.label=="Carrec Path")
assert(not actions.second.run({routeAction="stop",target=1}))
local ok,_,start=actions.second.run(route)
assert(ok)
start()
local encoded="cr1|0,10,20,30,0,0,90,0,0,0,0,0;1000,11,20,30,0,0,90,0,0,0,0,0"
complete(encoded)
assert(initial.routeRec==encoded and not route.routeRec and not car.routeRec)
apply({target=1,routeAction="drive"})
assert(route.routeRec==encoded and route.routePoints=="" and route.drivePath~="")
print("Drive route Carrec Path capture and apply passed.")

-- Exercise the clipboard with references inside the same group.
DyomObjectsEditor.commit=noop
vehicles[2],vehicles[3]={model=584,trailerAttach=3},{model=515}
duplicate("vehicles",{2,3},"Duplicated")
assert(vehicles[2].trailerAttach==3 and vehicles[4].trailerAttach==5)
duplicate("vehicles",{4},"Duplicated")
assert(vehicles[5].trailerAttach==0 and vehicles[4].trailerAttach==6)
copy("vehicles",{2},true)
assert(#vehicles==5)
paste("vehicles",0)
assert(vehicles[1].trailerAttach==3 and vehicles[3].model==515)
copy("vehicles",{1},true)
duplicate("vehicles",{1},"Duplicated")
paste("vehicles",5)
assert(vehicles[6].trailerAttach==3 and vehicles[3].model==515)
vehicles[7],vehicles[8],vehicles[9]={model=537},{model=569,trainAttach=7},{model=570,trainAttach=8}
copy("vehicles",{7,8,9})
paste("vehicles",1)
paste("vehicles",2)
assert(vehicles[4].trainAttach==3 and vehicles[5].trainAttach==4)
assert(vehicles[6].trainAttach==2 and vehicles[7].trainAttach==6)
assert(vehicles[14].trainAttach==13 and vehicles[15].trainAttach==14)
copy("vehicles",{2,6,7},true)
paste("vehicles",12)
assert(vehicles[14].trainAttach==13 and vehicles[15].trainAttach==14)
do
    -- several rows in one form: only what was filled in changes, as one undo step
    dofile("client/editor_bulk.lua")
    function getWeaponNameFromID(id) return "Weapon "..id end
    local editor=DyomEditorUnderTest
    editor.active,editor.free=true,function() return true end
    for i=#rows,1,-1 do rows[i]=nil end
    for i=1,10 do
        rows[i]={name="Guard "..i,group="neutral",behaviour="Legacy",weapon=22,ammo=i,health=100,accuracy=30,shoot=300,model=102,
            x=0,y=0,z=0,rot=0,spawn=0,hide=0,survive=0,vehicle=0,glue=0,dropPickup=0,block="",anim="",dual=i==1,customWeapon=i==2 and "gun" or nil}
    end
    rows[3].group,rows[3].behaviour="friend","ALLY_HOLD"
    gui.actorPanel,gui.showActor=nil,nil
    local form
    function dyomOpenInspector(title,fields,row,apply) form={title=title,fields=fields,apply=apply} end
    local ids={1,2,3,4,5,6,7,8,9,10}
    editor.editSelected("peds",ids)
    assert(form.title:find("10 selected"))
    local values,by={},{}
    for _,field in ipairs(form.fields) do values[field.key],by[field.key]=field.default,field end
    assert(by.bulk_health.label:find("now 100") and by.bulk_ammo.label:find("now mixed") and by.bulk_group.optionLabel("keep")=="Keep (mixed)")
    local ok,reason=form.apply(values); assert(ok==false and reason:find("at least one"))
    local function choose(key,label)
        for _,id in ipairs(by[key].values) do if by[key].optionLabel(id)==label then values[key]=id; return end end
        error(label)
    end
    choose("bulk_group",DyomOptions.groupLabels.enemy1); choose("bulk_weapon","Weapon 31"); choose("bulk_meleeDifficulty","Hard")
    values.bulk_health="250"
    ok,reason=form.apply(values); assert(ok==false and reason:find("1 to 200") and rows[1].health==100)
    values.bulk_health="150"
    local before=recorded or 0
    assert(form.apply(values)~=false)
    assert(recorded==before+1,"one step to undo")
    for i,row in ipairs(rows) do
        assert(row.group=="enemy1" and row.weapon==31 and row.health==150 and row.meleeDifficulty=="hard" and row.ammo==i and row.name=="Guard "..i)
        assert(row.behaviour=="Legacy" and not row.dual and not row.customWeapon)
    end
    -- nothing changes when one of them would become invalid
    rows[4].hide,rows[4].spawn=1,2
    for key in pairs(values) do values[key]=by[key].default end
    values.bulk_health="50"
    ok,reason=form.apply(values); assert(ok==false and reason:find("ID 4") and rows[1].health==150)
    local W=DyomEditorWorkflow
    assert(W.waypointSlot({{0,0,0},{10,0,0},{10,10,0}},{5,1,0})==2 and W.waypointSlot({{0,0,0},{10,0,0},{10,10,0}},{9,6,0})==3)
end
print("Vehicle clipboard links passed.")
