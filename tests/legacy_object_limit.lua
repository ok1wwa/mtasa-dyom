-- Run from the repository root with Lua 5.1: a converted DYOM mission may hold 200 objects (100 placed plus one per
-- object objective); an editor mission stays at 100.
dofile("tests/support/coop_server.lua")
dofile("vehicles/vehicle_customization.lua")
dofile("modules/objects.lua")
local entries = {}
for i = 1, 101 do
    -- model,x,y,z,rx,ry,rz,scale,interior,spawn,hide,flags(21 = breakable+collisions+frozen),hp,arrow size,colour,name
    entries[i] = ("1337,%d,0,3,0,0,0,1,0,0,0,21,100,1,default,%s"):format(i,("41"):rep(1))
end
local function mission()
    return {name="Objects",start={x=0,y=0,z=3,rot=0,int=0},player={mapObjects="mo1|"..table.concat(entries,";")},
        peds={},vehicles={},pickups={},objectives={{type="destroyObject",text="Break it",timeLimit=0,target=101}}}
end
local legacy,err = DyomCore.clean(mission(),true)
assert(legacy, err)
assert(legacy.objectives[1].target == 101)
local editor,why = DyomCore.clean(mission())
assert(not editor and why:find("Object ID"), why)
print("Converted DYOM missions keep their objective objects past 100.")
