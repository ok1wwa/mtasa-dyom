-- Free camera, mission serialization, preview, network playback and guide geometry without MTA.
dofile("modules/options.lua")
local D = DyomOptions
local function noop() end
local function no() return false end
root,resourceRoot,localPlayer = {},{},{}
addEvent,cancelEvent,setCameraTarget,setElementFrozen = noop,noop,noop,noop
isPlayerHudComponentVisible,isElementFrozen,isCursorShowing,isMTAWindowActive = no,no,no,no
setPlayerHudComponentVisible,toggleAllControls = noop,noop
DyomAudio = {stop=noop}
local events,keys,now,matrix = {},{},0
function getTickCount() return now end
function addEventHandler(name,_,fn) events[name]=fn end
function bindKey(name,state,fn) keys[state=="up" and name.."Up" or name]=fn end
function guiGetScreenSize() return 1600,900 end
function getCameraMatrix() return 0,0,2,0,20,2 end
function setCameraMatrix(...) matrix={...} end
function getElementInterior() return 0 end
function getKeyState(key) return key=="d" end
dofile("client/cutscene.lua")
DyomTrains={recording=function() return true end}
assert(dyomCameraBusy(),"Train recording must block other editor tools")
DyomTrains=nil
assert(not dyomCameraBusy())
local render=events.onClientPreRender
local cancelled,controls=false,true
function cancelEvent() cancelled=true end
function toggleAllControls(enabled) controls=enabled end
local function confirm(key)
    key=key or "enter"
    cancelled=false
    events.onClientKey(key,true)
    assert(cancelled and not controls and dyomFreeCamActive())
    events.onClientKey(key,false)
end
assert(not keys.enter and not keys.num_enter)
events.onClientKey("enter",true)
assert(not cancelled and controls)
local handled=0
dyomStartFreeCam("Attachment",nil,noop,70,{onKey=function(key)
    assert(key=="num_enter")
    handled=handled+1
    dyomFreeCamFinish(true)
    return true
end})
events.onClientKey("enter",false)
assert(handled==0)
confirm("num_enter")
assert(handled==1 and controls and not dyomFreeCamActive())
cancelled=false
events.onClientKey("enter",true)
assert(not cancelled)

local shot={type="cutscene",mode="linear",seconds=4,fov=70,endFov=40,smooth=false}
local done
local function finish(ok) done=ok end
dyomCaptureCamera(shot,2,finish)
render(0)
confirm()
events.onClientKey("mouse_wheel_up",true)
render(1000)
confirm()
render(1000)
confirm()
assert(done and shot.cx==0 and shot.ex==24 and shot.fov==70 and shot.endFov==40)
local points = D.cameraPoints(shot.cameraPath)
assert(#points==1 and points[1][1]==12 and points[1][7]==65)
local path = shot.cameraPath
dyomCaptureCamera(shot,3,finish)
render(1000)
confirm()
render(1000)
keys.backspace()
assert(done==false and shot.cameraPath==path and shot.cx==0 and shot.ex==24 and not dyomCameraBusy())

local longest={mode="linear",fov=70}
dyomCaptureCamera(longest,8,finish)
for i=1,9 do render(1000); confirm() end
assert(done and #D.cameraPoints(longest.cameraPath)==7 and longest.ex==108)
assert(longest.endFov==0 and D.cameraEndFov(longest)==70)

-- Release the cancel click before reopening. A new take must start immediately.
longest.cameraPoint=5
local original=longest.cameraPath
dyomCaptureCamera(longest,8,finish)
render(1000)
keys.mouse2()
assert(dyomCameraBusy())
keys.mouse2Up()
assert(not done and not dyomCameraBusy() and longest.cameraPath==original)
dyomCaptureCamera(longest,8,finish)
render(0)
assert(matrix[1]==60 and matrix[8]==70)
events.onClientKey("mouse_wheel_up",true)
render(500)
confirm()
assert(done and not dyomCameraBusy() and longest.cx==12 and longest.ex==108)
local edited=D.cameraPoints(longest.cameraPath)
for i,p in ipairs(D.cameraPoints(original)) do
    if i==4 then assert(edited[i][1]==66 and edited[i][7]==65)
    else assert(table.concat(edited[i],",")==table.concat(p,",")) end
end
local middle=longest.cameraPath
longest.cameraPoint=1
dyomCaptureCamera(longest,8,finish)
events.onClientKey("mouse_wheel_down",true)
render(250)
confirm()
assert(done and longest.cx==15 and longest.fov==75 and D.cameraEndFov(longest)==70)
longest.cameraPoint=9
dyomCaptureCamera(longest,8,finish)
render(250)
confirm()
assert(done and longest.ex==111 and longest.cx==15 and longest.cameraPath==middle)
dyomCaptureCamera(longest,2,finish)
assert(not done and not dyomCameraBusy())

local clean={}
assert(D.apply(D.objective("cutscene"),shot,clean))
assert(clean.cameraPath==path and clean.endFov==40 and clean.showCameraCone)
for _,bad in ipairs({"1,2,3","0,0,0,0,0,0,50,0","0,0,0,1,1,1,121,0",path..";",(path..";"):rep(7)..path,false}) do
    assert(not D.apply(D.objective("cutscene"),{cameraPath=bad},{}))
end
assert(not D.apply(D.objective("cutscene"),{endFov=12},{}))
assert(D.apply(D.objective("cutscene"),{endFov=0},{}))
local function check(time,x,fov)
    now=time
    render(16)
    assert(matrix[1]==x and matrix[4]==x and matrix[8]==fov)
end
events["dyom:cutscene"](clean,nil,localPlayer)
check(0,0,70)
check(1000,6,67.5)
check(2000,12,65)
check(3000,18,52.5)
check(4500,24,40)
dyomStopCutscene()
-- A late co-op join starts on the current frame of the original path.
clean.elapsed=2000
events["dyom:cutscene"](clean,nil,localPlayer)
check(4500,12,65)
dyomStopCutscene()
clean.elapsed=nil
clean.smooth=true
assert(dyomStartCutscene(clean,nil,{preview=true}))
check(5000,1.875,69.21875)
dyomStopCutscene()
clean.cameraPath,clean.endFov=nil,nil
assert(dyomStartCutscene(clean,nil,{preview=true}))
check(7000,12,70)
dyomStopCutscene()

local hint
tocolor=noop
DyomText={draw=function(text) hint=text end,clean=function(text) return text end}
DyomMissionAssets={translate=noop}
dxDrawRectangle=noop
assert(dyomStartCutscene(shot,nil,{preview=true}))
render(16)
events.onClientRender()
assert(hint:find("Points 1 to 2",1,true))
now=now+2000
render(16)
events.onClientRender()
assert(hint:find("Points 2 to 3",1,true))
dyomStopCutscene()

local returns=0
local function returnToForm() returns=returns+1 end
assert(dyomStartCutscene(clean,nil,{preview=true,onFinish=returnToForm}))
keys.backspace()
assert(returns==1 and not dyomCameraBusy())
assert(dyomStartCutscene(clean,nil,{preview=true,onFinish=returnToForm}))
now=now+4500
render(16)
assert(returns==2 and not dyomCameraBusy())

local lines={}
tocolor=noop
function dxDrawLine3D(...) lines[#lines+1]={...} end
dyomDrawCameraCone(1,2,3,1,22,3,90)
assert(#lines==9 and lines[1][5]==6)
assert(math.abs(lines[2][1]+3)<0.001 and math.abs(lines[2][6]-0.75)<0.001)
dyomDrawCameraCone(0,0,0,0,0,10,60)
assert(#lines==18 and lines[10][6]==4)
print("Camera paths, FOV, cancellation, legacy shots and view cone passed.")

-- Native camera fades also change GTA sound levels. A shot must only fade the picture.
function fadeCamera() error("Cutscene changed GTA audio") end
function tocolor(_,_,_,a) return a end
local opacity,timer,ready
function dxDrawRectangle(_,_,w,h,a)
    if w==1600 and h==900 then opacity=a end
end
local function checkFade(elapsed,expected)
    now=now+elapsed
    opacity=nil
    events.onClientRender()
    assert(opacity==expected,("fade expected %s, got %s"):format(tostring(expected),tostring(opacity)))
end
function setTimer(fn) timer=fn; return fn end
function isTimer(t) return t==timer end
function killTimer(t) assert(isTimer(t)); timer=nil end
function triggerServerEvent(name,_,id) if name=="dyom:cutsceneReady" then ready=id end end
local scene={mode="static",seconds=3,objective=7,fade=true}
now=now+1000
events["dyom:cutscene"](scene)
checkFade(0,255)
checkFade(300,127)
checkFade(300,nil)
-- The editor's fade setting belongs to each shot, even on an immediate cut.
events["dyom:objective"]()
events["dyom:cutscene"](scene)
checkFade(0,255)
checkFade(300,127)
scene.fade=false
events["dyom:cutscene"](scene)
checkFade(0,nil)
dyomStopCutscene()
scene.loadFirst=true
events["dyom:cutscene"](scene)
checkFade(3000,255)
timer()
assert(ready==7 and not timer)
checkFade(0,nil)
scene.fade=true
events["dyom:cutscene"](scene)
checkFade(3000,255)
timer()
checkFade(0,255)
checkFade(300,127)
checkFade(300,nil)
events["dyom:cutscene"](scene)
checkFade(0,255)
events["dyom:objective"]()
assert(not timer)
checkFade(0,nil)
now=now+1000
scene.loadFirst=false
events["dyom:cutscene"](scene)
checkFade(120,204)
events["dyom:banner"]()
checkFade(0,nil)
-- The preview clock starts when local audio becomes available.
local audioReady
function DyomAudio.open(options) audioReady=options.onReady; return {} end
scene.sound="audio:intro.ogg"
assert(dyomStartCutscene(scene,nil,{preview=true}))
checkFade(1000,255)
audioReady()
checkFade(0,255)
checkFade(300,127)
checkFade(300,nil)
dyomStopCutscene()
print("Cutscene fades, loading, consecutive shots and interruption preserve GTA audio.")

-- Separate live skeletons for actor and player, including editor previews.
dofile("client/view_settings.lua")
local actor={head=0.95,neck=0.71}
localPlayer.head,localPlayer.neck=0.65,0.50
function isElement(p) return p==actor or p==localPlayer end
function isElementStreamedIn(p) return not p.missing end
function getPedOccupiedVehicle() return false end
function getElementRotation() return 0,0,0 end
function getElementPosition() return 1,2,3 end
function getPedBonePosition(p,id)
    assert(id==8 or id==5)
    return 1,2,3+(id==8 and p.head or p.neck)
end
local shot={mode="actor first person",seconds=2}
local function pose(height,scale)
    local _,y,z=dyomCameraSubjectPose(shot,actor,localPlayer)
    assert(math.abs(y-2-0.22*scale)<0.0001 and math.abs(z-3-height-0.05*scale)<0.0001)
end
pose(0.95,0.24/0.18)
shot.mode="player first person"
pose(0.65,0.15/0.18)
localPlayer.missing=true
pose(0.70,1)
print("First-person shots respect individual actor and player skeletons.")
