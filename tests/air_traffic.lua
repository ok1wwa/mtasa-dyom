local events,now,dim,int,plane,count={},0,100,0,nil,0
root,resourceRoot,localPlayer={},{},{}
function addEvent() end
function addEventHandler(name,_,fn) events[name]=fn end
function getTickCount() return now end
function getElementDimension() return dim end
function getElementInterior() return int end
function isElement(e) return e and not e.dead end
function destroyElement(e) assert(isElement(e)); e.dead=true; count=count-1 end
function createVehicle(model,x,y,z,_,_,rz)
    count=count+1
    assert(count==1 and model==519 and rz==90)
    plane={x=x,y=y,z=z}
    return plane
end
function setElementDimension(e,d) assert(d==dim); e.dim=d end
function setElementAlpha(e,a) e.alpha=a end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
local function off(e,v) assert(e==plane and not v) end
local function on(e,v) assert(e==plane and v) end
setElementStreamable,setElementCollisionsEnabled,setVehicleLandingGearDown=off,off,off
setVehicleDamageProof,setElementFrozen,setVehicleEngineState=on,on,on
dofile("client/air_traffic.lua")
local function fly(age)
    events["dyom:flight"]({model=519,heading=90,x=20,y=30,z=200,dim=100,duration=20000},age)
end
fly(0)
assert(not plane)
events["dyom:started"]()
fly(0)
assert(plane.alpha==0 and plane.x==570 and plane.dim==100)
now=10000
events.onClientPreRender()
assert(plane.alpha==255 and plane.x==20 and plane.y==30 and plane.z==200)
now=20000
events.onClientPreRender()
assert(count==0)
fly(10000)
assert(plane.x==20)
int=5
events.onClientPreRender()
assert(count==0)
fly(0)
assert(count==0)
int,dim=0,101
fly(0)
assert(count==0)
dim=100
fly(0)
events["dyom:flight"](false)
assert(count==0)
fly(0)
events["dyom:banner"]()
fly(0)
assert(count==0)
events["dyom:started"]()
fly(0)
events["dyom:ended"]()
assert(count==0)
print("Mission flyover interpolation, rejoin, dimensions and teardown passed.")
