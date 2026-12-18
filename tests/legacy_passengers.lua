-- Run from the repository root. Legacy passengers: a seat the car does not have or that is taken gives another
-- free passenger seat, and a "leave car" actor with a seat number sits there instead of taking the wheel.
root,resourceRoot={},{}
local function noop() end
setTimer,addEventHandler,addEvent,addCommandHandler,outputServerLog=noop,noop,noop,noop,noop
function getTickCount() return 100 end
function hash(_,s) return s end
function getVehicleType() return "Bike" end
function getVehicleMaxPassengers(model) return model == 448 and 1 or 3 end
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
local function copy(t) local c = {}; for k,v in pairs(t) do c[k] = v end; return c end
-- DYOM3's pizza boy (actor 33) rides a Pizza Boy (one passenger seat). Add a passenger next to him.
local function withPassenger(anim,distInt)
    local m = DyomLegacy.parse(bytes)
    local rider = m.actors[34]
    local extra = copy(rider)
    extra.anim,extra.distInt,extra.x = anim,distInt,rider.x+0.5
    m.actors[#m.actors+1] = extra
    local mission,skipped = DyomLegacy.translate(m,"DYOM3")
    local added
    for _,row in ipairs(mission.peds) do
        if math.abs(row.x-(rider.x+0.5)) < 0.01 and math.abs(row.y-rider.y) < 0.01 then added = row end
    end
    return assert(added,"the passenger exists"),mission.peds[34],skipped
end
-- "sit in car" in seat 3 of a bike: the bike's only passenger seat instead
local p,rider,skipped = withPassenger(-6,3)
assert(p.vehicle == 16 and p.seat == 1,"seat 3 of a bike becomes its passenger seat")
assert(rider.vehicle == 16 and rider.seat == 0,"the rider keeps the handlebars")
local said
for _,line in ipairs(skipped) do said = said or line:find("takes seat 1",1,true) end
assert(said,"the change is reported")
-- "leave car" with seat 1: the passenger seat, not the wheel
p,rider = withPassenger(-5,1)
assert(p.vehicle == 16 and p.seat == 1 and rider.seat == 0,"a leave-car passenger rides pillion")
print("Legacy passengers: missing or taken seats and leave-car passengers passed.")
