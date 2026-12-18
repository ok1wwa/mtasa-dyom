-- Exercise the real render and input handlers with deterministic MTA frames.
localPlayer,root,resourceRoot = {},{},{}
local handlers,enabled,headless = {},true,false
local model,bones,position = 7,{}, {1,2,3}
local controls,weapon = {},0
local target,matrix = localPlayer,{1,-2,4,1,2,4}
local restores,frames = 0,0
local dead,frozen,down,cursor,busy,wall = false,false,false,false,false,nil

function addEventHandler(name,_,fn) handlers[name]=fn end
function guiGetScreenSize() return 1600,900 end
function getCameraTarget() return target end
function getCameraMatrix() return unpack(matrix) end
function setCameraMatrix(...)
    frames,target,matrix = frames+1,false,{...}
    return true
end
function setCameraTarget(p)
    assert(p==localPlayer)
    restores,target = restores+1,p
    return true
end
function getElementPosition() return unpack(position) end
function getElementModel() return model end
function getPedBonePosition(p,bone)
    assert(p==localPlayer)
    if bones[bone] then return unpack(bones[bone]) end
    return false
end
function isPedHeadless() return headless end
function setPedHeadless(p,b) assert(p==localPlayer); headless=b; return true end
function isPedDead() return dead end
function isElementFrozen() return frozen end
function isElementAttached() return false end
function getElementData(_,key) assert(key=="dyom:incapacitated"); return down end
function isCursorShowing() return cursor end
function isMTAWindowActive() return false end
function isPlayerMapVisible() return false end
local trunk,route,walk,command
function dyomTrunkCameraBusy() return trunk end
function dyomPlayerRouteActive() return route end
function dyomLegacyWalkActive() return walk end
function isPedWearingJetpack() return false end
function getPedAnimation() return false end
function addCommandHandler(name,fn) assert(name=="fpp"); command=fn end
function outputChatBox() end
function dyomCameraBusy() return busy end
function dyomVehicleWorkshopOpen() return false end
function isPedInVehicle() return false end
function getPedOccupiedVehicle() return false end
function getPedWeapon() return weapon end
function getPedControlState(_,key) return controls[key] end
function processLineOfSight(x,y,z,tx,ty,tz,_,_,_,_,_,_,_,_,ignored)
    assert(ignored==localPlayer)
    if wall and y<wall and ty>=wall then return true,x,wall,z end
    return false
end
DyomView = {firstPerson=function(on) if on~=nil then enabled=on end; return enabled end,fov=function() return 96 end}
dofile("client/first_person.lua")
local render,mouse = handlers.onClientPreRender,handlers.onClientCursorMove
local function near(a,b) assert(math.abs(a-b)<0.0001,a.." ~= "..b) end
local function skin(id,height,size)
    model = id
    bones[8],bones[4] = {1,2,3+height},{1,2,3+height-size}
end

render(16)
assert(frames==0 and not headless)
handlers["dyom:started"]()
render(16)
assert(frames==0) -- waiting for a skeleton
skin(7,0.65,0.20)
render(16)
assert(frames==1 and headless and matrix[8]==96)
near(matrix[2],2.17)
near(matrix[3],3.694)
-- Live custom skin change and crouching. No stale calibration from skin 7.
skin(20007,0.92,0.25)
render(16)
near(matrix[3],3.975)
near(matrix[2],2.2125)
skin(20007,0.30,0.25)
render(16)
assert(matrix[3]<3.975 and matrix[3]>3.355)
render(500)
near(matrix[3],3.355)
wall=2.18
render(16)
near(matrix[2],2.08)
wall=2.02
render(16)
assert(target==localPlayer and not headless)
wall=nil
render(16)
mouse(nil,nil,1350,450) -- discard first delta
render(16)
near(matrix[1],1)
for i=1,2 do mouse(nil,nil,800+math.pi/4/0.0018,450) end
render(33)
near(matrix[4]-matrix[1],10)
mouse(nil,nil,800,-1000)
render(16)
near(matrix[6]-matrix[3],10*math.sin(math.rad(80)))
position={100,250,3}
render(16)
assert(target==localPlayer and not headless) -- stale skeleton after teleport
position={1,2,3}
headless=true
render(16)
enabled=false
render(16)
assert(target==localPlayer and headless) -- preserve a pre-existing headless skin
headless,enabled=false,true
render(16)
handlers["dyom:ended"]()
assert(not headless and target==localPlayer)
-- Missions and rejoin, cutscene chains, trunk close, scripted walks.
handlers["dyom:started"]()
render(16)
busy=true
render(16)
assert(not headless and target==localPlayer)
local before=frames
for i=1,2 do render(16) end
busy,trunk=false,true
render(16)
trunk,walk=false,true
render(16)
walk,route=false,true
render(16)
route,dyomGunnerActive=false,true
render(16)
assert(frames==before)
dyomGunnerActive=false
render(16)
assert(headless)
-- A server spectate target and an unrelated script's matrix win immediately.
local partner={}
local previous=restores
target,down=partner,true
render(16)
assert(not headless and restores==previous and target==partner)
down=false
render(16)
assert(target==partner)
target=localPlayer
render(16)
assert(headless)
matrix[1]=matrix[1]+1
render(16)
assert(not headless and not target and previous==restores)
target=localPlayer
render(16)
cursor=true
render(16)
command()
cursor=false
render(16)
assert(not enabled and not headless and target==localPlayer)
command()
render(16)
assert(headless)
handlers["dyom:banner"]()
handlers["dyom:ended"]()
render(16)
assert(target==localPlayer and not headless)
handlers["dyom:started"]()
render(16)
assert(headless)
handlers.onClientResourceStop()
assert(not headless and target==localPlayer)
print("First-person camera passed.")
