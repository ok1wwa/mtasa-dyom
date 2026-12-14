-- Run from the repository root. The editor's forms open as windows, or as classic menu pages when
-- the classic DYOM menu style is on (client/inspector.lua).
dofile("options.lua")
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
local queue = {{kind="jump"}}
dyomOpenActorActions(1,queue,noop,noop,noop,noop)
assert(#buttons==9 and buttons[9].title=="Back")
for i,b in ipairs(buttons) do
    if i==1 or i==5 then assert(b.x==12)
    else assert(math.abs(b.x-buttons[i-1].x-buttons[i-1].w-6)<0.001) end
    if i==4 or i==9 then assert(math.abs(b.x+b.w-452)<0.001) end
    if i>=5 then assert(b.w==buttons[5].w) end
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
local tabs,labels = {},{}
function guiCreateTab(title)
    tabs[#tabs+1] = title
    return title
end
function guiCreateLabel(x,y,w,h,title,relative,parent)
    if type(parent) == "string" then
        assert(y+h <= 220, title.." is clipped")
        labels[title] = parent
    end
    return {}
end
guiCreateScrollPane = function() error("Unexpected scrolling in cutscene form") end
getElementType = function() return "gui-edit" end
DyomPicker = {dropdown=noop}
dyomOpenInspector("Cutscene",DyomOptions.inspector("cutscene"),{type="cutscene"},noop)
assert(table.concat(tabs,",") == "Camera,Effects,Subtitles & Audio")
assert(labels["Camera mode"] == "Camera" and labels["Ease in & Ease out"] == "Camera")
assert(labels["Cinematic bars"] == "Effects")
assert(labels.Text == tabs[3] and labels["Sound volume %"] == tabs[3])
dyomCloseInspector()
