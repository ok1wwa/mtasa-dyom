-- The server owns every slot and every open session, including in co-op.
local T = DyomTrunk
local trunks, sessions, lastOpen = {}, {}, {}
local nextSession = 0

local function tell(player, message)
    outputChatBox("[Trunk] "..message,player,255,220,120)
end

local function visibleState(trunk)
    local empty = true
    for _,slot in ipairs(trunk.slots) do
        if slot.ready then empty = false; break end
    end
    setElementData(trunk.vehicle,T.dataKey,{
        marker=trunk.marker and (not empty or not trunk.hideEmpty),
        locked=trunk.locked,
    },true,"deny")
end

local function sendSlots(trunk)
    local slots = {}
    for i,slot in ipairs(trunk.slots) do
        slots[i] = slot.ready and {item=slot.item,amount=slot.amount} or false
    end
    triggerClientEvent(trunk.player,"dyom:trunkSlots",resourceRoot,trunk.token,slots)
end

local function moveLid(trunk, target, duration)
    local vehicle,door = trunk.vehicle,trunk.spec.door
    local from = getVehicleDoorOpenRatio(vehicle,door) or (1-target)
    trunk.lidMove = (trunk.lidMove or 0)+1
    local move = trunk.lidMove
    local edge = math.floor(duration*0.2)
    -- Three native transitions approximate ease-in and ease-out for all observers.
    setVehicleDoorOpenRatio(vehicle,door,from+(target-from)*0.1,edge)
    setTimer(function()
        if trunks[vehicle] == trunk and trunk.lidMove == move then
            setVehicleDoorOpenRatio(vehicle,door,from+(target-from)*0.9,duration-2*edge)
        end
    end,edge,1)
    setTimer(function()
        if trunks[vehicle] == trunk and trunk.lidMove == move then
            setVehicleDoorOpenRatio(vehicle,door,target,edge)
        end
    end,duration-edge,1)
end

local function release(trunk, closeLid)
    local player = trunk.player
    if not player then return end
    sessions[player],trunk.player = nil,nil
    if closeLid ~= false and trunks[trunk.vehicle] == trunk and isElement(trunk.vehicle) then
        moveLid(trunk,0,350)
    end
    if isElement(player) then
        triggerClientEvent(player,"dyom:trunkClosed",resourceRoot,trunk.token,closeLid ~= nil)
    end
end

function T.register(mission, vehicle, row, canUse)
    if not row.trunkEnabled then return end
    local trunk = {
        mission=mission, vehicle=vehicle, spec=T.profile(row.model), canUse=canUse,
        locked=row.trunkLocked, autoClose=row.trunkAutoClose,
        marker=row.trunkMarker, hideEmpty=row.trunkHideEmpty, refill=row.trunkRefill,
        slots={},
    }
    for i=1,T.slotCount do
        local item = row["trunkItem"..i]
        trunk.slots[i] = {item=item,amount=row["trunkAmount"..i],ready=item ~= "empty"}
    end
    trunks[vehicle] = trunk
    visibleState(trunk)
end

function T.closeMission(mission)
    for _,trunk in pairs(sessions) do
        if trunk.mission == mission then release(trunk) end
    end
end

function T.capture(vehicle, now)
    local trunk = trunks[vehicle]
    if not trunk then return end
    local slots = {}
    for i,slot in ipairs(trunk.slots) do
        slots[i] = {ready=slot.ready,delay=slot.refillAt and math.max(0,slot.refillAt-now)}
    end
    return slots
end

function T.restore(vehicle, slots, now)
    local trunk = trunks[vehicle]
    if not trunk or not slots then return end
    for i,slot in ipairs(trunk.slots) do
        slot.ready = slots[i].ready
        slot.refillAt = slots[i].delay and now+slots[i].delay
    end
    visibleState(trunk)
end

local function distance(trunk, player)
    local mission,vehicle = trunk.mission,trunk.vehicle
    if not trunk.canUse(mission,player) or isPedInVehicle(player)
        or getElementDimension(player) ~= getElementDimension(vehicle)
        or getElementInterior(player) ~= getElementInterior(vehicle) then return end
    local matrix = getElementMatrix(vehicle)
    if not T.vehicleAvailable(vehicle,matrix,trunk.spec)
        or (trunk.player and T.vehicleMoved(matrix,trunk.origin)) then return end
    local x,y,z = T.point(matrix,trunk.spec)
    local px,py,pz = getElementPosition(player)
    return getDistanceBetweenPoints3D(x,y,z,px,py,pz),matrix,px,py
end

local function outOfReach(trunk, range, x, y)
    return range > T.leaveRadius or (trunk.autoClose and T.playerMoved(x,y,trunk.playerStart))
end

local function remote(name, handler)
    addEvent("dyom:"..name,true)
    addEventHandler("dyom:"..name,resourceRoot,function(...)
        if client then handler(client,...) end
    end,false)
end

function T.open(player, vehicle)
    local trunk = trunks[vehicle]
    if not trunk or sessions[player] then return end
    local now = getTickCount()
    if lastOpen[player] and now-lastOpen[player] < 300 then return end
    lastOpen[player] = now
    local range,matrix,px,py = distance(trunk,player)
    if not range then
        if trunk.canUse(trunk.mission,player) then tell(player,"The trunk is unavailable.") end
        return
    end
    if range > T.openRadius or not T.isBehind(matrix,trunk.spec,px,py) then return end
    if trunk.locked then return tell(player,"The trunk is locked.") end
    if trunk.player then return tell(player,"Someone is already using this trunk.") end

    nextSession = nextSession+1
    trunk.player,trunk.token,trunk.readyAt,trunk.origin = player,nextSession,now+420,matrix[4]
    trunk.playerStart = {px,py}
    sessions[player] = trunk
    local x,y = T.world(matrix,0,-trunk.spec.rear,0)
    setElementRotation(player,0,0,math.deg(math.atan2(px-x,y-py))%360,"default",true)
    setPedAnimation(player,"ped","CAR_open_LHS",400,false,false,true,false)
    moveLid(trunk,1,650)
    triggerClientEvent(player,"dyom:trunkOpened",resourceRoot,vehicle,trunk.token,trunk.autoClose)
    sendSlots(trunk)
    return true
end

remote("trunkClose",function(player, token, walkedAway)
    local trunk = sessions[player]
    if not trunk or trunk.token ~= token then return end
    local range = distance(trunk,player)
    local leaveOpen = walkedAway == true and range and range > T.leaveRadius and not trunk.autoClose
    release(trunk,not leaveOpen)
end)

remote("trunkTake",function(player, token, index, replacement)
    local trunk = sessions[player]
    if not trunk or trunk.token ~= token or getTickCount() < trunk.readyAt then return end
    local slot = trunk.slots[index]
    if not slot or not slot.ready then return end
    local range,_,x,y = distance(trunk,player)
    if not range then return release(trunk) end
    if outOfReach(trunk,range,x,y) then return release(trunk,trunk.autoClose) end

    local item, amount = slot.item,slot.amount
    local granted, message
    if item == "health" or item == "armour" then
        local health = item == "health"
        local current = health and getElementHealth(player) or getPedArmor(player)
        local limit = health and DyomOptions.healthLimit(player) or 100
        if current >= limit-0.01 then return tell(player,T.itemName(item).." is already full.") end
        local value = math.min(current+amount,limit)
        local setter = health and setElementHealth or setPedArmor
        granted, message = setter(player,value),("%s +%d"):format(T.itemName(item),math.floor(value-current+0.5))
    else
        local weaponSlot = getSlotFromWeapon(item)
        local previous = getPedWeapon(player,weaponSlot)
        if previous ~= 0 and previous ~= item and previous ~= replacement then
            return tell(player,"Confirm the weapon replacement.")
        end
        granted = giveWeapon(player,item,amount,true)
        if granted and previous ~= 0 and previous ~= item and weaponSlot >= 3 and weaponSlot <= 5 then
            setWeaponAmmo(player,item,amount)
        end
        message = T.itemName(item)
        if weaponSlot >= 2 and weaponSlot <= 9 then message = ("%s: %d ammo"):format(message,amount) end
    end
    if not granted then return tell(player,"Could not take this item.") end

    slot.ready = false
    slot.refillAt = trunk.refill > 0 and getTickCount()+trunk.refill*1000 or nil
    setPedAnimation(player,"ped","CAR_close_LHS",320,false,false,true,false)
    visibleState(trunk)
    sendSlots(trunk)
    tell(player,message)
end)

setTimer(function()
    local now = getTickCount()
    for player,trunk in pairs(sessions) do
        local range,_,x,y = distance(trunk,player)
        if not range then release(trunk)
        elseif outOfReach(trunk,range,x,y) then release(trunk,trunk.autoClose) end
    end
    for _,trunk in pairs(trunks) do
        local changed = false
        for _,slot in ipairs(trunk.slots) do
            if slot.refillAt and now >= slot.refillAt then
                slot.ready,slot.refillAt,changed = true,nil,true
            end
        end
        if changed then
            visibleState(trunk)
            if trunk.player then sendSlots(trunk) end
        end
    end
end,150,0)

addEventHandler("onElementDestroy",root,function()
    local trunk = trunks[source]
    if not trunk then return end
    trunks[source] = nil
    release(trunk)
end)

addEventHandler("onPlayerQuit",root,function()
    lastOpen[source] = nil
    if sessions[source] then release(sessions[source]) end
end)
