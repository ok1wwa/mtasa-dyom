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
local function child(kind,x,y,w,h,text,parent)
    local e=element(kind); e.x,e.y,e.w,e.h,e.text,e.parent=x,y,w,h,text,parent; return e
end
function guiCreateScrollPane(x,y,w,h,_,parent) return child("pane",x,y,w,h,nil,parent) end
function guiCreateStaticImage(x,y,w,h,path,_,parent) return child("image",x,y,w,h,path,parent) end
function guiCreateLabel(x,y,w,h,text,_,parent) return child("label",x,y,w,h,text,parent) end
function guiCreateCheckBox(x,y,w,h,text,on,_,parent) local e=child("check",x,y,w,h,text,parent); e.on=on; return e end
function guiCreateButton(x,y,w,h,text,_,parent) return child("button",x,y,w,h,text,parent) end
function guiCreateFont(path,size) assert(io.open(path)):close(); local e=element("font"); e.path,e.size=path,size; return e end
function guiSetFont(e,font) e.font=font end
function guiSetText(e,text) e.text=text end
function guiLabelGetTextExtent(e) return #e.text*7.4*(e.font.size/11) end
function guiLabelGetFontHeight(e) return 20*(e.font.size/11) end
function guiLabelSetColor(e,r,g,b) e.color={r,g,b} end
function guiSetProperty(e,_,v) e.colour=v:match("tl:(%x+)") end
function guiScrollPaneSetVerticalScrollPosition(e,v) e.position=v end
function guiScrollPaneGetVerticalScrollPosition(e) return e.position end
for _,name in ipairs({"guiWindowSetSizable","guiBringToFront","guiSetEnabled","guiSetAlpha","guiSetVisible",
    "guiLabelSetHorizontalAlign","guiLabelSetVerticalAlign","guiScrollPaneSetScrollBars"}) do _G[name]=noop end
function guiGetVisible(e) return e.visible end
function guiCheckBoxGetSelected(e) return e.on end
function isElement(e) return type(e)=="table" and not e.destroyed end
function destroyElement(e)
    e.destroyed=true
    for _,other in ipairs(created) do if other.parent==e and not other.destroyed then destroyElement(other) end end
end
local guiClicks,keyHandlers,frames={},{},{}
function addEventHandler(name,el,fn) if name=="onClientGUIClick" then guiClicks[el]=fn elseif name=="onClientPreRender" then frames[#frames+1]=fn elseif name=="onClientKey" then keyHandlers[#keyHandlers+1]=fn end end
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
    -- (the last four are only in older and DYOM Legacy missions now, not in the editor's lists)
    assert(seen[kind] or kind=="collect" or kind=="wait" or kind=="animation"
        or kind=="actorTask" or kind=="actorAnimation" or kind=="vehicleRoute","objective missing from the help: "..kind)
end
print("The help has a welcome tab with the Discord link and bug reporting, and every objective in two sentences or less.")

-- the window: every page fits its columns, nothing overlaps, and the wheel moves long pages
local screens={{1280,720},{1920,1080},{800,600},{2560,1440}}
for _,screen in ipairs(screens) do
    function guiGetScreenSize() return screen[1],screen[2] end
    H.open()
    local list={}
    for _,e in ipairs(created) do
        if e.kind=="button" and not e.destroyed and e.parent==windows[#windows] then list[#list+1]=e end
    end
    assert(#list==#pages+2,"every page in the list, and two buttons")
    for i=2,#pages do assert(list[i].y>=list[i-1].y+list[i-1].h and list[i].y+list[i].h<=list[#list].y,"the list fits") end
    for i,page in ipairs(pages) do
        guiClicks[list[i]]("left","up")
        local pane
        for _,e in ipairs(created) do if e.kind=="pane" and not e.destroyed then assert(not pane,"one page at a time"); pane=e end end
        local words,rows={},{}
        for _,e in ipairs(created) do
            if not e.destroyed and e.parent==pane then
                if e.kind=="label" then
                    words[#words+1]=e.text
                    assert(e.x+guiLabelGetTextExtent(e)<=pane.w-20,"too wide: "..e.text)
                elseif e.h>2 then rows[#rows+1]=e end
            end
        end
        for n=2,#rows do assert(rows[n].y>=rows[n-1].y+rows[n-1].h,"rows overlap") end
        local shown=table.concat(words," ")
        for _,block in ipairs(H.blocks(page.text)) do
            assert(shown:find(block.heading or block.name or block.text:match("%S+"),1,true),"missing: "..(block.heading or block.name or block.text))
        end
        if page.id=="vehicles" then
            for _=1,200 do keyHandlers[#keyHandlers]("mouse_wheel_down",true); for _,fn in ipairs(frames) do fn(16) end end
            for _=1,60 do for _,fn in ipairs(frames) do fn(16) end end
            assert(math.abs(pane.position-100)<0.01,"down to the end")
        end
        if os.getenv("DUMP_GUI")==page.id and screen[1]==1920 then
            for _,e in ipairs(created) do
                if not e.destroyed and e.w and (e.kind~="button") then
                    print(("GUI\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s"):format(e.kind,e.x,e.y,e.w,e.h,e.parent==pane and "pane" or "window",
                        e.colour or "",e.color and table.concat(e.color,",") or "",e.font and (e.font.path..","..e.font.size) or "",e.text or ""))
                end
            end
        end
    end
    H.close()
end
function guiGetScreenSize() return 1920,1080 end
print("The help window fits from 800x600 to 2560x1440.")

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
H.open("actors"); assert(H.isOpen()); H.close()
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
