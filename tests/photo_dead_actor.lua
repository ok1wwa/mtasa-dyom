-- Lua 5.1. Exercise both sides of the camera event without MTA.
dofile("modules/options.lua")
local D = DyomOptions
local o = {type="photoDeadActor"}
assert(D.apply(D.inspector(o.type),{},o))
assert(D.refsActor(o) and o.target==1 and o.maximum==35 and o.markerColor=="default")
assert(not D.apply(D.objective(o.type),{maximum=101},{}))
local row = {name="Actor",spawn=0,hide=0,vehicle=0,survive=0}
local m = {objectives={{type="wait"},o},peds={row},vehicles={},pickups={}}
assert(D.checkMission(m))
row.hide=1
assert(not D.checkMission(m))
row.hide,row.survive=2,2
assert(not D.checkMission(m))
row.survive=1
assert(D.checkMission(m))
row.mustSurvive=true
assert(not D.checkMission(m))
row.mustSurvive=false

local events = {}
local actor,other,car = {kind="ped"},{kind="ped",dead=true},{kind="vehicle"}
local s = {m=m,idx=2,peds={actor,other},vehs={car},dim=7}
local hit,screenX,range,camera = actor,640,12,43
resourceRoot,localPlayer = {},{}
source,client = resourceRoot,localPlayer
function addEvent() end
function addEventHandler(name,el,fn) events[name]=fn end
function isElement(e) return type(e)=="table" end
function getElementType(e) return e.kind end
function isPedDead(e) return e.dead end
function isElementStreamedIn() return true end
function getElementDimension(e) return e.dim or 7 end
function getElementInterior(e) return e.int or 0 end
function getPedWeapon() return camera end
function activeMember(session,p) return session==s and p==client end
function busy() return s end
function distanceTo() return range end
function guiGetScreenSize() return 1280,720 end
function outputChatBox() end
function getCameraMatrix() return 0,0,1 end
function getWorldFromScreenPosition() return 10,0,0 end
function getScreenFromWorldPosition() return screenX,360 end
function getPedBonePosition() return 3,0,0 end
function getElementPosition() return 0,0,0 end
function getDistanceBetweenPoints3D() return range end
function processLineOfSight() return hit~=nil,0,0,0,hit end
function triggerServerEvent(name,root,...) events[name](...) end
dofile("tests/support/session.lua")
local src=assert(io.open("server/server.lua")):read("*a")
assert(loadstring(assert(src:match('(addEvent%("dyom:photographed".-)addEvent%("dyom:pedMovement"'))))()
dofile("client/mission_effects.lua")
local submit,shoot=events["dyom:photographed"],events.onClientPlayerWeaponFire
events["dyom:photoTarget"](actor,2,35)
shoot(43)
submit(actor,2)
assert(not s.photoTaken)
actor.dead=true
submit(other,2)
submit(actor,1)
actor.int=1
submit(actor,2)
actor.int=nil
camera=0
submit(actor,2)
camera,range=43,36
submit(actor,2)
shoot(43)
assert(not s.photoTaken)
range,hit=35,other
shoot(43)
assert(not s.photoTaken)
hit,screenX=nil,100
shoot(43)
assert(not s.photoTaken)
screenX=640
shoot(43)
assert(s.photoTaken==2)
s.photoTaken,hit=nil,actor
events["dyom:objective"]()
shoot(43)
assert(not s.photoTaken)
o.type,hit="photo",car
events["dyom:photoTarget"](car,2,35)
shoot(43)
assert(s.photoTaken==2)
print("Dead actor and vehicle camera objectives passed.")
