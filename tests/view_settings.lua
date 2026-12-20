-- Simulate two resource starts, HUD captures and unavailable shader support.
root = {}
local camera = {player=70,vehicle=70,vehicle_max=100}
local handlers,values,prefs = {},{},{fov="bad"}
local resources,draws,writes,warnings = 0,0,0,0
local function read(k) return prefs[k] end
local function save(k,v) prefs[k]=v; writes=writes+1; return true end
function outputChatBox() warnings=warnings+1 end
function getCameraFieldOfView(mode) return assert(camera[mode]) end
function setCameraFieldOfView(mode,v) assert(camera[mode]); camera[mode]=v end
function guiGetScreenSize() return 3440,1440 end
local matchAspect = true
function dxGetStatus() return {SettingAspectRatio="auto",SettingHUDMatchAspectRatio=matchAspect} end
function dxCreateScreenSource() resources=resources+1; return {} end
dxCreateShader=dxCreateScreenSource
function destroyElement() resources=resources-1 end
function dxSetShaderValue(_,key,...) values[key]={...}; return true end
local captures,aiming,weapon = 0,false,34
function getPedControlState(_,control) return control=="aim_weapon" and aiming end
function getPedWeapon() return weapon end
function dxUpdateScreenSource() captures=captures+1; return true end
local frame = {}
function dxDrawImage(x,y,w,h)
    draws=draws+1
    local pivot = values.pivotOffset
    if values.corner[1]==0 and values.corner[2]==1 then
        local stretch = matchAspect and (3440/1440)*0.75 or 1
        assert(math.abs(pivot[1]-36/640)<1e-6 and math.abs(pivot[2]+24/448*stretch)<1e-6)
    else
        assert(pivot[1]==0 and pivot[2]==0)
    end
    frame[#frame+1]=table.concat({x,y,w,h,pivot[1],pivot[2],unpack(values.hudScale)},",")
end
function addEventHandler(event,_,fn) handlers[event]=fn end
function removeEventHandler(event,_,fn) assert(handlers[event]==fn); handlers[event]=nil end
local chat,otherWindow = false,false
function isChatBoxInputActive() return chat end
function isMTAWindowActive() return chat or otherWindow end
function isPlayerMapVisible() return false end

local vehicle,visible,now,labels = nil,true,0,0
function getPedOccupiedVehicle() return vehicle end
function getVehicleName() return "Manana" end
function getTickCount() return now end
function dxGetTextWidth() return 500 end
function dxGetFontHeight() return 20 end
function tocolor(...) return {...} end
function dxDrawText(text,_,_,x,y,color,scale)
    assert(text=="MANANA" and x<3440 and y<1440*0.70 and 500*scale<=3440*0.36)
    if color[4]>0 then labels=labels+1 end
end
function isPlayerHudComponentVisible(key) assert(key=="vehicle_name"); return visible end
function setPlayerHudComponentVisible(key,on) assert(key=="vehicle_name"); visible=on; return true end

local function start()
    dofile("client/view_settings.lua")
    dofile("client/compact_hud.lua")
    DyomView.start(read,save,outputChatBox)
    return DyomView
end

local v=start()
assert(v.fov()==70 and not v.compactHud() and resources==0)
v.fov(0,true)
v.fov(150,true)
assert(v.fov()==120 and camera.vehicle_max==150 and writes==0)
v.commit()
v.commit()
assert(writes==1 and prefs.fov=="120")
assert(v.compactHud(true) and resources==3)
v.stop()
assert(resources==0 and not next(handlers) and camera.player==70)
v=start()
assert(v.fov()==120 and camera.vehicle==120 and v.compactHud() and writes==2)
handlers.onClientHUDRender()
handlers.onClientRender()
assert(draws==4 and math.abs(values.hudScale[1]-values.hudScale[2])<1e-6)
assert(math.abs(values.hudScale[1]*3440/1440*0.75-0.94)<1e-6)
assert(values.screenSize[1]==3440 and values.screenSize[2]==1440)
assert(values.screenSize[3]==1/3440 and values.screenSize[4]==1/1440)
aiming=true
for _,id in ipairs({34,35,36,43}) do
    weapon=id
    handlers.onClientHUDRender()
    handlers.onClientRender()
    assert(captures==2 and draws==4 and v.compactHud() and writes==2)
end
weapon=34
aiming=false
handlers.onClientHUDRender()
handlers.onClientRender()
assert(captures==4 and draws==8)
weapon=24
aiming=true
handlers.onClientHUDRender()
handlers.onClientRender()
assert(captures==6 and draws==12)
function isPlayerMapVisible() return true end
handlers.onClientHUDRender()
handlers.onClientRender()
assert(captures==6 and draws==12)
function isPlayerMapVisible() return false end
-- Opening, typing in and closing chat must preserve all four transforms.
local function renderFrame()
    frame={}
    handlers.onClientHUDRender()
    handlers.onClientRender()
    return table.concat(frame,"|")
end
for _,match in ipairs({true,false}) do
    matchAspect=match
    handlers.onClientRestore()
    local normal=renderFrame()
    assert(#frame==4)
    chat=true
    assert(renderFrame()==normal and renderFrame()==normal)
    chat=false
    assert(renderFrame()==normal)
    otherWindow=true
    assert(renderFrame()=="" and visible)
    otherWindow=false
end
assert(v.compactHud() and writes==2)
vehicle={}
handlers.onClientHUDRender()
assert(not visible)
handlers.onClientRender()
assert(visible)
now=400
handlers.onClientHUDRender()
handlers.onClientRender()
assert(labels==2 and visible)
now=4100
handlers.onClientHUDRender()
handlers.onClientRender()
assert(labels==2 and visible)
handlers.onClientHUDRender()
v.compactHud(false)
assert(visible)
assert(resources==0 and not next(handlers) and prefs.compactHud=="false")
function dxCreateShader() return false end
assert(not v.compactHud(true) and warnings==1 and resources==0 and prefs.compactHud=="false")
v.stop()
assert(not v.firstPerson())
assert(v.firstPerson(true) and prefs.firstPerson=="true")
v=start()
assert(v.firstPerson() and not v.firstPerson(false) and prefs.firstPerson=="false")
v.stop()
-- A saved third-person FOV must neither set nor be replaced by the FPP lens.
prefs.fov,prefs.firstPersonFov="92","invalid"
v=start()
assert(v.fov()==92 and camera.player==92 and v.firstPersonFov()==120)
assert(v.firstPerson(true) and v.fov()==120 and v.fraction()==1)
v.slide(.96)
assert(v.fov()==118 and camera.player==92 and camera.vehicle==92)
v.commit()
assert(prefs.firstPersonFov=="118" and prefs.fov=="92")
v.stop()
v=start()
assert(v.firstPerson() and v.fov()==118 and camera.player==92)
assert(not v.firstPerson(false) and v.fov()==92 and v.firstPersonFov()==118)
v.fov(81)
assert(v.firstPerson(true) and v.fov()==118 and camera.player==81)
v.stop()
assert(camera.player==70 and camera.vehicle==70)
-- GTA's circular radar, with and without the compact HUD transform.
local cx,cy,tip,radar
function isPlayerHudComponentVisible(key) return key=="radar" and radar end
function dxDrawCircle(x,y) cx,cy=x,y end
function dxDrawPrimitive(kind,_,first) assert(kind=="trianglefan"); tip=first end
function getCameraMatrix() return 0,0,1,0,1,1 end
function getElementMatrix(car) return {{},car} end
v.drawHeading()
assert(not tip)
radar,matchAspect=true,true
v.drawHeading()
assert(math.abs(cx-87*3440/640)<0.001 and math.abs(cy-(1440-66*3440*0.75/448))<0.001)
assert(tip[1]==cx and tip[2]<cy)
v.drawHeading({1,0})
assert(tip[1]>cx and math.abs(tip[2]-cy)<0.001)
function getCameraMatrix() return 0,0,1,1,0,1 end
v.drawHeading({1,0})
assert(tip[1]==cx and tip[2]<cy)
v.drawHeading({0,1})
assert(tip[1]<cx)
local oldX,oldY=cx,cy
dxCreateShader=dxCreateScreenSource
assert(v.compactHud(true))
renderFrame()
v.drawHeading({-1,0})
assert(cx<oldX and cy>oldY and tip[2]>cy)

-- A door fade affects the entire GTA HUD pass, including the radar. Run
-- the real doorway callbacks without replacing Compact HUD's render hook.
local door,fade={},{}
function addEvent() end
function setTimer() end
function addEventHandler(event,_,fn) door[event]=fn end
function getGameSpeed() return 1 end
function fadeCamera(on,seconds) fade={on,seconds} end
dofile("client/enex.lua")
local before=renderFrame()
local previousWrites=writes
local function fadingFrame(dt)
    local previous=captures
    door.onClientPreRender(dt)
    assert(renderFrame()=="" and captures==previous)
    tip=nil
    v.drawHeading()
    assert(not tip and v.compactHud() and writes==previousWrites and resources==3)
end
for i=1,2 do -- enter and leave, including a delayed server response
    door["dyom:doorFade"](false,450)
    assert(fade[1]==false and fade[2]==0.45)
    for j=1,15 do fadingFrame(50) end
    door["dyom:doorFade"](true,450)
    assert(fade[1] and fade[2]==0.45)
    fadingFrame(800) -- one slow streaming frame cannot consume the whole fade
    for j=1,8 do fadingFrame(50) end
    door.onClientPreRender(16)
    assert(renderFrame()==before)
    v.drawHeading()
    assert(tip)
end
-- A mission ending at black restores the camera and ignores the late reply.
door["dyom:doorFade"](false,450)
door["dyom:ended"]()
door["dyom:doorFade"](true,450)
assert(fade[1] and fade[2]==0 and renderFrame()==before)
v.compactHud(false)
print("Camera, local preferences and compact HUD lifecycle passed.")
