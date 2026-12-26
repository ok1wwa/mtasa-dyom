-- Run from the repository root with Lua 5.1: an objective's target that "sits in car" (DYOM2's Ballas bomber pilot)
-- gets its car, its seat and the car's route like any actor; it used to stand on foot where the car was (in mid-air
-- for a plane), and the plane was left without a pilot. A seat an actor already has makes it take another one.
local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
getResourceFromName=function() return false end
function getVehicleType(v) local model=type(v)=="number" and v or (type(v)=="table" and v.model) or 0
    return (model==511 or model==553) and "Plane" or "Automobile" end
dofile("modules/objects.lua")
dofile("modules/wanted.lua")
dofile("modules/traffic.lua")
dofile("server/server_objects.lua")
dofile("server/server_wanted.lua")
dofile("server/server_traffic.lua")
dofile("server/server_legacy.lua")
local function int(n)
    n=(n or 0)%4294967296
    return string.char(n%256,math.floor(n/256)%256,math.floor(n/65536)%256,math.floor(n/16777216)%256)
end
local function float(x)
    if not x or x==0 then return int(0) end
    local mantissa,exponent=math.frexp(math.abs(x))
    return int((x<0 and 2147483648 or 0)+(exponent+126)*8388608+math.floor((2*mantissa-1)*8388608+0.5))
end
local function binary(obj,cars,actors,px,points,pickups,objects)
    local out={int(6),"Cars\0test\0\0\0\0\0",int(#obj),int(#actors),int(#cars),int(#(pickups or {})),int(#(objects or {})),
        int(0),int(12),int(0),int(0),int(6),int(0),
        float(px or 100),float(0),float(10),float(0),int(0),int(7),int(0),int(0),int(100)}
    local function columns(rows,n,fields)
        for key in fields:gmatch("%S+") do
            local write=(key=="x" or key=="y" or key=="z" or key=="a") and float or int
            for i=1,n do out[#out+1]=write(rows[i] and rows[i][key]) end
        end
    end
    columns(obj,100,"x y z a interior type model data ammo color props health accuracy timeLimit anim dist")
    out[#out+1]=string.rep("\0",100)
    columns(actors,100,"model gang x y z a interior weapon ammo props health accuracy spawn hide live anim dist")
    columns(cars,50,"model c1 c2 x y z a interior health props spawn hide live")
    columns(pickups or {},50,"model ammo mode x y z spawn hide")
    for _,key in ipairs({"model","x","y","z","rx","ry","rz","interior","spawn","hide"}) do
        local write=(key=="model" or key=="interior" or key=="spawn" or key=="hide") and int or float
        for i=1,100 do out[#out+1]=write((objects or {})[i] and objects[i][key]) end
    end
    columns(points or {},400,"link x y z")
    return table.concat(out)
end


local wait={type=8,data=60000}
-- route points 0 -> 1 -> 2 (DYOM's shared table; link = the next point, -1 ends the chain)
local points={{link=1,x=1000,y=0,z=140},{link=2,x=1500,y=0,z=140},{link=-1,x=2000,y=0,z=140}}
-- a Beagle in the sky from the second objective on (DYOM index 1), and the bomber target at the third
local bomber={model=511,x=500,y=0,z=140,a=90,interior=0,health=1000,props=0,spawn=1,hide=-1}
local target={type=5,x=501,y=0,z=141,a=90,model=103,anim=-6,dist=-1000,health=100,data=0,ammo=0,props=0}
local m,err,entry=DyomLegacy.convert(binary({wait,wait,target,wait},{bomber},{},nil,points),"Bomber")
assert(m,err)
local row,id
for i,p in ipairs(m.peds) do if p.name:find("Target") then row,id=p,i end end
assert(row and row.vehicle==1 and row.seat==0,"the target pilots the Beagle")
local driver=m.legacyInfo.drivers[id]
assert(driver and driver.vehicle==1 and driver.route,"and flies the route")
print("A kill target that sits in a plane pilots it and flies its route.")

-- an actor already at the wheel at the same time: the target takes a passenger seat
local pilot={x=500,z=140,model=102,gang=24,health=100,anim=-6,dist=0,spawn=1,hide=-1,weapon=0,ammo=0,accuracy=50}
m,err,entry=DyomLegacy.convert(binary({wait,wait,target,wait},{bomber},{pilot},nil,points),"Bomber2")
assert(m,err)
for _,p in ipairs(m.peds) do if p.name:find("Target") then row=p end end
assert(row.vehicle==1 and row.seat==1,"seat 0 is the actor's: the target sits beside it")
local said
for _,line in ipairs(entry.skipped) do said=said or line:find("the target takes seat 1",1,true) end
assert(said,"noted")
print("A target whose seat is taken sits in a free one instead of rejecting the mission.")
