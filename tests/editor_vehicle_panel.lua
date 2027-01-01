-- Run from the repository root with Lua 5.1.
dofile("modules/options.lua")
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")
local function element(kind,parent,text)
    local e={kind=kind,parent=parent,text=text or "",visible=true,enabled=true,handlers={},children={}}
    if parent then parent.children[#parent.children+1]=e end
    return e
end
local function fire(e,event,...)
    for _,fn in ipairs(e.handlers[event] or {}) do fn(...) end
end
function addEventHandler(event,target,callback)
    target.handlers[event]=target.handlers[event] or {}
    table.insert(target.handlers[event],callback)
end
function guiCreateScrollPane(x,y,w,h,relative,parent) return element("pane",parent) end
function guiCreateButton(x,y,w,h,text,relative,parent) return element("button",parent,text) end
function guiCreateStaticImage(x,y,w,h,path,relative,parent) return element("image",parent) end
function guiCreateLabel(x,y,w,h,text,relative,parent) return element("label",parent,text) end
function guiCreateEdit(x,y,w,h,text,relative,parent) return element("edit",parent,text) end
function guiCreateComboBox(x,y,w,h,text,relative,parent) local e=element("combo",parent,text);e.items={};e.selected=-1;return e end
function guiCreateCheckBox(x,y,w,h,text,checked,relative,parent) local e=element("checkbox",parent,text);e.checked=checked;return e end
function guiSetText(e,text) e.text=text; if e.kind=="edit" then fire(e,"onClientGUIChanged") end end
function guiGetText(e) return e.text end
function guiSetVisible(e,v) assert(type(v)=="boolean"); e.visible=v end
function guiSetEnabled(e,v) e.enabled=v end
function guiSetProperty(e,key,value) e[key]=value end
function guiSetAlpha(e,value) e.alpha=value end
function guiSetFont() end
function guiSetPosition(e,x,y) e.x,e.y=x,y end
function guiLabelSetVerticalAlign() end
function guiLabelSetHorizontalAlign() end
function guiEditSetMaxLength() end
function guiCheckBoxSetSelected(e,v) e.checked=v end
function guiCheckBoxGetSelected(e) return e.checked end
function guiComboBoxAddItem(e,value) e.items[#e.items+1]=value;return #e.items-1 end
function guiComboBoxClear(e) e.items={};e.selected=-1 end
function guiComboBoxSetSelected(e,index) e.selected=index end
function guiComboBoxGetSelected(e) return e.selected end
function getWeaponNameFromID(id) return "Weapon "..id end

dofile("vehicles/vehicle_trunk.lua")
dofile("modules/carrec.lua")
root=element("root")
dofile("client/mission_weapons.lua")
dofile("client/editor_vehicle_panel.lua")
local recorded=false
local fleet={{model=411},{model=515,name="Roadtrain"},{model=514,name="Tanker"},{model=584}}
local panel=DyomVehiclePanel.create(element("parent"),1,{vehicles=function() return fleet end,actions={record=function() recorded=true end},browse=function(_,pick) pick(458) end,objectives=function() return {"Checkpoint", "Reach car"} end})
local reset,restored
panel.captureScroll=function(changed)
    reset,restored=changed,false
    return function() restored=true end
end
panel.load(fleet[4])
assert(reset and restored)
panel.load(fleet[4])
assert(reset==false and restored)
local hitch=panel.fields.trailerAttach.control
assert(hitch.visible and #hitch.items==3 and hitch.items[2]=="2: Roadtrain [515]")
guiComboBoxSetSelected(hitch,2)
fire(hitch,"onClientGUIComboBoxAccepted")
assert(panel.dirty and panel.read().trailerAttach==3 and not fleet[4].trailerAttach)
fleet[4].trailerAttach=3
panel.load(fleet[4])
assert(hitch.selected==2 and not panel.dirty)
fire(panel.fields.model.button,"onClientGUIClick","left","up")
assert(not hitch.visible and panel.read().trailerAttach==0)
panel.load({model=569,trainAttach=3})
assert(panel.read().trainAttach==3)
fire(panel.fields.model.button,"onClientGUIClick","left","up")
assert(panel.read().trainAttach==0,"switching to a road car must clear its train link")
local vehicle={name="Test car",model=405,spawn=1,hide=2,survive=0,trunkEnabled=true,trunkItem1="empty",trunkAmount1=50}
panel.load(vehicle)
assert(not hitch.visible and panel.read().trailerAttach==0)
local v,reason=panel.read(); assert(v,reason)
assert(v.name=="Test car" and v.spawn==1 and v.hide==2 and v.trunkEnabled and v.trunkItem1=="empty")
assert(panel.fields.spawn.control.items[2]=="1: Checkpoint")
local route=panel.groups[4]
assert(route.name=="Vehicle route" and not route.actions[1].button.visible)
fire(route.button,"onClientGUIClick","left","up")
assert(route.actions[1].button.visible and route.actions[1].button.x==2 and route.actions[2].button.x==181)
assert(not reset and restored)
fire(route.actions[1].button,"onClientGUIClick","left","up")
assert(recorded)
fire(route.button,"onClientGUIClick","left","up")
assert(not route.actions[1].button.visible)
assert(panel.fields.paintjob==nil)
local trunk=panel.groups[3]
fire(trunk.button,"onClientGUIClick","left","up")
assert(panel.fields.trunkItem1.control.y==panel.fields.trunkItem2.control.y and panel.fields.trunkItem2.control.y==panel.fields.trunkItem3.control.y)
assert(panel.fields.trunkItem1.control.x<panel.fields.trunkItem2.control.x and panel.fields.trunkItem2.control.x<panel.fields.trunkItem3.control.x)
assert(panel.fields.trunkItem4.control.y==panel.fields.trunkItem5.control.y and panel.fields.trunkItem5.control.y==panel.fields.trunkItem6.control.y)
assert(panel.fields.trunkItem4.control.y>panel.fields.trunkItem1.control.y)
assert(panel.fields.trunkAmount1.control.y==panel.fields.trunkAmount3.control.y)
fire(panel.fields.model.button,"onClientGUIClick","left","up")
assert(panel.dirty and panel.read().model==458 and vehicle.model==405)
assert(panel.draft.model==458 and panel.draft.name=="Test car")
guiComboBoxSetSelected(panel.fields.spawn.control,0)
fire(panel.fields.spawn.control,"onClientGUIComboBoxAccepted")
assert(panel.draft.spawn==0 and vehicle.spawn==1)
panel.load(vehicle)
guiSetText(panel.fields.name.control,"Changed"); assert(panel.dirty and vehicle.name=="Test car")
assert(panel.read().name=="Changed" and panel.draft.name=="Changed")
-- typing a field back to its stored value is no change: no "Apply changes" prompt for it
guiSetText(panel.fields.name.control,"Test car"); assert(not panel.dirty, "changed back")
guiSetText(panel.fields.name.control,"Changed")
panel.load(vehicle); assert(not panel.dirty)
-- choosing the same value in a list again is no change either
fire(panel.fields.spawn.control,"onClientGUIComboBoxAccepted"); assert(not panel.dirty)
guiComboBoxSetSelected(panel.fields.hide.control,0)
assert(panel.read().hide==0)
vehicle.customModel="405_sedan"
panel.load(vehicle)
local custom=panel.read()
assert(custom.customModel=="405_sedan" and custom.rims==0 and #custom.upgrades==0)
fire(panel.fields.model.button,"onClientGUIClick","left","up")
assert(not panel.read().customModel and not panel.draft.customModel and vehicle.customModel=="405_sedan")
DyomMissionModels={rows=function() return {{id="30_blue",weapon=30},{id="30_bad",weapon=30,error="broken"}} end}
panel.load(vehicle)
local combo=panel.fields.trunkItem1.control
assert(combo.items[#combo.items]=="30 blue")
guiComboBoxSetSelected(combo,#combo.items-1)
fire(combo,"onClientGUIComboBoxAccepted")
DyomMissionModels.rows=function() return {} end
panel.refreshTrunk()
assert(panel.read().trunkItem1=="30_blue")
local amount=panel.fields.trunkAmount1
assert(amount.control.enabled and amount.label.text=="Ammo")
guiSetText(amount.control,"")
assert(not panel.read())
local function selectSlot(index)
    guiComboBoxSetSelected(combo,index)
    fire(combo,"onClientGUIComboBoxAccepted")
end
selectSlot(0)
assert(not amount.control.enabled and panel.read().trunkAmount1==50 and not panel.dirty)
selectSlot(1)
assert(amount.control.enabled and amount.label.text=="Pts" and not panel.read())
guiSetText(amount.control,"101")
assert(not panel.read())
guiSetText(amount.control,"100")
assert(panel.read().trunkAmount1==100)
selectSlot(2)
assert(amount.label.text=="Pts")
selectSlot(3)
assert(amount.label.text=="Ammo")
guiComboBoxSetSelected(panel.fields.spawn.control,-1)
assert(not panel.read(),"A missing selection cannot reset a reference to its default")
-- A replacement model cannot strand an old recording behind hidden controls
-- or leave server-rejected upgrades on the saved mission row.
dofile("vehicles/vehicle_customization.lua")
function getVehicleType(id) return DyomOptions.isTrain(id) and "Train" or "Automobile" end
function createVehicle(model) return {model=model} end
function destroyElement(v) v.deleted=true end
function getVehicleCompatibleUpgrades(v,slot)
    if v.model==458 and slot==2 then return {1010} end
end
local choose,workshop,pending=538
local replacement=DyomVehiclePanel.create(element("replace"),1,{
    vehicles=function() return {} end,objectives=function() return {} end,
    browse=function(_,pick) pending=pick; pick(choose,nil,workshop) end})
local function replace(row)
    replacement.load(row)
    fire(replacement.fields.model.button,"onClientGUIClick","left","up")
    return replacement.read()
end
local routeCar={model=405,drivePath="1,2,3",upgrades={1020}}
local result,err=replace(routeCar)
assert(not result and err:find("route") and routeCar.drivePath=="1,2,3")
choose=458
result,err=replace(routeCar)
assert(not result and err:find("upgrade") and routeCar.upgrades[1]==1020)
routeCar.upgrades={1010}
assert(replace(routeCar).model==458)
routeCar.upgrades={1020}
workshop={upgrades={1010},rims=0}
assert(replace(routeCar).upgrades[1]==1010 and routeCar.upgrades[1]==1020)
assert(replacement.draft.upgrades[1]==1010)
choose=405
workshop={model=405,upgrades={1020},rims=0}
assert(replace(routeCar) and not replacement.dirty,"Unchanged workshop selections compare by value")
choose=458
workshop=nil
result,err=replace({model=538,trainRide="ride"})
assert(not result and err:find("ride"))
replacement.load(routeCar)
pending(458)
assert(not replacement.dirty and replacement.read().model==405)
replacement.load(nil)
pending(458)
assert(not replacement.draft)
-- The pane switches between train controls, the single carriage link
-- and ordinary routes. A hidden edit must no longer prevent Apply.
local rail=replacement.groups[5]
local carRoute=replacement.groups[4]
replacement.load({model=538,trainSpeed=80})
fire(rail.button,"onClientGUIClick","left","up")
assert(rail.actions[1].button.y>400)
guiSetText(replacement.fields.trainSpeed.control,"")
assert(not replacement.read())
fire(rail.button,"onClientGUIClick","left","up")
assert(not replacement.read(),"Collapsing a section must still validate its inputs")
fire(rail.button,"onClientGUIClick","left","up")
local function selectModel(id)
    choose=id
    fire(replacement.fields.model.button,"onClientGUIClick","left","up")
end
selectModel(569)
assert(replacement.read().trainSpeed==80 and replacement.fields.trainAttach.control.visible)
assert(not replacement.fields.trainSpeed.control.visible and not rail.actions[1].button.visible)
selectModel(411)
assert(replacement.read().trainSpeed==80 and rail.name=="Train route" and rail.title.text=="Train route (trains only)")
assert(not rail.button.enabled and carRoute.button.enabled and rail.button.y>carRoute.button.y,"both are there, the train's is grey")
assert(not rail.actions[1].button.visible and rail.actions[1].button.y==0 and replacement.fields.trainAttach.control.y==0)
fire(carRoute.button,"onClientGUIClick","left","up")
guiSetText(replacement.fields.routeSpeed.control,"")
assert(not replacement.read())
selectModel(537)
assert(not carRoute.button.enabled and carRoute.title.text=="Vehicle route (not for trains)" and rail.button.enabled)
assert(not carRoute.actions[4].button.visible and carRoute.actions[4].button.y==0 and replacement.fields.routeSpeed.control.y==0)
assert(guiGetText(replacement.fields.trainSpeed.control)=="")
guiSetText(replacement.fields.trainSpeed.control,"60")
assert(replacement.read().trainSpeed==60)
print("Vehicle panel drafts, model compatibility, objectives and trunk passed.")

-- The item tabs share the renderer, with separate staged edits and filters.
function guiScrollPaneSetVerticalScrollPosition(pane,v) pane.offset=v end
local selection,filtered={1}
local function noop() end
DyomLayout={scale=1,registerFormScrollPane=noop,registerSearch=noop,styleButton=noop,styleInput=noop,
    blocked=function() return false end,rowSelection=function() return selection end,
    filterRows=function(_,ids) filtered=ids end}
dofile("client/editor_item_panel.lua")
local page=element("parent")
DyomMissionModels.rows=function() return {{id="30_blue",weapon=30}} end
local items={{name="Aid",kind="health",model=1240},{name="Cash",kind="object",model=1212}}
local form=DyomItemPanel.create(page,{title="pick-ups",fields=DyomOptions.pickups,
    pickupModel=function(row)
        if row.kind=="weapon" then return DyomOptions.weaponModel(row.weapon) end
        return ({health=1240,armour=1242,bribe=1247,jetpack=370})[row.kind]
    end,
    groups={{name="General",keys={"name","kind","model","scale","spawn","hide","respawn"}},
        {name="Contents",keys={"weapon","ammo","amount"}}},
    rows=function() return items end,caption=function(p) return p.name end,
    objectives=function() return {"Start","End"} end,say=noop,
    apply=function(id,v) items[id]=v; return true end})
local function click(label)
    for _,control in ipairs(page.children) do
        if control.text==label then fire(control,"onClientGUIClick","left","up"); return end
    end
    error(label)
end
local size=form.fields.scale.control
assert(form.read().scale==1)
for _,bad in ipairs({"0","5.1","abc"}) do
    guiSetText(size,bad)
    assert(not form.read())
end
guiSetText(size,"1.75")
assert(form.draftRow(1).scale==1.75 and not items[1].scale)
click("Apply changes")
assert(items[1].scale==1.75)
guiSetText(size,"0.1")
click("Cancel")
assert(form.read().scale==1.75)
local respawn=form.fields.respawn.control
assert(respawn.kind=="edit" and guiGetText(respawn)=="0")
for _,bad in ipairs({"","-1","1.5","abc","2147484"}) do
    guiSetText(respawn,bad)
    assert(not form.read())
end
guiSetText(respawn,"17")
click("Apply changes")
assert(items[1].respawn==17)
guiSetText(respawn,"0")
assert(form.read().respawn==0)
click("Cancel")
assert(guiGetText(respawn)=="17")
local kind,weapon=form.fields.kind.control,form.fields.weapon.control
assert(table.concat(kind.items,",")=="Object,Weapon,Health,Armour,Bribe,Jetpack")
assert(weapon.kind=="combo" and weapon.items[19]=="Weapon 22")
local function checkContents(enabled)
    for _,key in ipairs({"weapon","ammo"}) do
        assert(form.fields[key].label.enabled==enabled and form.fields[key].control.enabled==enabled)
    end
    assert(form.fields.amount.control.enabled==(kind.selected==2 or kind.selected==3))
    assert(form.fields.model.control.enabled==(kind.selected==0))
end
local function chooseKind(index)
    guiComboBoxSetSelected(kind,index)
    fire(kind,"onClientGUIComboBoxAccepted")
    checkContents(index==1)
end
checkContents(false)
local modelID=form.fields.model.control
assert(modelID.text=="1240")
guiSetText(form.fields.amount.control,"")
assert(not form.read())
chooseKind(0)
assert(form.read().amount==50)
guiSetText(modelID,"1210")
chooseKind(4)
assert(form.read().model==1247 and modelID.text=="1247" and form.draft.model==1247)
chooseKind(5)
assert(form.read().model==370)
chooseKind(0)
assert(form.read().model==1210 and form.draft.model==1210)
guiSetText(modelID,"")
assert(not form.read())
chooseKind(3)
assert(modelID.text=="1242" and not form.read())
guiSetText(form.fields.amount.control,"99")
assert(form.read().model==1242)
chooseKind(0)
assert(modelID.text=="" and not form.read())
click("Cancel")
chooseKind(1)
assert(form.draft.weapon==28 and form.draft.model==DyomOptions.weaponModel(28))
for i,name in ipairs(weapon.items) do
    if name=="Weapon 30 / 30_blue" then guiComboBoxSetSelected(weapon,i-1) end
end
fire(weapon,"onClientGUIComboBoxAccepted")
assert(form.read().weapon==30 and form.read().customWeapon=="30_blue")
assert(form.read().model==DyomOptions.weaponModel(30))
form.refreshWeapons()
assert(weapon.items[weapon.selected+1]=="Weapon 30 / 30_blue")
guiComboBoxSetSelected(weapon,18)
fire(weapon,"onClientGUIComboBoxAccepted")
assert(not form.read().customWeapon)
assert(form.draftRow(1).kind=="weapon" and form.draftRow(1).weapon==22 and not form.draftRow(2))
assert(form.read().weapon==22 and items[1].kind=="health")
guiSetText(form.fields.ammo.control,"")
chooseKind(3)
assert(form.read().kind=="armour")
chooseKind(1)
guiSetText(form.fields.ammo.control,"500")
for _,index in ipairs({0,2,3,4,5}) do chooseKind(index) end
chooseKind(1)
assert(form.read().weapon==22 and form.read().ammo==500)
click("Cancel")
checkContents(false)
assert(not form.draftRow(1) and form.read().kind=="health" and form.read().weapon==28)
chooseKind(1)
guiSetText(form.fields.ammo.control,"")
chooseKind(2)
assert(not form.dirty,"An invalid, inactive ammo edit cannot block leaving an unchanged health pick-up")
click("Cancel")
guiSetText(form.fields.name.control,"First aid")
assert(items[1].name=="Aid" and not DyomLayout.beforeSelectPage(page,{}))
assert(not DyomLayout.beforeSelectRows(page,{2}))
click("Cancel")
assert(guiGetText(form.fields.name.control)=="Aid")
guiSetText(form.fields.name.control,"First aid")
click("Apply changes")
assert(items[1].name=="First aid" and items[1].kind=="health" and not form.dirty)
for _,control in ipairs(page.children) do
    if control.kind=="edit" then guiSetText(control,"cash") end
end
assert(#filtered==1 and filtered[1]==2)
selection={1,2}
form.show()
assert(not form.pane.enabled)
print("Item panel filters, selection guards, Apply and Cancel passed.")

-- Exercise the actual Objects panel against a map preview and a sky catalogue.
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")
root,resourceRoot=element("root"),element("resource")
page,selection=element("objects"),{1}
DyomLayout.window,DyomLayout.objects=element("window"),page
DyomLayout.onTabSelected,DyomLayout.setVisible=noop,noop
DyomLayout.createRightList=function() return element("grid") end
DyomLayout.restoreRows,DyomLayout.selectRows=noop,noop
guiGridListClear,guiGridListAddRow,guiGridListSetItemText=noop,noop,noop
function guiGetScreenSize() return 1280,720 end
function isElement(e) return type(e)=="table" and not e.deleted end
function destroyElement(e) e.deleted=true end
function createObject(model) return {model=model} end
function getElementModel(e) return e.model end
function setElementModel(e,model) e.model=model end
function setObjectScale(e,v) e.scale=v end
function getElementInterior() return 0 end
getElementDimension=getElementInterior
addEvent,triggerServerEvent,setTimer,createBlip=noop,noop,noop,noop
setElementInterior,setElementDimension,setElementFrozen,setElementDoubleSided=noop,noop,noop,noop
setElementCollisionsEnabled,setElementAlpha,setElementPosition=noop,noop,noop
local cameraZ=16
function getCameraMatrix() return 0,0,cameraZ,0,1,cameraZ end
DyomPicker={open=function(menu) menu.onPick(#DyomObjects.CATEGORIES) end}
DyomAssetPreview={browse=function(_,_,_,_,choose)
    cameraZ=1000
    choose({model=1228,name="Barrier"})
end}
local createPanel=DyomItemPanel.create
DyomItemPanel.create=function(...) form=createPanel(...); return form end
dofile("client/objects_editor.lua")
local editor=DyomObjectsEditor
local obj=DyomObjects.defaultObject(1228,1,2,3,0,0,0,0)
editor.rows()[1]=obj
fire(resourceRoot,"onClientResourceStart")
triggerServerEvent("dyom:editor",resourceRoot,true)
editor.refreshPreviews()
local preview
editor.visitPreviews(function(_,_,el) preview=el end)
assert(not form.fields.x and not form.fields.rz)
guiSetText(form.fields.scale.control,"2")
assert(preview.scale==2 and obj.scale==1)
guiSetText(form.fields.model.control,"1229")
assert(preview.model==1229 and form.draftRow(1).model==1229 and obj.model==1228)
guiSetText(form.fields.scale.control,"6")
assert(preview.scale==2)
click("Cancel")
assert(preview.scale==1 and preview.model==1228 and not form.dirty and not form.draftRow(1))
local marker
function getElementPosition() return 1,2,3 end
function createMarker(x,y,z,kind,size,r,g,b,a)
    assert(kind=="arrow" and not isElement(marker))
    marker={size=size,r=r,g=g,b=b,alpha=a}
    return marker
end
function attachElements(m,target,x,y,z) m.target,m.offset=target,z end
function setMarkerColor(m,r,g,b,a) m.r,m.g,m.b,m.alpha=r,g,b,a end
function setMarkerSize(m,size) m.size=size end
local arrow=form.fields.arrow.control
local function toggle(enabled)
    guiCheckBoxSetSelected(arrow,enabled)
    fire(arrow,"onClientGUIClick","left","up")
end
toggle(true)
assert(marker.target==preview and marker.offset==1.4 and marker.g==195 and not obj.arrow)
guiComboBoxSetSelected(form.fields.arrowColor.control,2)
fire(form.fields.arrowColor.control,"onClientGUIComboBoxAccepted")
guiSetText(form.fields.arrowSize.control,"2")
assert(marker.g==230 and marker.size==1.4)
toggle(false)
assert(marker.deleted)
toggle(true)
click("Cancel")
assert(marker.deleted and not obj.arrow)
for group,height in pairs({peds=2.4,vehicles=2.5,pickups=1.2}) do
    local update=DyomEditorWorkflow.previewArrow
    local m=update(group,preview,{arrow=true,arrowColor="blue",arrowSize=2})
    assert(m.offset==height and m.size==2 and m.b==255 and m.r==60)
    assert(not update(group,preview,{arrow=false},m) and m.deleted)
end
print("Editor marker visibility, size, colour, attachment and Cancel passed.")
local rayZ
function processLineOfSight(_,_,z) rayZ=rayZ or z; return false end
getElementBoundingBox,getObjectScale,isElementFrozen,showCursor=noop,noop,noop,noop
isPlayerHudComponentVisible,setPlayerHudComponentVisible,toggleAllControls=noop,noop,noop
outputChatBox,dyomEditorMenuKey=noop,function() return "u" end
getGroundPosition=getElementInterior
click("Browse objects")
assert(rayZ==16 and cameraZ==1000)
print("Objects scale, Cancel and pre-catalogue placement camera passed.")
setCameraTarget,cancelEvent,isCursorShowing,isMTAWindowActive,guiGetInputEnabled=noop,noop,noop,noop,noop
local held,centered
function getKeyState(key) return key==held end
function setCursorPosition(x,y) centered=x==640 and y==360 end
dyomCancelObjectEditor()
function getVehicleNameFromModel() return "Landstalker" end
local mission={player={mapObjects=DyomObjects.encode(editor.rows())},vehicles={{model=400},{model=400,name="Escape"}}}
editor.recordMission=noop
editor.sync(mission)
function dyomEditorMenuKey() return "f10" end
click("Move")
fire(root,"onClientKey","F10",true)
assert(not dyomObjectEditorBusy())
for _,key in ipairs({"mouse1","enter","num_enter"}) do
    centered=false
    click("Move")
    held=key
    fire(root,"onClientKey",key,true)
    fire(root,"onClientPreRender",16)
    assert(dyomObjectEditorBusy() and not centered)
    held=nil
    fire(root,"onClientPreRender",16)
    assert(not dyomObjectEditorBusy() and centered)
end
print("Move waits for release and returns the cursor to screen centre.")

-- Freecam results belong to the same draft as the sidebar fields.
form.show(true)
local model=form.fields.model
local original=editor.rows()[1].model
local pick
DyomAssetPreview.browse=function(_,kind,rows,initial,choose)
    assert(kind=="object" and rows==DyomObjects.CATALOG and initial==1210)
    pick=choose
end
guiSetText(model.control,"1210")
guiSetText(form.fields.scale.control,"2")
assert(model.browse.visible and model.browse.enabled and model.control.visible)
fire(model.browse,"onClientGUIClick","left","up")
pick({model=1225})
assert(form.read().model==1225 and form.read().scale==2 and editor.rows()[1].model==original)
assert(not dyomObjectEditorBusy())
click("Cancel")
assert(form.read().model==original)
pick({model=1229})
assert(not form.dirty and form.read().model==original,"A delayed catalogue callback must not change a restored draft")
guiSetText(model.control,"1210")
fire(model.browse,"onClientGUIClick","left","up")
pick({model=1225})
click("Apply changes")
assert(DyomObjects.decode(mission.player.mapObjects)[1].model==1225 and #editor.rows()==1)
local route=form.groups[#form.groups]
assert(route.name=="Route")
fire(route.button,"onClientGUIClick","left","up")
local function action(i)
    assert(route.actions[i].button.enabled and route.actions[i].button.visible)
    fire(route.actions[i].button,"onClientGUIClick","left","up")
end
local function input(key,value) guiSetText(form.fields[key].control,tostring(value)) end
local complete,absolute
DyomObjectRoute={start=function(_,points,mv,done)
    absolute,complete=points,done
    assert(mv.speed==8 and mv.mode=="pingpong" and mv.face==false)
    return true
end}
input("speed",8)
input("zOffset",2)
input("pause",1.5)
guiComboBoxSetSelected(form.fields.mode.control,2)
guiCheckBoxSetSelected(form.fields.face.control,false)
action(1)
complete({{1,2,12,10,20,30}})
assert(form.dirty and not editor.rows()[1].move)
action(1)
assert(absolute[1][3]==12 and absolute[1][6]==30)
complete(nil)
click("Apply changes")
local saved=DyomObjects.decode(mission.player.mapObjects)[1].move
assert(saved.speed==8 and saved.mode=="pingpong" and not saved.face and saved.pause==1.5)
assert(saved.zOffset==2 and saved.points[1][3]==10 and saved.points[1][6]==30)
assert(not form.differs(),"Compare saved route fields against the move section")
input("speed",9)
assert(form.dirty)
input("speed",8)
assert(not form.dirty,"Returning to saved speed must undo the change")
action(2)
input("speed",9)
input("speed",8)
assert(form.dirty,"A pending freecam change must survive unrelated edits")
click("Cancel")
assert(not form.dirty and not form.differs())
action(1)
assert(absolute[1][3]==12)
complete(nil)
local car=form.fields.car.control
assert(form.fields.car.label.text=="Attach to vehicle" and car.kind=="combo")
assert(table.concat(car.items,",")=="None,1: Landstalker,2: Escape (Landstalker)")
assert(table.concat(form.fields.mode.control.items,",")=="Once,Loop,Pingpong")
guiComboBoxSetSelected(car,2)
fire(car,"onClientGUIComboBoxAccepted")
assert(form.read().car==2)
guiComboBoxSetSelected(car,1)
fire(car,"onClientGUIComboBoxAccepted")
click("Apply changes")
assert(form.dirty and editor.rows()[1].move)
action(2)
DyomGlueEditor={start=function(_,car,_,_,_,done)
    assert(car==mission.vehicles[1])
    complete=done
    return true
end}
action(3)
complete({x=1,y=2,z=3,rx=0,ry=0,rz=-10,wx=11,wy=12,wz=13})
assert(editor.rows()[1].car==0 and form.read().arz==350)
click("Apply changes")
local placed=DyomObjects.decode(mission.player.mapObjects)[1]
assert(placed.car==1 and placed.ax==1 and placed.arz==350 and placed.x==11 and not placed.move)
action(4)
assert(form.read().car==0)
click("Cancel")
assert(form.read().car==1)
print("Object route and attachment drafts, freecam, Apply, Cancel and persistence passed.")
assert(route.actions[1].button.y>form.fields.zOffset.control.y)
assert(route.actions[1].button.y<form.fields.car.control.y)
assert(route.actions[3].button.y>form.fields.arz.control.y)
local inspectorFields,tools
function dyomOpenInspector(_,fields,_,_,_,_,actions)
    inspectorFields,tools={},actions
    for _,field in ipairs(fields) do inspectorFields[field.key]=true end
end
editor.edit(1)
assert(not inspectorFields.mv_speed and not inspectorFields.car and not tools)
DyomLayout.classic=true
editor.edit(1)
assert(inspectorFields.mv_speed and inspectorFields.car and tools and tools.second)
print("Route actions are grouped with their fields and remain available in classic mode.")

-- Changes in the right pane must follow the actual car through a preview
-- rebuild. Applying to the same selection must not reset its scrollbar.
do
    DyomLayout.classic=false
    local savedRow=editor.rows()[1]
    local first={x=100,interior=3}
    local second={x=200,interior=4}
    mission.vehicles[1].interior,mission.vehicles[2].interior=3,4
    function getElementInterior(el) return el and el.interior or 0 end
    function setElementInterior(el,v) el.interior=v end
    function setElementDoubleSided(el,v) el.doublesided=v end
    function setElementAttachedOffsets(el,x,y,z,rx,ry,rz)
        assert(el.car)
        el.x,el.rz=el.car.x+x,rz
    end
    function attachElements(el,target,...)
        el.car=target
        setElementAttachedOffsets(el,...)
        return true
    end
    function detachElements(el,target) assert(el.car==target); el.car=nil end
    function setElementPosition(el,x) el.x=x end
    function setElementRotation(el,_,_,rz) el.rz=rz end
    function getElementPosition(el) return el.x,20,30 end
    local function previewObject()
        local result
        editor.visitPreviews(function(_,id,el) if id==1 then result=el end end)
        return assert(result)
    end
    local reset
    form.captureScroll=function(changed) reset=changed; return noop end
    editor.syncVehicles({first,second})
    assert(editor.anchor(1).x==101 and editor.anchor(1).interior==3)
    input("ax",5)
    input("arz",90)
    input("scale",2)
    input("model",1228)
    local sides=form.fields.doublesided.control
    guiCheckBoxSetSelected(sides,false)
    fire(sides,"onClientGUIClick","left","up")
    guiComboBoxSetSelected(car,2)
    fire(car,"onClientGUIComboBoxAccepted")
    assert(editor.anchor(1).x==205 and editor.anchor(1).interior==4)
    assert(savedRow.car==1 and savedRow.scale==1 and savedRow.ax==1)
    editor.refreshPreviews()
    local current=previewObject()
    assert(current.car==second and current.x==205 and current.rz==90)
    assert(current.scale==2 and current.model==1228 and not current.doublesided)
    click("Cancel")
    assert(current.car==first and current.x==101 and current.rz==350 and current.doublesided,"double-sided by default")
    assert(current.model==1225 and current.scale==1 and not form.dirty)
    action(2)
    assert(not form.dirty,"Clearing an empty route is a no-op")
    input("ax",4)
    editor.syncVehicles({{x=300,interior=3},second})
    assert(editor.anchor(1).x==304)
    click("Apply changes")
    assert(reset==false and editor.rows()[1]==savedRow and not form.dirty)
    local attached=DyomObjects.decode(mission.player.mapObjects)[1]
    assert(attached.car==1 and attached.interior==3 and attached.ax==4)
    action(4)
    assert(form.draftRow(1).car==0 and not previewObject().car and previewObject().x==attached.x)
    click("Apply changes")
    action(4)
    assert(not form.dirty and not form.differs(),"Repeating Detach must not block switching rows")
    local create=createObject
    function createObject(model,...)
        if model==411 then return false end
        return create(model,...)
    end
    local before=mission.player.mapObjects
    input("model",411)
    editor.refreshPreviews()
    click("Apply changes")
    assert(form.dirty and savedRow.model==1225 and mission.player.mapObjects==before)
    click("Cancel")
    assert(not form.dirty and previewObject().model==1225)
    print("Object attachment preview, draft refresh, scroll preservation and model checks passed.")
end
