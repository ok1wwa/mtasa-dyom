-- Run from the repository root with Lua 5.1: DYOM files that used to be rejected as a whole by one value the
-- editor does not allow ("Objective #35. Invalid Radius (m).") or by an objective type MTA DYOM does not know.
local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
getResourceFromName=function() return false end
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


local function convert(obj,cars,actors)
    local m,err,entry=DyomLegacy.convert(binary(obj,cars or {},actors or {}),"Known")
    assert(m,err)
    return m,entry.skipped
end
local function noted(skipped,text)
    for _,line in ipairs(skipped) do if line:find(text,1,true) then return true end end
    return false
end
local wait={type=8,data=60000}
local function marker(x,a) return {type=2,x=x,y=0,z=10,a=a,model=1} end

-- 1. a checkpoint bigger than the editor's 20 m: DYOM's size is kept up to 60 m, anything bigger is cut to 60
local m,skipped=convert({marker(100,35),marker(200,250),wait})
assert(m.objectives[1].size==35,"a 35 m checkpoint stays 35 m")
assert(m.objectives[2].size==60 and noted(skipped,"Objective 2: "),"a 250 m checkpoint becomes 60 m, noted")
print("Big DYOM checkpoints load: up to 60 m kept, bigger ones cut to 60 m.")

-- 2. an objective type MTA DYOM does not know is skipped without shifting the stages of everything after it
local actor={x=5,z=10,model=7,gang=4,health=100,anim=-1,dist=0,spawn=2,hide=-1,weapon=24,ammo=50,accuracy=300}
m,skipped=convert({marker(100,3),{type=30,x=0,y=0,z=0},marker(150,3),marker(200,3)},{},{actor})
assert(#m.objectives==3 and noted(skipped,"unknown objective type 30"),"the unknown type is skipped and noted")
assert(m.peds[1].spawn<=#m.objectives,"the actor's stage is still a real objective")
local countdown,cskipped=convert({{type=8,x=0,y=0,z=0,data=900000000},wait})
local field
for _,f in ipairs(DyomOptions.objective("countdown")) do if f.key=="seconds" then field=f end end
assert(countdown.objectives[1].seconds==field.max and noted(cskipped,"Objective 1: "),"a countdown longer than allowed: the longest")
print("Unknown DYOM objective types are skipped without breaking the stages after them.")

-- 3. a weather change to a weather that does not exist; a car to destroy that is invulnerable (bit 4)
m,skipped=convert({{type=11,x=0,y=0,z=0,data=-1},{type=1,x=50,y=0,z=10,model=411,props=8+256,health=1000},wait})
assert(m.objectives[1].type=="changeEnvironment" and m.objectives[1].weather>=0,"an unknown weather becomes weather 0")
assert(m.objectives[2].type=="destroy" and not m.vehicles[m.objectives[2].target].proof,"the car can be destroyed")
print("A weather that does not exist and an invulnerable car to destroy no longer reject the mission.")

-- 4. an object objective with a model that is not an object (a ped / car ID) becomes a short wait
m,skipped=convert({{type=19,x=10,y=0,z=10,model=178,props=0},wait})
assert(m.objectives[1].type=="wait" and noted(skipped,"is not an object"),"not an object: skipped, noted")
print("Object objectives with a model that is not an object are skipped.")

assert(DyomLegacy.summary({"Objective 3: x","Adjusted: Objective 2: y"})
    =="1 feature(s) of this mission are not supported yet, 1 value(s) were brought into range")
assert(DyomLegacy.summary({"Adjusted: a"})=="1 value(s) were brought into range")
print("The chat says how many features are missing and how many values were brought into range.")
