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
local queue = {{kind="jump"}}
dyomOpenActorActions(1,queue,noop,noop,noop,noop)
assert(not opened.actions and dyomInspectorOpen(),"modern style: the action queue window opens")
dyomCloseInspector()
classic = true
dyomOpenActorActions(1,queue,noop,noop,noop,noop)
dyomOpenEquipment({weapons=""},noop)
dyomOpenInspector("Test",{},{},noop)
assert(opened.actions and opened.equipment and opened.form,"classic style: menu pages open")
print("Action queue, equipment and edit forms open in both menu styles.")
