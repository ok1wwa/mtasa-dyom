-- Server fixture shared by seat and package integration tests.
root,resourceRoot = {},{}
local events,commands,timers = {},{},{}
local function noop() end
local function no() return false end
local function zero() return 0 end
local function empty() return {} end
-- Keep independent listeners on the same element. Expose the latest
-- registration for older tests that call a specific element directly.
local listeners,scheduled={},{}
function addEventHandler(name,element,fn,_,priority)
    listeners[name]=listeners[name] or {}
    local list=listeners[name][element] or {}
    listeners[name][element]=list
    table.insert(list,priority=="high" and 1 or #list+1,fn)
    events[name]=function(...)
        for _,callback in ipairs(list) do callback(...) end
    end
end
function addCommandHandler(name,fn) commands[name]=fn end
function setTimer(fn,ms,repeats,...)
    local args={...}
    local callback=function() return fn(unpack(args)) end
    scheduled[ms]=scheduled[ms] or {}
    table.insert(scheduled[ms],{callback=callback,repeats=repeats})
    timers[ms]=callback
    return callback
end
function getRealTime() return {timestamp=1234567} end
function getElementPosition() return 0,0,0 end
getElementRotation=getElementPosition
function isElement(e) return type(e)=="table" end
function getElementType() return "player" end
function getElementDimension(p) return p.dim or 0 end
function getElementModel() return 7 end
function getPlayerName(p) return p.name end
getPlayerSerial=getPlayerName
function spawnPlayer(p,x,y,z,rot,skin,int,dim,team) p.dim=dim; return true end
function getPedOccupiedVehicle(p) return p.car end
function getPedOccupiedVehicleSeat(p) return p.seat end
function isPedInVehicle(p) return p.car~=nil end
function getVehicleOccupant(car,seat) return car[seat] end
function getVehicleMaxPassengers(car) return car==481 and 0 or 3 end
function isVehicleBlown(car) return car.blown end
function removePedFromVehicle(p)
    local old=source
    source=p.car
    p.car[p.seat]=nil
    p.car,p.seat=nil,nil
    events.onVehicleExit(p)
    source=old
    return true
end
function warpPedIntoVehicle(p,car,seat)
    assert(not p.car and not car[seat])
    p.car,p.seat,car[seat]=car,seat,p
    return true
end
function setPedDoingGangDriveby(p,on) p.driveby=on end
getPedArmor,getPedStat,getPedWeaponSlot,getPedTotalAmmo,getPedWeapon=zero,zero,zero,zero,zero
getPedRotation,getElementInterior,getPedWalkingStyle,getElementHealth,getTickCount=zero,zero,zero,zero,zero
getValidPedModels,getElementsByType=getValidPedModels or empty,empty
isPedDead,isElementFrozen,isPedWearingJetpack,isTimer,getPlayerTeam=no,no,no,no,no
addEvent,getResourceInfo,getThisResource,outputChatBox,getCameraTarget=noop,noop,noop,noop,noop
setElementData,removeElementData,setElementFrozen,setElementHealth=noop,noop,noop,noop
setPedWearingJetpack,setPedArmor,setPedStat,setPedWalkingStyle,setPedWeaponSlot=noop,noop,noop,noop,noop
takeAllWeapons,fadeCamera,setCameraTarget,setElementInterior,setElementDimension=noop,noop,noop,noop,noop
setElementPosition,setElementRotation=noop,noop
DyomObjects={prepareRun=noop,restoreRunState=function() return true end}
DyomPictures={prefetch=noop}
DyomLinks={prepare=function(_,launch) launch() end,clean=function(l) return l or {} end}
DyomLegacy={playRandom=noop}
DyomCameras={stop=noop}
getPlayerAccount=no
if ... == "gamemode" then
    dofile("gamemode/config.lua")
    dofile("gamemode/server.lua")
else
    dofile("tests/support/session.lua")
end
dofile("modules/options.lua")
dofile("client/editor_skin_names.lua")
function getVehicleNameFromModel(id) return id==411 and "Infernus" or nil end
function getWeaponNameFromID(id) return "Item "..id end
dofile("vehicles/vehicle_trunk.lua")
dofile("server/server_data.lua")
dofile("server/server_vehicle_trunk.lua")
dofile("server/server_mission_packages.lua")
dofile("server/server_library.lua")
dofile("server/server_retry.lua")
dofile("server/server.lua")
dofile("server/server_vehicle_sequence.lua")
return events,commands,timers,listeners,scheduled
