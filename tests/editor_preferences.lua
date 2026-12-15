-- Load the real editor twice with MTA's private XML file and keyboard simulated.
local function noop() end
local function no() return false end
local file,binds,commands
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
    dofile("client/editor.lua")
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
print("Local preferences, reserved keys, rebinding and restart passed.")
