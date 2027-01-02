-- Run from the repository root. The sequence of a vehicle: routes one after another, objectives, loops, stops, retries,
-- validation, and the editor's side of it.
math.atan2=math.atan2 or function(y,x) return math.atan(y,x) end
unpack=unpack or table.unpack
local events,_,timers,clock=dofile("tests/support/mission_sim.lua")
dofile("server/server_carrec.lua")
local D,C,VS=DyomOptions,DyomCarrec,DyomVehicleSequence
DyomPedSync={initial=function() end}
function getElementSyncer() return false end
function isVehicleOnGround() return true end
function setElementRotation() end
-- recordings: straight lines, each from where the one before it ends
local function line(from,to,loop)
    return (assert(C.encodeRoute({x=from,y=0,z=10,rz=270},{{to,0,10}},{speed=10,loop=loop})))
end
local first,second,around=line(0,100),line(100,220),line(220,260,true)
local function drive(rec,extra)
    local step={kind="drive",objective=0,seconds=0,routeLoop=false,routeScale=100,routeSpeed=30,routePoints="",routeRec=rec}
    for k,v in pairs(extra or {}) do step[k]=v end
    return step
end

-- what the server accepts
local car={model=411}
local clean=assert(D.readVehicleActions({drive(second,{junk=1}),{kind="stop",seconds=2.5}},car))
assert(#clean==2 and clean[1].drivePath~="" and not clean[1].junk and clean[2].objective==0)
local function refused(actions,row,text)
    local ok,reason=D.readVehicleActions(actions,row or car); assert(not ok and reason:find(text),reason)
end
refused({drive("")},nil,"Draw or record")
refused({drive("cr1|nonsense")},nil,"invalid route")
refused({{kind="move"}},nil,"unknown action")
refused({drive(around,{routeLoop=true}),drive(second)},nil,"Step 2 needs an objective")
refused({drive(second)},{model=411,drivePath="0,0,0;1,0,0",routeLoop=true},"Step 1 needs an objective")
assert(D.readVehicleActions({drive(around,{routeLoop=true}),drive(second,{objective=3})},car))

-- a mission session with one car and its driver
local function session(row)
    local host={kind="player",name="Host",dim=5}
    local vehicle={kind="vehicle",model=411,x=0,y=0,z=10,dim=5,hp=1000}
    local driver={kind="ped",dim=5}
    warpPedIntoVehicle(driver,vehicle,0)
    row.spawn,row.hide=0,0
    local s={player=host,members={},idx=1,dim=5,all={},peds={driver},vehs={vehicle},routeDrivers={},vehicleRoutes={},
        m={peds={{leaveAfterRoute=true}},vehicles={row},objectives={{},{},{},{},{}}}}
    DyomCore.running[host]=s
    return s,vehicle,driver
end
local function tick(ms)
    for _=1,math.max(1,math.floor((ms or 250)/250)) do clock.now=clock.now+250; timers[250](); timers[200]() end
end
local function playing(s) local route=s.vehicleRoutes[s.vehs[1]]; return route and route.recording and route.recording.routeRec end
local left=0
DyomCore.exitActor=function() left=left+1 end

local row={actions=assert(D.readVehicleActions({drive(second,{seconds=1}),{kind="stop",objective=0,seconds=3},drive(around,{objective=3,routeLoop=true}),
    drive(line(220,300),{objective=4})},car))}
local s,vehicle,driver=session(row)
assert(DyomCore.setVehicleRoute(s,vehicle,{routeRec=first,routeScale=100,routeSpeed=30}))
tick(2000); assert(playing(s)==first,"the vehicle's own route goes first")
tick(13000); assert(s.vehicleRoutes[vehicle] and playing(s)==second,"the second route starts where the first one ended")
assert(left==0,"the driver stays while there are steps to come")
tick(17000); assert(not playing(s))
tick(5000); assert(not playing(s),"the next step waits for its objective")
s.idx=3; tick(); assert(playing(s)==around)
tick(30000); assert(playing(s)==around,"a loop goes on")
s.idx=4; tick(250); assert(playing(s)==around,"the lap is driven to its end")
for _=1,80 do tick(); if playing(s)~=around then break end end
tick(500); assert(playing(s)==row.actions[4].routeRec)
assert(left==0); tick(20000)
assert(not playing(s) and left==1,"after the last step the driver may leave")

-- a respawn point in the middle of a stop, and during a route
s,vehicle=session({actions=row.actions})
tick(500); local saved=VS.capture(s,clock.now); assert(saved[1].delay and saved[1].next==1)
tick(1000); assert(playing(s)==second)
saved=VS.capture(s,clock.now); s.carSteps=nil
VS.restore(s,saved,clock.now); tick(); assert(playing(s)==second and s.carSteps[1].next==2,"it is not started again")

-- a test from objective 4 begins with the step of objective 4
s=session({actions=row.actions}); s.idx,s.testFrom=4,4
tick(500); assert(playing(s)==row.actions[4].routeRec)

-- without a driver it waits, and says so in a test
local said
function outputChatBox(text) said=text end
s,vehicle,driver=session({actions={drive(second)}}); s.draftTest=true
function isPedDead(e) return e.dead==true end
driver.dead=true
tick(1000); assert(not playing(s) and said and said:find("seat an actor") and not s.failed)
driver.dead=nil; tick(); assert(playing(s)==second)
for host in pairs(DyomCore.running) do DyomCore.running[host]=nil end

-- the editor: each route begins where the one before it ends
function dyomObjectiveRecordingSpec(c)
    local own=C.info(c.routeRec)
    return {model=c.model,x=own and own.finish[2] or c.x,y=c.y,z=c.z,rot=c.rot}
end
dofile("client/vehicle_sequence.lua")
local E=DyomVehicleSequenceEditor
local placed={model=411,x=0,y=0,z=10,rot=270,routeRec=first,drivePath="x",actions={drive(second),{kind="stop",objective=2,seconds=5},drive(line(500,600))}}
assert(math.abs(E.startOf(placed,1).x-100)<0.1 and math.abs(E.startOf(placed,2).x-220)<0.1 and math.abs(E.startOf(placed,3).x-220)<0.1)
local label,state=E.describe(placed,1,placed.actions[1]); assert(label:find("Route · 120 m") and state:find(" s$"))
label,state=E.describe(placed,2,placed.actions[2]); assert(label=="Obj. 2: Stop" and state=="5 s")
label,state=E.describe(placed,3,placed.actions[3]); assert(state=="Starts 280 m away")

local list,form,drawn,refreshed
function dyomOpenActorActions(_,queue,edit,place,changed,back,selection,opts) list={queue=queue,edit=edit,place=place,back=back,selection=selection,opts=opts} end
function dyomOpenInspector(title,fields,step,apply,_,cancel,extra) form={title=title,step=step,apply=apply,cancel=cancel,extra=extra} end
function dyomCloseInspector() end
function dyomCameraBusy() return false end
DyomVehicleDraw={draw=function(owner,spec,_,done) drawn={owner=owner,spec=spec,done=done}; return true end}
local hidden=0
placed.actions=nil
E.open(1,placed,{refresh=function() refreshed=true end,say=error,hide=function() hidden=hidden+1 end,show=function() hidden=hidden-1 end,
    valid=function() return true end},nil,function() list=nil end)
assert(list.opts.adds[1][1]=="drive" and list.opts.placeKind=="drive")
list.edit(nil,"drive")
local ok,reason=form.apply({objective=0,seconds=0}); assert(ok==false and reason:find("Draw or record") and #list.queue==0)
local _,_,go=form.extra.run({objective=2,seconds=1,routeLoop=true,routeScale=100})
go(); assert(hidden==1 and math.abs(drawn.spec.x-100)<0.1,"drawn from the end of the vehicle's own route")
drawn.done({routeRec=second,routePoints="p",drivePath="d",routeLoop=true,routeSpeed=40,routeScale=100})
assert(hidden==0 and form.step.objective==2 and form.step.routeRec==second,"the form comes back with the route")
local _,_,back=form.apply({objective=2,seconds=1,routeLoop=true,routeScale=100}); back()
assert(#placed.actions==1 and refreshed and list.selection==1)
list.edit(nil,"stop")
ok,reason=form.apply({objective=0,seconds=4}); assert(ok==false and reason:find("loops") and #placed.actions==1)
assert(form.apply({objective=3,seconds=4})~=false and #placed.actions==2)
list.back(); assert(not list and #placed.actions==2)
-- steps follow their objectives when those are moved
dofile("modules/objects.lua")
dofile("client/editor_workflow.lua")
local groups={peds={},pickups={},objects={},settings={{player={}}},objectives={{type="countdown"},{type="message"},{type="countdown"}},
    vehicles={{model=411,spawn=0,hide=0,survive=0,actions={drive(second,{objective=1}),{kind="stop",objective=3,seconds=1}}}}}
assert(DyomEditorWorkflow.reorder(groups,"objectives",{2,3,1}))
assert(groups.vehicles[1].actions[1].objective==3 and groups.vehicles[1].actions[2].objective==2)
print("Vehicle sequences: order, objectives, loops, stops, respawn points, tests, checks and the editor passed.")
