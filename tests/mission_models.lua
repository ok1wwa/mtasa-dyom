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
    assert(kind=="ped" and base==7 or kind=="object" and base==1337 or kind=="vehicle" and base>=400 and base<=611)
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
dofile("modules/options.lua")
function fileOpen() return nil end -- the stubbed asset paths are not files: loaded as they are
dofile("client/mission_weapons.lua")
dofile("client/dff_strip.lua")
dofile("client/rhino.lua")
local renderRhino=events.onClientPreRender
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
local saved={}
local skinKey=M.captureModel(saved,guest)
assert(skinKey==M.captureModel(saved,actor) and saved.models[skinKey].id=="detective")
assert(not M.captureModel(saved,outsider))
-- A joining player may have the server tag before the first local stream-in.
local remote={model=7,tag={10,"detective",7}}
local remoteKey,remoteBase=M.captureModel(saved,remote,nil,"player")
assert(remoteKey==skinKey and remoteBase==7)
assert(M.captureModel(saved,remote,nil,"ped")==skinKey)
remote.tag=nil
assert(not M.captureModel(saved,remote,nil,"player"),"stock skin 7 must stay stock")
remote.model=actor.model
assert(M.captureModel(saved,remote,nil,"player")==skinKey and M.base(remote)==7)
assert(not M.captureModel(saved,outsider,nil,"player"))
local id=car.model
source,car.model=car,411
events.onClientElementStreamIn()
assert(car.model==id)
source,guest.tag=guest,nil
events.onClientElementDataChange("dyom:missionModel")
assert(guest.model==7)
-- A teleport can swap two appearances without changing the server's base ID.
guest.tag={10,"detective",7}
events.onClientElementDataChange("dyom:missionModel")
assert(guest.model==actor.model)
M.load("actors",model("guard"),7,function(id) assert(id) end)
guest.tag={10,"guard",7}
events.onClientElementDataChange("dyom:missionModel")
assert(guest.model==M.id("actors",7,"guard") and guest.model~=actor.model)
guest.tag=nil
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

-- Two simultaneous variants of one base, plus a stock bystander.
local hidden,held={},{}
function getElementData(e,key)
    if key=="dyom:weaponVariant" then return e.variant end
    return e.tag
end
function dxCreateShader(_,_,_,_,kind) assert(kind=="ped"); return {} end
function engineGetModelTextureNames(id) assert(id==348 or id==355); return {"original"} end
function engineApplyShaderToWorldTexture(_,name,e) assert(name=="original"); hidden[e]=true; return true end
function engineRemoveShaderFromWorldTexture(_,_,e) hidden[e]=nil end
function isElementStreamedIn(e) return not e.out end
function isPedDead() return false end
function getPedWeapon(e) return e.weapon end
function getElementBoneMatrix(e,bone)
    assert(bone==24)
    return {{2,0,0},{1,e.collapsed and 0 or 3,0},{0,0,4},{11,12,13},ped=e}
end
function getElementPosition() return 0,0,0 end
function createObject(id) assert(id==355 or allocated[id]==1337); return {model=id} end
function setElementMatrix(obj,matrix)
    for i=1,3 do
        assert(matrix[i][i]==1 and matrix[i][4]==0 and matrix[4][i]==10+i)
    end
    assert(matrix[2][1]==0 and matrix[4][4]==1 and obj.frozen)
    held[matrix.ped]=obj
    return true
end
function setElementCollisionsEnabled() end
function setElementFrozen(obj,value) obj.frozen=value end
function setElementAlpha(e,a) e.alpha=a end
function getElementAlpha(e) return e.alpha or 255 end
function getElementDimension() return 10 end
function getElementInterior() return 0 end
DyomMissionAssets.fetch=function(token,cb) cb(token) end
local one,two=model("24_red"),model("24_blue")
one.model,two.model=348,348
local third=model("30_green")
third.model=355
actor.variant,guest.variant,outsider.variant={10,one.id,third.id},{10,two.id},{11,one.id}
actor.weapon,guest.weapon,outsider.weapon=24,24,24
events["dyom:runAssets"](10,{},{weapons={[one.id]=one,[two.id]=two,[third.id]=third}},41,52)
drain()
assert(ready==41 and not next(failures))
events["dyom:assetsReady"](41,{})
events.onClientPedsProcessed()
assert(held[actor].model~=held[guest].model and not held[outsider])
assert(hidden[actor] and hidden[guest] and not hidden[outsider])
local ground={model=348}
M.pickup(ground,one.id)
assert(ground.model==held[actor].model)
local redGun,blueGun=M.captureModel(saved,actor,24),M.captureModel(saved,guest,24)
local joining={model=7,variant={10,third.id,two.id}}
assert(M.captureModel(saved,joining,24)==blueGun)
assert(M.captureModel(saved,joining,30)=="weapons:355:30_green")
joining.variant={11,two.id}
assert(not M.captureModel(saved,joining,24))
assert(redGun~=blueGun and saved.models[redGun].id=="24_red" and saved.models[blueGun].id=="24_blue")
assert(not M.captureModel(saved,actor,22) and not M.captureModel(saved,outsider,24))
assert(DyomWeaponVariants.isHandProp(held[actor]) and not DyomWeaponVariants.isHandProp(ground))
assert(M.captureModel(saved,ground)==redGun)
local trunk={model=ground.model}
assert(M.base(trunk)==348 and M.captureModel(saved,trunk)==redGun)
guest.collapsed=true
events.onClientPedsProcessed()
assert(not hidden[guest] and held[guest].deleted)
guest.collapsed=nil
local first=held[actor]
actor.weapon=30
events.onClientPedsProcessed()
assert(first.deleted and held[actor].model~=first.model and hidden[actor])
actor.weapon=0
events.onClientPedsProcessed()
assert(not hidden[actor] and held[actor].deleted and hidden[guest])
actor.weapon=24
events.onClientPedsProcessed()
events["dyom:modelFallbacks"](41,{["weapons:348:24_red"]=true})
assert(not M.captureModel(saved,actor,24),"a shared fallback must stay disabled")
assert(ground.model==348 and not hidden[actor] and hidden[guest] and held[actor].deleted)
actor.weapon=30
events.onClientPedsProcessed()
assert(hidden[actor])
events["dyom:ended"]()
frames(2)
assert(not next(hidden) and not next(allocated) and held[guest].deleted)
print("Concurrent held variants, switching, isolated fallback and cleanup passed.")

function isPedDoingGangDriveby(ped) return ped.driveby end
local passenger={weapon=30,driveby=true}
DyomWeaponVariants.trackRifle(passenger)
events.onClientPedsProcessed()
assert(held[passenger].model==355 and hidden[passenger])
passenger.out=true
events.onClientPedsProcessed()
assert(not hidden[passenger] and held[passenger].deleted)
localPlayer={weapon=30,driveby=true}
events.onClientPedsProcessed()
assert(held[localPlayer].model==355 and hidden[localPlayer] and held[localPlayer].alpha==255)
localPlayer.driveby,localPlayer.alpha,dyomGunnerActive=false,0,true
events.onClientPedsProcessed()
assert(held[localPlayer].alpha==255 and not held[localPlayer].deleted)
dyomGunnerActive=false
events.onClientPedsProcessed()
assert(not hidden[localPlayer] and held[localPlayer].deleted)
localPlayer=nil
-- Reload after all original IDs were retired, using only the file tokens.
local playback={}
DyomMissionAssets.cached=function(token,ext)
    assert(token:sub(-3)==ext)
    if token~="24_blue.txd" then return token end
end
local skin=M.replayModel(playback,saved,"actors",skinKey,7)
local gun=M.replayModel(playback,saved,"weapons",redGun,348)
assert(allocated[skin.id]==7 and allocated[gun.id]==1337)
assert(not M.replayModel(playback,saved,"weapons",redGun,355))
assert(not M.replayModel(playback,saved,"weapons",blueGun,348))
assert(M.replayModel(playback,saved,"weapons",redGun,348)==gun)
local copy={model=skin.id,weapon=24}
DyomWeaponVariants.bind(copy,gun)
events.onClientPedsProcessed()
assert(held[copy].model==gun.id and hidden[copy])
M.release(true)
events.onClientPedsProcessed()
assert(hidden[copy] and not held[copy].deleted)
M.releaseReplay(playback)
frames(2)
assert(not hidden[copy] and held[copy].deleted and not next(allocated))
print("Player and actor skins, hand, pickup and trunk replay variants passed.")

-- Two playable tanks keep native physics, despite distinct visual IDs.
local skins={}
function isVehicleBlown(e) return e.blown end
function createVehicle(id)
    assert(allocated[id]==432)
    return {model=id}
end
function setVehicleDamageProof(e,value) e.proof=value end
function setVehicleLocked(e,value) e.locked=value end
function setElementCollisionsEnabled(e,value) e.collisions=value; return true end
function attachElements(e,tank)
    if tank.reject then return false end
    skins[tank]=e
    return true
end
function setElementInterior() end
function setElementDimension() end
function getVehicleColor() return 0,0,0 end
function setVehicleColor() end
function getVehicleOccupant(e,seat) assert(seat==0); return e.driver end
function isPedInVehicle(ped) return ped.seated end
function getVehicleWheelStates(e) return unpack(e.wheels or {0,0,0,0}) end
function setVehicleComponentVisible(e,name,value)
    assert(e.model~=432 and not value)
    e.mask=e.mask or {}
    e.mask[name]=true
end
function getVehicleComponents() return {wheel_lf_dummy=true,wheel_rf_dummy=false,spare_lm_dummy=true,misc_a=true} end
function getVehicleComponentPosition(e,name,base)
    assert(base=="root")
    if e.offset and name=="wheel_lf_dummy" then return -5,1,0 end
    return 1,2,0
end
function setVehicleWheelStates(e,...) e.wheels={...} end
function getVehicleComponentRotation(tank,name,base)
    assert(tank.model==432 and name=="misc_a" and base=="parent")
    return 0,0,35
end
function setVehicleComponentRotation(e,name,x,y,z) e.angle=z end
local tanks={vehicles={}}
for i,name in ipairs({"432_t34","432_tiger"}) do
    local row=model(name)
    row.bases={["432"]=true}
    tanks.vehicles[name]=row
    local tank=elements.vehicle[i]
    tank.model,tank.tag=432,{10,name,432}
end
traffic.model=432
car.alpha=210
events["dyom:runAssets"](10,{},tanks,42,53)
drain()
events["dyom:assetsReady"](42,{})
renderRhino()
local t34,tiger=skins[car],skins[other]
local clip={}
local key=M.captureModel(clip,car)
assert(clip.models[key].id=="432_t34" and DyomRhino.isVisual(t34))
assert(DyomRhino.originalAlpha(car)==210)
assert(car.model==432 and other.model==432 and not skins[traffic])
assert(t34.model~=tiger.model and t34.proof and t34.locked and t34.collisions==false)
-- The T-34 mesh can be displaced even if all its wheel pivots are in bounds.
assert(table.concat(t34.wheels)=="2222" and not tiger.wheels and not car.wheels)
assert(t34.mask.wheel_lf_dummy and t34.mask.wheel_rf_dummy and t34.mask.spare_lm_dummy)
assert(not t34.mask.misc_a and not tiger.mask)
-- Reusing an editor preview must restore wheel states before preparing the next variant.
source,eventName=traffic,"onClientElementModelChange"
traffic.model,traffic.wheels=t34.model,{0,1,0,0}
events.onClientElementModelChange()
renderRhino()
assert(table.concat(traffic.wheels)=="2222")
traffic.model=tiger.model
events.onClientElementModelChange()
renderRhino()
assert(table.concat(traffic.wheels)=="0100")
traffic.offset=true
events.onClientElementModelChange()
renderRhino()
assert(table.concat(traffic.wheels)=="2100")
traffic.model=432
events.onClientElementModelChange()
assert(table.concat(traffic.wheels)=="0100")
eventName=nil
local driver={alpha=185}
car.driver=driver
renderRhino()
assert(driver.alpha==185)
driver.seated=true
renderRhino()
assert(driver.alpha==0)
car.driver,other.driver=nil,driver
renderRhino()
assert(driver.alpha==0)
other.driver=nil
renderRhino()
assert(driver.alpha==185)
car.driver=driver
renderRhino()
assert(driver.alpha==0)
assert(car.alpha==0 and t34.alpha==210 and tiger.angle==35)
car.blown=true
renderRhino()
assert(car.alpha==210 and t34.alpha==0 and driver.alpha==185)
car.blown=false
renderRhino()
assert(car.alpha==0 and t34.alpha==210)
source=car
events.onClientElementStreamOut()
assert(t34.deleted and car.alpha==210 and driver.alpha==185)
events.onClientElementStreamIn()
renderRhino()
assert(skins[car]~=t34 and skins[car].model==t34.model)
events["dyom:modelFallbacks"](42,{["vehicles:432:432_t34"]=true})
assert(skins[car].deleted and car.alpha==210 and not tiger.deleted and driver.alpha==185)
source=other
events.onClientElementStreamOut()
other.reject=true
events.onClientElementStreamIn()
assert(tiger.deleted and other.alpha==255 and report[1]==42 and report[2]=="vehicles:432:432_tiger")
events["dyom:ended"]()
frames(2)
assert(not next(allocated))
print("Native Rhino physics ID, skin isolation, wheels, turret, streaming and fallback passed.")

local spec={model=411,customModel="411_red"}
local preview={model=411}
local pendingRow={id=spec.customModel,txd="delayed",dff="red.dff"}
DyomMissionAssets.fetch=function(token,cb)
    if token=="delayed" then delayed=cb else cb(token) end
end
M.load("vehicles",pendingRow,411,function() end)
M.carrecVehicle(preview,spec)
assert(preview.model==411)
delayed("red.txd")
local allocatedRed=preview.model
assert(allocatedRed>20000)
preview.model,source=411,preview
events.onClientElementStreamIn()
assert(preview.model==allocatedRed)
M.unbindVehicle(preview)
assert(preview.model==411)
M.release()
frames(2)
assert(not next(allocated))
print("Carrec late load, re-stream and cleanup passed.")
