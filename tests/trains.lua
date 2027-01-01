-- Run from the repository root with Lua 5.1: trains are made on the nearest track, drive at their speed or replay
-- a recorded ride, race rivals wait, carriages couple, and the editor's preview sits on the track at the cursor.
local function ok(e) return type(e)=="table" and not e.dead end
HOST={}
local timers={}
function setTimer(fn,ms,times) local t={fn=fn,ms=ms}; timers[#timers+1]=t; return t end
function killTimer(t) t.killed=true end
function getTickCount() return now end
now=0
function outputDebugString() end
resourceRoot,root,localPlayer={}, {}, {}
function addEvent() end
function addEventHandler() end
DyomGame={on=function() end}
DyomData={set=function(e,k,v) e.data=e.data or {}; e.data[k]=v end}
dofile("modules/options.lua")
dofile("modules/train_ride.lua")
dofile("modules/race_course.lua")
local D,R=DyomOptions,DyomTrainRide
assert(D.isTrain(449) and D.isTrain("537") and D.isTrain(590) and not D.isTrain(400), "trams, engines and carriages")
local keys={}
for _,field in ipairs(D.vehicles) do keys[field.key]=field end
assert(keys.trainMode and keys.trainSpeed and keys.trainAttach and keys.trainRide.hidden and not keys.trainTrack)
assert(table.concat(keys.trainMode.values,",")=="still,drive,ride")

-- the ride codec
local ride=R.encode(false,{{0,0,100,1,2,3},{200,0.25,101.5,4,5,6},{400,0.5,104,7,8,9}})
local decoded=assert(R.decode(ride))
assert(decoded.forward==false and #decoded.frames==3 and decoded.duration==400 and decoded.frames[2][2]==0.25)
local speed,position=R.sample(decoded,300)
assert(math.abs(speed-0.375)<1e-9 and math.abs(position-102.75)<1e-9)
assert(R.sample(decoded,1000)==0, "the train stops at the end of the ride")
assert(not R.decode("tr1|1|0,0,0,0,0,0") and not R.decode("cr1|x"))

assert(not R.decode("tr1|1|0,0,,0,0,0,0;200,0,0,0,0,0"))
assert(not R.decode("tr1|1|0,0,0,0,0,0;200,0,0,0,0,0,extra"))
local train={model=449,trainMode="ride",spawn=0,hide=0}
local mission={peds={},pickups={},objectives={},vehicles={train}}
assert(not D.checkMission(mission))
assert(not D.checkTrainRide(train,{trainRide="broken"}))
assert(D.checkTrainRide(train,{trainRide=ride}))
assert(D.checkTrainRide(train,{trainAttach=2}))
assert(D.checkTrainRide(train,{model=590}))
train.trainRide=ride
assert(D.checkMission(mission))

-- server
isElement=ok
function getElementModel(v) return v.model end
function setTrainDirection(v,d) v.forward=d end
function setTrainDerailable(v,d) v.derailable=d end
function setTrainSpeed(v,s) v.speed=s end
function setTrainPosition(v,p) v.pos=p end
function getTrainPosition(v) return v.pos end
function isVehicleBlown() return false end
function getElementSyncer(v) return v.syncer end
function setElementSyncer(v,p) v.syncer=p end
local links={}
function attachTrailerToVehicle(a,b) links[#links+1]={a,b}; return true end
dofile("server/server_trains.lua")
local s={m={vehicles={},peds={},objectives={}},timers={},player=HOST}
local engine={model=537}
DyomTrains.start(s,engine,{model=537,trainMode="drive",trainSpeed=90,trainDirection="backward"},1)
assert(engine.pos==nil, "made where it was placed: no position from another track")
assert(engine.forward==false and engine.derailable==false and engine.speed==0.5)
assert(engine.data["dyom:trainDrive"].speed==90 and engine.data["dyom:trainDrive"].forward==false)

local tram={model=449}
DyomTrains.start(s,tram,{model=449,trainMode="ride",trainRide=ride,trainRideLoop=false},2)
assert(tram.forward==false and tram.pos==100 and #timers==1 and tram.syncer==HOST, "the ride starts where it was recorded")
now=300; tram.pos=40; timers[1].fn()
local drive=tram.data["dyom:trainDrive"]
assert(math.abs(drive.raw-0.375)<1e-9 and math.abs(drive.pos-102.75)<1e-9)
assert(tram.pos==40, "never moved along the track by the server: the train drives there")
now=500; timers[1].fn()
assert(tram.data["dyom:trainDrive"].raw==0 and timers[1].killed, "stops after the ride")

-- a race rival's train waits for the race
s.m={vehicles={{model=538,trainMode="drive"}},peds={{vehicle=1,seat=0}},objectives={{type="race",rivals="1"}}}
local rival={model=538}
DyomTrains.start(s,rival,s.m.vehicles[1],1)
assert(rival.speed==0 and not rival.data, "waits")
assert(DyomRaceCourse.isRival(s.m,1) and not DyomRaceCourse.isRival(s.m,2))

-- carriages follow what pulls them: no drive of their own, whatever they are set to
local wagon={model=569}
DyomTrains.start({m={vehicles={},peds={},objectives={}},timers={},player=HOST},wagon,{model=569,trainMode="drive",trainSpeed=80},3)
local hooked={model=537}
DyomTrains.start({m={vehicles={},peds={},objectives={}},timers={},player=HOST},hooked,{model=537,trainMode="drive",trainAttach=1},4)
assert(not wagon.data and not hooked.data and wagon.speed==0)

local carriage,car={model=569},{model=400}
s={m={vehicles={{model=537},{model=569,trainAttach=1},{model=400,trainAttach=1},{model=570,trainAttach=9}}},vehs={engine,carriage,car}}
DyomTrains.couple(s)
DyomTrains.couple(s)
assert(#links==1 and links[1][1]==engine and links[1][2]==carriage, "the carriage once, not a car or a missing leader")
print("Trains: made on their track, drive, replay rides, wait for races and couple.")

-- editor: the preview is made again at the cursor (GTA puts a new train on the nearest track)
local tracks={8,13}   -- two tracks side by side, along x at y = 8 and y = 13
local made={}
function createVehicle(model,x,y,z)
    local best
    for _,ty in ipairs(tracks) do if not best or math.abs(ty-y)<math.abs(best-y) then best=ty end end
    local v={model=model,x=x,y=best,z=z}; made[#made+1]=v; return v
end
function destroyElement(v) v.dead=true end
for _,name in ipairs({"setElementDimension","setElementInterior","setElementAlpha","setElementCollisionsEnabled","setVehicleColor"}) do _G[name]=function() end end
function getElementDimension() return 0 end
function getElementInterior() return 0 end
function getElementAlpha() return 150 end
function getVehicleColor() return 1,2,3 end
function getElementPosition(v) return v.x,v.y,v.z end
function getElementRotation() return 0,0,90 end
dofile("client/trains.lua")
local preview={model=537,x=0,y=0,z=0}
now=1000
preview=DyomTrains.follow(preview,50,9,5)
function getTrainTrack(v) return v.track end
preview.track,preview.pos=1,932.75
local spot=DyomTrains.placement(preview)
local restored={track=1}
R.place(restored,spot)
assert(restored.pos==932.75 and spot.railTrack==1)
local parallel={track=2}
R.place(parallel,spot)
assert(not parallel.pos,"distance on a different track is unsafe")
R.place(parallel,{railPosition=-1})
assert(not parallel.pos,"old saves rely on the XYZ spawn")
local original=setTrainPosition
function setTrainPosition(v,pos)
    v.pos=pos
    v.x=pos==932.75 and 400 or 50
    return true
end
local migrated={track=1,pos=900,x=50,y=8,z=5}
R.place(migrated,spot)
assert(migrated.pos==900 and migrated.x==50,"a stale rail distance must not move a train far away")
setTrainPosition=original
assert(spot and spot.y==8, "the nearer track")
now=1100
assert(DyomTrains.follow(preview,50,12.5,5)==preview, "not made again too soon")
now=1300
preview=DyomTrains.follow(preview,50,12.5,5)
assert(DyomTrains.placement(preview).y==13, "the other track, side by side")
now=1500
preview=DyomTrains.follow(preview,50,200,5)
local none,reason=DyomTrains.placement(preview)
assert(not none and reason:find("railway"), "far from every track is refused")
assert(DyomTrains.wanted({raw=-0.2})==-0.2 and DyomTrains.wanted({speed=90})==0.5)
-- a ride: the recorded speed, a little more when behind the ride's place along the track
local loco={}
assert(DyomTrains.rideSpeed(loco,{raw=0.3,pos=100},0.3,100)==0.3)
assert(DyomTrains.rideSpeed(loco,{raw=0.3,pos=120},0.3,101)>0.3, "behind: faster")
assert(DyomTrains.rideSpeed(loco,{raw=0.3,pos=80},0.3,102)<0.3, "ahead: slower")
local reverse={}
DyomTrains.rideSpeed(reverse,{raw=0.3,pos=100},0.3,100)
assert(DyomTrains.rideSpeed(reverse,{raw=0.3,pos=80},0.3,99)>0.3, "the place counts down for this train: learnt")
print("The editor places trains on the track nearest the cursor, on either of two tracks.")
