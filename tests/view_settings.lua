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
function dxGetStatus() return {SettingAspectRatio="auto",SettingHUDMatchAspectRatio=true} end
function dxCreateScreenSource() resources=resources+1; return {} end
dxCreateShader=dxCreateScreenSource
function destroyElement() resources=resources-1 end
function dxSetShaderValue(_,key,...) values[key]={...}; return true end
function dxUpdateScreenSource() return true end
function dxDrawImage() draws=draws+1 end
function addEventHandler(event,_,fn) handlers[event]=fn end
function removeEventHandler(event,_,fn) assert(handlers[event]==fn); handlers[event]=nil end
function isMTAWindowActive() return false end
function isPlayerMapVisible() return false end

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
function isPlayerMapVisible() return true end
handlers.onClientHUDRender()
handlers.onClientRender()
assert(draws==4)
v.compactHud(false)
assert(resources==0 and not next(handlers) and prefs.compactHud=="false")
function dxCreateShader() return false end
assert(not v.compactHud(true) and warnings==1 and resources==0 and prefs.compactHud=="false")
v.stop()
print("Camera, local preferences and compact HUD lifecycle passed.")
