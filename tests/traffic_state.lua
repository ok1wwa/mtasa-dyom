-- Lua 5.1. (MTA stub from tests/mission_fixes.lua)
local events, timers = {}, {}
root,resourceRoot = {},{}
function addEvent() end
function addCommandHandler() end
function addEventHandler(name,element,fn) events[name]=fn end
function setTimer(fn,ms) timers[ms]=fn end
function getTickCount() return 5000 end
function isElement(e) return type(e)=="table" and not e[1] and not e.destroyed end
function destroyElement(e) e.destroyed=true end
function getElementType(e) return e.kind or "player" end
function getElementDimension() return 101 end
function getElementInterior() return 0 end
function getElementAlpha() return 255 end
function getElementData(e,k) return e[k] end
function setElementData(e,k,v) e[k]=v end
function removeElementData(e,k) e[k]=nil end
function isPedDead() return false end
function getResourceFromName() return false end
function getElementPosition(e) return e.x,0,0 end
local flight,elapsed,recipients
local requests,vehicleRequest,pedRequest = {}
function triggerClientEvent(players,event,_,id,kind)
    if event=="dyom:flight" then flight,elapsed,recipients=id,kind,players end
    if event=="dyom:trafficFindSpawn" and kind=="vehicle" then vehicleRequest=id end
    if event=="dyom:trafficFindSpawn" and kind=="ped" then pedRequest=id end
    if event=="dyom:trafficFindSpawn" then requests[#requests+1]=kind end
end
dofile("modules/traffic.lua")
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_traffic.lua")

-- The traffic a mission has set by an objective counts from that objective on, also when a run starts (or is
-- retried) past it. Traffic used to change only when the "Set traffic" objective itself was reached.
local T = DyomTraffic
local m = {objectives={{type="wait"},{type="setTraffic",trafficEnabled=true,carDensity=0,pedDensity=0.5},
    {type="wait"},{type="setTraffic",trafficEnabled=false},{type="wait"},{type="setTraffic",trafficEnabled=true}}}
local e,c,p = T.trafficStateAt(m,1)
assert(e and c==1 and p==0.5,"normal traffic before any setting")
e,c,p = T.trafficStateAt(m,3)
assert(e and c==0 and p==0.5,"no cars from objective 2 on")
e = T.trafficStateAt(m,5)
assert(e==false,"no traffic from objective 4 on")
e,c = T.trafficStateAt(m,6)
assert(e and c==1,"back on at objective 6")

local host,guest={x=200},{x=2}
DyomCore={running={[host]={m=m}}}
triggerClientEvent(host,"dyom:started",resourceRoot,host,{guest})
local function traffic(i,expected)
    requests={}
    triggerClientEvent(host,"dyom:objective",resourceRoot,"",0,i)
    timers[900]()
    assert(table.concat(requests,",")==expected,"objective "..i..": "..table.concat(requests,","))
end
-- a retry from the checkpoint at objective 3: no cars, although objective 2 was not reached in this run
traffic(3,"ped")
traffic(5,"")
-- started again from the beginning: normal traffic until the setting
function getTickCount() return 9000 end
triggerClientEvent(host,"dyom:started",resourceRoot,host,{guest})
traffic(1,"vehicle,ped")
-- A host can report a blocked point even when the host itself is outside the zone.
source,client = resourceRoot,host
local checked = false
function getZoneName(x,y,z)
    assert(x==1500 and y==-2500 and z==13)
    checked = true
    return "Los Santos International"
end
events["dyom:trafficSpawnPoint"](vehicleRequest,1500,-2500,13,0,1,2,1)
assert(checked,"server validates the proposed vehicle spawn")
checked = false
events["dyom:trafficSpawnPoint"](pedRequest,1500,-2500,13,0,1,2,0)
assert(checked,"server validates the proposed pedestrian spawn")
print("Traffic settings hold from their objective on, also for runs started past them.")
