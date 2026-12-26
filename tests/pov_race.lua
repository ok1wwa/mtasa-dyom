-- Run from the repository root with Lua 5.1: point of view objectives (which view is on, 2D line, aim assist
-- target) and the race objective (course, standings, countdown, checkpoints, winning and losing).
local events = {}
resourceRoot, root, localPlayer = {}, {}, {kind="player"}
function triggerClientEvent(to, name, _, ...) events[#events+1] = {to=to, name=name, args={...}} end
function outputDebugString() end
local timers = {}
function setTimer(fn, ms, times) timers[#timers+1] = {fn=fn, ms=ms, times=times}; return timers[#timers] end
DyomData = {set=function() end}
dofile("modules/options.lua")
dofile("modules/train_ride.lua")
dofile("modules/race_course.lua")
local D = DyomOptions
assert(D.names.pov and D.names.povOff and D.names.race and D.positions.pov)
local raceFields = D.objective("race")
assert(raceFields[#raceFields].key == "routeRec" and raceFields[#raceFields].hidden, "the course is recorded, not typed")

-- server: which view is on
local advanced, failed = 0, nil
local monitors = {}
DyomCore = {
    audience=function() return "all" end,
    after=function(s, ms, fn) fn() end,
    advance=function() advanced = advanced + 1 end,
    fail=function(_, reason) failed = reason end,
    isCurrent=function() return true end,
    monitor=function(_, _, fn) monitors[#monitors+1] = fn end,
    active=function() return true end,
}
dofile("server/server_pov.lua")
local objectives = {
    {type="checkpoint"},
    {type="pov", x=10, y=20, z=5, povHeight=3, povMode="2D side view", interior=0},
    {type="kill"},
    {type="povOff"},
    {type="kill"},
    {type="pov", x=1, y=2, z=3, povMode="fixed camera", aimAssist=false, interior=-1},
    {type="kill"},
}
assert(DyomPov.at(objectives, 1) == nil)
local view, from = DyomPov.at(objectives, 3)
assert(from == 2 and view.mode == "side" and view.z == 8 and view.aimAssist == true)
assert(DyomPov.at(objectives, 5) == nil and select(2, DyomPov.at(objectives, 5)) == 4)
view = DyomPov.at(objectives, 7)
assert(view.mode == "fixed" and view.aimAssist == false and view.z == 7, "the default height is 4 m")

local s = {m={objectives=objectives}, idx=1, objTimers={}}
DyomPov.sync(s)
assert(#events == 0, "nothing to send before any point of view")
s.idx = 3; DyomPov.sync(s)        -- e.g. a retry from objective 3
assert(#events == 1 and events[1].name == "dyom:pov" and events[1].args[1].mode == "side")
DyomPov.sync(s)
assert(#events == 1, "sent once")
s.joinHooks[1]("guest")
assert(events[2].to == "guest" and events[2].args[1].mode == "side", "a late co-op player gets the view")
s.idx = 4; DyomObjectiveKinds.povOff(s, objectives[4], "host")
assert(events[3].args[1] == false and advanced == 1 and s.pov == nil)
s.idx = 5; DyomPov.sync(s)
assert(#events == 3)
print("Point of view: the view on at each objective, retries and late players.")

-- client: the 2D line and aim assist
local peds = {}
function getElementsByType() return peds end
function isPedDead(p) return p.dead end
function getElementData(p, k) return p[k] end
function getElementPosition(p) return p.x, p.y, p.z end
function isLineOfSightClear(_, _, _, x) return x ~= 13 end      -- a wall in front of the actor at x = 13
function addEvent() end
function addEventHandler() end
dofile("client/pov.lua")
local line = DyomPov.sideLine(0, 0, 10, 0, 12, 2)
assert(line.fx == 0 and line.fy == 1 and line.rx == 1 and line.ry == 0 and line.depth == 12 and line.height == 8,
    "looking north: right on the screen is east")
peds = {{x=0, y=30, z=0, ["dyom:group"]="enemy"}, {x=5, y=0, z=0, ["dyom:group"]="friend"},
    {x=13, y=0, z=0, ["dyom:group"]="enemy2"}, {x=0, y=-20, z=0, ["dyom:group"]="enemy3", dead=true},
    {x=0, y=90, z=0, ["dyom:group"]="enemy1"}}
assert(DyomPov.nearestEnemy(0, 0, 0, 60) == peds[1], "nearest live, visible enemy in range")
assert(DyomPov.nearestEnemy(0, 0, 0, 20) == nil)
local seen = DyomPov.enemies(0, 0, 0, 100)
assert(#seen == 2 and seen[1] == peds[1] and seen[2] == peds[5], "nearest first")
assert(DyomPov.cycle(seen, peds[1], 1) == peds[5] and DyomPov.cycle(seen, peds[5], 1) == peds[1]
    and DyomPov.cycle(seen, peds[1], -1) == peds[5] and DyomPov.cycle(seen, "gone", 1) == peds[1], "switching targets")
assert(DyomPov.offLine(line, 3, 14) == 2 and DyomPov.offLine(line, -7, 12) == 0, "depth from the 2D line")
print("Point of view: 2D line and aim assist target.")

-- race
dofile("server/server_race.lua")
-- the course is a recording (here a train ride along y): a checkpoint every 50 m, the finish at the end
local function recording(length)
    local frames = {}
    for i = 0, length / 5 do frames[#frames + 1] = {i * 200, 0.3, i * 5, 0, i * 5, 0} end
    return DyomTrainRide.encode(true, frames)
end
local course, lap, train = DyomRace.course({routeRec=recording(160), raceSpacing=50, laps=2})
assert(train and lap == 3 and #course == 6 and course[1][2] == 50 and course[2][2] == 100 and course[3][2] == 160)
course = DyomRace.course({routeRec=recording(110), raceSpacing=50, laps=1})
assert(#course == 2 and course[2][2] == 110, "a checkpoint just before the finish makes way for it")
assert(not DyomRace.course({routeRec=""}) and not DyomRace.course({routeRec="tr1|1|junk"}))
assert(DyomRace.beyond(0, 95, 0, {0, 50, 0}, {0, 100, 0}) and not DyomRace.beyond(0, 60, 0, {0, 50, 0}, {0, 100, 0}))
local order = DyomRace.standings({{name="a", passed=2, gap=50}, {name="b", passed=3, gap=80}, {name="c", passed=2, gap=10},
    {name="d", finished=1, passed=6}, {name="e", out=true, passed=9}})
assert(order[1].name == "d" and order[2].name == "b" and order[3].name == "c" and order[4].name == "a" and #order == 4)

-- a race against one rival on a straight road, first place needed
local made, routes, frozen = {}, {}, {}
local function element(kind, t) t = t or {}; t.kind = kind; made[#made+1] = t; return t end
function createMarker(x, y, z, kind) return element("marker", {x=x, y=y, z=z, style=kind}) end
function createBlip(x, y, z) return element("blip", {x=x, y=y, z=z}) end
function setMarkerTarget(m, x) m.target = x end
function setMarkerIcon(m, icon) m.icon = icon end
function isElement(e) return type(e) == "table" and not e.dead end
function destroyElement(e) e.dead = true end
function getElementType(e) return e.kind end
function getElementInterior(e) return e.interior or 0 end
local now=1000
function getTickCount() return now end
function getDistanceBetweenPoints2D(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end
function getPedOccupiedVehicle(p) return p.car end
function getVehicleOccupant(car) return car.driver end
function getVehicleController(car) return car.driver end
function isVehicleBlown(car) return car.blown end
function isElementFrozen(e) return frozen[e] end
function setElementFrozen(e, on) frozen[e] = on or nil end
DyomCore.setVehicleRoute = function(_, car, route) routes[car] = route; return true end
DyomCore.eachParticipant = function(session, fn) fn(session.player) end
local function race(place,laps,length,spacing,id)
    id=id or 1
    events, monitors, made, routes, failed, advanced = {}, {}, {}, {}, nil, 0
    local player = {kind="player", x=0, y=-5, z=0}
    local car = {kind="vehicle", x=0, y=-5, z=0, driver=player}
    player.car = car
    local rival = {kind="ped", x=5, y=-5, z=0}
    local rivalCar = {kind="vehicle", x=5, y=-5, z=0, driver=rival}
    rival.car = rivalCar
    local row = {model=411, drivePath="rec", routeRec="cr1|..."}
    local actors={}
    for i=1,id do actors[i]={} end
    if id > 100 then row.drivePath=nil end
    local session = {player=player, peds={[id]=rival}, vehs={rivalCar}, m={peds=actors,vehicles={row}}, idx=4, objTimers={}}
    local o = {type="race", routeRec=recording(length or 100), raceSpacing=spacing or 50, rivals=tostring(id), laps=laps or 1, racePlace=place, raceCountdown=3, size=8}
    DyomObjectiveKinds.race(session, o, player, function(e) return e end)
    return session, o, player, car, rival, rivalCar
end
local session, o, player, car, rival, rivalCar = race(1)
assert(routes[rivalCar] and routes[rivalCar].drivePath == "rec", "the rival plays its car's recording")
assert(not frozen[car] and not frozen[rivalCar], "the countdown has let everyone go")
assert(events[1].name == "dyom:race" and events[1].args[1].countdown == 3 and events[1].args[1].racers == 2)
local tick = monitors[1]
local marker = made[1]
assert(marker.style == "checkpoint" and marker.y == 50 and marker.target == 0, "a race checkpoint pointing at the next")
car.x, car.y = 0, 49; rivalCar.y = 20
assert(tick() == false and not failed)
local state = events[#events].args[1]
assert(state.place == 1 and state.passed == 1 and state.total == 2)
assert(made[#made].kind == "blip" and made[#made - 1].icon == "finish", "the last checkpoint is the finish")
rivalCar.y = 52; tick()
rivalCar.y = 100
assert(tick() == false and failed == "You lost the race.", "the rival is home first")

session, o, player, car, rival, rivalCar = race(1)
tick = monitors[1]
car.y = 50; tick(); car.y = 99
rivalCar.y = 90
assert(tick() == true and not failed, "won the race")

session, o, player, car, rival, rivalCar = race(2)
tick = monitors[1]
rival.car = nil                                     -- the rival is out of the race (left the car)
car.y = 50; tick(); car.y = 100
assert(tick() == true and not failed)
player.car = nil; car.driver = nil
local spaced=DyomRaceCourse.lap({{0,0,0},{0,30,0},{145,30,0}},50)
assert(#spaced==4 and spaced[1][1]==20 and spaced[2][1]==70 and spaced[3][1]==120 and spaced[4][1]==145,
    "sparse frames keep the configured spacing, including around bends")
assert(not DyomRace.beyond(0,95,100,{0,50,0},{0,100,0}),"a different level does not pass the gate")
session, o, player, car, rival, rivalCar = race(1)
tick=monitors[1]
rivalCar.driver=player
rivalCar.y=100
car.y=50
assert(not tick() and not failed and events[#events].args[1].racers==1,"a rival in a passenger seat cannot race")

session, o, player, car, rival, rivalCar = race(1)
tick=monitors[1]
car.y,rivalCar.x,rivalCar.y=50,0,55
tick()
assert(events[#events].args[1].place==2,"standings use distance to the new gate")
car.y,rivalCar.y=90,90
now=now+1000
tick()
car.y,rivalCar.y=105,95
now=now+200
assert(tick() and not failed,"first over the line wins even if both finish on the same tick")

session, o, player, car, rival, rivalCar = race(1,2,20)
tick=monitors[1]
car.y,rivalCar.y=20,20
assert(not tick() and not failed)
assert(not tick() and not failed,"parking on a one-checkpoint finish must not earn extra laps")
car.y=0
tick()
car.y=20
assert(tick() and not failed,"returning to the finish completes the next lap")
session, o, player, car, rival, rivalCar = race(1,2,40,20)
tick=monitors[1]
rivalCar.x,rivalCar.y=0,40
assert(not tick() and not failed,"a rival cannot take two laps through overlapping gates")
assert(not tick() and not failed,"a stationary rival must leave the finish before scoring again")
rivalCar.y=20
tick()
rivalCar.y=40
assert(not tick() and failed=="You lost the race.","an actual second lap counts")
session, o, player, car, rival, rivalCar = race(1,1,100,50,101)
assert(routes[rivalCar] and routes[rivalCar].routeRec,"high actor IDs and Carrec without a waypoint path")
tick=monitors[1]
car.y=50
tick()
player.car=nil
tick()
player.car=car
car.y=100
assert(tick() and not failed,"returning to the car resumes at the next checkpoint")

-- Reversing along a track and passing the same gate on the way back is valid.
local frames={{0,-0.5,100,0,100,0},{5000,-0.5,0,0,0,0},{10000,0.5,100,0,100,0}}
course,lap=DyomRace.course({routeRec=DyomTrainRide.encode(false,frames),raceSpacing=50,laps=9})
assert(lap==4 and #course==36 and course[1][2]==50 and course[2][2]==0 and course[3][2]==50 and course[36][2]==100)
local jumps={}
for i=0,10 do jumps[#jumps+1]={i*200,0.5,0,0,(i%2==0 and 8000 or -8000),0} end
local tooLong={type="race",routeRec=DyomTrainRide.encode(false,jumps),raceSpacing=20,laps=9}
assert(not DyomRace.course(tooLong),"malformed jumps cannot create an unbounded course")
local ok,why=D.checkMission({objectives={tooLong},peds={},vehicles={},pickups={}})
assert(not ok and why:find("spacing",1,true))
print("Race: course, standings, countdown, checkpoints, winning and losing.")
