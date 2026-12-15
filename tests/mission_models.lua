-- Lua 5.1. Simulate two local IDs for one GTA vehicle base, a shared
-- actor/player skin, re-streaming and an editor download that outlives a run.
root,resourceRoot={},{}
local events,timers,allocated={}, {}, {}
local ready,seq,delayed=nil,20000,nil
local car={model=411,tag={10,"411_red",411}}
local other={model=411,tag={10,"411_blue",411}}
local traffic={model=411}
local guest={model=7,tag={10,"detective",7}}
local actor={model=7,tag={10,"detective",7}}
local outsider={model=7,tag={11,"detective",7}}
local elements={player={guest,outsider},ped={actor},vehicle={car,other,traffic}}
function addEvent() end
function addEventHandler(event,_,fn) events[event]=fn end
function triggerServerEvent(event,_,dim) if event=="dyom:runAssetsReady" then ready=dim end end
function setTimer(fn,_,__,i) table.insert(timers,function() fn(i) end) end
function getElementsByType(kind) return elements[kind] end
function getElementData(e) return e.tag end
function getElementModel(e) return e.model end
function getElementType(e) return (e==car or e==other or e==traffic) and "vehicle" or "ped" end
function setElementModel(e,id) e.model=id; return true end
function isElement(e) return type(e)=="table" and not e.deleted end
function destroyElement(e) e.deleted=true end
function engineRequestModel(kind,base)
    assert(kind=="ped" and base==7 or kind=="vehicle" and base==411)
    seq=seq+1
    allocated[seq]=base
    return seq
end
function engineRestoreModel(id) assert(allocated[id]) end
function engineFreeModel(id) allocated[id]=nil end
function engineLoadTXD(path) return {path=path} end
function engineLoadDFF(path) return path~="invalid" and {path=path} end
function engineImportTXD(txd,id) return txd.path and allocated[id] end
function engineReplaceModel(dff,id) return dff.path and allocated[id] end
DyomMissionAssets={fetch=function(token,cb)
    if token=="delayed" then delayed=cb else cb(token) end
end}
dofile("client/mission_models.lua")
local M=DyomMissionModels
local function model(id) return {id=id,name=id,txd=id..".txd",dff=id..".dff",bases={["411"]=true}} end
local manifest={actors={detective=model("detective")},vehicles={["411_red"]=model("411_red"),["411_blue"]=model("411_blue")}}
events["dyom:started"]()
events["dyom:runAssets"](10,{{dir="audio",token="music",size=5,name="track"}},manifest,true)
assert(not ready)
while timers[1] do table.remove(timers,1)() end
assert(ready==10 and seq==20003 and car.model~=other.model)
assert(traffic.model==411 and M.base(car)==411 and M.base(other)==411)
assert(guest.model==actor.model and actor.model>20000 and outsider.model==7)
local id=car.model
source,car.model=car,411
events.onClientElementStreamIn()
assert(car.model==id)
source,guest.tag=guest,nil
events.onClientElementDataChange("dyom:missionModel")
assert(guest.model==7)
events["dyom:ended"]()
assert(car.model==411 and other.model==411 and actor.model==7 and not next(allocated))
M.load("actors",{id="incomplete",txd="yes",dff="invalid"},7,function(id) assert(not id) end)
assert(not next(allocated))
M.load("actors",{id="stale",txd="delayed",dff="old"},7,function() error("stale callback") end)
M.release()
delayed("old")
assert(not next(allocated))
print("Dynamic IDs, stream-in, isolated traffic, failure cleanup and cancellation passed.")
