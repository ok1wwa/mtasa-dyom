-- Free camera, mission serialization, preview, network playback and guide geometry without MTA.
dofile("options.lua")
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
function bindKey(name,_,fn) keys[name]=fn end
function guiGetScreenSize() return 1600,900 end
function getCameraMatrix() return 0,0,2,0,20,2 end
function setCameraMatrix(...) matrix={...} end
function getElementInterior() return 0 end
function getKeyState(key) return key=="d" end
dofile("client/cutscene.lua")
local render=events.onClientPreRender
local shot={type="cutscene",mode="linear",seconds=4,fov=70,endFov=40,smooth=false}
local done
local function finish(ok) done=ok end
dyomCaptureCamera(shot,2,finish)
render(0)
keys.enter()
events.onClientKey("mouse_wheel_up",true)
render(1000)
keys.enter()
render(1000)
keys.enter()
assert(done and shot.cx==0 and shot.ex==24 and shot.fov==70 and shot.endFov==40)
local points = D.cameraPoints(shot.cameraPath)
assert(#points==1 and points[1][1]==12 and points[1][7]==65)
local path = shot.cameraPath
dyomCaptureCamera(shot,3,finish)
render(1000)
keys.enter()
render(1000)
keys.backspace()
assert(done==false and shot.cameraPath==path and shot.cx==0 and shot.ex==24 and not dyomCameraBusy())

local longest={mode="linear",fov=70}
dyomCaptureCamera(longest,8,finish)
for i=1,9 do render(1000); keys.enter() end
assert(done and #D.cameraPoints(longest.cameraPath)==7 and longest.ex==108)
assert(longest.endFov==0 and D.cameraEndFov(longest)==70)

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
clean.smooth=true
assert(dyomStartCutscene(clean,nil,{preview=true}))
check(5000,1.875,69.21875)
dyomStopCutscene()
clean.cameraPath,clean.endFov=nil,nil
assert(dyomStartCutscene(clean,nil,{preview=true}))
check(7000,12,70)
dyomStopCutscene()

local lines={}
tocolor=noop
function dxDrawLine3D(...) lines[#lines+1]={...} end
dyomDrawCameraCone(1,2,3,1,22,3,90)
assert(#lines==9 and lines[1][5]==6)
assert(math.abs(lines[2][1]+3)<0.001 and math.abs(lines[2][6]-0.75)<0.001)
dyomDrawCameraCone(0,0,0,0,0,10,60)
assert(#lines==18 and lines[10][6]==4)
print("Camera paths, FOV, cancellation, legacy shots and view cone passed.")
