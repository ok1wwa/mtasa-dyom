-- Run from the repository root with Lua 5.1.
dofile("modules/options.lua")
assert(DyomOptions.read(DyomOptions.attackRadius,nil)==10)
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
function guiCreateScrollBar(x,y,w,h,horizontal,relative,parent) return element("slider",parent) end
function guiScrollBarGetScrollPosition(e) return e.position end
function guiScrollBarSetScrollPosition(e,value) e.position=value; fire(e,"onClientGUIScroll") end
function guiCreateButton(x,y,w,h,text,relative,parent) return element("button",parent,text) end
function guiCreateStaticImage(x,y,w,h,path,relative,parent) return element("image",parent) end
function guiCreateLabel(x,y,w,h,text,relative,parent) return element("label",parent,text) end
function guiCreateEdit(x,y,w,h,text,relative,parent) return element("edit",parent,text) end
function guiCreateComboBox(x,y,w,h,text,relative,parent) local e=element("combo",parent,text);e.items={};e.selected=-1;return e end
function guiCreateCheckBox(x,y,w,h,text,checked,relative,parent) local e=element("checkbox",parent,text);e.checked=checked;return e end
function guiSetText(e,text) e.text=text; if e.kind=="edit" then fire(e,"onClientGUIChanged") end end
function guiGetText(e) return e.text end
function guiSetVisible(e,v) e.visible=v end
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

root=element("root")
DyomMissionModels={rows=function() return {{id="24_red",weapon=24,name="Red"},{id="24_blue",weapon=24,name="Blue"}} end}
dofile("client/mission_weapons.lua")
function getClothesTypeName(slot) return "Slot "..slot end
function getClothesByTypeIndex(slot,index) if index==0 then return "tex"..slot,"model" end end
dofile("client/inspector.lua")
dofile("client/editor_actor_panel.lua")
local vehicles={{name="Patrol car"},{name="Van"}}
local function dropChoices(actor)
    return DyomEditorWorkflow.dropChoices({{dropPickup=1},actor},{{name="Keycard"},{name="Briefcase",model=1210}},actor)
end
local panel=DyomActorPanel.create(element("parent"),1,{validSkin=function(id)return id>=0 and id<=312 end,vehicles=function() return vehicles end,dropChoices=dropChoices,objectives=function() return {"Reach point","Enter car"} end,patrol=function() end,glue=function() end})
local actor={name="Guard",model=26,spawn=1,hide=3,survive=2,group="enemy1",weapon=24,ammo=123,vehicle=2,glue=9,attackRadius=6.5,behaviour="PATROL",block="PED",anim="IDLE",x=123.456}
panel.load(actor)
local drop=panel.fields.dropPickup.control
assert(panel.read().dropPickup==0 and drop.items[1]=="None" and drop.items[2]=="2: Briefcase [1210]")
guiComboBoxSetSelected(drop,1)
fire(drop,"onClientGUIComboBoxAccepted")
assert(panel.dirty and panel.draft.dropPickup==2 and not actor.dropPickup)
-- back to the stored choice: nothing to apply
guiComboBoxSetSelected(drop,0)
fire(drop,"onClientGUIComboBoxAccepted")
assert(not panel.dirty, "changed back")
guiComboBoxSetSelected(drop,1)
fire(drop,"onClientGUIComboBoxAccepted")
assert(panel.dirty)
panel.load(panel.read())
assert(panel.read().dropPickup==2 and not panel.read().dropWeapon)
panel.load(actor)
assert(panel.read().leaveAfterRoute==false)
guiCheckBoxSetSelected(panel.fields.leaveAfterRoute.control,true)
panel.load(assert(panel.read()))
assert(panel.read().leaveAfterRoute==true)
panel.load(actor)
local picker
DyomAnimationBrowser={open=function(options) picker=options end}
fire(panel.groups[5].extra,"onClientGUIClick","left","up")
picker.onPick("DANCING","dance_loop")
assert(panel.dirty and panel.draft.block=="DANCING" and panel.draft.anim=="dance_loop")
assert(panel.read().anim=="dance_loop" and actor.block=="PED" and actor.anim=="IDLE")
panel.load(actor)
local clothes=panel.fields.clothes
local function checkClothing(enabled)
    assert(clothes.control.enabled==enabled and clothes.item.enabled==enabled)
    for _,widget in ipairs({clothes.label,clothes.control,clothes.item}) do
        assert(widget.alpha==(enabled and 1 or 0.4))
    end
end
checkClothing(false)
panel.setSkin(0,"custom")
checkClothing(false)
panel.setSkin(0)
checkClothing(true)
guiComboBoxSetSelected(clothes.item,1)
fire(clothes.item,"onClientGUIComboBoxAccepted")
assert(panel.draft.clothes=="0,tex0,model;2,jeansdenim,jeans;3,sneakerbincblk,sneaker" and panel.read().clothes==panel.draft.clothes and not actor.clothes)
panel.load(panel.read())
assert(guiComboBoxGetSelected(clothes.item)==1)
guiComboBoxSetSelected(clothes.item,0)
fire(clothes.item,"onClientGUIComboBoxAccepted")
assert(panel.read().clothes=="2,jeansdenim,jeans;3,sneakerbincblk,sneaker")
panel.load(actor)
assert(not panel.dirty)
local values,reason=panel.read()
assert(values,reason)
assert(values.name=="Guard" and values.model==26 and values.weapon==24 and values.ammo==123)
assert(values.spawn==1 and values.hide==3 and values.survive==2 and values.attackRadius==6.5)
assert(values.block=="PED" and values.anim=="IDLE" and values.x==nil and values.patrolPath==nil)
assert(values.vehicle==2 and values.glue==9)
assert(panel.fields.vehicle.control.items[3]=="2: Van" and panel.fields.glue.control.items[4]=="9: Unavailable")
assert(panel.fields.spawn.control.items[1]=="Mission start" and panel.fields.spawn.control.items[2]=="1: Reach point")
assert(panel.fields.hide.control.items[1]=="Never" and panel.fields.hide.control.items[4]=="3: Unavailable")
assert(panel.fields.spawn.label.text=="Spawn at objective" and panel.fields.hide.label.text=="Hide after objective")
assert(panel.fields.survive.label.text=="Protect through objective" and panel.fields.survive.control.items[1]=="Disabled")
assert(panel.fields.survive.control.items[3]=="2: Enter car")
guiComboBoxSetSelected(panel.fields.survive.control,0)
assert(panel.read().survive==0)
panel.load(actor)
assert(panel.fields.arrowSize.label.text=="Marker size" and panel.fields.arrowColor.label.text=="Marker colour")
assert(panel.fields.special==nil and panel.fields.bar.height==30)
actor.special="Emmet"
assert(panel.read().special==nil)
panel.setSkin(47)
checkClothing(false)
assert(panel.read().special=="None")
panel.load(actor)
guiComboBoxSetSelected(panel.fields.vehicle.control,1)
assert(panel.read().vehicle==1)
panel.load(actor)
assert(panel.groups[1].open and not panel.groups[2].open)
fire(panel.groups[2].header,"onClientGUIClick","left","up")
assert(panel.groups[2].open and panel.fields.weapon.control.visible)
fire(panel.groups[2].header,"onClientGUIClick","left","up")
assert(not panel.groups[2].open and not panel.fields.weapon.control.visible)
guiSetText(panel.fields.name.control,"Edited")
assert(panel.dirty and actor.name=="Guard")
assert(panel.read().name=="Edited")
guiComboBoxSetSelected(panel.fields.group.control,0)
fire(panel.fields.group.control,"onClientGUIComboBoxAccepted")
panel.setSkin(47)
assert(panel.draft.name=="Edited" and panel.draft.group==panel.fields.group.values[1] and panel.draft.model==47)
assert(actor.group=="enemy1" and actor.model==26 and actor.name=="Guard")
panel.load(actor)
assert(not panel.dirty and guiGetText(panel.fields.name.control)=="Guard")
assert(panel.draft.group==actor.group and panel.draft.model==actor.model)
guiComboBoxSetSelected(panel.fields.hide.control,1)
assert(not panel.read())
-- Save in freecam, edit another field, Apply changes and reopen the same actor.
actor.vehicle,actor.glue=0,2
panel.load(actor)
panel.saveGluePosition(actor,{x=-1.25,y=0.78,z=2.14,rx=350.5,ry=22,rz=179.9})
assert(not panel.dirty)
guiSetText(panel.fields.name.control,"Passenger")
for key,value in pairs(assert(panel.read())) do actor[key]=value end
panel.load(nil)
panel.load(actor)
local saved=assert(panel.read())
assert(saved.name=="Passenger" and saved.glue==2 and actor.x==123.456)
assert(saved.glueX==-1.25 and saved.glueY==0.78 and saved.glueZ==2.14)
assert(saved.glueRx==350.5 and saved.glueRy==22 and saved.glueRz==179.9)
panel.load(nil)
panel.setSkin(47)
assert(panel.read().model==47)
print("Actor panel sections, drafts, validation and skin selection passed.")
actor.model,actor.customModel=7,"detective"
panel.load(actor)
assert(panel.read().customModel=="detective")
panel.setSkin(7,"guard")
assert(panel.read().customModel=="guard" and panel.draft.customModel=="guard")
panel.setSkin(7)
assert(not panel.read().customModel and not panel.draft.customModel)
assert(actor.customModel=="detective")

actor.customWeapon="24_red"
panel.load(actor)
local menu=panel.fields.weapon.control
assert(panel.read().customWeapon=="24_red")
guiComboBoxSetSelected(menu,menu.selected+1)
fire(menu,"onClientGUIComboBoxAccepted")
assert(panel.read().customWeapon=="24_blue" and panel.read().weapon==24)
guiComboBoxSetSelected(menu,menu.selected-2)
fire(menu,"onClientGUIComboBoxAccepted")
assert(not panel.read().customWeapon and panel.read().weapon==24)
assert(actor.customWeapon=="24_red")

panel.load(actor)
assert(panel.read().combatStyle=="balanced")
local style=panel.fields.combatStyle.control
guiComboBoxSetSelected(style,3)
fire(style,"onClientGUIComboBoxAccepted")
assert(panel.dirty and panel.read().combatStyle=="supportive" and actor.combatStyle=="balanced")
panel.load(panel.read())
assert(panel.read().combatStyle=="supportive")

local driver,gap=panel.fields.driveMode.control,panel.fields.followDistance
local function chooseDriver(index)
    guiComboBoxSetSelected(driver,index)
    fire(driver,"onClientGUIComboBoxAccepted")
end
panel.load(actor)
fire(panel.groups[4].header,"onClientGUIClick","left","up")
assert(not gap.slider.visible and not gap.control.visible and panel.read().followDistance==2)
local nextY=panel.fields.followVehicle.control.y
chooseDriver(1)
assert(gap.slider.visible and gap.control.visible and gap.control.y==gap.slider.y)
assert(gap.control.y==nextY and panel.fields.followVehicle.control.y>nextY)
guiScrollBarSetScrollPosition(gap.slider,50)
assert(panel.read().followDistance==25.5 and panel.dirty and panel.draft.followDistance==25.5)
guiSetText(gap.control,"8,25")
assert(math.abs(gap.slider.position-7.25*100/49)<0.001 and panel.read().followDistance==8.25)
assert(actor.followDistance==2,"edit a draft only")
guiSetText(gap.control,"51")
assert(not panel.read())
chooseDriver(2)
assert(not gap.slider.visible and not gap.control.visible and panel.fields.followVehicle.control.y==nextY)
assert(panel.read().followDistance==8.25)
chooseDriver(1)
local escort=panel.read()
panel.load(actor)
assert(not gap.slider.visible and not panel.dirty)
panel.load(escort)
assert(gap.slider.visible and panel.read().followDistance==8.25 and not panel.dirty)
fire(panel.groups[4].header,"onClientGUIClick","left","up")
assert(not gap.slider.visible and not gap.control.visible)
print("Driver distance slider, manual input and saved draft passed.")

-- A picker may close after a different row or a restored draft has loaded.
panel.load(actor)
fire(panel.groups[5].extra,"onClientGUIClick","left","up")
panel.load(escort)
picker.onPick("DANCING","dance_loop")
assert(not panel.dirty and panel.read().anim==escort.anim)
local skinPick
DyomAssetPreview={browseActorSkins=function(_,choose) skinPick=choose end}
fire(panel.fields.model.extra,"onClientGUIClick","left","up")
panel.load(actor)
skinPick({model=22})
assert(not panel.dirty and panel.read().model==actor.model)

-- Invalid behaviour and action stages should fail at Apply.
actor.actions={{objective=0}}
panel.load(actor)
local group=panel.fields.group.control
guiComboBoxSetSelected(group,3)
fire(group,"onClientGUIComboBoxAccepted")
local changed,why=panel.read()
assert(not changed and why:lower():find("behaviour"))
guiComboBoxSetSelected(group,0)
fire(group,"onClientGUIComboBoxAccepted")
assert(panel.read())
guiComboBoxSetSelected(panel.fields.survive.control,0)
guiComboBoxSetSelected(panel.fields.hide.control,1)
guiComboBoxSetSelected(panel.fields.actionStart.control,2)
changed,why=panel.read()
assert(not changed and why:lower():find("sequence"))
guiComboBoxSetSelected(panel.fields.actionStart.control,0)
assert(panel.read())
actor.actions[1].objective=2
changed,why=panel.read()
assert(not changed and why:lower():find("step 1"))
print("Actor draft ownership and stage/behaviour guards passed.")

-- Unselected GUI combos are distinct from omitted file fields. Loading an
-- old Follow actor must not turn it into the first enemy in the list.
local old={name="Passenger",model=7,group="follow",behaviour="Legacy",weapon=24,customWeapon="24_red"}
panel.load(old)
assert(panel.read().group=="friend" and panel.read().behaviour=="ALLY_FOLLOW")
guiSetText(panel.fields.name.control,"Renamed")
guiSetText(panel.fields.name.control,"Passenger")
assert(not panel.dirty and old.group=="follow" and old.behaviour=="Legacy")
guiComboBoxSetSelected(group,-1)
fire(group,"onClientGUIComboBoxAccepted")
assert(not panel.read() and panel.dirty)
panel.load(old)
guiComboBoxSetSelected(menu,0)
assert(panel.read().weapon==0 and not panel.read().customWeapon)
panel.load({model=7,weapon=31,customWeapon="24_red"})
assert(not panel.read())
local cj={model=0,name="CJ",clothes="3,sneakerbincblk,sneaker;2,jeansdenim,jeans"}
panel.load(cj)
guiSetText(panel.fields.name.control,"Renamed")
guiSetText(panel.fields.name.control,"CJ")
assert(not panel.dirty and panel.read().clothes==cj.clothes)
guiComboBoxSetSelected(clothes.item,1)
fire(clothes.item,"onClientGUIComboBoxAccepted")
assert(panel.dirty and panel.read().clothes:match("^0,tex0"))
guiComboBoxSetSelected(clothes.item,0)
fire(clothes.item,"onClientGUIComboBoxAccepted")
assert(not panel.dirty and panel.read().clothes==cj.clothes)
panel.load({model=7,hostile=true})
assert(panel.read().group=="enemy1")
panel.load({model=7,group="enemy"})
assert(panel.read().group=="enemy1")
panel.load({model=7,group="invalid"})
assert(not panel.read())

-- Check partial edits before changing the live actor. A pick-up or seat may
-- be used in a draft before any objective is created.
local lead={name="Pilot",model=7,group="friend",vehicle=1,seat=0,spawn=0,hide=1}
local rider={name="Passenger",model=7,group="friend",vehicle=1,seat=1,spawn=1,hide=0}
local mission={peds={lead,rider},vehicles={{model=411},{model=400,spawn=2,hide=4}},pickups={{name="Case",hide=2}},objectives={}}
function getVehicleMaxPassengers(model) return model==411 and 1 or 3 end
local function check(changes) return DyomActorPanel.checkChange(rider,changes,mission) end
assert(check({}))
assert(not check({seat=0}) and not check({seat=2}))
assert(check({seat=0,spawn=2}))
assert(not check({vehicle=2}) and check({vehicle=2,spawn=2}) and not check({vehicle=2,spawn=5}))
assert(not check({glue=1}) and check({glue=1,vehicle=0}))
assert(not check({vehicle=0,glue=2}) and check({vehicle=0,glue=2,spawn=4}))
assert(not check({dropPickup=2}) and check({dropPickup=1}))
assert(not check({dropPickup=1,mustSurvive=true}))
assert(not check({dropPickup=1,survive=2}) and check({dropPickup=1,survive=1}))
lead.dropPickup=1
assert(not check({dropPickup=1}))
assert(rider.vehicle==1 and rider.seat==1 and rider.spawn==1 and not rider.dropPickup)

local nested=DyomActorPanel.create(element("parent"),1,{
    validSkin=function() return true end,mission=function() return mission end,
    vehicles=function() return mission.vehicles end,dropChoices=function(row)
        return DyomEditorWorkflow.dropChoices(mission.peds,mission.pickups,row)
    end})
local captured,restored=0,0
nested.captureScroll=function(reset)
    if reset then captured=captured+1 end
    return function() restored=restored+1 end
end
nested.load(rider)
assert(captured==1 and restored==1)
nested.load(rider)
fire(nested.groups[4].header,"onClientGUIClick","left","up")
assert(captured==1 and restored==3)
local function selectChoice(key,index)
    local control=nested.fields[key].control
    guiComboBoxSetSelected(control,index)
    fire(control,"onClientGUIComboBoxAccepted")
end
selectChoice("seat",0)
local changes,err=nested.read()
assert(not changes and err:find("Actor ID 1") and nested.dirty)
selectChoice("seat",1)
assert(nested.read() and not nested.dirty)
guiSetText(nested.fields.block.control,"PED")
assert(not nested.read())
guiSetText(nested.fields.anim.control,"IDLE")
assert(nested.read())
guiCheckBoxSetSelected(nested.fields.dual.control,true)
assert(not nested.read())
for index,id in ipairs(nested.fields.weapon.values) do
    if id==22 then selectChoice("weapon",index-1); break end
end
assert(nested.read().dual and nested.read().weapon==22)
nested.load(lead)
assert(captured==2 and restored==4 and not nested.dirty)
mission.vehicles[1].spawn=2
guiSetText(nested.fields.name.control,"Changed")
assert(not nested.read())
guiSetText(nested.fields.name.control,"Pilot")
assert(not nested.dirty and lead.name=="Pilot")
print("Actor combos, legacy groups, seat overlap, carrier limits and partial edits passed.")
