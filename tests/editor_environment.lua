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
local page={}
DyomLayout.settingsGeometry={x=20,right=417,toggleY=204,toggleStep=30,menuWidth=350}
function guiCreateCheckBox(x,y,w,h,title,checked,relative,parent)
    assert(parent==page and x==20 and w==350 and h==26 and not relative)
    return {control=true,checked=checked,text=title,y=y}
end
function guiCheckBoxGetSelected(box) return box.checked end
function guiCheckBoxSetSelected(box,value) box.checked=value end
local saves=0
function toJSON(m) saves=saves+1; return tostring(m.snowMode)..tostring(m.showMissionTime) end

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
local toggles=editor.buildMissionModes(page)
assert(#toggles==5)
for i,title in ipairs({"Snow mode","Show mission time on completion","Waypoint guides","Lock players from joining","Riot mode"}) do
    assert(toggles[i].text==title and toggles[i].y==204+(i-1)*30)
end
local guides=gui.waypointGuides
assert(guides.checked)
guides.checked=false
guides.onClientGUIClick("left","up")
assert(not DyomEditorApi.guides() and saves==0 and not gui.showMissionTime.checked)
local snow=gui.snowMode
assert(not snow.checked)
snow.checked=true
snow.onClientGUIClick()
assert(DyomEditorApi.mission().snowMode=="enabled" and preview=="enabled" and saves==1)
gui.hour.text=""
gui.hour.onClientGUIChanged()
assert(hour==12 and preview=="enabled")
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
assert(preview=="enabled")
assert(weather==8 and hour==0 and minute==59)
-- Reuse the same widgets when switching missions, including older saves.
editor.syncMissionModes()
assert(snow.checked)
snow.checked=false
snow.onClientGUIClick()
assert(DyomEditorApi.mission().snowMode=="default" and preview=="default" and saves==2)
for _,mode in ipairs({"enabled","disabled","enabled","default","enabled"}) do
    DyomEditorApi.mission().snowMode=mode
    editor.syncMissionModes()
    assert(snow.checked==(mode=="enabled") and DyomEditorApi.mission().snowMode==mode)
end
resetMission()
assert(not snow.checked and DyomEditorApi.mission().snowMode=="default")
DyomEditorApi.mission().snowMode=nil
editor.syncMissionModes()
assert(not snow.checked and saves==2)
local time=gui.showMissionTime
assert(not time.checked)
time.checked=true
time.onClientGUIClick()
local previous=DyomEditorApi.mission()
assert(previous.showMissionTime and saves==3)
resetMission()
assert(not time.checked and not DyomEditorApi.mission().showMissionTime)
DyomEditorApi.mission().showMissionTime=previous.showMissionTime
editor.syncMissionModes()
assert(time.checked)
time.checked=false
time.onClientGUIClick()
assert(DyomEditorApi.mission().showMissionTime==false and saves==4)
DyomEditorApi.mission().showMissionTime=nil
editor.syncMissionModes()
assert(not time.checked)
editor.active=false
DyomEnvironment.restore()
gui.minute.onClientGUIChanged()
assert(weather==4 and hour==16 and minute==30 and duration==1000)
print("Editor environment preview passed.")
