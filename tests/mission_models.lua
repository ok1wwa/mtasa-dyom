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
local failures,report
function triggerServerEvent(event,_,run,data)
    if event=="dyom:runAssetsReady" then ready,failures=run,data end
    if event=="dyom:modelFailed" then report={run,data} end
end
function outputChatBox() end
function engineGetModelNameFromID(id) if id==411 then return "Infernus" end end
function engineGetModelIDFromName() error("arbitrary name lookup") end
function isTimer() return false end
function getTickCount() return 1000 end
function triggerEvent() end
function setTimer(fn,_,__,i) table.insert(timers,function() fn(i) end) end
function getElementsByType(kind) return elements[kind] end
function getElementData(e) return e.tag end
function getElementModel(e) return e.model end
function getElementType(e) return (e==car or e==other or e==traffic) and "vehicle" or "ped" end
function setElementModel(e,id)
    if e.reject and id>20000 then return false end
    e.model=id
    return true
end
function isElement(e) return type(e)=="table" and not e.deleted end
function destroyElement(e) e.deleted=true end
function engineRequestModel(kind,base)
    assert(kind=="ped" and base==7 or kind=="vehicle" and base>=400 and base<=611)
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
dofile("options.lua")
dofile("client/mission_models.lua")
local function drain() while timers[1] do table.remove(timers,1)() end end
local function frames(n) for _=1,n do events.onClientPreRender() end end
local M=DyomMissionModels
local function model(id) return {id=id,name=id,txd=id..".txd",dff=id..".dff",bases={["411"]=true}} end
local manifest={actors={detective=model("detective")},vehicles={["411_red"]=model("411_red"),["411_blue"]=model("411_blue")}}
events["dyom:started"]()
events["dyom:runAssets"](10,{{dir="audio",token="music",size=5,name="track"}},manifest,37)
assert(not ready)
drain()
assert(ready==37 and not next(failures) and seq==20003)
events["dyom:assetsReady"](36,{})
assert(car.model==411 and other.model==411)
events["dyom:assetsReady"](37,{})
assert(car.model~=other.model)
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
assert(allocated[id])
frames(1)
assert(allocated[id],"freed in the same frame as the native vehicle")
frames(1)
assert(car.model==411 and other.model==411 and actor.model==7 and not next(allocated))
M.load("actors",{id="incomplete",txd="yes",dff="invalid"},7,function(id) assert(not id) end)
assert(not next(allocated))
M.load("actors",{id="stale",txd="delayed",dff="old"},7,function() error("stale callback") end)
M.release()
delayed("old")
assert(not next(allocated))
print("Dynamic IDs, stream-in, isolated traffic, failure cleanup and cancellation passed.")


local red,blue="vehicles:411:411_red","vehicles:411:411_blue"
manifest.vehicles["411_red"].dff="invalid"
events["dyom:runAssets"](10,{},manifest,38)
drain()
assert(ready==38 and failures[red] and not failures[blue])
other.reject=true
events["dyom:assetsReady"](38,{[red]=true})
assert(car.model==411 and other.model==411 and report[1]==38 and report[2]==blue)
events["dyom:ended"]()
frames(2)
other.reject=nil
manifest.vehicles["411_red"].dff="valid"
events["dyom:runAssets"](10,{},manifest,39)
drain()
events["dyom:assetsReady"](39,{[red]=true})
assert(car.model==411 and other.model>20000 and actor.model>20000)
events["dyom:modelFallbacks"](38,{[blue]=true})
assert(other.model>20000)
events["dyom:modelFallbacks"](39,{[blue]=true})
assert(other.model==411 and actor.model>20000)
source=other
events.onClientElementStreamIn()
assert(other.model==411)
events["dyom:ended"]()
frames(2)
assert(not next(allocated))
print("Initial and late model failures, variant isolation and stale run rejection passed.")

local cancel=M.load("actors",{id="late",txd="delayed",dff="d"},7,function() error("closed preview") end,true)
cancel()
delayed("old")
assert(not next(allocated))
local item=model("manual")
for base=400,611 do
    local close=M.load("vehicles",item,base,function(id) assert(allocated[id]) end,true)
    close()
    frames(2)
    assert(not next(allocated),"preview leaked a slot")
end
local close=M.load("vehicles",item,411,function(id) traffic.model=id end,true)
local old=traffic.model
close()
local keep=M.load("vehicles",item,411,function(id) assert(id~=old) end,true)
keep(true)
frames(2)
assert(allocated[old] and traffic.model==411)
frames(2)
assert(not allocated[old] and M.id("vehicles",411,item.id)>20000)
M.release()
frames(2)
assert(not next(allocated))
M.setMission("m")
local rows={actors={},vehicles={{id="infernus"},{id="custom"}}}
events["dyom:visualCatalog"]("m",rows)
assert(rows.vehicles[1].model==411 and not rows.vehicles[2].model)
print("Temporary previews, deferred deletion, ID reuse and vehicle lookup passed.")


local fetches=0
DyomMissionAssets.fetch=function(_,cb) fetches=fetches+1; cb(nil) end
local file={dir="vehicles",token="411_red.txd",name="411_red.txd",size=5}
events["dyom:runAssets"](10,{file},{vehicles={["411_red"]=manifest.vehicles["411_red"]}},40,51)
drain()
assert(ready==40 and failures[red] and fetches==1,"failed transfer was requested twice")
events["dyom:ended"]()
