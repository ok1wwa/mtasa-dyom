-- Run from the repository root. Legacy ground fix: nothing is put on a porch roof or a ceiling, actors and pick-ups
-- that sank into the ground come up, and a pick-up in a wall is pushed out of it.
resourceRoot,root,localPlayer = {},{},{x=0,y=0,z=11}
local timer
function setTimer(fn) timer = fn end
function addEvent() end
function addEventHandler() end
function getTickCount() return 0 end
function isElement(e) return type(e) == "table" end
function getElementPosition(e) return e.x,e.y,e.z end
function getElementDimension() return 0 end
function getElementInterior() return 0 end
function getElementData(e,k) return e[k] end
function isElementAttached() return false end
function isPedInVehicle() return false end
function getDistanceBetweenPoints3D(a,b,c,d,e,f) return math.sqrt((a-d)^2+(b-e)^2+(c-f)^2) end
local elements = {ped={},pickup={},marker={},object={}}
function getElementsByType(kind) return elements[kind] or {} end
-- the world: floor at z 10 everywhere, a porch roof at z 12.4 over x < 5, a wall at x = 20.3 (from x 20.3 to 21)
local function cross(a,b,level) return (a-level)*(b-level) <= 0 end
function processLineOfSight(x,y,z,ex,ey,ez)
    if x == ex and y == ey then
        local down = ez < z
        local hits = {}
        if x < 5 and cross(z,ez,12.4) then hits[#hits+1] = 12.4 end
        if cross(z,ez,10) and z >= 10 then hits[#hits+1] = 10 end -- the ground is solid from above only
        table.sort(hits,function(a,b) if down then return a > b else return a < b end end)
        if hits[1] then return true,x,y,hits[1] end
        return false
    end
    if (x-20.3)*(ex-20.3) <= 0 then -- horizontal ray through the wall's face
        local t = (20.3-x)/(ex-x)
        return true,20.3,y+(ey-y)*t,z
    end
    return false
end
local moves = {}
function triggerServerEvent(name,_,el,z,nx,ny) moves[el] = {z=z,x=nx,y=ny} end
dofile("client/ground_fix.lua")
local function run(el,kind)
    el["dyom:snap"] = kind
    elements[kind] = {el}
    timer()
    elements[kind] = {}
    return moves[el]
end

local porch = {x=2,y=0,z=11}
assert(not run(porch,"ped"),"an actor under a porch roof stays under it")
local sunk = {x=10,y=0,z=9.3}
local m = run(sunk,"ped")
assert(m and math.abs(m.z-11) < 0.01,"an actor sunk into the ground comes up onto it")
local deep = {x=3,y=0,z=6}
assert(not run(deep,"ped"),"nothing is lifted onto a roof 6 m up")
local floating = {x=2,y=0,z=11}
assert(not run(floating,"pickup"),"a pick-up under a porch roof stays under it")
local buried = {x=12,y=0,z=9.6}
m = run(buried,"pickup")
assert(m and math.abs(m.z-10.7) < 0.01,"a pick-up in the ground comes up")
local inWall = {x=20.1,y=0,z=11}
m = run(inWall,"pickup")
assert(m and m.x and m.x < 20 and m.x > 19.2,("a pick-up against a wall is pushed out (%.2f)"):format(m and m.x or 0))
print("Ground fix: roofs and ceilings left alone, sunk actors and pick-ups lifted, pick-ups out of walls passed.")
function getMarkerType() return "cylinder" end
local door={x=10,y=0,z=9.6}
local ray=processLineOfSight
processLineOfSight=function() return false end
assert(not run(door,"marker"))
processLineOfSight=ray
assert(run(door,"marker").z==10)
print("Legacy doorway cylinder waits for collision and aligns with the floor.")
