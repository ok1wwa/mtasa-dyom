-- Run from the repository root. The editor's forms open as windows, or as classic menu pages when
-- the classic DYOM menu style is on (client/inspector.lua).
dofile("modules/options.lua")
local function noop() end
local function element() return {} end
setmetatable(_G,{__index=function(_,name)
    if name:find("^gui") then return name:find("Get") and function() return 0 end or element end
end})
guiGetScreenSize = function() return 1920,1080 end
addEventHandler,destroyElement,isElement = noop,noop,function(e) return type(e) == "table" end
getWeaponNameFromID = function(id) return "W"..id end
DyomLayout = {styleWindow=noop}
dofile("client/inspector.lua")

local classic,opened = false,{}
DyomClassicMenu = {
    wantsForms=function() return classic end, closeForms=noop, formOpen=function() return false end,
    openActions=function() opened.actions = true end, openEquipment=function() opened.equipment = true end,
    openForm=function() opened.form = true end,
}
local buttons={}
function guiCreateButton(x,y,w,h,title)
    buttons[#buttons+1]={x=x,w=w,title=title}
    return {}
end
local queue = {{kind="jump"},{kind="exitVehicle",objective=2,seconds=1.5}}
dyomOpenActorActions(1,queue,noop,noop,noop,noop)
-- top row: Add animation, Add move, Add jump, Add group, Exit vehicle, Place waypoints; bottom row: Up, Down, Delete, Edit, Back
assert(#buttons==11 and buttons[5].title=="Exit vehicle" and buttons[11].title=="Back" and buttons[4].title=="Add group")
for i,b in ipairs(buttons) do
    if i==1 or i==7 then assert(b.x==12)
    else assert(math.abs(b.x-buttons[i-1].x-buttons[i-1].w-6)<0.001) end
    if i==6 or i==11 then assert(math.abs(b.x+b.w-558)<0.001) end
    if i>=7 then assert(b.w==buttons[7].w) end
end
assert(not opened.actions and dyomInspectorOpen(),"modern style: the action queue window opens")
dyomCloseInspector()
classic = true
dyomOpenActorActions(1,queue,noop,noop,noop,noop)
dyomOpenEquipment({weapons=""},noop)
dyomOpenInspector("Test",{},{},noop)
assert(opened.actions and opened.equipment and opened.form,"classic style: menu pages open")
print("Action queue, equipment and edit forms open in both menu styles.")

classic = false
local tabs,labels,choices = {},{},{}
local height,tabBottom,buttonY
function guiCreateTabPanel(x,y,w,h)
    height,tabBottom=h-25,y+h
    return {}
end
function guiCreateTab(title)
    tabs[#tabs+1] = title
    return title
end
local current
function guiCreateLabel(x,y,w,h,title,relative,parent)
    if type(parent) == "string" then
        assert(y>=0 and y+h<=height, title.." is clipped")
        current = {x=x,y=y,h=h,tab=parent,title=title}
        labels[title]=current
        return current
    end
    return {}
end
local function input(x,y,w,h,value)
    assert(current.y==y and current.h==25 and current.x==24 and x==217,current.title)
    current.input = {x=x,y=y,value=value}
    return current.input
end
guiCreateEdit,guiCreateCheckBox=input,input
function guiCreateComboBox(...)
    local c=input(...)
    c.kind,c.items="gui-combobox",{}
    return c
end
function guiComboBoxAddItem(c,text) c.items[#c.items+1]=text; return #c.items-1 end
function guiComboBoxSetSelected(c,index) c.index=index end
function guiComboBoxGetSelected(c) return c.index end
function guiSetEnabled(c,value) c.enabled=value end
function guiSetAlpha(c,value) c.alpha=value end
local actions={}
function guiGetText(c) return c.value end
function guiCheckBoxGetSelected() return false end
function addEventHandler(event,c,fn) c[event]=fn end
function guiCreateButton(x,y,w,h,title)
    if title=="Apply changes" then buttonY=y end
    actions[title]={x=x,w=w,y=y}
    return actions[title]
end
guiCreateScrollPane = function() error("Unexpected scrolling in cutscene form") end
getElementType = function(c) return c.kind end
DyomPicker = {dropdown=function(combo,change,title)
    choices[title]={combo=combo,change=change}
    return combo
end}
local row={type="cutscene",mode="static",target=2}
local fields=dyomCutsceneFields(row,{{name="Alex"},{name="Sam"}})
dyomOpenInspector("Cutscene",fields,row,noop)
assert(table.concat(tabs,",") == "Camera,Effects,Subtitles & Audio")
assert(buttonY-tabBottom==25)
assert(labels["Camera mode"].tab==tabs[1] and labels["Linear moves"].tab==tabs[1])
assert(labels["Show view cone in editor"].tab==tabs[2])
assert(labels.Text.tab==tabs[3] and labels["Loop sound"].tab==tabs[3])
local actors=choices["Actor ID"].combo
assert(actors.items[2]=="2: Sam" and actors.index==1)
local mode=choices["Camera mode"]
local actorLabel=labels["Actor ID"]
assert(not actors.enabled and not actorLabel.enabled and actors.alpha==0.45)
for i,name in ipairs(DyomOptions.cutsceneModes) do
    mode.combo.index=i-1
    mode.change()
    local enabled=name:find("actor")~=nil
    assert(actors.enabled==enabled and actorLabel.enabled==enabled,name)
    assert(actors.alpha==(enabled and 1 or 0.45) and actorLabel.alpha==actors.alpha,name)
    assert(actors.index==1,"Changing camera mode lost the actor selection")
end
local ease=labels["Ease in & Ease out"]
assert(not ease.enabled and not ease.input.enabled and ease.alpha<1)
mode.combo.index=1
mode.change()
assert(ease.enabled and ease.input.enabled and ease.alpha==1)
mode.combo.index=2
mode.change()
assert(not ease.enabled and not choices["Linear moves"].combo.enabled)
dyomCloseInspector()
print("Cutscene tabs, controls, actor choices and mode changes passed.")

row.mode="linear"
row.cx,row.cy,row.cz,row.lx,row.ly,row.lz=1,2,3,4,5,6
row.ex,row.ey,row.ez,row.elx,row.ely,row.elz=7,8,9,10,11,12
row.cameraPath="4,5,6,7,8,9,70,0"
local entered,preview
local extra={label="Set camera position",run=function(values) entered=values.cameraPoint end,
    second={label="Preview",run=function(values)
        return true,nil,function() assert(not dyomInspectorOpen()); preview=values end
    end}}
local edits={}
dyomOpenInspector("Cutscene",dyomCutsceneFields(row,{{},{}}),row,noop,nil,nil,extra,function(key,value)
    edits[key]=value
end)
assert(not next(edits))
local scope=choices["Edit point"].combo
assert(table.concat(scope.items,",")=="Entire path,1 - Start,Point 2,3 - End")
scope.index=2
local right=0
for _,label in ipairs({"Apply changes","Set camera position","Preview","Cancel"}) do
    local button=actions[label]
    assert(button.x>right and button.y==buttonY)
    right=button.x+button.w
    button.onClientGUIClick("right","up")
end
assert(not entered and not preview and dyomInspectorOpen() and right<454)
actions["Set camera position"].onClientGUIClick("left","up")
assert(entered==2)
local duration=labels["Duration (seconds)"].input
duration.value="8"
duration.onClientGUIChanged()
assert(tonumber(edits.seconds)==8)
actions.Preview.onClientGUIClick("left","up")
assert(preview.seconds==8 and preview.cameraPoint==2 and row.seconds==nil)
print("Point selector, footer click filtering and draft preview passed.")

local skin,saved
guiCreateScrollPane,guiCreateCheckBox=element,element
function guiCreateEdit(x,y,w,h,value) return {value=value} end
function guiCreateComboBox()
    skin={kind="gui-combobox",items={}}
    return skin
end
dyomOpenInspector("Pager",DyomOptions.objective("pager"),{type="pager",pagerSkin="Blue",seconds=5},
    function(values) saved=values end)
assert(skin and not choices["Pager skin"],"Pager skin should use the native dropdown")
assert(skin.items[skin.index+1]=="Blue")
guiComboBoxSetSelected(skin,2)
actions["Apply changes"].onClientGUIClick("left","up")
assert(saved and saved.pagerSkin=="Sumo Wordman")
print("Pager skin dropdown selection passed.")

local slider,entry
function guiCreateScrollBar() slider={}; return slider end
function guiScrollBarSetScrollPosition(c,value) c.position=value end
function guiScrollBarGetScrollPosition(c) return c.position end
function guiSetText(c,value) c.value=value end
function guiCreateEdit(x,y,w,h,value)
    local edit={value=value}
    if w==57 then entry=edit end
    return edit
end
dyomOpenInspector("Sequence",DyomOptions.inspector("actorTask"),{type="actorTask",task="hold"},
    function(values) saved=values end)
local task=choices.Task
assert(not slider.enabled and not entry.enabled)
task.combo.index=4
task.change()
assert(slider.enabled and entry.enabled and tonumber(entry.value)==2)
slider.position=100
slider.onClientGUIScroll()
assert(tonumber(entry.value)==50)
entry.value="17.5"
entry.onClientGUIChanged()
actions["Apply changes"].onClientGUIClick("left","up")
assert(saved.task=="drive follow player" and saved.followDistance==17.5)
