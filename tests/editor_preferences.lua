-- Reload the real editor with MTA's private XML file and keyboard simulated.
local function noop() end
local function no() return false end
local file,binds,commands,editor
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
addEvent,addEventHandler,setTimer,guiGetInputMode,guiSetInputMode=noop,noop,noop,noop,noop
showCursor,outputChatBox=noop,noop
local function loadEditor()
    binds,commands={},{}
    DyomLayout={actors={},vehicles={},pickups={},objects={},objectives={},classic=false,setVisible=noop}
    function DyomLayout.setClassic(on) DyomLayout.classic=on end
    local source=assert(io.open("client/editor.lua"))
    local code=source:read("*a")
    source:close()
    editor=assert(loadstring(code.."\nreturn editor"))()
    return DyomEditorApi
end
local api=loadEditor()
assert(api.style()=="modern" and api.textScale()==100 and binds.u)
assert(api.textScale(5)==80 and api.textScale(145)==140)
assert(api.textScale(115)==115 and DyomTextScale==1.15)
assert(api.setStyle("classic"))
for _,key in ipairs({"f1","f5","f6","f7","f8","mouse1","escape","invalid"}) do
    assert(not api.setMenuKey(key) and binds.u)
end
local toggled=false
DyomTools={toggleFly=function() toggled=true end}
binds.r()
assert(toggled and not api.setMenuKey("r") and not api.setToolsKey("r"))
assert(binds.f2 and not api.setMenuKey("f2"))
assert(not api.setToolsKey("f5") and not api.setToolsKey("u"))
assert(api.setToolsKey("f3") and binds.f3 and not binds.f2)
assert(api.setMenuKey("k") and binds.k and not binds.u)
commands.dyomexitkey("dyomexitkey","n")
assert(not api.setMenuKey("n") and api.menuKey()=="k")
api=loadEditor()
assert(api.style()=="classic" and api.textScale()==115 and api.menuKey()=="k")
assert(binds.f3 and api.toolsKey()=="f3" and not api.setToolsKey("k"))
assert(binds.k and not binds.u and dyomEditorMenuKey()=="k")
assert(api.setStyle("modern") and api.setMenuKey("u"))
file.textSize="invalid"
api=loadEditor()
assert(api.style()=="modern" and api.textScale()==100 and api.menuKey()=="u")
assert(api.shortcut("exitKey")=="n" and binds.n and not binds.f6)
local originalTest,originalExit=binds.f5,binds.n
assert(api.setShortcut("testKey","f6") and binds.f6==originalTest and not binds.f5)
assert(api.setShortcut("exitKey","f5") and binds.f5==originalExit and not binds.n)
assert(not api.setShortcut("homeKey","f6") and not api.setShortcut("testKey","r"))
assert(not api.setShortcut("homeKey","invalid") and binds.f1)
assert(api.setShortcut("homeKey","f2") and not binds.f1)
assert(api.setShortcut("toolsKey","f1") and not binds.f3)
api=loadEditor()
assert(api.shortcut("testKey")=="f6" and api.shortcut("exitKey")=="f5")
assert(api.shortcut("toolsKey")=="f1" and api.shortcut("homeKey")=="f2")
isMTAWindowActive,isChatBoxInputActive,guiGetInputEnabled=no,no,no
local action
DyomHome={returnToMenu=function() action="home" end}
DyomTools={toggle=function() action="tools" end,beforeTest=function() action="test" end}
function executeCommandHandler(command) action=command end
DyomLayout.blocked=function() return true end
binds.f2("f2"); assert(action=="home")
binds.f1("f1"); assert(action=="tools")
editor.active=true
binds.f5("f5"); assert(action=="tools")
binds.f6("f6"); assert(action=="test")
editor.testing=true
dyomInputUses=function(k) return k=="f5" end
binds.f5("f5"); assert(action=="test")
dyomInputUses=no
binds.f5("f5"); assert(action=="exitmission")
binds.f6("f6"); assert(action=="exitmission")
isChatBoxInputActive=function() return true end
binds.f2("f2"); assert(action=="exitmission")
file.homeKey="invalid"
api=loadEditor()
assert(binds.f1 and binds.f2 and binds.f5 and binds.f6 and binds.u and not binds.f3)
print("Local preferences, conflicts, mission shortcuts, swapped keys and restart passed.")
