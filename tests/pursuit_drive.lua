-- Run from the repository root with Lua 5.1: mission drivers chasing the player in a car.
local function noop() end
resourceRoot,root,localPlayer={},{},{}
DyomWanted,DyomCombat={},{}
function guiGetScreenSize() return 1920,1080 end
addEvent,addEventHandler,setTimer,addCommandHandler=noop,noop,noop,noop
local now=0
function getTickCount() return now end
dofile("client/wanted_ai.lua")

local elements={}
local function vehicle(x,y,h) local v={x=x,y=y,z=10,h=h or 0,vel={0,0,0},ground=true,up=1,nose=0}; elements[v]=true; return v end
function isElement(e) return elements[e]==true end
local player={x=0,y=200,z=10,kind="ped",vel={0,0,0}}
elements[player]=true
local walls={}            -- [heading] = true: blocked that way (from anywhere)
local walled=nil          -- function(x,y,tx,ty) -> blocked
local drop=false
function getElementPosition(e) return e.x,e.y,e.z end
function getPedOccupiedVehicle() return nil end
function getElementVelocity(e) return unpack(e.vel) end
function getElementRotation(e) return 0,0,e.h or 0 end
function setElementRotation(e,_,_,h) e.h=h end
function setElementVelocity(e,x,y,z) e.vel={x,y,z} end
function getElementAngularVelocity() return 0,0,0 end
function setElementAngularVelocity() end
function getElementType(e) return e.kind or "vehicle" end
function getElementMatrix(e) return {{1,0,0},{0,1,e.nose},{0,0,e.up},{e.x,e.y,e.z}} end
function isVehicleOnGround(v) return v.ground end
function setPedControlState() end
function setPedAnalogControlState() end
function getVehicleEngineState() return true end
function processLineOfSight(x1,y1,_,x2,y2)
    if walled and walled(x1,y1,x2,y2) then return true,x2,y2,0,{} end
    local h=(-math.deg(math.atan2(x2-x1,y2-y1)))%360
    for blocked in pairs(walls) do if math.abs(((h-blocked+180)%360)-180) < 5 then return true,x2,y2,0,{} end end
    return false
end
function getGroundPosition() return drop and 0.5 or 9.4 end
function getWaterLevel() return false end
local function kmh(v) local vx,vy=unpack(v.vel); return math.sqrt(vx*vx+vy*vy)*180 end
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
-- frames of 50 ms; `real` scales the speed the car really manages (a post in the way: 0)
local function frames(n,cars,mode,real)
    for _=1,n do
        now=now+50
        for _,v in ipairs(cars) do
            dyomPursuitDrive({},v,player,dist(v,player),mode or "ram",50)
            local k=real and real(v) or 1
            v.vel={v.vel[1]*k,v.vel[2]*k,v.vel[3]}
            v.x,v.y=v.x+v.vel[1]*50*0.05,v.y+v.vel[2]*50*0.05
        end
    end
end

-- 1. far behind: flat out
local car=vehicle(0,-2000)
frames(100,{car})
assert(kmh(car) > 115, "far behind: flat out, "..kmh(car))

-- 2. in the air, on its side or standing on end: left to physics
car.ground=false; car.vel={0.3,0.4,-0.2}
frames(3,{car})
assert(car.vel[1]==0.3 and car.vel[3]==-0.2,"airborne")
car.ground=true; car.up=0.1; car.vel={0.01,0.02,0}
frames(3,{car})
assert(car.vel[2]==0.02,"flipped: no more chasing")
car.up=1; car.nose=0.9
frames(3,{car})
assert(car.vel[2]==0.02,"on end: no driving")
car.nose=0

-- 3. a wall straight ahead: it turns to one side and keeps to it (no weaving)
car=vehicle(0,0); player.x,player.y=0,400
frames(40,{car})
walls[0]=true
local sides={}
for _=1,10 do
    frames(1,{car})
    local d=((car.h+180)%360)-180
    if d~=0 then sides[d>0 and 1 or -1]=true end
end
assert(next(sides) and not (sides[1] and sides[-1]),"keeps to one side of the wall")
walls={}

-- 4. a ledge everywhere ahead: it brakes instead of driving off
drop=true
for _=1,40 do frames(1,{car}) end
assert(kmh(car) <= 11, "stopped at the ledge, "..kmh(car))
drop=false

-- 5. at speed it cannot pivot
car=vehicle(0,-3000); player.x,player.y=0,400
frames(100,{car})
local before=car.h
player.x,player.y=3000,-3000
frames(1,{car})
local turned=math.abs(((car.h-before+180)%360)-180)
assert(turned > 0 and turned < 2, "at speed about 1 degree in 50 ms, "..turned)

-- 6. hits a post that does not give way: no pushing on, it backs off, then drives on
car=vehicle(0,-500,0); player.x,player.y=0,400
frames(60,{car})
local blocked=true
frames(8,{car},"ram",function(v) return (blocked and v.vel[2] > 0) and 0 or 1 end)
assert(car.vel[2] < 0,"backing off the post")
blocked=false
frames(30,{car})
assert(car.vel[2] > 0 and kmh(car) > 20,"driving on afterwards")

-- 7. three cars after one player: a line behind them, not a scrum for the spot behind the player
player.x,player.y,player.vel=0,0,{0,0.2,0}
local a,b,c=vehicle(0,-30),vehicle(3,-35),vehicle(-3,-40)
for _=1,400 do
    now=now+50
    player.y=player.y+0.2*50*0.05
    for _,v in ipairs({a,b,c}) do
        dyomPursuitDrive({},v,player,dist(v,player),"follow",50)
        v.x,v.y=v.x+v.vel[1]*50*0.05,v.y+v.vel[2]*50*0.05
    end
end
local order={a,b,c}
table.sort(order,function(p,q) return dist(p,player)<dist(q,player) end)
assert(dist(order[1],player) < 20,"the first follows the player")
assert(dist(order[2],order[1]) > 6 and dist(order[3],order[2]) > 6,"the others keep a gap to the car ahead")
assert(dist(order[3],player) > dist(order[2],player)+5,"in a line")

-- 8. the player out of sight behind a block: it drives the road route instead of straight at the block
player.x,player.y,player.vel=0,300,{0,0,0}
car=vehicle(0,0,0)
walled=function(x1,y1,x2,y2) return y1 < 150 and y2 > 150 and math.abs(x1) < 100 and math.abs(x2) < 100 end
DyomPaths={isReady=true,carRoute=function() return {{0,0,10},{120,20,10},{120,280,10},{0,300,10}} end}
frames(10,{car})
assert(car.h > 270 or car.h < 90,"still forward")
assert(((car.h+180)%360)-180 < -5,"turning right toward the road round the block, "..car.h)
DyomPaths=nil; walled=nil

print("Mission drivers chase hard, keep a line, drive round blocks, back off posts and do not drive flipped.")
