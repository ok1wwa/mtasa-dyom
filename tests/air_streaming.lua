-- Run from the repository root with Lua 5.1: a mission plane or helicopter on a route stays loaded in every
-- player's game (with its pilot) while the route lasts, so it is drawn and moved far from the camera; a car is not.
resourceRoot, root = {}, {}
local handlers, timers = {}, {}
function addEventHandler(name, _, fn) handlers[name] = fn end
function setTimer(fn) timers[#timers + 1] = fn end
local elements = {}
function isElement(e) return elements[e] == true end
function getElementType(e) return e.kind end
function getVehicleType(v) return v.type end
function getElementData(e, k) return e[k] end
function isVehicleBlown(v) return v.blown end
function getVehicleMaxPassengers() return 1 end
function getVehicleOccupant(v, seat) return v.seats[seat] end
function getPedOccupiedVehicle(p) return p.car end
function getElementsByType() local list = {} for e in pairs(elements) do list[#list + 1] = e end return list end
function setElementStreamable(e, on) e.streamable = on return true end
local function add(e) elements[e] = true return e end
dofile("client/air_streaming.lua")
local A = DyomAirStreaming
local function changed(e) source = e; handlers.onClientElementDataChange("dyom:vehiclePath") end

local pilot = add({kind = "ped"})
local plane = add({kind = "vehicle", type = "Plane", seats = {[0] = pilot}})
pilot.car = plane
local car = add({kind = "vehicle", type = "Automobile", seats = {}})

plane["dyom:vehiclePath"] = {robot = true, air = true}
changed(plane)
assert(plane.streamable == false and pilot.streamable == false, "the plane and its pilot stay loaded")
car["dyom:vehiclePath"] = {robot = true}
changed(car)
assert(car.streamable == nil, "a car on a route is left to MTA")

-- the route ends: MTA's again
plane["dyom:vehiclePath"] = nil
changed(plane)
assert(plane.streamable == true and pilot.streamable == true, "after the route the plane and pilot stream as usual")

-- a pilot seated after the route was given is picked up by the check every second
local late = add({kind = "ped"})
plane.seats[0] = nil
plane["dyom:vehiclePath"] = {robot = true, air = true}
changed(plane)
plane.seats[0], late.car = late, plane
timers[1]()
assert(late.streamable == false, "a pilot who got in later stays loaded too")
-- blown up: streamed as usual
plane.blown = true
timers[1]()
assert(plane.streamable == true and late.streamable == true, "a wreck is MTA's again")
print("Mission aircraft on a route stay loaded in every game while the route lasts, with their pilots.")
