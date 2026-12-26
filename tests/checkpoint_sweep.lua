-- Run from the repository root with Lua 5.1: a car that crosses a checkpoint between two checks still reaches it.
dofile("tests/support/coop_server.lua")
local now = 1000
function getTickCount() return now end
function getDistanceBetweenPoints2D(x1,y1,x2,y2) return math.sqrt((x1-x2)^2+(y1-y2)^2) end
local car = {dim=5,int=0}
function getElementDimension(e) return e.dim end
function getElementInterior(e) return e.int end
function getElementPosition(e) return e.x,e.y,e.z end
local s = {dim=5}
local cp = {x=100,y=0,z=10,size=3,interior=0}
local at = DyomCore.atDestination
local function check(x,dt) now=now+(dt or 150); car.x,car.y,car.z=x,1,10; return at(s,car,cp) end
assert(not check(96))
assert(check(104.5), "57 m/s: before the checkpoint at one check, past it at the next")
-- the next checkpoint, passed in the moment between two objectives
local nextCp = {x=109,y=0,z=10,size=3,interior=0}
now=now+150; car.x=113
assert(at(s,car,nextCp))
-- going past to the side, or a teleport across it, does not count
assert(not check(96,1500)); car.y=20; now=now+150; car.x=104; assert(not at(s,car,cp))
car.y=1; assert(not check(-500,150)); assert(not check(600,150), "a teleport is not a drive")
-- a gap of more than a second (lag) is not swept either
assert(not check(96,1500)); assert(not check(104,1500))
-- several checkpoints checked in one go each keep their own last position
local a,b = {x=200,y=0,z=10,size=2,interior=0},{x=300,y=0,z=10,size=2,interior=0}
car.x,car.y,car.z=196,0,10; now=now+150; at(s,car,a); at(s,car,b)
car.x=204; now=now+150
assert(at(s,car,a) and not at(s,car,b))
now=now+150
car.x=196
assert(not at({dim=5},car,a),"A fresh run cannot inherit a crossing from a previous run")
-- A ramp can enter through the top after the car has passed the centre.
local entry=DyomOptions.markerEntry
assert(entry({-4,0,5,1000},{4,0,0,1200},0,0,2,-2,2)==1120)
assert(not entry({-4,0,10,1000},{4,0,0,1200},0,0,2,-2,2))
assert(entry({0,0,4,1000},{0,0,-4,1200},0,0,2,-2,2)==1050)
assert(not entry({0,0,40,1000},{0,0,-40,1200},0,0,2,-2,2))
print("Checkpoint crossings, slopes, teleports and separate runs passed.")
