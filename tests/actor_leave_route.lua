-- Run from the repository root with Lua 5.1.
local events,_,timers = dofile("tests/support/coop_server.lua")
dofile("modules/carrec.lua")
dofile("server/server_data.lua")
dofile("server/server_carrec.lua")
dofile("vehicles/vehicle_doors.lua")
dofile("server/server_vehicle_exit.lua")
local exits={}
DyomPedSync={animateExit=function(p,v,seat) exits[p]=seat end}
local car,other = {},{}
local host = {name="host"}
local driver,passenger,stay,dead,away = {},{},{},{dead=true},{}
local s = {player=host,peds={driver,passenger,stay,dead,away},routeDrivers={},vehicleRoutes={},
    m={peds={{leaveAfterRoute=true},{leaveAfterRoute=true},{},{leaveAfterRoute=true},{leaveAfterRoute=true}}}}
DyomCore.running[{}] = s
local kinds = {}
function getElementType(e) return e==host and "player" or "ped" end
function isPedDead(ped) return ped.dead end
-- Vehicle at (100,200,10) facing north: right is +x, forward is +y.
function getElementMatrix() return {{1,0,0},{0,1,0},{0,0,1},{100,200,10}} end
function getVehicleType() return "Automobile" end
local syncer
function getElementSyncer() return syncer end
local asked = {}
function triggerClientEvent(player,name,_,ped,vehicle,seat) asked[#asked+1]={player=player,name=name,ped=ped,seat=seat} end
local placed = {}
function setElementPosition(e,x,y,z) placed[e]={x,y,z} end
local exitTimers = {}
local baseTimer = setTimer
function setTimer(fn,ms,times,...)
    if ms==700 then local args={...}; exitTimers[#exitTimers+1]=function() fn(unpack(args)) end; return end
    return baseTimer(fn,ms,times,...)
end
-- the timers below were registered with the fixture's setTimer
warpPedIntoVehicle(stay,car,2)
warpPedIntoVehicle(dead,car,3)
warpPedIntoVehicle(away,other,0)
local function board()
    warpPedIntoVehicle(driver,car,0)
    warpPedIntoVehicle(passenger,car,1)
end
local function settle()
    for _,fn in ipairs(exitTimers) do fn() end
    exitTimers = {}
end
local function checkExit()
    assert(not driver.car and not passenger.car and not s.vehicleRoutes[car])
    assert(exits[driver]==0 and exits[passenger]==1 and not exits[stay])
    exits={}
    assert(stay.car==car and dead.car==car and away.car==other)
end

-- Waypoint route: nobody answers, so the server's estimate puts each actor by its own door.
board()
local route = {robot=true,points={{0,0,0}},loop=true,finished=true}
s.vehicleRoutes[car]=route
timers[100]()
assert(driver.car and passenger.car)
route.loop=false
timers[100]()
assert(driver.car and passenger.car and #asked==2 and asked[1].player==host and asked[1].name=="dyom:doorSpot")
settle()
checkExit()
assert(placed[driver][1] < 100 and placed[passenger][1] > 100, "driver on the left, passenger on the right")
assert(math.abs(placed[driver][1]-100) > 1.2 and math.abs(placed[driver][2]-200.25) < 0.01)

-- Recorded route: the vehicle's syncer measures the doors and its spot is used.
board()
placed,asked = {},{}
syncer = host
function setVehicleEngineState() end
function getElementData(_,key) return key=="dyom:vehiclePath" end
function setElementVelocity() end
getElementVelocity=getElementPosition
function getElementPosition(e) if e==car then return 100,200,10 end return 0,0,0 end
function DyomCarrec.validate() return true,{duration=100,frames={{100,0,0,0,0,0,0}}} end
s.vehicleRoutes[car]={}
assert(DyomCarrec.startPlayback(car,{}))
function getTickCount() return 100 end
timers[250]()
assert(#asked==2 and driver.car)
client = {}
events["dyom:doorSpot"](driver,98.4,200.3,9.1,0)   -- not the asked player: ignored
assert(driver.car)
client = host
events["dyom:doorSpot"](driver,98.4,200.3,9.1,0)
assert(not driver.car and placed[driver][1]==98.4 and placed[driver][3]==9.1)
events["dyom:doorSpot"](passenger,500,500,9,0)      -- too far from the car: the estimate is used
assert(not passenger.car and placed[passenger][1] > 100 and placed[passenger][1] < 103)
settle()   -- late timeouts change nothing
assert(placed[driver][1]==98.4)
checkExit()
print("Actor exits on waypoint and recorded routes passed.")

dofile("server/server_legacy.lua")
board()
s.legacy,s.vehs,s.m.legacyInfo=true,{car},{leave={1,1}}
DyomCore.finishVehicleRoute(s,car)
settle()
checkExit()
