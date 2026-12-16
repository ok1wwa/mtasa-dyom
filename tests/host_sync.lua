-- Lua 5.1. Host authority, independent targets, visibility and delayed boarding.
local now,timers,events=10000,{},{}
local host,guest={x=35},{x=1}
local enemy={x=0,kind="ped",["dyom:group"]="enemy"}
local cop={x=0,kind="ped",["dyom:police"]={}}
local friend={x=0,kind="ped",["dyom:group"]="friend"}
local mission={player=host,members={guest},dim=5}
root,resourceRoot={},{}
DyomCore={running={[host]=mission}}
DyomOptions={enemy=function(g) return g=="enemy" end}
function getTickCount() return now end
function addEvent() end
function addEventHandler(name,_,fn) events[name]=fn end
function setTimer(fn,ms) timers[ms]=fn end
function isElement(e) return type(e)=="table" end
function getElementsByType() return {enemy,cop,friend} end
function getElementType(e) return e.kind or "player" end
function getElementDimension() return 5 end
function getElementInterior(e) return e.int or 0 end
function getElementAlpha() return 255 end
function getElementPosition(e) return e.x,0,0 end
function getDistanceBetweenPoints3D(x,_,_,a) return math.abs(x-a) end
function getElementData(e,k) return e[k] or false end
function setElementData(e,k,v) e[k]=v end
function removeElementData(e,k) e[k]=nil end
function getElementSyncer(e) return e.owner end
function setElementSyncer(e,p,persistent) assert(persistent); e.owner=p end
function isPedDead() return false end
isPedInVehicle,isElementAttached=isPedDead,isPedDead
function isElementFrozen(e) return e.frozen end
function setElementFrozen(e,v) e.frozen=v end
function setPedAnimation() return true end
function getVehicleType() return "Automobile" end
function getElementRotation() return 0,0,0 end
function setElementRotation() end
function getVehicleDoorState() return 0 end
function getVehicleDoorOpenRatio() return 0 end
function setVehicleDoorOpenRatio(car,door,ratio) car[door]=ratio end
dofile("tests/support/session.lua")
dofile("server/server_ped_sync.lua")
DyomPedSync.initial(enemy,mission)
assert(enemy.owner==host)
DyomPedSync.addThreat(enemy,guest,100)
DyomPedSync.addThreat(cop,guest,100)
enemy.owner=guest
timers[500]()
assert(enemy.owner==host and cop.owner==host and friend.owner==host)
assert(enemy["dyom:target"]==guest and cop["dyom:target"]==host)
host["dyom:incapacitated"]=true
timers[500]()
assert(cop["dyom:target"]==guest and cop.owner==host)
host["dyom:incapacitated"]=nil
host.x=160
timers[500]()
assert(enemy.frozen and enemy.owner==host)
host.x=40
timers[500]()
assert(not enemy.frozen and cop["dyom:target"]==host)
local car={}
assert(not DyomPedSync.readyToBoard(friend,car,1))
assert(car[3]>0 and friend["dyom:anim"].a=="CAR_getin_RHS")
now=now+650
timers[650]()
assert(car[3]==0 and not DyomPedSync.readyToBoard(friend,car,1))
now=now+250
timers[900]()
assert(DyomPedSync.readyToBoard(friend,car,1) and not friend["dyom:anim"])
assert(not DyomPedSync.readyToBoard(friend,car,0))
setPedAnimation(friend,"ped","wave")
timers[900]()
assert(friend["dyom:anim"].a=="wave")
print("Host ownership, guest threat, police priority, wake and car boarding passed.")
