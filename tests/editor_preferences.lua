-- Reload the real editor with MTA's private XML file and keyboard simulated.
local function noop() end
local function no() return false end
local file,binds,commands,editor,gui
function fileExists(path) return path=="@dyom-interface.xml" and file~=nil end
function xmlCreateFile(path)
    assert(path=="@dyom-interface.xml")
    file={}
    return file
end
function xmlLoadFile(path) if fileExists(path) then return file end end
function xmlNodeGetAttribute(data,name) return data[name] or false end
function xmlNodeSetAttribute(data,name,value) data[name]=value; return true end
function xmlSaveFile() return true end
xmlUnloadFile=noop
function bindKey(key,_,fn)
    if key=="invalid" then return false end
    binds[key:lower()]=fn
    return true
end
function unbindKey(key,_,fn)
    assert(binds[key:lower()]==fn)
    binds[key:lower()]=nil
end
function addCommandHandler(name,fn) commands[name]=fn end
function guiGetScreenSize() return 1920,1080 end
function getValidPedModels() return {0} end
DyomObjectsEditor,DyomObjects,DyomWanted,DyomTraffic,DyomEditorWorkflow={},{},{},{},{}
DyomOptions={positions={}}
DyomClassicMenu={reset=noop}
addEvent,setTimer,guiGetInputMode,guiSetInputMode=noop,noop,noop,noop
showCursor,outputChatBox=noop,noop
local start
function addEventHandler(name,_,handler)
    if name=="onClientResourceStart" then start=handler end
end
DyomView={start=noop}
local function loadEditor()
    dofile("client/editor_audio.lua")
    binds,commands={},{}
    DyomLayout={actors={},vehicles={},pickups={},objects={},objectives={},classic=false,setVisible=noop}
    function DyomLayout.setClassic(on) DyomLayout.classic=on end
    local source=assert(io.open("client/editor.lua"))
    local code=source:read("*a")
    source:close()
    editor,gui=assert(loadstring(code.."\nreturn editor,gui"))()
    start()
    return DyomEditorApi
end
local api=loadEditor()
assert(api.style()=="modern" and api.textScale()==100 and binds.u)
assert(api.textScale(5)==80 and api.textScale(145)==140)
assert(api.textScale(115)==115 and DyomTextScale==1.15)
assert(api.setStyle("classic"))
assert(DyomSounds.enabled("checkpoint") and DyomSounds.toggle("checkpoint"))
assert(file.sound_checkpoint=="false")
assert(DyomSounds.volume("checkpoint")==50 and DyomSounds.setVolume("checkpoint",28))
file.volume_hover="invalid"
file.volume_openEditor="-5"
file.volume_missionSaved="111"
for _,key in ipairs({"F1","F2","F3","F4","F7","F8","F11","f1","f3","f4","f7","f8","mouse1","escape","invalid"}) do
    assert(not api.setMenuKey(key) and binds.u)
end
local toggled=false
DyomTools={toggleFly=function() toggled=true end}
assert(not binds.r and binds["2"])
binds["2"]()
assert(not api.setMenuKey("2") and not api.setToolsKey("2"))
assert(toggled and not api.setMenuKey("r") and not api.setToolsKey("r"))
assert(binds.f2 and not api.setMenuKey("f2"))
assert(not api.setToolsKey("f3") and not api.setToolsKey("u"))
assert(api.setToolsKey("F5") and binds.f5 and not binds.f2)
assert(api.setMenuKey("k") and binds.k and not binds.u)
commands.dyomexitkey("dyomexitkey","n")
assert(not api.setMenuKey("n") and api.menuKey()=="k")
api=loadEditor()
assert(api.style()=="classic" and api.textScale()==115 and api.menuKey()=="k")
assert(not DyomSounds.enabled("checkpoint") and DyomSounds.enabled("click"))
assert(DyomSounds.toggle("checkpoint") and file.sound_checkpoint=="true")
assert(DyomSounds.volume("checkpoint")==28 and DyomSounds.volume("hover")==50)
assert(DyomSounds.volume("openEditor")==0 and DyomSounds.volume("missionSaved")==100)
assert(binds.f5 and api.toolsKey()=="f5" and not api.setToolsKey("k"))
assert(binds.k and not binds.u and dyomEditorMenuKey()=="k")
assert(api.setStyle("modern") and api.setMenuKey("u"))
file.textSize="invalid"
api=loadEditor()
assert(api.style()=="modern" and api.textScale()==100 and api.menuKey()=="u")
assert(api.shortcut("exitKey")=="n" and binds.n and not binds.f4)
local originalTest,originalExit=binds.f3,binds.n
assert(api.setShortcut("testKey","f4") and binds.f4==originalTest and not binds.f3)
assert(api.setShortcut("exitKey","f3") and binds.f3==originalExit and not binds.n)
assert(not api.setShortcut("homeKey","f4") and not api.setShortcut("testKey","r"))
assert(not api.setShortcut("homeKey","invalid") and binds.f1)
assert(api.setShortcut("homeKey","f2") and not binds.f1)
assert(api.setShortcut("toolsKey","f1") and not binds.f5)
api=loadEditor()
assert(api.shortcut("testKey")=="f4" and api.shortcut("exitKey")=="f3")
assert(api.shortcut("toolsKey")=="f1" and api.shortcut("homeKey")=="f2")
isMTAWindowActive,isChatBoxInputActive,guiGetInputEnabled=no,no,no
local action
DyomHome={returnToMenu=function() action="home" end}
DyomTools={toggle=function() action="tools" end,beforeTest=function() action="test" end}
function executeCommandHandler(command) action=command end
DyomLayout.blocked=function() return true end
binds.f2("F2"); assert(action=="home")
binds.f1("F1"); assert(action=="tools")
editor.active=true
binds.f3("F3"); assert(action=="tools")
binds.f4("F4"); assert(action=="test")
editor.testing=true
dyomInputUses=function(k) return k=="f3" end
binds.f3("F3"); assert(action=="test")
dyomInputUses=no
binds.f3("F3"); assert(action=="exitmission")
binds.f4("F4"); assert(action=="exitmission")
isChatBoxInputActive=function() return true end
binds.f2("F2"); assert(action=="exitmission")
assert(api.shortcut("passKey")=="f6" and not api.setMenuKey("F6"))
for _,key in ipairs({"F5","F9","F10","F12"}) do
    assert(api.setMenuKey(key) and api.menuKey()==key:lower())
end
file.menuKey="F6"
file.toolsKey="2"
api=loadEditor()
assert(api.menuKey()=="f6" and binds.f6)
-- the player's own F6 stays; the newer shortcut takes a free key
assert(api.shortcut("passKey")=="f5" and binds.f5)
assert(api.toolsKey()=="f1" and file.toolsKey=="f1" and api.shortcut("homeKey")=="f2")
assert(api.shortcut("testKey")=="f4" and api.shortcut("exitKey")=="f3")
file.homeKey="invalid"
api=loadEditor()
assert(binds.f1 and binds.f2 and binds.f3 and binds.f4 and binds.u and not binds.f5)
print("Local preferences, conflicts, mission shortcuts, swapped keys and restart passed.")

-- The number-row shortcut must yield to existing bindings.
local cursor=true
function showCursor(on) cursor=on end
function isCursorShowing() return cursor end
isChatBoxInputActive,dyomCameraBusy,dyomInspectorOpen=no,no,no
function isElement(el) return el~=nil end
function guiGetVisible(el) return el.visible end
local control,command,other
function getBoundKeys(name) return name==control and {["1"]="down"} end
function getCommandsBoundToKey(key) assert(key=="1"); return command or {} end
function getFunctionsBoundToKey(key) return {binds[key],other} end
api=loadEditor()
gui.window={visible=true}
local one=assert(binds["1"])
one("1"); assert(cursor)
editor.active=true
one("1"); assert(not cursor and gui.window.visible)
one("1"); assert(cursor)
control="jump"
one("1"); assert(cursor)
assert(binds.f3 and binds.f4 and not binds.f5)
action=nil
DyomLayout.blocked=function() return true end
binds.f4("F4"); assert(not action and cursor)
binds.f3("F3"); assert(action=="test")
editor.testing=true
binds.f4("F4"); assert(action=="exitmission")
editor.testing=false
control=nil
one("1"); assert(not cursor)
command={custom=""}
one("1"); assert(not cursor)
command,other=nil,noop
one("1"); assert(not cursor)
other=nil
editor.testing=true
one("1"); assert(not cursor)
editor.testing=false
guiGetInputEnabled=function() return true end
one("1"); assert(not cursor)
guiGetInputEnabled=no
assert(api.setMenuKey("1"))
one("1"); assert(not cursor)
print("Editor cursor shortcut and binding priority passed.")
