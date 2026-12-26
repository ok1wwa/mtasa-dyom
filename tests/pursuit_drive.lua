-- Run from the repository root with Lua 5.1: mission drivers chasing the player in a car.
local function noop() end
resourceRoot,root,localPlayer={},{},{}
DyomWanted,DyomCombat={},{}
function guiGetScreenSize() return 1920,1080 end
addEvent,addEventHandler,setTimer,addCommandHandler=noop,noop,noop,noop
local now=0
function getTickCount() return now end
dofile("modules/options.lua")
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
function getPedOccupiedVehicle(ped) return ped.car end
function getVehicleTowedByVehicle(v) return v.trailer end
function getElementBoundingBox(v)
    if not v.front then return false end
    return -1,-v.rear,-0.5,1,v.front,1
end
function getElementVelocity(e) return unpack(e.vel) end
function getElementRotation(e) return 0,0,e.h or 0 end
function setElementRotation(e,_,_,h) e.h=h end
function setElementVelocity(e,x,y,z) e.vel={x,y,z} end
function getElementAngularVelocity() return 0,0,0 end
function setElementAngularVelocity() end
function getElementType(e) return e.kind or "vehicle" end
function getElementMatrix(e)
    local rad=math.rad(e.h)
    local c,s=math.cos(rad),math.sin(rad)
    return {{c,s,0},{-s,c,e.nose},{0,0,e.up},{e.x,e.y,e.z}}
end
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
function getElementData(e,key) return type(e)=="table" and e[key] or nil end
local watchers={}
function getElementsByType() return watchers end
local onScreen=false
function getScreenFromWorldPosition() return onScreen and 1 or false end
function getCameraMatrix() return 0,0,0 end
function isLineOfSightClear() return true end
function getElementDistanceFromCentreOfMassToBaseOfModel() return 0.6 end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
local function kmh(v) local vx,vy=unpack(v.vel); return math.sqrt(vx*vx+vy*vy)*180 end
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
-- frames of 50 ms; `real` scales the speed the car really manages (a post in the way: 0)
local function frames(n,cars,mode,real,followDistance)
    for _=1,n do
        now=now+50
        for _,v in ipairs(cars) do
            dyomPursuitDrive({},v,player,dist(v,player),mode or "ram",50,followDistance)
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

-- 9. Stop behind a long vehicle, even when the player's seat is well ahead of its centre.
local lead=vehicle(0,0)
player.car,player.y=lead,3
lead.front,lead.rear=3,5
car=vehicle(0,-90)
car.front,car.rear=2.5,2
local function clearance() return lead.y-lead.rear-car.y-car.front end
frames(250,{car},"follow",nil,12.5)
assert(math.abs(clearance()-12.5)<0.15 and kmh(car)==0,"custom distance between bumpers")
frames(150,{car},"follow")
assert(math.abs(clearance()-2)<0.15 and kmh(car)==0,"bumper gap at rest: "..clearance())
local parked=car.y
lead.y=0.2
frames(20,{car},"follow")
assert(car.y==parked,"small position updates must not restart a parked escort")

-- A rolling queue below the old minimum speed, then a sudden stop.
lead.vel={0,5/180,0}
for i=1,160 do
    lead.y=lead.y+5/3.6*0.05
    player.y=lead.y+3
    frames(1,{car},"follow")
    assert(clearance()>=1.99,"ran into slow traffic")
end
assert(car.y>parked and math.abs(kmh(car)-5)<0.1,"match a crawling player")
lead.vel={0,0,0}
frames(100,{car},"follow")
assert(math.abs(clearance()-2)<0.15 and kmh(car)==0,"stop again after crawling")

-- A player braking at close range can leave less room than normal braking requires.
now=now+500 -- let the previous escort leave the convoy
car=vehicle(0,lead.y-11)
car.front,car.rear=2.5,2
car.vel={0,100/180,0}
frames(5,{car},"follow")
assert(clearance()>=1.99 and kmh(car)==0,"emergency stop")
frames(3,{car},"ram")
assert(kmh(car)>0 and clearance()<2,"switching to attack still permits ramming")

-- A sideways truck presents its side, not its long rear overhang.
player.car=vehicle(0,0,90)
player.car.front,player.car.rear=3,5
player.y=0
car=vehicle(0,-25)
car.front,car.rear=2.5,2
frames(200,{car},"follow")
assert(math.abs(-car.y-car.front-1-2)<0.15 and kmh(car)==0,"stop beside a sideways truck")

-- After the player gets out, leave room in front of the escort's bumper.
player.car=nil
frames(100,{car},"follow")
assert(math.abs(-car.y-car.front-2)<0.15 and kmh(car)==0,"stop short of a pedestrian")

-- Mixed lengths and individual gaps. Run in reverse order on alternate frames.
local function convoy(cars,n)
    for i=1,n do
        now=now+50
        local lead=player.car
        lead.y=lead.y+lead.vel[2]*2.5
        player.y=lead.y
        for j=1,#cars do
            local v=cars[i%2==0 and j or #cars+1-j]
            dyomPursuitDrive({},v,player,dist(v,player),"follow",50,v.gap,v.id)
        end
        for _,v in ipairs(cars) do
            v.x,v.y=v.x+v.vel[1]*2.5,v.y+v.vel[2]*2.5
        end
    end
end
local function truck(x,y,front,rear,gap,id)
    local v=vehicle(x,y)
    v.front,v.rear,v.gap,v.id=front,rear,gap,id
    return v
end
local function checkGap(front,back)
    local gap=front.y-front.rear-back.y-back.front
    assert(math.abs(gap-back.gap)<0.15 and kmh(back)==0,("expected %g m, got %g"):format(back.gap,gap))
end
player.car=truck(0,0,2,2)
a,b,c=truck(0,-25,6,6,3,3),truck(0,-46,6,6,5.5,2),truck(0,-85,2,3,12,1)
player.car.vel[2]=80/180
convoy({a,b,c},250)
player.car.vel[2]=0
convoy({a,b,c},400)
checkGap(player.car,a)
checkGap(a,b)
checkGap(b,c)
elements[b]=nil
convoy({a,c},200)
checkGap(a,c)

-- Tied drivers yield by actor ID. The second merges only after the first pulls ahead.
player.car=truck(0,0,2,2)
a,b=truck(-2,-40,2,2,2,1),truck(2,-40,2,2,5,2)
for i=1,300 do
    convoy({a,b},1)
    assert(math.abs(a.x-b.x)>2 or a.y-b.y>=4,"side-by-side drivers cut into each other")
end
assert(a.y>b.y and math.abs(dist(a,b)-9)<0.5,"tied drivers must form one queue")

-- Measure from a hitched trailer on both the player's truck and a mission truck.
player.car=truck(0,0,2,2)
player.car.trailer=truck(0,-9,4,6)
a=truck(0,-50,3,3,4,1)
convoy({a},240)
checkGap(player.car.trailer,a)
a.trailer=truck(0,a.y-10,5,6)
b=truck(0,-90,2,2,3,2)
convoy({a,b},240)
checkGap(a.trailer,b)
a.trailer=nil
convoy({a,b},200)
checkGap(a,b)

print("Mission drivers chase, form a convoy, allow for trailers and recover from obstacles.")

-- Recovery: on its roof for 3 s where nobody sees it, an escort far behind is put back on the road behind the
-- player, a police car is only turned back over where it lies; seen by the player, nothing happens.
local function upside(v) v.up, v.nose = -1, 0 end
local escort = vehicle(0, -400, 0)
upside(escort)
player.h = 0
onScreen = true
frames(80, {escort}, "follow")
assert(escort.up == -1 and escort.y == -400, "not while the player can see it")
onScreen = false
frames(30, {escort}, "follow")
assert(escort.h ~= nil and math.abs(escort.y - (player.y - 50)) < 1, "an escort far away is put behind the player: " .. escort.y)
local cop = vehicle(10, 150, 90)
upside(cop)
local copPed = {["dyom:police"] = {tier = 2}}
for _ = 1, 80 do now = now + 50; dyomPursuitDrive(copPed, cop, player, dist(cop, player), "ram", 50) end
assert(cop.x == 10 and cop.y == 150 and cop.z > 10, "police: turned back over where it lies, " .. cop.x .. "," .. cop.y)
print("Flipped pursuit cars are put right out of sight; escorts far behind come back behind the player.")
