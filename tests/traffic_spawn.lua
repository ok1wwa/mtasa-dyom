-- (setup copied from traffic_robot.lua) Run from the repository root. Mission traffic cars on the real GTA path map (client/paths/san_andreas):
-- robotic movement along the lanes, red lights, pedestrians and players in the way, the car ahead,
-- and leaving robot mode after a crash.
root,resourceRoot = {},{}
local now = 0
local timers = {}
function setTimer(fn,ms,times,...) local t = {fn=fn,args={...},times=times}; timers[#timers+1] = t; return t end
function isTimer() return false end
function killTimer() end
function outputDebugString() end
function getTickCount() return now end
function fileExists(p) local f = io.open(p,"rb"); if f then f:close() end; return f ~= nil end
function fileOpen(p) return io.open(p,"rb") end
function fileGetSize(f) local cur = f:seek(); local size = f:seek("end"); f:seek("set",cur); return size end
function fileRead(f,n) return f:read(n) end
function fileClose(f) f:close() end
local lightState = 6
function getTrafficLightState() return lightState end

local handlers = {}
function addEvent() end
function addEventHandler(event,_,fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event],fn) end
local elements = {}
local function element(kind,props) local e = {kind=kind,dim=500,x=0,y=0,z=0,rx=0,ry=0,rz=0,vx=0,vy=0,vz=0,health=1000,controls={}}
    for k,v in pairs(props or {}) do e[k] = v end; elements[#elements+1] = e; return e end
localPlayer = element("player",{x=0,y=0,z=-50})
function getElementsByType(kind) local list = {}; for _,e in ipairs(elements) do if e.kind == kind and not e.gone then list[#list+1] = e end end; return list end
function getElementType(e) return e.kind end
function getElementDimension(e) return e.dim end
function getElementInterior() return 0 end
function getElementPosition(e) return e.x,e.y,e.z end
function setElementPosition(e,x,y,z) e.x,e.y,e.z = x,y,z end
function getElementRotation(e) return e.rx,e.ry,e.rz end
function setElementRotation(e,x,y,z) e.rx,e.ry,e.rz = x,y,z end
function getElementVelocity(e) return e.vx,e.vy,e.vz end
function setElementVelocity(e,x,y,z) e.vx,e.vy,e.vz = x,y,z end
function setElementAngularVelocity(e,x,y,z) e.az = z end
function getElementAngularVelocity(e) return 0,0,e.az or 0 end
function getElementHealth(e) return e.health end
function getElementBoundingBox() return -1,-2.3,-0.8,1,2.3,0.8 end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.6 end
function getVehicleOccupant(v,seat) return seat == 0 and v.driver or nil end
function getPedOccupiedVehicle(p) return p.vehicle end
function getElementData(e,key) return key == "dyom:traffic" and e.traffic or nil end
function isPedDead() return false end
function isElement(e) return type(e) == "table" and not e.gone end
function isElementSyncer() return true end
function isVehicleBlown() return false end
function isElementFrozen() return false end
function isElementOnScreen() return true end
source = nil
function setPedControlState(p,c,v) p.controls[c] = v end
function setPedAnalogControlState(p,c,v) p.controls[c] = v end
local gone = {}
local sent = {}
function triggerServerEvent(name,_,...) sent[#sent+1] = {name,...} end
function getScreenFromWorldPosition() return false end
local slope = 0
function isLineOfSightClear() return true end
function getGroundPosition(x,y,z) return z-2.5+slope*x end

local zone = "Downtown"
function getZoneName() return zone end
dofile("modules/traffic.lua")
dofile("client/traffic_paths.lua")
dofile("client/traffic_ai.lua")
local P = DyomPaths
for _,fn in ipairs(handlers["dyom:started"]) do fn() end
local guard = 0
while not P.isReady and #timers > 0 and guard < 100000 do
    guard = guard+1
    local t = table.remove(timers,1)
    t.fn((table.unpack or unpack)(t.args))
    if t.times == 0 and not P.isReady then timers[#timers+1] = t end
end
assert(P.isReady,"path map loaded")

-- Traffic spawns on hills: the car is dropped onto the road from just above its highest point (nose, middle or
-- tail) instead of being put level at the path's height with its nose or tail in the road; too steep: not used.
local k = 0.1                -- rise per metre along the lane
local probes,startZ,objectsChecked
local overhead=false       -- a tree / lamp post / awning 2.6 m over the lane
function processLineOfSight(x,y,z1,_,_,z2,buildings,vehicles,peds,objects)
    probes = probes+1
    local along = ({0,2.6,-2.6})[(probes-1)%3+1]
    local laneZ = z1-1.2-math.abs(along)*0.5
    if probes%3 == 1 then startZ = z1 end
    objectsChecked = objectsChecked or objects
    if overhead and z1 >= laneZ+2.6 then return true,x,y,laneZ+2.6 end
    local gz = laneZ+k*along
    if gz <= z1 and gz >= z2 then return true,x,y,gz end
    return false
end
local px,py = -2000,800     -- San Fierro
localPlayer.x,localPlayer.y = px,py
local near = P.nodesInRing("cars",px,py,0,60)
local _,_,nzz = P.nodePos(near[1])
localPlayer.z = nzz
math.randomseed(7)
local function ask(kind)
    sent,probes = {},0
    for _,fn in ipairs(handlers["dyom:trafficFindSpawn"]) do fn(1,kind or "vehicle") end
    return sent[1]
end
local found = 0
for _=1,10 do
    local s = ask()
    if s then
        found = found+1
        local sz = s[5]
        local pathZ = startZ-1.2
        assert(probes%3 == 0,"nose, middle and tail measured")
        assert(math.abs(sz-(pathZ+k*2.6+0.35)) < 1e-6,"dropped from just above the highest point")
        assert(not objectsChecked,"the road, not objects")
    end
end
assert(found > 0,"spots on a gentle slope")
k = 1.2                    -- about 50 degrees
for _=1,10 do assert(not ask(),"too steep: not used") end
k = 0.1
-- something over the lane (a tree, a lamp post, an awning) is not the road: the car goes on the road under it
overhead = true
for _=1,10 do
    local s = ask()
    if s then assert(s[5] < startZ-1.2+0.35+k*2.6+0.01,"not on top of what hangs over the road") end
end
overhead = false

for _,kind in ipairs({"vehicle","ped"}) do
    for _,blocked in ipairs({"Los Santos International","Easter Bay Airport","Las Venturas Airport",
        "Verdant Meadows","Restricted Area","Back o Beyond","Shady Creeks","Shady Cabin",
        "Leafy Hollow","Mount Chiliad","The Panopticon","Fern Ridge"}) do
        zone = blocked
        assert(not ask(kind),kind.." in "..zone)
        assert(probes == 0,"no terrain checks inside "..zone)
    end
    zone = "Angel Pine"
    local foundSpot = false
    for _=1,10 do if ask(kind) then foundSpot = true; break end end
    assert(foundSpot,kind.." should still spawn in towns")
end

-- Los Santos International ends at y=-2179. Keep the adjacent streets open
-- even when the host stands just inside the airport.
localPlayer.x,localPlayer.y,localPlayer.z = 1600,-2180,14
function getZoneName(x,y,z)
    if y <= -2179 then return "Los Santos International" end
    return "Verdant Bluffs"
end
for _,kind in ipairs({"vehicle","ped"}) do
    local count = 0
    for _=1,30 do
        local point = ask(kind)
        if point then
            assert(point[4] > -2179,"spawn crossed the airport boundary")
            count = count+1
        end
    end
    assert(count > 0,"no "..kind.." on neighboring streets")
end

-- road routes for drivers who cannot see their target: across a district in a few milliseconds
local t0 = os.clock()
local route = P.carRoute(-2000,800,-1800,1100,3000)
local spent = os.clock()-t0
assert(route and #route > 3,"a route across San Fierro")
assert(spent < 0.25,"route search time "..spent)
local last = route[#route]
assert((last[1]+1800)^2+(last[2]-1100)^2 < 60^2,"ends near the goal")
for i = 2,#route do
    local a,b = route[i-1],route[i]
    assert((a[1]-b[1])^2+(a[2]-b[2])^2 < 200^2,"connected nodes")
end
t0 = os.clock()
local far = P.carRoute(-2000,800,-2600,-200,3000)
assert(far and #far > 20 and os.clock()-t0 < 0.25,"a 1.2 km route across the city")
print("Traffic spawns sit on hills, steep lanes are skipped, road routes are found ("..#route.." nodes, "..math.floor(spent*1000).." ms).")
