-- Run from the repository root with Lua 5.1.
local _,_,timers = dofile("tests/support/coop_server.lua")
dofile("modules/carrec.lua")
dofile("server/server_carrec.lua")
local car,other = {},{}
local driver,passenger,stay,dead,away = {},{},{},{dead=true},{}
local s = {peds={driver,passenger,stay,dead,away},routeDrivers={},vehicleRoutes={},
    m={peds={{leaveAfterRoute=true},{leaveAfterRoute=true},{},{leaveAfterRoute=true},{leaveAfterRoute=true}}}}
DyomCore.running[{}] = s
function getElementType() return "ped" end
function isPedDead(ped) return ped.dead end
function setPedExitVehicle(ped)
    ped.car[ped.seat]=nil
    ped.car=nil
end
warpPedIntoVehicle(stay,car,2)
warpPedIntoVehicle(dead,car,3)
warpPedIntoVehicle(away,other,0)
local function board()
    warpPedIntoVehicle(driver,car,0)
    warpPedIntoVehicle(passenger,car,1)
end
local function checkExit()
    assert(not driver.car and not passenger.car and not s.vehicleRoutes[car])
    assert(stay.car==car and dead.car==car and away.car==other)
end

board()
local route = {robot=true,points={{0,0,0}},loop=true,finished=true}
s.vehicleRoutes[car]=route
timers[100]()
assert(driver.car and passenger.car)
route.loop=false
timers[100]()
checkExit()

board()
function setVehicleEngineState() end
function getVehicleType() return "Automobile" end
function getElementData() return true end
function setElementVelocity() end
getElementVelocity=getElementPosition
function DyomCarrec.validate() return true,{duration=100,frames={{100,0,0,0,0,0,0}}} end
s.vehicleRoutes[car]={}
assert(DyomCarrec.startPlayback(car,{}))
function getTickCount() return 100 end
timers[250]()
checkExit()
print("Actor exits on waypoint and recorded routes passed.")
