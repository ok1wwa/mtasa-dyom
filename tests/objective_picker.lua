-- Lua 5.1. Drive the actual inspector and picker with small CEGUI stand-ins.
dofile("modules/options.lua")
dofile("modules/objects.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")
dofile("client/editor_workflow.lua")
local D,W=DyomOptions,DyomEditorWorkflow
local function noop() end
local function control(x,y,w,h,text,_,parent)
    return {x=x,y=y,w=w,h=h,text=text,parent=parent,items={},selected=-1}
end
resourceRoot={}
DyomLayout={styleWindow=noop}
function addEventHandler(name,e,fn) e[name]=fn end
function isElement(e) return e and not e.deleted end
function destroyElement(e) e.deleted=true end
function getElementParent(e) return e.parent end
function getElementType(e) return e.kind end
function guiGetScreenSize() return 1280,720 end
function guiGetPosition() return 0,0 end
function guiGetSize() return 140,25 end
function guiSetText(e,text) e.text=text end
function guiSetEnabled(e,value) e.enabled=value end
guiSetAlpha=noop
function guiGetText(e) return e.text end
guiCreateWindow,guiCreateScrollPane,guiCreateCheckBox=control,control,control
guiCheckBoxGetSelected=function() return false end
guiSetVisible,guiSetSize,guiBringToFront,guiFocus,guiEditSetMaxLength=noop,noop,noop,noop,noop
guiLabelSetColor,guiLabelSetVerticalAlign=noop,noop
function guiLabelSetHorizontalAlign(e,_,wrap) e.wrap=wrap end
guiGridListSetSortingEnabled=noop
local buttons,search,grid,category,panel,description={}
function guiGridListAddColumn(e,title)
    if title=="Name" then grid=e
    elseif title=="Category" then category=e
    elseif title=="Description" then panel=e end
end
function guiCreateLabel(...)
    local label=control(...)
    if panel and label.parent==panel then description=label end
    return label
end
function guiCreateButton(...)
    local b=control(...)
    buttons[#buttons+1]=b
    return b
end
function guiCreateEdit(...) search=control(...); return search end
function guiGridListSetItemColor() end
guiCreateGridList=control
function guiGridListClear(e) e.items={}; e.selected=-1 end
function guiGridListAddRow(e) e.items[#e.items+1]=""; return #e.items-1 end
function guiGridListSetItemText(e,row,_,text) e.items[row+1]=text end
function guiGridListGetSelectedItem(e) return e.selected end
function guiGridListSetSelectedItem(e,row) e.selected=row end
function guiCreateComboBox(...) local e=control(...); e.kind="gui-combobox"; return e end
guiComboBoxClear,guiComboBoxGetSelected,guiComboBoxSetSelected=guiGridListClear,guiGridListGetSelectedItem,guiGridListSetSelectedItem
function guiComboBoxGetItemCount(e) return #e.items end
function guiComboBoxGetItemText(e,i) return e.items[i+1] end
function guiComboBoxAddItem(e,label) e.items[#e.items+1]=label; return #e.items-1 end
dofile("client/picker.lua")
dofile("client/inspector.lua")
local function click(text)
    for i=#buttons,1,-1 do
        local b=buttons[i]
        if b.text==text then return b.onClientGUIClick("left","up") end
    end
    error("Missing button "..text)
end
local function choose(text)
    for i,label in ipairs(grid.items) do
        if label==text then grid.selected=i-1; click("Select"); return end
    end
    error("Missing choice "..text)
end
local function toggle(i)
    grid.selected=i-1
    grid.onClientGUIClick("left","up")
end
local m={peds={{name="Alex"},{name="Sam"}},vehicles={{name="Car"}},objects={{name="Box"},{name="Bell"}},
    pickups={{name="Red"},{name="Blue"},{name="Green"}}}
local saved,changed
local function open(row)
    buttons,saved,changed={},nil,{}
    assert(D.apply(D.objective(row.type),row,row))
    dyomOpenInspector("Test",W.objectiveFields(row,m,1),row,function(values) saved=values end,nil,nil,nil,
        function(k,v) changed[k]=v end)
end
open({type="board"})
click("1: Alex")
choose("2: Sam")
click("Apply changes")
assert(saved.target==2 and saved.vehicle==1 and changed.target==2)
open({type="parallel"})
click("Use object")
choose("Enter vehicle")
click("2: Unavailable")
choose("1: Car")
click("Apply changes")
assert(saved.taskA=="Use object" and saved.refA==1 and saved.taskB=="Enter vehicle" and saved.refB==1)
function getElementPosition() return 7.5,-50,20 end
function getElementInterior() return 3 end
open({type="parallel"})
click("Use object")
choose("Checkpoint")
click("Here")
click("Apply changes")
assert(saved.taskB=="Checkpoint" and saved.xB==7.5 and saved.yB==-50 and saved.zB==20 and saved.interiorB==3)
assert(saved.taskA=="Use object" and saved.xA==0)
open({type="collectSet",pickups="2"})
click("2")
toggle(1)
click("Cancel")
assert(not changed.pickups)
click("2")
assert(grid.items[2]=="[x]  2: Blue")
search.text="green"
search.onClientGUIChanged()
assert(#grid.items==1)
toggle(1)
search.text=""
search.onClientGUIChanged()
assert(grid.items[3]=="[x]  3: Green")
toggle(1)
click("Select")
click("Apply changes")
assert(saved.pickups=="2,3,1" and changed.pickups==saved.pickups)
open({type="kill",target=0,actors="1"})
click("1")
toggle(1)
click("Select")
click("Apply changes")
assert(saved.actors=="" and saved.target==0)
print("Objective picker controls, dependent choices, selection order, filtering and cancellation passed.")

open({type="checkpoint"})
local name=search
assert(name.enabled==false)
click("Disabled")
choose("Custom name")
assert(name.enabled)
name.text="Garage"
click("Apply changes")
assert(W.applyRetryMode("checkpoint",saved))
assert(saved.saveRetryPoint and saved.retryName=="Garage" and not saved.retryMode)
open({type="checkpoint",saveRetryPoint=true,retryName="Garage"})
name=search
assert(name.enabled)
click("Custom name")
choose("Objective 1 (auto)")
assert(not name.enabled)
click("Apply changes")
assert(W.applyRetryMode("checkpoint",saved) and saved.saveRetryPoint and saved.retryName=="")
open({type="retryPoint"})
click("Objective 1 (auto)")
assert(#grid.items==2)
choose("Custom name")
click("Apply changes")
assert(not W.applyRetryMode("retryPoint",saved))
saved.retryName="Dock"
assert(W.applyRetryMode("retryPoint",saved) and saved.retryName=="Dock" and saved.saveRetryPoint==nil)
local off={retryMode="off",retryName="Garage"}
assert(W.applyRetryMode("checkpoint",off) and off.saveRetryPoint==false and not off.retryMode)
print("Checkpoint and standalone respawn choices preserve mission fields.")

-- Exercise every built-in objective list through the windowed inspector.
local addItem=guiComboBoxAddItem
local count=0
function guiComboBoxAddItem(combo,label)
    assert(not label:match("^%l"),"Lowercase choice: "..label)
    count=count+1
    return addItem(combo,label)
end
for _,kind in ipairs(D.types) do
    for _,field in ipairs(D.inspector(kind[1])) do
        if field.values and not field.hidden then
            dyomOpenInspector("Test",{field},{},function(values) saved=values end)
            click("Apply changes")
            assert(saved[field.key]==field.default,kind[1].." / "..field.key)
        end
    end
end
open({type="checkpoint"})
click("Cylinder")
choose("Invisible")
click("Apply changes")
assert(saved.marker=="invisible")
print(("Checked %d objective choices and preserved stored values."):format(count))

open({type="keyInput",inputKey="space"})
click("Press key")
choose("Type letters")
click("Apply changes")
assert(saved.inputMode=="Type letters" and saved.inputLetters=="DYOM")
for _,row in ipairs(D.types) do
    local text=W.objectiveDescriptions[row[1]]
    assert(text and text:match("%S"),"Missing description for "..row[1])
end
assert(W.objectiveDescriptions.enter~=W.objectiveDescriptions.board)
assert(W.objectiveDescriptions.dialogue~=W.objectiveDescriptions.playerDialogue)
assert(not panel,"Other pickers should not show a description")
local picked
DyomPicker.open{title="Add objective",descriptions=W.objectiveDescriptions,groups={
    {section="Original",caption="Events",name="Original: Events",items={{label="Checkpoint",value="checkpoint"}}},
    {section="Optional",caption="Events",name="Optional: Events",items={
        {label="Parallel objectives",value="parallel"},{label="Key input",value="keyInput"}}}
},onPick=function(kind,_,name) picked={kind,name} end}
assert(table.concat(category.items,",")=="Original,Events,Optional,Events")
assert(category.selected==1 and grid.items[1]=="Checkpoint")
assert(panel.x==grid.x and panel.w==grid.w and panel.y>=grid.y+grid.h)
assert(panel.y+panel.h==category.y+category.h and panel.y>=265 and panel.y<=280)
assert(description.wrap and description.text=="")
toggle(1)
assert(description.text==W.objectiveDescriptions.checkpoint and not picked)
category.selected=3
category.onClientGUIClick()
assert(grid.items[2]=="Key input" and description.text=="")
toggle(1)
assert(description.text==W.objectiveDescriptions.parallel)
toggle(2)
assert(description.text==W.objectiveDescriptions.keyInput)
search.text="nothing matches"; search.onClientGUIChanged()
assert(#grid.items==0 and description.text=="")
search.text="key input"; search.onClientGUIChanged()
assert(table.concat(category.items,",")=="Optional,Events" and category.selected==1)
toggle(1)
assert(description.text==W.objectiveDescriptions.keyInput)
choose("Key input")
assert(picked[1]=="keyInput" and picked[2]=="Optional: Events")
DyomPicker.open{items={{label="Enter vehicle",value="enter"},{label="Enter vehicle",value="board"}},
    current="board",descriptions=W.objectiveDescriptions,onPick=function(kind) picked=kind end}
assert(description.text==W.objectiveDescriptions.board)
toggle(1)
assert(description.text==W.objectiveDescriptions.enter)
grid.onClientGUIDoubleClick()
assert(picked=="enter" and not DyomPicker.isOpen())
print(("Section headers, search and descriptions for %d objectives passed."):format(#D.types))
