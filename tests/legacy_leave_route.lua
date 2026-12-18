-- Run from the repository root. DYOM3 objective 40: the pizza boy ("leave car" actor) rides his whole route
-- (95 points, ~1.6 km) with the player in pursuit and gets off at its end; the bike is driven like the traffic.
root,resourceRoot={},{}
local function noop() end
setTimer,addEventHandler,addEvent,addCommandHandler,outputServerLog=noop,noop,noop,noop,noop
function getTickCount() return 100 end
function hash(_,s) return s end
function getVehicleType() return "Bike" end
function getVehicleNameFromModel(m) return "veh"..m end
function getWeaponNameFromID(w) return "w"..w end
DyomCore={running={},clean=function(m) return m end}
dofile("modules/options.lua"); dofile("legacy/legacy_data.lua"); dofile("modules/carrec.lua"); dofile("modules/carrec_build.lua")
dofile("modules/objects.lua"); dofile("modules/enex_data.lua"); dofile("modules/cameras.lua"); dofile("vehicles/vehicle_colors.lua")
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_legacy.lua")
local bytes = dofile("tests/support/legacy_sample.lua")("DYOM3.dat")
if not bytes then print("Skipped: set DYOM_SAMPLES to a folder with DYOM3.dat"); return end
local mission,skipped,info = DyomLegacy.translate(DyomLegacy.parse(bytes),"DYOM3")
for _,line in ipairs(skipped) do assert(not line:find("route cut",1,true),line) end
local rider = mission.peds[34]
assert(rider.vehicle == 16 and rider.seat == 0 and info.leave[34] == 16,"the pizza boy starts on his bike and gets off")
local route = assert(info.routes[16],"the pizza boy's bike has a route")
assert(route.kmh == 108 and route.drive and not route.rec,"driven like the traffic at DYOM's speed")
assert(#route.drive == 95,"every route point is kept")
local last = route.drive[#route.drive]
assert(math.abs(last[1]-2526.39) < 1 and math.abs(last[2]+1104.75) < 1,"rides to the end of the DYOM route")
print("Legacy leave-car driver routes: the DYOM3 pizza boy rides his whole route.")
