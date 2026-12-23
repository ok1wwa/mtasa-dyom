-- Lua 5.1. Exercise normal mission validation, spawning and retry with MTA doubles.
local _,_,timers=dofile("tests/support/coop_server.lua")
dofile("vehicles/vehicle_customization.lua")
utf8=utf8 or {len=string.len}
local function noop() end
function getVehicleNameFromModel(model) return "Vehicle "..model end
function getElementData(e,key) return e[key] end
function setElementData(e,key,value) e[key]=value end
function getElementPosition(e) return e.x or 0,e.y or 0,e.z or 0 end
function getElementRotation(e) return 0,0,e.rot or 0 end
function setElementPosition(e,x,y,z) e.x,e.y,e.z=x,y,z end
function setElementRotation(e,_,_,angle) e.rot=angle end
function getElementType(e) return e.model and "vehicle" or "player" end
function createVehicle(model,x,y,z,_,_,rot) return {model=model,x=x,y=y,z=z,rot=rot} end
function getVehicleTowedByVehicle(e) return e.trailer end
local links=0
function attachTrailerToVehicle(truck,trailer)
    assert(not truck.trailer and truck.model==515 and trailer.model==584)
    links=links+1
    truck.trailer=trailer
    return true
end
function getPedClothes() return false end
function addPedClothes() return true end
function isElementAttached() return false end
function getVehicleWheelStates() return 0,0,0,0 end
function getVehicleColor() return 1,2,3 end
getVehiclePanelState,getVehicleDoorState,getVehiclePaintjob=getTickCount,getTickCount,getTickCount
getVehicleEngineState,isVehicleLocked=isPedDead,isPedDead
setVehicleEngineState,setVehicleWheelStates,setVehiclePanelState,setVehicleDoorState=noop,noop,noop,noop
setVehicleDoorOpenRatio,setVehicleDamageProof,setVehicleLocked,setVehiclePaintjob,setVehicleColor=noop,noop,noop,noop,noop
triggerClientEvent,destroyElement,setPedAnimation,setElementModel=noop,noop,noop,noop
DyomObjects.captureRunState=function() return {} end

local raw={name="Convoy",start={},vehicles={{model=584,trailerAttach=3},{model=515},{model=515,x=10,rot=90,spawn=1}},
    objectives={{type="retryPoint",retryName="Hooked"},{type="retryPoint",retryName="Released"},{type="countdown",seconds=5}}}
local m=assert(DyomCore.clean(raw))
assert(m.vehicles[1].trailerAttach==3 and m.vehicles[2].trailerAttach==0)
m=assert(DyomCore.clean(m))
local trailer=raw.vehicles[1]
for _,id in ipairs({1,4,51}) do
    trailer.trailerAttach=id
    assert(not DyomCore.clean(raw))
end
trailer.trailerAttach=3
raw.vehicles[3].model=411
assert(not DyomCore.clean(raw))
raw.vehicles[3].model=515
trailer.interior=1
assert(not DyomCore.clean(raw))
trailer.interior=0
raw.vehicles[4]={model=435,trailerAttach=3,spawn=2}
assert(not DyomCore.clean(raw),"cannot assign two trailers to one truck at the same time")
trailer.hide=1
assert(DyomCore.clean(raw),"a later trailer may reuse the same truck")
raw.vehicles[3].spawn=2
assert(not DyomCore.clean(raw),"the two vehicles must coexist")

local host={name="Host"}
local function start(point)
    DyomCore.start(host,m,false,nil,false,point)
    return assert(DyomCore.running[host])
end
local s=start()
assert(links==0 and s.vehs[1] and not s.vehs[3])
timers[1200]()
assert(links==1 and s.vehs[3].trailer==s.vehs[1] and not s.vehs[2].trailer)
assert(s.vehs[1].rot==90 and s.vehs[1].x>10)
local hooked=assert(s.retryPoint)
assert(hooked.vehicles[1].hitched)
s.vehs[3].trailer=nil
timers[100]()
assert(links==1 and not s.vehs[3].trailer and not s.retryPoint.vehicles[1].hitched)
s=start(s.retryPoint)
assert(links==1 and not s.vehs[3].trailer)
s=start(hooked)
assert(links==2 and s.vehs[3].trailer==s.vehs[1])
print("Trailer assignments, validation, delayed spawn, uncoupling and retry passed.")
