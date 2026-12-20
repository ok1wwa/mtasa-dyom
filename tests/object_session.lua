-- Run from the repository root with Lua 5.1: an object session starts with the mission being started.
local now = 50
root,resourceRoot={},{}
local function noop() end
addEvent,addEventHandler,setTimer=noop,noop,noop
DyomGame={on=noop}
function getTickCount() return now end
function isTimer() return false end
function isElement(e) return type(e)=="table" end
function getElementType(e) return e.kind end
function getElementInterior() return 0 end
function triggerClientEvent() end
DyomOptions={}
DyomObjects={getMissionObjects=function(m) return m.objs end}
dofile("server/server_data.lua")
dofile("server/server_objects.lua")
local O=DyomObjects
local host={kind="player"}
local old,new={objs={"old"}},{objs={"new"}}
-- the server just started (tick 50): nothing validated yet, the start prepares its own mission
O.prepareRun(host,new)
O._onServerBroadcast(host,"dyom:started",nil,host,{})
assert(O._session(host).m == new)
-- validated a moment ago (another mission), then this host starts "new": the prepared one wins
now = 5000
O._onMissionValidated(old,old.objs)
O.prepareRun(host,new)
O._onServerBroadcast(host,"dyom:started",nil,host,{})
assert(O._session(host).m == new)
-- a start without O.prepareRun right after a validation: the validated mission, not the earlier prepared one
now = 9000
O._onMissionValidated(old,old.objs)
O._onServerBroadcast(host,"dyom:started",nil,host,{})
assert(O._session(host).m == old)
print("Object sessions use the mission being started.")

-- A recorded shot damages mission props once, independently of co-op size.
local s=O._session(host)
s.dim=7
s.members={{},{}}
function getElementDimension(e) return e.dim end
function getElementInterior(e) return e.int or 0 end
function getElementPosition(e) return e.x or 0,0,0 end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
local function prop(x,int)
    return {el={x=x,int=int},spec={breakable=true},hp=200}
end
s.objects={prop(0),prop(12),prop(0,1)}
O.tankImpact({dim=8},0,0,0)
assert(s.objects[1].hp==200)
O.tankImpact({dim=7},0,0,0)
assert(s.objects[1].hp==40 and s.objects[2].hp==200 and s.objects[3].hp==200)
print("Rhino blast damage is scoped to the mission, interior and blast radius.")
