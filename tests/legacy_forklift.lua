-- Lua 5.1. Translate Legacy cargo and run the real object spawn and client physics handlers.
local events,_,timers=dofile("tests/support/mission_sim.lua")
dofile("vehicles/vehicle_doors.lua")
dofile("modules/objects.lua")
dofile("server/server_legacy.lua")
dofile("server/server_objects.lua")
local function prop(model,x,y,raw)
    return {model=model,x=x,y=y,z=3,rx=0,ry=0,rz=0,rawInterior=raw,interior=1,spawnWith=0,hideWith=1000}
end
local mission,skipped,info=DyomLegacy.translate({
    name="Forklift",intro={},weather=0,timeOfDay=12,timeLimit=0,properties=0,minWanted=0,maxWanted=0,
    player={x=0,y=0,z=3,a=0,interior=1,model=7,health=100,weapon=0,ammo=0},
    actors={},cars={},objectives={},pickups={},
    objects={prop(-133,2,0),prop(2912,2,0),prop(2977,7,0),prop(-147,-2,0),prop(1337,2,0),
        prop(1220,2,0,1001001),prop(1220,2,0,2001001)},
    points={{x=5,y=1,z=3,link=2},{x=0,y=0,z=0,link=3},{x=1,y=4,z=0,link=4},{x=0,y=0,z=0,link=-1}}
},"Forklift")
assert(#skipped==0,skipped[1])
mission.legacy,mission.legacyInfo=true,info
local function noop() end
setObjectScale,setElementDoubleSided,moveObject=noop,noop,noop
function createObject(model,x,y,z) return {model=model,kind="object",x=x,y=y,z=z} end
function setElementFrozen(e,state) e.frozen=state; return true end
function isElementFrozen(e) return e.frozen end
local host={dim=42,int=1}
DyomCore.running[host]={m=mission,vehs={}}
local O=DyomObjects
O._onServerBroadcast(host,"dyom:started",nil,host,{})
local specs=O._session(host).objectSpecs
for i=8,10 do specs[i]=O.defaultObject(2991,2,0,3,0,0,0,1) end
specs[8].breakable,specs[9].car,specs[10].collisions=true,1,false
O._onServerBroadcast(host,"dyom:env")
local objects={}
for i=1,#specs do
    objects[i]=assert(O.runEntry(host,i)).el
    assert(objects[i].frozen)
end
assert(objects[1].model==2991,objects[1].model)
assert(info.prox[6] and O.runEntry(host,7).spec.move)
local editor={dim=42,int=1}
DyomCore.running[editor]={m={player=mission.player}}
O._onServerBroadcast(editor,"dyom:started",nil,editor,{})
O._onServerBroadcast(editor,"dyom:env")
objects[11]=O.runEntry(editor,1).el
localPlayer=host
function guiGetScreenSize() return 800,600 end
function isElementStreamedIn() return true end
function engineGetModelPhysicalPropertiesGroup(model) return model end
function engineGetObjectGroupPhysicalProperty(model,key)
    assert(key=="special_col_response")
    return ({[2912]="small_box",[2977]="big_box"})[model] or "none"
end
local partner={dim=42,int=1}
function getElementsByType() return {host,partner} end
function getElementMatrix(car) return {{0,-1,0},{1,0,0},{0,0,1},{0,0,3}} end
function getElementsWithinRange(x,y,z,r,kind,int,dim)
    assert(kind=="object")
    local found={}
    for _,obj in ipairs(objects) do
        if obj.int==int and obj.dim==dim and getDistanceBetweenPoints3D(x,y,z,obj.x,obj.y,obj.z)<=r then
            found[#found+1]=obj
        end
    end
    return found
end
dofile("client/objects.lua")
events["dyom:started"]()
for _,obj in ipairs(objects) do source=obj; events.onClientElementStreamIn() end
local car={kind="vehicle",model=411,int=1,dim=42,[0]=partner}
partner.car=car
timers[150]()
car.model,car.int=530,2
timers[150]()
car.int,car.dim=1,43
timers[150]()
for _,obj in ipairs(objects) do assert(obj.frozen) end
car.dim=42
timers[150]()
assert(not objects[1].frozen and not objects[2].frozen,"Legacy cargo stays frozen in front of a forklift")
assert(objects[3].frozen)
source=objects[3]
events.onClientElementStreamOut()
objects[3].x=2
partner.car,host.car,car[0]=nil,car,host
timers[150]()
assert(objects[3].frozen)
events.onClientElementStreamIn()
timers[150]()
assert(not objects[3].frozen)
for i=4,#objects do assert(objects[i].frozen,"Unexpected release of object "..i) end
print("Legacy forklift frees loose cargo in front of the forks and preserves scripted objects.")
