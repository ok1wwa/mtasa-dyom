-- Objective blips: kept with invisible markers, and at the entrance while a player is outside the building.
local timers,blips={},{}
root,resourceRoot={},{}
function addEvent() end
addEventHandler=addEvent
function getTickCount() return 0 end
DyomData={set=addEvent}
DyomGame={on=addEvent,command=addEvent}
DyomEnexData={{1,100,0,5,0,0,10,10,1000,0,4},{2,900,0,5,0,0,10.5,10,1000,0,4},{3,500,0,5,0,0,400,10,1000,0,4}}
function isElement(e) return type(e)=="table" and not e.gone end
function destroyElement(e) e.gone=true end
function getElementInterior(e) return e.int or 0 end
function getElementPosition(e) return e.x,e.y,e.z end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function setElementDimension(e,dim) e.dim=dim end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
function getBlipColor() return 255,200,0,255 end
function createBlip(x,y,z,_,_,_,_,_,_,_,distance,to)
    assert(distance<=16383)
    local blip={x=x,y=y,z=z,int=0,seen={[to]=true}}
    blips[#blips+1]=blip
    return blip
end
function isElementVisibleTo(e,p) return e.seen[p]==true end
function setElementVisibleTo(e,p,on) e.seen[p]=on end
function setTimer(fn) local timer={fn=fn}; timers[#timers+1]=timer; return timer end
function isTimer(t) return t and not t.dead end
function killTimer(t) t.dead=true end
dofile("server/server_enex.lua")
local host,guest={x=850,y=0,z=5},{x=12,y=10,z=1000,int=4}
local s={dim=7,player=host,members={guest},cur={},objTimers={}}
local blip={x=15,y=12,z=1000,int=4,seen={[host]=true,[guest]=true}}
DyomEnex.guide(s,{x=1,y=2,z=3,int=0,seen={}})
assert(#timers==0,"nothing to do outdoors")
DyomEnex.guide(s,blip)
assert(#blips==1 and blips[1].x==900 and blips[1].dim==7 and blips[1].seen[host],"the closest entrance of that room")
assert(not blip.seen[host] and blip.seen[guest],"inside, the objective itself")
host.x=150; timers[1].fn(); assert(#blips==1 and blips[1].x==100)
blips[1].seen[guest]=true; timers[1].fn(); assert(not blips[1].seen[guest],"only its own player")
host.int=4; timers[1].fn(); assert(blips[1].gone and blip.seen[host])
host.int=0; timers[1].fn(); assert(#blips==2 and not blips[2].gone and not blip.seen[host])
blip.gone=true; timers[1].fn(); assert(blips[2].gone and timers[1].dead,"gone with the objective")
DyomEnex.guide(s,{x=3000,y=12,z=1000,int=4,seen={}}); assert(#timers==1,"a room without an entrance keeps its blip")

-- an invisible marker stays on the minimap unless "Show on minimap" is off; older missions keep it off
timers,blips=nil,nil
dofile("tests/support/mission_sim.lua")
local function clean(blip,marker,path)
    local m,why=DyomCore.clean({name="T",start={x=0,y=0,z=0},player={actions={{kind="move",objective=1,path="1,2,3",pathInterior=6}}},
        objectives={{type="checkpoint",x=1,y=2,z=3,size=2,marker=marker,blip=blip},
        {type="playerRoute",path="1,2,3;4,5,6",pathInterior=path}}})
    assert(m,why)
    return m
end
assert(clean(nil,"invisible").objectives[1].blip==false and clean(true,"invisible").objectives[1].blip==true)
assert(clean(nil,"cylinder").objectives[1].blip==true and clean(false,"cylinder").objectives[1].blip==false)
-- the interior of a player's walk is saved with it
local m=clean(nil,"cylinder",5)
assert(m.objectives[2].pathInterior==5 and m.player.actions[1].pathInterior==6)
assert(clean(nil,"cylinder").objectives[2].pathInterior==-1)
print("Objective blips: invisible markers, building entrances and the interiors of player walks passed.")
