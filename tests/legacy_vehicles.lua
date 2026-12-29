-- Synthetic binary fixtures exercise the real parser, converter, validator
-- and server mission loop without depending on external DYOM samples.
local ev,cmd,tm,clock=dofile("tests/support/mission_sim.lua")
dofile("server/server_legacy.lua")
-- little-endian 32-bit numbers for finite coordinates in these probes
local function int(n)
    n=(n or 0)%4294967296
    return string.char(n%256,math.floor(n/256)%256,math.floor(n/65536)%256,math.floor(n/16777216)%256)
end
local function float(x)
    if not x or x==0 then return int(0) end
    local mantissa,exponent=math.frexp(math.abs(x))
    return int((x<0 and 2147483648 or 0)+(exponent+126)*8388608+math.floor((2*mantissa-1)*8388608+0.5))
end
local function binary(obj,cars,actors,px,points)
    local out={int(6),"Cars\0test\0\0\0\0\0",int(#obj),int(#actors),int(#cars),int(0),int(0),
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
    out[#out+1]=string.rep("\0",4*(8*50+10*100))
    columns(points or {},400,"link x y z")
    return table.concat(out)
end
local function car(x,model,interior,spawn)
    return {x=x,model=model or 411,interior=interior or 0,z=10,health=1000,hide=-1,spawn=spawn}
end
local function actor(x,anim,seat,spawn)
    return {x=x,z=10,model=7,gang=4,health=100,anim=anim,dist=seat,spawn=spawn,hide=-1}
end
local function sit(seat,x,anim) return {type=22,x=x or 100,z=10,anim=anim or -6,dist=seat} end
local function tele(x,model,interior)
    local t=car(x,model,interior)
    t.type=9
    return t
end
local wait={type=8,data=60000}
local function convert(obj,cars,actors,points)
    local b=binary(obj,cars or {},actors or {},nil,points)
    local m,err,detail=DyomLegacy.convert(b,"Probe")
    assert(m,err)
    return m
end
local id=0
local function run(m,guest,failOnce)
    id=id+1
    local host={name="host"..id,kind="player",rejectOnce=failOnce}
    DyomCore.start(host,m,false,guest and {guest} or {})
    tm[1200]()
    local s=DyomCore.running[host]
    assert(s.idx==1)
    return s,host
end
local function marker(x) return {type=2,x=x,z=10,a=3,model=1} end
for seat=0,3 do
    local obj=tele(150,560)
    obj.ammo=seat
    local m=convert({obj,wait})
    local bytes=binary({obj,wait},{},{})
    local s,h=run(m)
    tm[150]()
    assert(DyomLegacy.parse(bytes).objectives[1].ammo==seat)
    assert(m.objectives[1].seat==seat and h.seat==seat and h.car==s.vehs[1] and s.idx==2)
end
-- Car (type 1) waits for completed entry. A confirmed passenger is valid
-- in Legacy and the next marker still requires the objective vehicle.
local entry=tele(136,560)
entry.type=1
local carRun,rider=run(convert({entry,marker(185),wait},{},{actor(136,-6,0)}))
local objectiveCar=carRun.vehs[1]
assert(warpPedIntoVehicle(rider,objectiveCar,2))
source=objectiveCar
ev.onVehicleStartEnter(rider,2)
tm[150]()
assert(carRun.idx==1)
ev.onVehicleEnter(rider,2)
tm[150]()
assert(carRun.idx==2 and carRun.m.legacyInfo.markerCars[2]==1)
objectiveCar.x=185
tm[150]()
assert(carRun.idx==3)
local trip=tele(150,560)
trip.ammo,trip.props=3,512
-- A hidden actor must neither reserve the wheel nor break conversion when
-- another actor has already claimed that seat.
do
    local hidden,visible=actor(150,-6,0),actor(150,-6,0)
    hidden.hide=0
    for _,pair in ipairs({{visible,hidden},{hidden,visible}}) do
        local m=convert({trip,wait},{},pair)
        local driver=pair[1]==visible and 1 or 2
        assert(m.peds[driver].vehicle==1 and m.peds[3-driver].vehicle==0)
    end
    local m=convert({wait,wait},{car(100)},{actor(100,-5,3)})
    assert(m.peds[1].vehicle==1 and m.peds[1].seat==1)
end

-- A chase belongs to the designated driver, not to an earlier occupant.
do
    local first=actor(101,-6,0)
    first.hide=1
    local s=run(convert({wait,wait},{car(101,560)},{first,actor(101,-6,-5,1)}))
    assert(s.vehs[1][0]==s.peds[1] and not s.peds[1]["dyom:chaseFar"])
    removePedFromVehicle(s.peds[1])
    tm[60000]()
    assert(s.vehs[1][0]==s.peds[2] and s.peds[2]["dyom:chaseFar"])
end

-- Reusing the car for a different driver must preserve both commands.
do
    local first=actor(101,-6,-4)
    first.hide=1
    local s=run(convert({wait,wait},{car(101,560)},{first,actor(101,-6,-5,1)}))
    assert(s.peds[1]["dyom:chaseFar"] and s.m.peds[1].driveMode=="attack player")
    removePedFromVehicle(s.peds[1])
    tm[60000]()
    assert(s.peds[2]["dyom:chaseFar"] and s.m.peds[2].driveMode=="follow player")
    first.dist=-999
    local points={{},{x=175,z=10},{x=275,z=10}}
    for _,action in ipairs({-6,-5}) do
        s=run(convert({wait,wait},{car(101,560)},{first,actor(101,action,-998,1)},points))
        assert(s.vehicleRoutes[s.vehs[1]].points[1][1]==175)
        removePedFromVehicle(s.peds[1])
        tm[60000]()
        assert(s.vehicleRoutes[s.vehs[1]].points[1][1]==275)
    end
end

-- A delayed exit must not eject a later occupant from a reused car.
do
    local first=actor(101,-5,0)
    first.hide=1
    local s=run(convert({wait,wait},{car(101,560)},{first,actor(101,-5,0,1)}))
    local firstExit=tm[1500]
    removePedFromVehicle(s.peds[1])
    tm[60000]()
    local exit,leaving=DyomCore.exitActor,nil
    DyomCore.exitActor=function(_,ped) leaving=ped end
    firstExit()
    assert(not leaving)
    tm[1500]()
    assert(leaving==s.peds[2])
    DyomCore.exitActor=exit
end

-- MTA can report the host as occupant while the door is still opening.
do
    local s,h=run(convert({tele(130,560),wait}))
    source=s.vehs[1]
    assert(warpPedIntoVehicle(h,source,0))
    ev.onVehicleStartEnter(h,0)
    tm[150]()
    assert(s.idx==1)
    ev.onVehicleEnter(h,0)
    tm[150]()
    assert(s.idx==2)
end

-- A transient warp refusal must not give the driver's seat to the host
-- or permanently strand the driver beside the mission vehicle.
do
    local spawn=createPed
    function createPed(...)
        local ped=spawn(...)
        ped.rejectOnce=true
        return ped
    end
    for _,action in ipairs({-6,-4}) do
        local s,h=run(convert({tele(150,560),wait},{},{actor(150,action,0)}))
        tm[150]()
        assert(h.seat==1 and not s.peds[1].car)
        clock.now=clock.now+(action==-4 and 12001 or 250)
        tm[250]()
        clock.now=clock.now+250
        tm[250]()
        assert(s.vehs[1][0]==s.peds[1])
    end
    createPed=spawn
    local s=run(convert({trip,wait},{},{actor(150,-4,0)}))
    s.failed=true
    clock.now=clock.now+12001
    tm[250]()
    assert(not s.peds[1].car)
end

for _,action in ipairs({-4,-6}) do
    local m=convert({trip,wait,wait},{},{actor(150,action,0,0)})
    local s,h=run(m)
    tm[150]()
    assert(h.seat==3 and h.driveby and s.idx==2)
    if action==-4 then
        assert(DyomLegacy.reservedSeats(s,h.car)[0])
    else
        assert(h.car[0]==s.peds[1])
    end
    local blocked=false
    function cancelEvent() blocked=true end
    source=h.car
    ev.onVehicleStartExit(h)
    assert(blocked)
    tm[60000]()
    assert(h.driveby and s.idx==3)
end

-- Keep the mission vehicle even across several markers, passengers included.
local m=convert({trip,marker(200),marker(210),wait},{car(200)},{actor(150,-6,0),actor(150,-6,1,1)})
local s,h=run(m)
tm[150]()
local target=h.car
assert(target==s.vehs[2] and target[1]==s.peds[2] and h.seat==3)
removePedFromVehicle(h)
h.x=200
tm[150]()
assert(s.idx==2)
warpPedIntoVehicle(h,s.vehs[1],0)
tm[150]()
assert(s.idx==2)
removePedFromVehicle(h)
warpPedIntoVehicle(h,target,3)
source=target
ev.onVehicleEnter(h)
target.x=200
tm[150]()
assert(s.idx==3)
target.blown=true
tm[150]()
assert(s.failed)

-- Re-evaluate the live objective car when an actor spawns. Two hosts
-- sharing the same converted mission can pick different cars.
local shared=convert({trip,marker(240),wait},{car(200,560)},{actor(202,-6,1,1)})
local moved,driver=run(shared)
moved.vehs[2].x=202
tm[150]()
assert(moved.peds[1].car==moved.vehs[2] and driver.car==moved.vehs[2])
local still=run(shared)
tm[150]()
assert(still.peds[1].car==still.vehs[1] and shared.peds[1].vehicle==1)

-- Guests may ride with the host and a non-player driver.
local passenger={kind="player",name="Rider"}
local gate=marker(195)
gate.type=4
s,h=run(convert({trip,gate,wait},{},{actor(150,-6,0)}),passenger)
tm[150]()
assert(warpPedIntoVehicle(passenger,h.car,2))
source=h.car
ev.onVehicleEnter(passenger,2)
h.car.x=195
tm[150]()
assert(s.idx==3 and passenger.car==h.car)

-- One transient refusal should succeed on retry. Do not select unrelated
-- objective cars, cars in other interiors, or vehicles outside the 999 m radius.
for _,o in ipairs({sit(1),tele(120)}) do
    s,h=run(convert({o,wait},{car(120)}),nil,true)
    if o.type==9 then tm[150]() end
    assert(not h.car and s.idx==1)
    tm[150]()
    assert(h.car and s.idx==2)
end
for _,row in ipairs({car(2100),car(101,411,1)}) do
    s,h=run(convert({sit(1),wait},{row}))
    assert(s.failed and not h.car)
end
s,h=run(convert({sit(0),wait},{car(101,411,1),car(103,411,0)},{actor(101,-6,0)}))
assert(s.peds[1].car==s.vehs[2] and h.car==s.vehs[2] and h.seat==1)
s,h=run(convert({wait,sit(1),wait},{car(101),car(150)}))
s.vehs[1].x,s.vehs[2].x=240,105
tm[60000]()
assert(h.car==s.vehs[1])
s,h=run(convert({tele(112),tele(155),{type=7,x=113,z=10,model=7,health=200},sit(1),wait},{car(119)}))
tm[150]();tm[150]();tm[150]()
assert(h.car==s.vehs[1] and h.hp==200 and DyomOptions.healthLimit(h)==200)

-- Disabling a slot cannot silently skip a seat action. A missing passenger
-- slot cannot convert the player to a driver.
s,h=run(convert({wait,sit(1),wait},{car(105)}),{kind="player",name="guest"})
s.downed[h]=true
tm[60000]();tm[150]()
assert(s.idx==2 and not h.car)
s.downed[h]=nil
tm[150]()
assert(s.idx==3 and h.seat==1)
s,h=run(convert({sit(1),wait},{car(105)},{actor(105,-6,1)}))
clock.now=clock.now+3000
tm[150]()
assert(s.failed and not h.car)

local approached,door=false,nil
function triggerClientEvent(_,event,_,data)
    if event=="dyom:playerRoute" then approached,door=data.boardCar,data.seat end
end
s,h=run(convert({sit(1,105,-4),wait},{car(105,560)}))
assert(not h.car and not approached)
clock.now=clock.now+1100
tm[150]()
assert(not h.car and approached==s.vehs[1] and door==1)
assert(warpPedIntoVehicle({kind="player"},approached,1))
tm[150]()
assert(not h.car and door==2)
DyomPedSync.atDoor=function() return true end
tm[150]()
assert(h.seat==2 and s.idx==2)
-- Begin the action with the first camera shot. The seat action still uses
-- the active mission car from the preceding stage.
local shot={type=6,x=100,y=-20,a=15,data=4000}
for _,anim in ipairs({-4,-6}) do
    s,h=run(convert({sit(1,100,anim),shot,wait},{car(103)}))
    assert(not h.car)
    tm[50]()
    assert(s.idx==2)
    if anim==-4 then
        assert(not h.car)
        clock.now=clock.now+1100
        tm[150]()
    end
    assert(h.car==s.vehs[1] and h.seat==1)
    DyomCore.advance(h)
    assert(s.idx==3)
end
s,h=run(convert({tele(105,560),sit(1),shot,wait}))
tm[150]();tm[50]()
assert(h.car==s.vehs[1] and h.seat==1 and s.idx==3)

-- A sequence skip must wait for filmed boarding, even if MTA rejects the
-- first warp. The following countdown and the next shot remain separate.
do
    local partner={name="Passenger",kind="player"}
    s,h=run(convert({sit(1,100,-4),shot,shot,wait,shot},{car(103)}),partner,true)
    tm[50]()
    local seq=s.lastObjective.shot.sequence
    client,source=partner,resourceRoot
    ev["dyom:skipCutscene"]("tap",seq,s.lastObjective.ticket)
    ev["dyom:skipCutscene"]("hold",seq)
    assert(s.idx==2 and not s.cutsceneSequence.heldAt and h.rejectOnce)
    client=h
    ev["dyom:skipCutscene"]("hold",seq)
    clock.now=clock.now+1000
    ev["dyom:skipCutscene"]("sequence",seq)
    assert(s.idx==2 and s.shotEnding and not h.car)
    tm[150]()
    assert(s.idx==4 and h.car==s.vehs[1] and h.seat==1 and getElementAlpha(partner)==255)
end

-- A cutscene can temporarily park a guest at its camera. Leaving the
-- host's vehicle must not cost the guest their separate car.
local guest={name="Guest driver",kind="player"}
s,h=run(convert({tele(130,560),sit(0,130,-5),shot,wait},{car(200)}),guest)
assert(warpPedIntoVehicle(guest,s.vehs[1],0))
tm[150]();tm[50]()
assert(s.idx==3 and not h.car)
DyomCore.advance(h)
assert(s.idx==4 and guest.car==s.vehs[1] and guest.seat==0)

-- Model-based collect effects apply to each player.
for _,model in ipairs({1240,1242,370,1247}) do
    for _,coop in ipairs({false,true}) do
        local bribes,guest=0,{name="guest",kind="player"}
        DyomWanted={bribe=function() bribes=bribes+1 end}
        s,h=run(convert({{type=3,model=model,x=100,z=10},wait}),coop and guest)
        h.hp,guest.hp=25,25
        if coop or model==370 then
            ev.onColShapeHit(h,true)
            if coop then ev.onColShapeHit(guest,true) end
            tm[150]()
        else
            ev.onPickupHit(h)
            tm[100]()
        end
        assert(s.idx==2)
        for _,player in ipairs(coop and {h,guest} or {h}) do
            if model==1240 then assert(player.hp==100)
            elseif model==1242 then assert(player.armor==100)
            elseif model==370 then assert(player.jet)
            else assert(bribes==(coop and 2 or 1)) end
        end
    end
end

-- Machinal rift (DYOM8.dat): a jetpack below ground is followed by a
-- four-second shot. The server zone must work even without a native pickup.
do
    local create,send,equip,sphere=createPickup,triggerClientEvent,setPedWearingJetpack,createColSphere
    local visible={}
    function createPickup() error("jetpack depends on a native pickup") end
    function createColSphere(x,y,z,r) return {kind="colshape",x=x,y=y,z=z,r=r} end
    function triggerClientEvent(p,event,_,shape,show,kind,model)
        if event=="dyom:personalPickup" then
            assert(kind==3 and model==370)
            visible[p]=show and shape or false
        end
    end
    function setPedWearingJetpack(p,state)
        if state and p.reject then return false end
        equip(p,state)
        return true
    end
    local m=convert({{type=3,model=370,ammo=9999,x=268.846,y=1883.664,z=-30.094,color=1},
        {type=6,x=266.12,y=1885.58,a=-30.791,data=4005},wait})
    assert(m.objectives[2].type=="cutscene" and m.objectives[2].seconds==4.005,"the cutscene keeps its milliseconds")
    for _,coop in ipairs({false,true}) do
        local guest=coop and {name="guest",kind="player"}
        local s,h=run(m,guest)
        local shape=assert(visible[h])
        assert(shape.x==268.846 and shape.y==1883.664 and shape.z==-30.094)
        assert(shape.dim==s.dim and shape.int==0 and #s.pickupPointers[shape]==2)
        setElementPosition(h,shape.x,shape.y,shape.z)
        h.reject=true
        ev.onColShapeHit(h,true)
        tm[150]()
        assert(visible[h]==shape and not h.jet and s.idx==1)
        h.reject=nil
        ev.onColShapeHit(h,true)
        tm[150]()
        assert(h.jet and visible[h]==false)
        if guest then
            assert(s.idx==1 and visible[guest]==shape and not guest.jet)
            setElementPosition(guest,shape.x,shape.y,shape.z)
            guest.int=1
            ev.onColShapeHit(guest,true)
            guest.int=0
            ev.onColShapeHit(guest,false)
            assert(visible[guest]==shape and not guest.jet)
            ev.onColShapeHit(guest,true)
            tm[150]()
            assert(guest.jet and visible[guest]==false)
        end
        assert(s.idx==2 and not isElement(shape))
        tm[4005]() -- DYOM keeps the cutscene length in milliseconds
        assert(s.idx==3 and h.jet and (not guest or guest.jet))
    end
    createPickup,triggerClientEvent,setPedWearingJetpack,createColSphere=create,send,equip,sphere
end

-- A late completion of the previous walk cannot finish the next one.
do
    local m=convert({wait,wait,wait})
    for i=1,2 do m.objectives[i]={type="legacyWalk",path="10,0,0",gait=1,timeLimit=0} end
    local s,h=run(m)
    source,client=resourceRoot,h
    local first=s.legacyWalkId
    assert(first)
    ev["dyom:legacyWalkDone"](first)
    assert(s.idx==2 and s.legacyWalkId~=first)
    ev["dyom:legacyWalkDone"](first)
    assert(s.idx==2)
    ev["dyom:legacyWalkDone"](s.legacyWalkId)
    assert(s.idx==3)
    client=nil
end

local hidden=marker(132)
hidden.model,hidden.color=5,-1
function createMarker() error("unexpected visible marker") end
function createBlip() error("unexpected blip") end
s,h=run(convert({hidden,wait}))
h.x=132
tm[150]()
assert(s.idx==2)
print("Binary Legacy Telecar, occupants, marker continuity, health and player seat actions passed.")
