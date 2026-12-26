-- Lua 5.1. Exercise legacy dispatch and client frame order without MTA.
local function noop() end
local function no() return false end
root,resourceRoot,localPlayer = {},{},{}
addEvent,addCommandHandler,setTimer,bindKey = noop,noop,noop,noop
isPedInVehicle,isPedDead,isPedDucked,isPlayerHudComponentVisible = no,no,no,no
setPlayerHudComponentVisible,toggleAllControls,setPedRotation,setCameraTarget = noop,noop,noop,noop
function getElementPosition() return 0,0,0 end
getElementRotation=getElementPosition
function guiGetScreenSize() return 1280,720 end
function getTickCount() return 100 end
function getDistanceBetweenPoints2D() return 10 end
local events,frames={},{}
function addEventHandler(name,_,fn)
    if name=="onClientPreRender" then frames[#frames+1]=fn end
    if name=="dyom:ended" and events[name] then
        local previous=events[name]
        events[name]=function() previous(); fn() end
    else events[name]=fn end
end
local sent,delay,forward,camera
function triggerClientEvent(_,name) sent=name end
function setPedControlState(_,key,state) if key=="forwards" then forward=state end end
function setCameraMatrix() camera=true end
DyomCore={after=function(_,ms) delay=ms end}
DyomAudio={stop=noop}
dofile("modules/options.lua")
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_legacy.lua")
local walk={type="legacyWalk",path="10,0,0",gait=1}
local s={m={objectives={walk,{type="cutscene"}}},idx=1}
for gait,speed in ipairs({"walk","run","sprint","crouch"}) do
    walk.gait=gait
    DyomLegacy.objective.legacyWalk(s,walk,localPlayer)
    assert(not sent and delay==50 and s.cinematicRoute.speed==speed and not s.legacyWalkId)
end
local route=s.cinematicRoute
s.m.objectives[2]={type="wait"}
s.cinematicRoute=nil
DyomLegacy.objective.legacyWalk(s,walk,localPlayer)
assert(sent=="dyom:legacyWalk" and delay>1000 and not s.cinematicRoute)

dofile("client/player_route.lua")
local stopRoute=events["dyom:objective"]
dofile("client/cutscene.lua")
local shot={objective=2,mode="static",seconds=3,cx=0,cy=0,cz=2,lx=1,ly=0,lz=0}
events["dyom:cutscene"](shot,nil,localPlayer)
route.cutscene=2
events["dyom:playerRoute"](route)
frames[1](16)
assert(not forward and not camera)
frames[2](16)
assert(camera and dyomShotReady(2) and not dyomShotReady(3))
frames[1](16)
assert(forward)
stopRoute()
events["dyom:objective"]()
assert(not forward and not dyomShotReady(2))
route.cutscene=nil
events["dyom:playerRoute"](route)
frames[1](16)
assert(forward)
print("Filmed walks wait for the matching camera frame. Standalone walks still start immediately.")

local target
function getCameraTarget() return target end
function setCameraTarget(player) target=player end
events["dyom:ended"]()
assert(target==localPlayer)
local other={}
target=other
events["dyom:ended"]()
assert(target==other)

-- The player runs around the bodywork to a passenger door on the far side.
dofile("vehicles/vehicle_doors.lua")
local car,points={},{{0,0,0}}
function getElementPosition() return -2,0,0 end
function getElementMatrix() return {{1,0,0},{0,1,0},{0,0,1},{0,0,0}} end
function getVehicleType() return "Automobile" end
function getElementBoundingBox() return -1,-2,0,1,2,1 end
function isElement(v) return v==car end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
events["dyom:playerRoute"]({points=points,boardCar=car,seat=1,speed="run"})
frames[1](16)
assert(forward and points[1][1]<0 and math.abs(points[1][2])>2)
function isPedInVehicle() return true end
frames[1](16)
assert(not forward)
