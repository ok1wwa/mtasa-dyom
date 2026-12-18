-- Run from the repository root with Lua 5.1.
dofile("modules/options.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")

local function noop() end
DyomLayout = {actors=1,vehicles=2,pickups=3,objects=4,objectives=5,setVisible=noop}
DyomObjectsEditor = {rows=function() return {} end,commit=noop}
guiGetInputMode,showCursor = noop,noop
guiGetScreenSize = function() return 1920,1080 end
getValidPedModels = function() return {} end
addEvent,addCommandHandler,bindKey,setTimer,guiSetInputMode=noop,noop,noop,noop,noop
fileExists,isElement = function() return false end,function() return false end
local preview
DyomSnow={preview=function(mode) preview=mode end}
local handlers = {}
function addEventHandler(name,target,fn,_,priority)
    if target and target.control then target[name]=fn
    elseif name=="dyom:ended" and priority=="low" then handlers.resume=fn
    else handlers[name]=fn end
end
function guiGetText(control) return control.text end
function guiSetText(control,text) control.text=text end
function guiComboBoxGetSelected(control) return control.row end
guiSetFont,guiLabelSetVerticalAlign,DyomLayout.styleLabel=noop,noop,noop
DyomLayout.scale,DyomLayout.isPanel=1,function() return true end
local page,captions={},{}
function guiCreateLabel(x,y,w,h,title,_,parent)
    assert(parent==page and y>291 and y+h<=332)
    captions[title]=x
    return {}
end
function guiCreateComboBox(x,y,w,h,caption,_,parent)
    assert(parent==page and y+25<392 and y+h<=462)
    return {control=true,x=x,w=w,items={},text=caption}
end
function guiComboBoxAddItem(box,name)
    table.insert(box.items,name)
    return #box.items-1
end
function guiComboBoxSetSelected(box,row) box.row=row end
local saves=0
function toJSON(m) saves=saves+1; return m.snowMode..tostring(m.forceFirstPerson) end

local weather,hour,minute,duration = 4,16,30,1000
function getTime() return hour,minute end
function getWeather() return weather end
function getMinuteDuration() return duration end
function setTime(h,m) hour,minute=h,m end
function setWeather(w) weather=w end
function setMinuteDuration(d) duration=d end

local code=assert(io.open("client/editor.lua")):read("*a")
local editor,gui,resetMission=assert(loadstring(code..[[
gui.weather,gui.hour,gui.minute={control=true,row=0},{control=true,text="12"},{control=true,text="0"}
combos[gui.weather]={[0]=0,[1]=8}
editor.loadModels,refresh=function() end,function() end
editor.bindEnvironmentFields()
return editor,gui,function() M=newMission(); editor.syncMissionModes() end
]]))()
dofile("client/hud.lua")
editor.active=true
gui.weather.row=1
gui.weather.onClientGUIComboBoxAccepted()
assert(weather==8 and hour==12 and minute==0 and duration==1000000)
assert(preview=="default")
editor.buildMissionModes(page)
local snow,fpp=gui.snowMode,gui.forceFirstPerson
assert(captions["Snow Mode"] and captions["FPP Mode"] and snow.x+snow.w<fpp.x)
assert(snow.row==0 and snow.text=="Default" and table.concat(snow.items,",")=="Default,Always on,Always off")
assert(fpp.row==0 and table.concat(fpp.items,",")=="Player choice,Force FPP")
for _,row in ipairs({1,0}) do
    fpp.row=row
    fpp.onClientGUIComboBoxAccepted()
    assert(DyomEditorApi.mission().forceFirstPerson==(row==1) and preview=="default")
end
snow.row=2
snow.onClientGUIComboBoxAccepted()
assert(DyomEditorApi.mission().snowMode=="disabled" and preview=="disabled" and saves==3)
gui.hour.text=""
gui.hour.onClientGUIChanged()
assert(hour==12 and preview=="disabled")
gui.hour.text="0"
gui.hour.onClientGUIChanged()
assert(hour==0)
gui.minute.text="75"
gui.minute.onClientGUIChanged()
assert(minute==59)

gui.hour.text="21:30"
gui.hour.onClientGUIChanged()
assert(hour==21 and minute==30)
gui.hour.text,gui.minute.text="0","59"
gui.hour.onClientGUIChanged()

editor.testing=true
preview=nil
handlers["dyom:env"](2,9,15)
assert(duration==1000) -- a running mission keeps the clock moving
gui.hour.onClientGUIChanged()
assert(weather==2 and hour==9 and minute==15 and not preview)
handlers["dyom:ended"]()
handlers.resume()
assert(preview=="disabled")
assert(weather==8 and hour==0 and minute==59)
-- Reuse the same widgets when switching missions, including older saves.
editor.syncMissionModes()
assert(snow.row==2 and snow.text=="Always off")
resetMission()
assert(snow.row==0 and snow.text=="Default" and DyomEditorApi.mission().snowMode=="default")
DyomEditorApi.mission().snowMode="enabled"
editor.syncMissionModes()
assert(snow.row==1 and snow.text=="Always on")
DyomEditorApi.mission().snowMode=nil
editor.syncMissionModes()
assert(snow.row==0 and snow.text=="Default" and saves==3)
editor.active=false
DyomEnvironment.restore()
gui.minute.onClientGUIChanged()
assert(weather==4 and hour==16 and minute==30 and duration==1000)
print("Editor environment preview passed.")
