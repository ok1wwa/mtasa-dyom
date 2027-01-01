-- Run from the repository root with Lua 5.1: route cars slow down with burst tyres and stop when wrecked; the
-- server replays a recording slower from the same point.
local car = {health = 1000, wheels = {0, 0, 0, 0}}
function getElementHealth(e) return e.health end
function getVehicleWheelStates(e) return unpack(e.wheels) end
dofile("modules/carrec.lua")
local C = DyomCarrec
assert(C.damageFactor(car) == 1)
car.wheels = {1, 0, 0, 0}
assert(C.damageFactor(car) == 0.75, "one burst tyre")
car.wheels = {1, 1, 2, 0}
assert(C.damageFactor(car) == 0.45, "three tyres gone")
car.health = 200
assert(C.damageFactor(car) == 0, "wrecked: stop")
print("Route cars slow down with burst tyres and stop when wrecked.")

-- the server: a burst tyre restarts the playback at a lower speed from the same elapsed time
local events, _, timers = dofile("tests/support/coop_server.lua")
function getElementHealth(e) return e.health or 1000 end
function getVehicleWheelStates(e) return unpack(e.wheels or {0, 0, 0, 0}) end
dofile("server/server_carrec.lua")
local now = 0
function getTickCount() return now end
function getElementModel() return 411 end
function getVehicleType() return "Automobile" end
function getElementsByType() return {} end
function getElementData() return nil end
function getElementVelocity() return 0, 0, 0 end
function getElementSyncer() return false end
function setVehicleEngineState() end
function setElementVelocity() end
function isVehicleBlown() return false end
function getVehicleOccupant(v, seat) return v[seat or 0] end
local driver = {}
function getElementType(e) return e == driver and "ped" or "vehicle" end
function isElement(e) return type(e) == "table" end
function isPedDead() return false end
local frames = {}
for i = 0, 20 do frames[#frames + 1] = {i * 100, i, 0, 0, 0, 0, 0, 10, 0, 0, 0, 0} end
local raw = assert(C.encode(frames))
local ride = {model = 411, [0] = driver, health = 1000, wheels = {0, 0, 0, 0}}
assert(C.startPlayback(ride, {routeRec = raw, routeScale = 100}))
now = 1000
timers[250]()
ride.wheels = {1, 0, 0, 0}
timers[250]()
local saved = C.capturePlayback(ride)
assert(math.abs(saved.routeScale - 75) < 1e-6 and math.abs(saved.elapsed - 1000) < 1e-6, "slower, same place")
ride.health = 100
timers[250]()
assert(not C.capturePlayback(ride), "a wrecked car stops its route")
print("The server slows a recording down for burst tyres and stops it when the car is wrecked.")

ride.health,ride[0]=1000,nil
assert(not C.startPlayback(ride,{routeRec=raw}),"an empty vehicle cannot follow a recording")
ride[0]=driver
function isPedDead(p) return p.dead end
driver.dead=true
assert(not C.startPlayback(ride,{routeRec=raw}))
driver.dead=false
assert(C.startPlayback(ride,{routeRec=raw}))
local stopped
function setElementVelocity(v,x,y,z) stopped=v==ride and x==0 and y==0 and z==0 end
source=driver
events.onPedWasted()
assert(stopped and not C.capturePlayback(ride),"driver death must stop the recording immediately")
assert(C.startPlayback(ride,{routeRec=raw}))
ride[0],stopped={},false
events.onPedWasted()
assert(not stopped and not C.capturePlayback(ride),"do not brake a vehicle taken over by another driver")
