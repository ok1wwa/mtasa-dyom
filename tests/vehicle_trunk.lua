-- Run from the repository root with Lua 5.1. Simulates server-side MTA events.
local now, events, outbox, timers, chat = 0,{},{},{},{}
resourceRoot,root = {},{}

function getWeaponNameFromID(id) return "Weapon "..id end
function addEvent() end
function addEventHandler(name,element,handler) events[name] = handler end
function setTimer(callback,delay,times)
    timers[#timers+1] = {callback=callback,delay=delay,left=times,at=now+delay}
end
function getTickCount() return now end
function isElement(element) return type(element) == "table" and not element.destroyed end
function isVehicleBlown(vehicle) return vehicle.blown == true end
function getVehicleDoorState(vehicle) return vehicle.doorState or 0 end
function getElementVelocity(vehicle) return vehicle.speed or 0,0,0 end
function getElementMatrix() return {{1,0,0},{0,1,0},{0,0,1},{0,0,0}} end
function getElementPosition(player) return player.x,player.y,0 end
function getElementDimension(element) return element.dim end
function getElementInterior() return 0 end
function isPedInVehicle() return false end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
function getDistanceBetweenPoints2D(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end
function removeElementData(player,key) player[key]=nil end
function setElementData(vehicle,key,value) vehicle[key] = value end
function getVehicleDoorOpenRatio(vehicle) return vehicle.lid or 0 end
function setVehicleDoorOpenRatio(vehicle,_,value) vehicle.lid = value end
function setElementRotation() end
function setPedAnimation() end
function outputChatBox(message) chat[#chat+1] = message end
function getPedStat() return 569 end
function getElementHealth(player) return player.health end
function setElementHealth(player,value) player.health = value; return true end
function getPedArmor(player) return player.armour end
function setPedArmor(player,value) player.armour = value; return true end
function getSlotFromWeapon(id) return id == 22 and 2 or 5 end
function getPedWeapon(player,slot) return player.weapons[slot] or 0 end
function getPedWeaponSlot(player) return player.current or 5 end
function getPedTotalAmmo(player) return player.ammo or 0 end
function takeWeapon(player,id)
    local slot = getSlotFromWeapon(id)
    assert(player.weapons[slot] == id)
    player.weapons[slot],player.ammo = nil,0
    return true
end
function giveWeapon(player,id,ammo)
    local slot = getSlotFromWeapon(id)
    player.weapons[slot],player.ammo = id,(player.ammo or 0)+ammo
    return true
end
function setWeaponAmmo(player,id,ammo) player.ammo = ammo end
function triggerClientEvent(player,name,_,...)
    outbox[#outbox+1] = {player=player,name=name,args={...}}
end

dofile("modules/options.lua")
dofile("vehicles/vehicle_trunk.lua")
dofile("tests/support/session.lua")
dofile("server/server_data.lua")
dofile("server/server_vehicle_trunk.lua")
local T,D = DyomTrunk,DyomOptions

local function advance(ms)
    now = now+ms
    local current = timers
    timers = {}
    for _,timer in ipairs(current) do
        if timer.at > now then
            timers[#timers+1] = timer
        else
            timer.callback()
            if timer.left == 0 then
                timer.at = now+timer.delay
                timers[#timers+1] = timer
            end
        end
    end
end

local function player()
    return {x=0,y=-3.3,health=60,armour=0,dim=100,weapons={}}
end

local function event(player,name,...)
    client = player
    events["dyom:"..name](...)
    client = nil
end

local function received(player,name)
    for i=#outbox,1,-1 do
        local packet = outbox[i]
        if packet.player == player and packet.name == "dyom:"..name then return unpack(packet.args) end
    end
end

local function take(player,token,index,replacement,revision)
    local _,slots = received(player,"trunkSlots")
    return event(player,"trunkTake",token,index,replacement,revision or (slots and slots[index] and slots[index].revision))
end

local function row(values)
    local result = {}
    assert(D.apply(D.vehicles,values,result))
    return result
end

local legacy = row({model=411})
assert(T.validate(legacy) and not legacy.trunkEnabled)
assert(legacy.trunkItem5 == "empty" and legacy.trunkItem6 == "empty")
assert(not T.validate(row({model=411,trunkEnabled=true})))
assert(not T.validate(row({model=405,trunkEnabled=true,trunkItem1="armour",trunkAmount1=101})))
local spec = row({model=405,trunkEnabled=true,trunkItem1="health",trunkItem2=30,trunkAmount2=90,trunkRefill=2})
assert(T.validate(spec))

local a,b,outsider = player(),player(),player()
local mission,car = {},{dim=100}
local function permit(s,p) return mission == s and (p == a or p == b) end
T.register(mission,car,spec,permit)
assert(not T.open(outsider,car))
b.dim = 101
assert(not T.open(b,car))
b.dim = 100
assert(T.open(a,car))
local _,token = received(a,"trunkOpened")
advance(T.openDuration)
assert(not T.open(b,car))
take(b,token,1)
assert(b.health == 60)

take(a,token,1)
assert(a.health == 100)
take(a,token,1)
local _,slots = received(a,"trunkSlots")
assert(slots[1] == false)
local checkpoint = T.capture(car,now)
assert(checkpoint[1].delay == 2000)

a.weapons[5],a.ammo = 31,200
take(a,token,2)
assert(a.weapons[5] == 31 and a.ammo == 200)
take(a,token,2,31)
assert(a.weapons[5] == 30 and a.ammo == 90)
T.closeMission(mission)
assert(received(a,"trunkClosed") == token)
advance(350)
assert(T.open(b,car))
local _,guestToken = received(b,"trunkOpened")
assert(guestToken ~= token)
local _,guestSlots = received(b,"trunkSlots")
assert(not guestSlots[1] and not guestSlots[2])
advance(2000)
local _,refilled = received(b,"trunkSlots")
assert(refilled[1].item == "health" and refilled[2].item == 30)

T.restore(car,checkpoint,now)
assert(not T.capture(car,now)[1].ready)
assert(T.capture(car,now)[2].ready)
car.speed = 0.2
take(b,guestToken,2)
assert(b.weapons[5] == nil)
assert(received(b,"trunkClosed") == guestToken)

local quickCar = {dim=100}
T.register(mission,quickCar,row({model=405,trunkEnabled=true,trunkItem1="armour"}),permit)
advance(350)
assert(T.open(a,quickCar))
local _,quickToken = received(a,"trunkOpened")
assert(quickToken)
-- If the opening gesture or initial sync nudges the player, rebase until the lid is open.
a.x = 0.22
advance(300)
assert(received(a,"trunkClosed") ~= quickToken)
a.x = 0.25
advance(350)
assert(received(a,"trunkClosed") ~= quickToken)
a.x = 0.48
take(a,quickToken,1)
assert(a.armour == 0 and received(a,"trunkClosed") == quickToken)
a.x = 0

local storageCar = {dim=100}
T.register(mission,storageCar,row({model=405,trunkEnabled=true,trunkRefill=1,
    trunkItem1=30,trunkAmount1=60}),permit)
advance(350)
assert(T.open(a,storageCar))
local _,storageToken = received(a,"trunkOpened")
advance(T.openDuration)
a.weapons[5],a.ammo = 30,90
event(a,"trunkStore",storageToken,1,30)
assert(a.weapons[5] == 30 and a.ammo == 90)
take(a,storageToken,1)
assert(a.ammo == 150)
event(a,"trunkStore",storageToken,1,31)
assert(a.weapons[5] == 30 and a.ammo == 150)
event(a,"trunkStore",storageToken,1,30)
assert(a.weapons[5] == nil and a.ammo == 0)
take(a,storageToken,1,nil,0) -- The original stock click cannot take the deposit.
assert(a.weapons[5] == nil)
local savedStorage = T.capture(storageCar,now)
assert(savedStorage[1].stored.item == 30 and savedStorage[1].stored.amount == 150)
T.closeMission(mission)
advance(1100)
assert(T.open(b,storageCar))
local _,depositedToken = received(b,"trunkOpened")
advance(T.openDuration)
local _,storedSlots = received(b,"trunkSlots")
assert(storedSlots[1].amount == 150)
take(b,depositedToken,1)
assert(b.weapons[5] == 30 and b.ammo == 150)
advance(150)
local _,restockedSlots = received(b,"trunkSlots")
assert(restockedSlots[1].amount == 60)
advance(1200)
local _,unchangedSlots = received(b,"trunkSlots")
assert(unchangedSlots[1].amount == 60)
T.closeMission(mission)

local checkpointCar = {dim=100}
T.register(mission,checkpointCar,row({model=405,trunkEnabled=true,trunkRefill=1,
    trunkItem1=30,trunkAmount1=60}),permit)
T.restore(checkpointCar,savedStorage,now)
assert(T.open(a,checkpointCar))
local _,checkpointToken = received(a,"trunkOpened")
advance(T.openDuration)
take(a,checkpointToken,1)
assert(a.weapons[5] == 30 and a.ammo == 150)
T.closeMission(mission)

local emptyCar = {dim=100}
local oldSettings = row({model=405,trunkEnabled=true,trunkHideEmpty=true,trunkAutoClose=false})
assert(oldSettings.trunkAutoClose == nil)
-- Legacy missions with auto-close disabled now close the lid on both network paths.
oldSettings.trunkAutoClose = false
T.register(mission,emptyCar,oldSettings,permit)
assert(emptyCar[T.dataKey].marker == false)
advance(500)
assert(T.open(a,emptyCar))
local _,emptyToken = received(a,"trunkOpened")
advance(150)
advance(390)
advance(130)
assert(emptyCar.lid == 1)
a.y = -7
advance(150)
assert(received(a,"trunkClosed") == emptyToken and emptyCar.lid < 1)
advance(350)
assert(emptyCar.lid == 0)

a.y = -3.3
assert(T.open(a,emptyCar))
local _,manualToken = received(a,"trunkOpened")
advance(T.openDuration)
a.y = -7
event(a,"trunkClose",manualToken,true)
assert(received(a,"trunkClosed") == manualToken)
advance(350)
assert(emptyCar.lid == 0)

local sixSlots = {dim=100}
T.register(mission,sixSlots,row({model=405,trunkEnabled=true,trunkItem6="armour"}),permit)
a.y = -3.3
advance(350)
assert(T.open(a,sixSlots))
local _,sixToken = received(a,"trunkOpened")
local _,sixContents = received(a,"trunkSlots")
assert(#sixContents == 6 and sixContents[5] == false and sixContents[6].item == "armour")
advance(T.openDuration)
take(a,sixToken,6)
assert(a.armour == 50)
T.closeMission(mission)

local moving = {dim=100,speed=0.1}
T.register(mission,moving,row({model=405,trunkEnabled=true}),permit)
a.y = -3.3
advance(350)
local chatCount = #chat
assert(not T.open(a,moving) and #chat == chatCount)
local available,reason = T.vehicleAvailable(moving,getElementMatrix(moving),T.profile(405))
assert(not available and reason == "Vehicle moving")
moving.speed,moving.doorState = 0,4
available,reason = T.vehicleAvailable(moving,getElementMatrix(moving),T.profile(405))
assert(not available and reason == "Trunk lid missing")
advance(350)
assert(not T.open(a,moving) and #chat == chatCount)

local locked = {dim=100}
T.register(mission,locked,row({model=405,trunkEnabled=true,trunkLocked=true}),permit)
a.y = -3.3
advance(350)
assert(not T.open(a,locked) and locked[T.dataKey].locked)
-- Two inventory slots, a saved trunk, then another player taking the item.
a,b=player(),player()
local custom={dim=100}
assert(not D.apply(D.vehicles,{trunkItem1="../30_blue"},{}))
assert(not D.apply(D.vehicles,{trunkItem1="19_test"},{}))
T.register(mission,custom,row({model=405,trunkEnabled=true,trunkItem1="30_Blue",trunkItem2="22_Red",
    trunkItem3=31,trunkAmount1=42}),permit)
assert(T.open(a,custom))
local _,customToken=received(a,"trunkOpened")
advance(T.openDuration)
take(a,customToken,1)
take(a,customToken,2)
local saved=a["dyom:weaponVariant"]
assert(saved[2]=="30_blue" and saved[3]=="22_red")
a.ammo=42
event(a,"trunkStore",customToken,4,30)
assert(a["dyom:weaponVariant"][2]=="22_red" and saved[2]=="30_blue")
assert(not T.replacement(a,22,22,a["dyom:weaponVariant"]))
assert(T.replacement(a,22,"22_green",a["dyom:weaponVariant"])=="22_red")
local stored=T.capture(custom,now)
assert(stored[4].stored.item=="30_blue" and stored[4].stored.amount==42)
take(a,customToken,4)
take(a,customToken,3,30)
assert(a.weapons[5]==30)
take(a,customToken,3,"30_blue")
assert(a.weapons[5]==31 and a["dyom:weaponVariant"][2]=="22_red" and not a["dyom:weaponVariant"][3])
T.closeMission(mission)
T.restore(custom,stored,now)
advance(500)
assert(T.open(b,custom))
local _,secondToken=received(b,"trunkOpened")
advance(T.openDuration)
take(b,secondToken,4)
assert(b.weapons[5]==30 and b.ammo==42 and b["dyom:weaponVariant"][2]=="30_blue")
event(b,"trunkStore",secondToken,5,30)
assert(not b["dyom:weaponVariant"])
a.dim=101
T.setVariants(a,saved)
assert(a["dyom:weaponVariant"][1]==101 and saved[1]==100)
print("Trunk ownership, weapon transfers, refill, retry and opening stabilisation checks passed.")
