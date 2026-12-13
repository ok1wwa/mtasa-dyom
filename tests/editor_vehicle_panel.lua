-- Run from the repository root with Lua 5.1.
dofile("options.lua")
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

dofile("vehicle_trunk.lua")
dofile("carrec.lua")
dofile("client/editor_vehicle_panel.lua")
local recorded=false
local panel=DyomVehiclePanel.create(element("parent"),1,{actions={record=function() recorded=true end},browse=function(_,pick) pick(458) end,objectives=function() return {"Checkpoint", "Reach car"} end})
local vehicle={name="Test car",model=405,spawn=1,hide=2,survive=0,trunkEnabled=true,trunkItem1="empty",trunkAmount1=50}
panel.load(vehicle)
local v,reason=panel.read(); assert(v,reason)
assert(v.name=="Test car" and v.spawn==1 and v.hide==2 and v.trunkEnabled and v.trunkItem1=="empty")
assert(panel.fields.spawn.control.items[2]=="1: Checkpoint")
local route=panel.groups[4]
assert(route.name=="Vehicle route" and not route.actions[1].button.visible)
fire(route.button,"onClientGUIClick","left","up")
assert(route.actions[1].button.visible and route.actions[1].button.x==2 and route.actions[2].button.x==181)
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
panel.load(vehicle)
guiSetText(panel.fields.name.control,"Changed"); assert(panel.dirty and vehicle.name=="Test car")
assert(panel.read().name=="Changed")
panel.load(vehicle); assert(not panel.dirty)
guiComboBoxSetSelected(panel.fields.hide.control,0)
assert(panel.read().hide==0)
print("Vehicle panel drafts, objectives and trunk passed.")

-- The item tabs share the renderer, with separate staged edits and filters.
function guiScrollPaneSetVerticalScrollPosition(pane,v) pane.offset=v end
local selection,filtered={1}
local function noop() end
DyomLayout={scale=1,registerFormScrollPane=noop,styleButton=noop,styleInput=noop,
    blocked=function() return false end,rowSelection=function() return selection end,
    filterRows=function(_,ids) filtered=ids end}
dofile("client/editor_item_panel.lua")
local page=element("parent")
local items={{name="Aid",kind="health",model=1240},{name="Cash",kind="object",model=1212}}
local form=DyomItemPanel.create(page,{title="pick-ups",fields=DyomOptions.pickups,
    groups={{name="General",keys={"name","kind","model","spawn","hide"}}},
    rows=function() return items end,caption=function(p) return p.name end,
    objectives=function() return {"Start","End"} end,say=noop,
    apply=function(id,v) items[id]=v; return true end})
local function click(label)
    for _,control in ipairs(page.children) do
        if control.text==label then fire(control,"onClientGUIClick","left","up"); return end
    end
    error(label)
end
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
