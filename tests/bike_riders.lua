-- Run from the repository root. Enemies riding bikes can be shot: a bullet GTA ignored is sent to the server,
-- one GTA already counted is not sent twice, and the head is told apart from the body.
root,resourceRoot,localPlayer = {},{},{kind="player"}
local now = 1000
function getTickCount() return now end
local timers = {}
function setTimer(fn,ms) timers[#timers+1] = fn end
local handlers = {}
function addEventHandler(event,_,fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event],fn) end
function addEvent() end
function isElement(e) return type(e) == "table" end
function getElementType(e) return e.kind end
function getElementDimension() return 5 end
function getElementData(e,k) return e[k] == nil and false or e[k] end
function isPedDead(p) return p.dead end
function isElementSyncer() return false end
function getPedOccupiedVehicle(p) return p.vehicle end
function getVehicleType(v) return v.type end
function getVehicleController() return nil end
function getWeaponProperty() return 30 end
local bones = {[8]=1.6,[3]=1.1,[1]=0.8}
function getPedBonePosition(p,bone) return p.x,p.y,bones[bone] end
local sent = {}
function triggerServerEvent(name,_,ped,weapon,part,loss) sent[#sent+1] = {name=name,ped=ped,part=part,loss=loss} end
local peds = {}
function getElementsByType() return peds end
dofile("client/coop_combat.lua")

local bike = {kind="vehicle",type="Bike"}
local rider = {kind="ped",x=10,y=0,vehicle=bike,["dyom:group"]="enemy",["dyom:headshot"]="normal"}
local walker = {kind="ped",x=10,y=3,["dyom:group"]="enemy"}
peds = {walker,rider}
local function fire(z,toZ)
    for _,fn in ipairs(handlers.onClientPlayerWeaponFire) do fn(31,0,0,12,0,toZ or z,nil,0,0,z) end
end
local function flush() local list = timers; timers = {}; for _,fn in ipairs(list) do fn() end end

-- 1. a body shot GTA ignored reaches the server
fire(1.1); flush()
assert(#sent == 1 and sent[1].name == "dyom:coopPedHit" and sent[1].ped == rider and sent[1].part == 3 and sent[1].loss == 30,"body shot")
-- 2. head shot
fire(1.6); flush()
assert(#sent == 2 and sent[2].part == 9 and sent[2].loss == 45,"head shot")
-- 3. instant headshot actors die at once
rider["dyom:headshot"] = "instant"
fire(1.6); flush()
assert(#sent == 3 and sent[3].name == "dyom:headshotKill","instant headshot")
-- 4. a bullet GTA did count is not sent again
now = now+500
fire(1.1)
source = rider
function isElementSyncer() return true end -- we run the rider: GTA's damage already counts, nothing is relayed
for _,fn in ipairs(handlers.onClientPedDamage) do fn(localPlayer,31,3,30) end
function isElementSyncer() return false end
flush()
assert(#sent == 3,"no double damage")
-- 5. missing the rider, or a rider on foot, sends nothing
now = now+500
fire(3.0); flush()
rider.vehicle = nil; fire(1.1); flush()
assert(#sent == 3,"misses")
print("Bike riders: body and head hits, instant headshots, no double damage, misses passed.")
