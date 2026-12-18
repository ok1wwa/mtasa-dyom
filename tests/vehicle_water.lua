-- Run from the repository root with Lua 5.1: actors' cars that end up under water stop and the actors drown.
local timer,handlers,sent={}, {}, {}
resourceRoot,root,localPlayer={},{},{}
function setTimer(fn) timer[#timer+1]=fn end
function addEvent() end
function addEventHandler(name,_,fn) handlers[name]=fn end
function isElement(e) return type(e)=="table" end
function getElementType(e) return e.kind end
function getElementData(e,k) return e[k] or false end
function getElementDimension() return 7 end
function getVehicleController(v) return v.driver end
function getVehicleType(v) return v.vtype or "Automobile" end
function getElementModel(v) return v.model or 400 end
function getElementPosition(v) return 0,0,v.z end
function getWaterLevel(_,_,z) return z < 0 and 0 or false end   -- the sea: surface at 0, only below it
function isElementSyncer(v) return v.mine end
function isVehicleBlown() return false end
function triggerServerEvent(name,_,v) sent[#sent+1]={name,v} end
dofile("client/vehicle_water.lua")
local enemy={kind="ped",["dyom:group"]="enemy"}
local player={kind="player"}
local car={kind="vehicle",driver=enemy,z=-2,mine=true}
local beach={kind="vehicle",driver=enemy,z=-0.1,mine=true}
local boat={kind="vehicle",driver=enemy,z=-1,vtype="Boat",mine=true}
local mine={kind="vehicle",driver=player,z=-2,mine=true}
local theirs={kind="vehicle",driver=enemy,z=-2,mine=false}
function getElementsByType() return {car,beach,boat,mine,theirs} end
timer[1]()
timer[1]()
assert(#sent==1 and sent[1][1]=="dyom:vehicleDrowned" and sent[1][2]==car, "only the sunken actor car I run, once")

-- server side
local killed,route,stopped={},nil,nil
local host={kind="player"}
local s={player=host,dim=7}
DyomCore={running={[host]=s},stopVehicleRoute=function(session,vehicle) route={session,vehicle} end}
function isPedDead(p) return p.dead end
function killPed(p) p.dead=true; killed[#killed+1]=p end
function getVehicleOccupants(v) return v.seats end
function getElementSyncer(v) return v.owner end
function setVehicleEngineState(v,on) v.engine=on end
function getElementVelocity() return 0.3,0.2,-0.1 end
function setElementVelocity(v,x,y,z) v.vel={x,y,z} end
function setElementData(e,k,val) e[k]=val end
dofile("server/server_data.lua")
dofile("server/server_vehicle_water.lua")
local friend={kind="ped",["dyom:group"]="friend"}
car.seats={[0]=enemy,[1]=friend,[2]=player}
car.owner=host
client=player                      -- not the game that runs the car: ignored
handlers["dyom:vehicleDrowned"](car)
assert(#killed==0)
client=host
handlers["dyom:vehicleDrowned"](car)
assert(route[2]==car and car.engine==false and car.vel[1]==0 and car.vel[3]==-0.1 and car["dyom:drowned"])
assert(#killed==2 and enemy.dead and friend.dead and not player.dead, "the actors drown, the player can swim out")
print("Actors' cars under water stop and their actors drown.")
