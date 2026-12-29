-- Run from the repository root with Lua 5.1: new rows spawn at the objective placed last, and the F9 help
-- (tabs built from the editor's objective list, shown at start until switched off).
local function noop() end
local function no() return false end
local file,binds,commands,editor,gui,setMission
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
-- the real option lists, objective names and descriptions (the help reads them)
function getVehicleNameFromModel(id) return "car"..id end
getResourceFromName=no
dofile("modules/options.lua")
dofile("modules/objects.lua")
dofile("modules/lowrider.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")
DyomObjectsEditor={}
dofile("client/editor_workflow.lua")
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
    editor,gui,setMission=assert(loadstring(code.."\nreturn editor,gui,function(m) M=m end"))()
    start()
    return DyomEditorApi
end
local api=loadEditor()
isMTAWindowActive,isChatBoxInputActive,guiGetInputEnabled=no,no,no

-- 1. default spawn: the objective placed last, else the last one, else the mission start
setMission({objectives={}})
assert(DyomEditorDefaultSpawn()==0)
local a,b,c={type="checkpoint"},{type="countdown"},{type="wait"}
setMission({objectives={a,b,c}})
assert(DyomEditorDefaultSpawn()==3,"no objective placed yet: the last one")
editor.latestObjective=b
assert(DyomEditorDefaultSpawn()==2,"the objective placed last")
setMission({objectives={a,c}})
assert(DyomEditorDefaultSpawn()==2,"a deleted objective falls back to the last one")
print("New actors, vehicles, pick-ups and objects spawn at the objective placed last.")

-- 2. help pages
local cursor,windows=false,{}
showCursor=function(on) cursor=on end
function isCursorShowing() return cursor end
local created={}
local function element(kind) local e={kind=kind,visible=true}; created[#created+1]=e; return e end
function guiCreateWindow(x,y,w,h,title) local e=element("window"); e.title=title; windows[#windows+1]=e; return e end
function guiCreateTabPanel() return element("panel") end
function guiCreateTab(title) local e=element("tab"); e.title=title; return e end
function guiCreateMemo(x,y,w,h,text) local e=element("memo"); e.text=text; return e end
function guiCreateCheckBox(x,y,w,h,text,on) local e=element("check"); e.on=on; return e end
function guiCreateButton(x,y,w,h,text) local e=element("button"); e.text=text; return e end
guiMemoSetReadOnly,guiWindowSetSizable,guiSetSelectedTab,guiBringToFront,guiSetProperty=noop,noop,noop,noop,noop
function guiGetVisible(e) return e.visible end
function guiCheckBoxGetSelected(e) return e.on end
function isElement(e) return type(e)=="table" and not e.destroyed end
function destroyElement(e) e.destroyed=true end
local guiClicks,keyHandlers={},{}
function addEventHandler(name,el,fn) if name=="onClientGUIClick" then guiClicks[el]=fn elseif name=="onClientKey" then keyHandlers[#keyHandlers+1]=fn end end
local timers={}
function setTimer(fn) timers[#timers+1]=fn end
function setClipboard() return true end
cancelEvent=noop
DyomLayout.styleWindow=nil
dofile("client/help_menu.lua")
local H=DyomHelp
assert(H.brief("One. Two. Three.")=="One. Two.")
local pages=H.pages()
assert(pages[1].id=="welcome" and pages[1].text:find(H.DISCORD,1,true) and pages[1].text:find("bug report",1,true))
local seen={}
for _,page in ipairs(pages) do
    for line in page.text:gmatch("[^\n]+") do
        local name,text=line:match("^%- (.-): (.*)$")
        if name then
            local sentences=select(2,(text.." "):gsub("[%.%!%?] ",""))
            assert(sentences<=2,page.id..": "..line)
        end
    end
    for kind,label in pairs(DyomOptions.names) do
        if page.text:find("- "..label..": ",1,true) then seen[kind]=true end
    end
end
for kind in pairs(DyomEditorWorkflow.objectiveDescriptions) do
    -- (the player animation objective is only for DYOM Legacy missions now: it is not in the editor's lists)
    assert(seen[kind] or kind=="collect" or kind=="wait" or kind=="animation","objective missing from the help: "..kind)
end
print("The help has a welcome tab with the Discord link and bug reporting, and every objective in two sentences or less.")

-- 3. shown at start until switched off; F9 toggles; Escape closes
H.entered()
assert(#timers==1); timers[1]()
assert(H.isOpen() and cursor==true)
local box
for _,e in ipairs(created) do if e.kind=="check" and not e.destroyed then box=e end end
box.on=true
guiClicks[box]()
assert(file.hideHelp=="true")
keyHandlers[#keyHandlers]("escape",true)
assert(not H.isOpen() and cursor==false,"Escape closes it and gives the cursor back")
timers={}
H.entered()
assert(#timers==0,"not shown at start once switched off")
local helpKey=binds.f9
helpKey("f9")
assert(H.isOpen(),"F9 opens it any time")
helpKey("f9")
assert(not H.isOpen())
assert(api.setMenuKey("f9"))
helpKey("f9")
assert(not H.isOpen(),"F9 is the editor menu key now: the help leaves it alone")
commands.dyomhelp()
assert(H.isOpen(),"/dyomhelp still opens it")
print("The help opens at start until switched off, and with F9 or /dyomhelp.")
if os.getenv("DUMP_HELP") then
    for _,page in ipairs(H.pages()) do print("===== "..page.title); print(page.text) end
end
