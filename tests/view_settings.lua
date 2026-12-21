-- MTA chooses the first supported technique. The SM3 path has twice
-- turned all three captured HUD regions into solid blocks on live clients.
do
    local file=assert(io.open("client/ui/compact_hud.fx","r"))
    local shader=file:read("*a"):gsub("//[^\n]*","")
    file:close()
    local _,passes=shader:gsub("PixelShader%s*=","")
    assert(passes==1 and shader:find("PixelShader%s*=%s*compile%s+ps_2_0%s+compact%s*%("),
        "Keep the single SM2 compositor until an alternative has been verified in MTA")
end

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
local function shader(path)
    local obj=dxCreateScreenSource()
    obj.path=path
    return obj
end
dxCreateShader=shader
function dxCreateTexture(path) resources=resources+1; return path end
function svgCreate(w,h,path) return dxCreateTexture(path) end
function destroyElement() resources=resources-1 end
function dxSetShaderValue(_,key,...) values[key]={...}; return true end
local captures,aiming,weapon = 0,false,34
function getPedControlState(_,control) return control=="aim_weapon" and aiming end
function getPedWeapon() return weapon end
function dxUpdateScreenSource() captures=captures+1; return true end
local frame = {}
local icons,digits=0,""
local rings,scopes,rifles=0,0,0
local scoped=false
function getTime() return 12,13 end
function dxDrawImageSection(x,y,w,h,u,_,_,_,tex)
    assert(tex=="client/ui/hud-clock.png" and x+w<3440 and y>0)
    digits=(u==560 and ":" or tostring(u/56))..digits
end
function dxDrawImage(x,y,w,h,tex)
    if tex=="client/ui/hud-sniper.svg" then rifles=rifles+1; return true end
    if tex.path=="client/ui/hud_scope.fx" then
        if w==1 then
        assert(x==0 and y==0 and h==1 and color[1]==255 and v.compactDoorFade)
        return true
    end
    assert(x==0 and y==0 and w==3440 and h==1440)
        scopes=scopes+1
        return true
    end
    if tex.path=="client/ui/hud_disc.fx" then
        assert(w==h and math.abs(x-w*36/102)<0.001 and math.abs(1440-y-h*108/84)<0.001)
        assert(values.quadrant[1]=="client/ui/hud-disc.png")
        rings=rings+1
        return true
    end
    if tex=="client/ui/hud-fist.png" then icons=icons+1; return end
    assert(values.corner[1]~=1 or values.corner[2]~=1,"do not split area names")
    assert(x%1==0 and y%1==0 and w%1==0 and h%1==0)
    draws=draws+1
    if values.corner[2]==1 then
        local stretch = matchAspect and (3440/1440)*0.75 or 1
        local sx,sy=3440*values.hudScale[1]/640,1440*values.hudScale[2]*stretch/448
        assert(x==0 and y+h==1440 and math.abs(102*sx-84*sy)<1e-6)
        assert(36*sx<1440*0.07 and 36*sx>1440*0.05)
        assert(values.pivotOffset[1]==0 and values.pivotOffset[2]==0)
    else
        assert(math.abs(values.hudScale[1]*3440/1440*0.75-0.94)<1e-6)
    end
    frame[#frame+1]=table.concat({x,y,w,h,unpack(values.hudScale)},",")
    return true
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
local channel,radio=1,nil
function getRadioChannel() return channel end
function getRadioChannelName(id) return ({[0]="Radio off","Playback FM","Master Sounds 98.3"})[id] end
function dxDrawText(text,left,top,x,y,color,scale,font,ax,ay)
    if font=="bankgothic" then
        if color[1]>0 then
            assert((left+x)/2==1720 and ax=="center" and ay=="top" and top>0)
            assert(dxGetTextWidth(text,scale,font)<=3440*0.4)
            radio=text
        end
        return
    end
    assert(text=="MANANA" and x<3440 and y<1440*0.70 and 500*scale<=3440*0.36)
    if color[4]>0 then labels=labels+1 end
end
local components={clock=true,weapon=true,crosshair=true,radar=true}
function isPlayerHudComponentVisible(key)
    if key=="vehicle_name" then return visible end
    return components[key]
end
function setPlayerHudComponentVisible(key,on)
    if key=="vehicle_name" then visible=on else components[key]=on end
    return true
end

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
assert(v.compactHud(true) and resources==9)
v.stop()
assert(resources==0 and not next(handlers) and camera.player==70)
v=start()
assert(v.fov()==120 and camera.vehicle==120 and v.compactHud() and writes==2)
DyomHome={inMenu=function() return true end}
handlers.onClientHUDRender()
handlers.onClientRender()
assert(captures==0 and draws==0 and components.clock and components.weapon)
DyomHome=nil
weapon=0
handlers.onClientHUDRender()
assert(not components.clock and not components.weapon)
handlers.onClientRender()
assert(components.clock and components.weapon and digits=="12:13" and icons==1)
digits=""
assert(draws==3 and #values.hudScale==2)
assert(values.screenSize[1]==3440 and values.screenSize[2]==1440)
assert(values.screenSize[3]==1/3440 and values.screenSize[4]==1/1440)
aiming=true
for _,id in ipairs({34,35,36,43}) do
    weapon=id
    handlers.onClientHUDRender()
    handlers.onClientRender()
    assert(captures==2 and draws==3 and v.compactHud() and writes==2)
end
assert(digits=="" and icons==1)
components.clock=false
weapon=34
aiming=false
handlers.onClientHUDRender()
handlers.onClientRender()
assert(captures==4 and draws==6 and digits=="" and icons==1 and not components.clock)
components.clock=true
weapon=24
aiming=true
handlers.onClientHUDRender()
handlers.onClientRender()
assert(captures==6 and draws==9)
function isPlayerMapVisible() return true end
handlers.onClientHUDRender()
handlers.onClientRender()
assert(captures==6 and draws==9)
function isPlayerMapVisible() return false end
-- Opening, typing in and closing chat must preserve all three transforms.
local function renderFrame()
    frame={}
    handlers.onClientHUDRender()
    handlers.onClientRender()
    return table.concat(frame,"|")
end
for _,match in ipairs({true,false}) do
    matchAspect=match
    handlers.onClientRestore()
    local width,height,radius=unpack(values.lens)
    local halfWidth=match and height*210/480 or width*210/640
    assert(radius+6<math.min(halfWidth,height*210/448))
    assert(radius>height*0.42)
    local normal=renderFrame()
    assert(#frame==3)
    chat=true
    assert(renderFrame()==normal and renderFrame()==normal)
    chat=false
    assert(renderFrame()==normal)
    otherWindow=true
    assert(renderFrame()=="" and visible)
    otherWindow=false
end
assert(v.compactHud() and writes==2)
assert(rifles==1 and rings==draws/3)
function isPlayerCrosshairVisible() return scoped end
weapon=34
renderFrame()
assert(#frame==3 and scopes==0 and rifles==2)
scoped=true
handlers.onClientHUDRender()
assert(not components.crosshair and not components.weapon)
handlers.onClientRender()
assert(components.crosshair and components.weapon and scopes==1 and rifles==3)
scoped,aiming=false,false
local beforeRings=rings
components.radar,components.weapon=false,false
renderFrame()
assert(rings==beforeRings and rifles==3 and not components.weapon)
components.radar,components.weapon=true,true
for id=0,46 do
    weapon=id
    handlers.onClientHUDRender()
    assert(components.weapon==(id~=0 and id~=34))
    handlers.onClientRender()
    assert(components.weapon)
end
assert(rifles==4 and icons==2)
-- Legacy capture with ammo and health present but both status sprites hidden.
components.health,components.ammo=true,true
components.clock,components.weapon=false,false
digits=""
for id=0,46 do
    weapon=id
    scoped=id==34
    handlers.onClientHUDRender()
    assert(components.weapon==(id~=0 and id~=34))
    handlers.onClientRender()
    assert(not components.weapon and not components.clock)
end
assert(digits==string.rep("12:13",47) and rifles==5 and icons==3 and scopes==2)
components.health,components.ammo=false,false
digits=""
weapon=34
renderFrame()
assert(rifles==5 and digits=="")
components.clock,components.weapon=true,true
weapon=0
handlers.onClientHUDRender()
assert(not components.weapon and not components.clock)
v.beforeHudSnapshot()
assert(components.weapon and components.clock and visible)
handlers.onClientRender()
weapon=24
vehicle={}
components.radio=true
handlers.onClientHUDRender()
assert(not visible and not components.radio)
handlers.onClientRender()
assert(visible and components.radio and radio=="PLAYBACK FM")
now=400
handlers.onClientHUDRender()
handlers.onClientRender()
assert(labels==2 and visible)
now=4100
radio=nil
handlers.onClientHUDRender()
handlers.onClientRender()
assert(labels==2 and visible and not radio)
channel=2
renderFrame()
assert(radio=="MASTER SOUNDS 98.3")
channel=0
renderFrame()
assert(radio=="RADIO OFF")
components.radio,radio=false,nil
renderFrame()
assert(not radio and not components.radio)
components.radio=true
weapon=0
handlers.onClientHUDRender()
assert(not components.weapon and not components.clock)
v.compactHud(false)
assert(visible and components.clock and components.weapon and components.radio)
assert(resources==0 and not next(handlers) and prefs.compactHud=="false")
function dxCreateShader() return false end
assert(not v.compactHud(true) and warnings==1 and resources==0 and prefs.compactHud=="false")
v.stop()
dxCreateShader=shader
assert(v.compactHud(true))
-- A door fade affects the entire GTA HUD pass, including the radar. Run
-- the real doorway callbacks without replacing Compact HUD's render hook.
local door,fade={},{}
function addEvent() end
function setTimer() end
local hudHandler=addEventHandler
function addEventHandler(event,_,fn) door[event]=fn end
function getGameSpeed() return 1 end
function fadeCamera(on,seconds) fade={on,seconds} end
dofile("client/enex.lua")
addEventHandler=hudHandler
local before=renderFrame()
local previousWrites=writes
local opacity,gain
DyomAudio={setDoorGain=function(value) gain=value end}
function dxDrawRectangle(x,y,w,h,color)
    if w==1 then
        assert(x==0 and y==0 and h==1 and color[1]==255 and v.compactDoorFade)
        return true
    end
    assert(x==0 and y==0 and w==3440 and h==1440 and #frame==3)
    assert(color[1]==0 and color[2]==0 and color[3]==0)
    opacity=color[4]
end
local function fadingFrame(dt)
    local previous=captures
    door.onClientPreRender(dt)
    assert(renderFrame()==before and captures==previous+2)
    assert(v.compactHud() and writes==previousWrites and resources==9)
    opacity=nil
    door.onClientRender()
    assert(values.measureFade[1]==(opacity and 1 or 0))
    assert(math.floor(255*(1-gain)+0.5)==(opacity or 0))
    return opacity
end
for i=1,2 do -- enter and leave, including a delayed server response
    door["dyom:doorFade"](false,450)
    assert(fade[1]==false and fade[2]==0.45)
    for j=1,9 do assert(fadingFrame(50)==math.floor(255*j/9+0.5)) end
    assert(fadingFrame(300)==255)
    door["dyom:doorFade"](true,450)
    assert(fade[1] and fade[2]==0.45 and gain==0)
    assert(fadingFrame(800)==255) -- streaming stall at the destination
    for j=1,8 do assert(fadingFrame(50)==math.floor(255*(9-j)/9+0.5)) end
    assert(fadingFrame(50)==nil)
end
door["dyom:doorFade"](false,450)
assert(fadingFrame(450)==255)
door["dyom:ended"]()
door["dyom:doorFade"](true,450)
assert(fadingFrame(50)==nil and fade[1] and fade[2]==0 and gain==1)
door["dyom:doorFade"](false,450)
assert(fadingFrame(225)==128)
door.onClientResourceStop()
assert(gain==1 and not v.compactDoorFade and fade[1] and fade[2]==0)
v.compactHud(false)
opacity=nil
-- Standard HUD uses the same gain curve and no DX overlay.
for i=1,2 do
    door["dyom:doorFade"](false,450)
    assert(fade[1]==false and fade[2]==0.45 and v.doorFading)
    for j=1,9 do
        door.onClientPreRender(50)
        assert(gain==1-j/9)
        door.onClientRender()
        assert(not opacity)
    end
    door.onClientPreRender(300)
    assert(gain==0)
    door["dyom:doorFade"](true,450)
    assert(fade[1] and fade[2]==0.45)
    door.onClientPreRender(800)
    assert(gain==0)
    for j=1,9 do
        door.onClientPreRender(50)
        assert(gain==j/9)
    end
    assert(not v.doorFading)
end
door["dyom:doorFade"](false,450)
door.onClientPreRender(225)
assert(gain==0.5)
door["dyom:ended"]()
door["dyom:doorFade"](true,450)
assert(fade[1] and fade[2]==0 and gain==1)
-- A failed HD texture allocation must leave native sprites enabled.
function dxCreateTexture() return false end
assert(v.compactHud(true) and resources==4)
components.health,components.ammo=true,true
components.clock,components.weapon=false,false
handlers.onClientHUDRender()
assert(components.clock and components.weapon)
handlers.onClientRender()
assert(not components.clock and not components.weapon)
components.clock,components.weapon=true,true
handlers.onClientHUDRender()
assert(components.clock and components.weapon)
handlers.onClientRender()
v.compactHud(false)
assert(resources==0)
assert(not v.showMissionTime and v.setMissionTime(true))
v.stop()
v=start()
assert(v.showMissionTime and v.setMissionTime(false))
v.stop()
assert(not start().showMissionTime)
print("Camera, local preferences and compact HUD lifecycle passed.")
