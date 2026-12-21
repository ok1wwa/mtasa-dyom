-- Run from the repository root with Lua 5.1: trains go on their track, drive at their speed, carriages couple,
-- and the editor only places a train on a railway.
local function ok(e) return type(e)=="table" end
DyomData={set=function(e,k,v) e.data=e.data or {}; e.data[k]=v end}
dofile("modules/options.lua")
local D=DyomOptions
assert(D.isTrain(449) and D.isTrain("537") and D.isTrain(590) and not D.isTrain(400), "trams, engines and carriages")
local keys={}
for _,field in ipairs(D.vehicles) do keys[field.key]=field end
assert(keys.trainMode and keys.trainSpeed and keys.trainAttach and keys.trainTrack.hidden and keys.trainPosition.hidden)

-- server
isElement=ok
function getElementModel(v) return v.model end
function setTrainTrack(v,t) v.track=t end
function setTrainPosition(v,p) v.pos=p end
function setTrainDirection(v,d) v.forward=d end
function setTrainDerailable(v,d) v.derailable=d end
function setTrainSpeed(v,s) v.speed=s end
local links={}
function attachTrailerToVehicle(a,b) links[#links+1]={a,b}; return true end
dofile("server/server_trains.lua")
local engine,carriage,car={model=537},{model=569},{model=400}
DyomTrains.start({},engine,{model=537,trainTrack=2,trainPosition=1234.5,trainMode="drive",trainSpeed=90,trainDirection="backward"})
assert(engine.track==2 and engine.pos==1234.5 and engine.forward==false and engine.derailable==false)
assert(engine.data["dyom:trainDrive"].speed==90 and engine.data["dyom:trainDrive"].forward==false and engine.speed==0.5)
DyomTrains.start({},carriage,{model=569,trainTrack=-1,trainPosition=-1,trainMode="still"})
assert(carriage.track==nil and carriage.pos==nil and carriage.speed==0 and not carriage.data, "still and not re-placed without a track")
local s={m={vehicles={{model=537},{model=569,trainAttach=1},{model=400,trainAttach=1},{model=570,trainAttach=9}}},vehs={engine,carriage,car}}
DyomTrains.couple(s)
DyomTrains.couple(s)
assert(#links==1 and links[1][1]==engine and links[1][2]==carriage, "the carriage once, not a car or a missing leader")
print("Trains spawn on their track, drive and couple.")

-- editor: the preview takes the nearest track found by the probe
local tracks={[0]={x=0,y=100},[1]={x=0,y=8},[2]={x=0,y=400},[3]={x=0,y=900}}
local made={}
function createVehicle(model) local v={model=model,x=0,y=0,z=0}; made[#made+1]=v; return v end
function destroyElement(v) v.dead=true end
function setElementAlpha() end
function setElementCollisionsEnabled() end
function setTrainDerailed() end
function setElementDimension() end
function setElementInterior() end
function getElementDimension() return 0 end
function getElementInterior() return 0 end
function setElementFrozen() end
function getTrainTrack(v) return v.track end
-- GTA puts a train onto its track at the nearest point: here every track is a line along x at its own y
function setElementPosition(v,x,y,z) local t=tracks[v.track or 0]; v.x,v.y,v.z=x,t.y,z end
function getElementPosition(v) return v.x,v.y,v.z end
function getElementRotation() return 0,0,90 end
function getTrainPosition(v) return v.x+1000 end
function setTimer() end
dofile("client/trains.lua")
local preview={model=537}
for _=1,5 do DyomTrains.follow(preview,50,10,5) end
local spot=DyomTrains.placement(preview)
assert(spot and spot.trainTrack==1 and spot.y==8 and spot.trainPosition==1050, "the nearest track")
local far={model=449}
for _=1,5 do DyomTrains.follow(far,50,200,5) end
local none,reason=DyomTrains.placement(far)
assert(not none and reason:find("railway"), "far from every track is refused")
DyomTrains.clear()
print("The editor places trains on the nearest railway track only.")
