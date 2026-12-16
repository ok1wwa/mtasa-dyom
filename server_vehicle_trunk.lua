-- The server owns every slot and every open session, including in co-op.
local T = DyomTrunk
local trunks, sessions, lastOpen = {}, {}, {}
local nextSession = 0

-- Immutable tags can be shared with retry, rescue and reconnect snapshots.
T.variants=setmetatable({},{__mode="k"})
function T.setVariants(player,tag)
    -- A retry allocates a new mission dimension, including for returning guests.
    if tag and tag[1]~=getElementDimension(player) then
        tag={getElementDimension(player),unpack(tag,2)}
    end
    if T.variants[player]==tag then return end
    T.variants[player]=tag
    if tag then setElementData(player,"dyom:weaponVariant",tag,true,"deny")
    else removeElementData(player,"dyom:weaponVariant") end
end

function T.replaceVariant(player,slot,item)
    local old=T.variants[player]
    local tag={getElementDimension(player)}
    for i=2,old and #old or 1 do
        if getSlotFromWeapon(T.base(old[i]))~=slot then tag[#tag+1]=old[i] end
    end
    if type(item)=="string" then tag[#tag+1]=item end
    T.setVariants(player,tag[2] and tag or nil)
end

local function tell(player, message)
    outputChatBox("[Trunk] "..message,player,255,220,120)
end

local function contents(slot)
    return slot.stored or (slot.ready and slot)
end

local function visibleState(trunk)
    local empty = true
    for _,slot in ipairs(trunk.slots) do
        if contents(slot) then empty = false; break end
    end
    setElementData(trunk.vehicle,T.dataKey,{
        marker=trunk.marker and (not empty or not trunk.hideEmpty),
        locked=trunk.locked,
    },true,"deny")
end

local function sendSlots(trunk)
    local slots = {}
    for i,slot in ipairs(trunk.slots) do
        local item = contents(slot)
        slots[i] = item and {item=item.item,amount=item.amount,revision=slot.revision} or false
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

local function release(trunk, smooth)
    local player = trunk.player
    if not player then return end
    sessions[player],trunk.player = nil,nil
    if trunks[trunk.vehicle] == trunk and isElement(trunk.vehicle) then
        moveLid(trunk,0,350)
    end
    if isElement(player) then
        triggerClientEvent(player,"dyom:trunkClosed",resourceRoot,trunk.token,smooth == true)
    end
end

function T.register(mission, vehicle, row, canUse)
    if not row.trunkEnabled then return end
    local trunk = {
        mission=mission, vehicle=vehicle, spec=T.profile(row.model), canUse=canUse,
        locked=row.trunkLocked,
        marker=row.trunkMarker, hideEmpty=row.trunkHideEmpty, refill=row.trunkRefill,
        slots={},
    }
    for i=1,T.slotCount do
        local item = row["trunkItem"..i]
        trunk.slots[i] = {item=item,amount=row["trunkAmount"..i],ready=item ~= "empty",revision=0}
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
        slots[i] = {ready=slot.ready,delay=slot.refillAt and math.max(0,slot.refillAt-now),
            stored=slot.stored and {item=slot.stored.item,amount=slot.stored.amount}}
    end
    return slots
end

function T.restore(vehicle, slots, now)
    local trunk = trunks[vehicle]
    if not trunk or not slots then return end
    for i,slot in ipairs(trunk.slots) do
        local saved = slots[i]
        if saved then
            slot.ready,slot.stored = saved.ready,saved.stored
            slot.refillAt = saved.delay and now+saved.delay
        end
    end
    visibleState(trunk)
end

local function distance(trunk, player)
    local mission,vehicle = trunk.mission,trunk.vehicle
    if not trunk.canUse(mission,player) then return nil,nil,nil,nil,"You cannot use the trunk right now." end
    if isPedInVehicle(player)
        or getElementDimension(player) ~= getElementDimension(vehicle)
        or getElementInterior(player) ~= getElementInterior(vehicle) then return end
    local matrix = getElementMatrix(vehicle)
    -- an unavailable car (moving, overturned, lid missing) is already shown by the client's prompt
    if not T.vehicleAvailable(vehicle,matrix,trunk.spec) then return end
    if trunk.player and T.vehicleMoved(matrix,trunk.origin) then return end
    local x,y,z = T.point(matrix,trunk.spec)
    local px,py,pz = getElementPosition(player)
    -- Ground distance: an unsynced parked car can still sit at its spawn height on the server.
    local range = getDistanceBetweenPoints2D(x,y,px,py)
    if math.abs(z-pz) > 2.5 then range = range+math.abs(z-pz)-2.5 end
    return range,matrix,px,py
end

local function outOfReach(trunk, range, x, y)
    if range > T.leaveRadius+T.serverSlack then return true end
    if getTickCount() < trunk.openedAt+T.openDuration then
        trunk.playerStart[1],trunk.playerStart[2] = x,y
        return false
    end
    return T.playerMoved(x,y,trunk.playerStart,T.syncAwayDistance)
end

local function remote(name, handler)
    addEvent("dyom:"..name,true)
    DyomGame.on("dyom:"..name,resourceRoot,function(...)
        if client then handler(client,...) end
    end,false)
end

function T.open(player, vehicle)
    local trunk = trunks[vehicle]
    if not trunk or sessions[player] then return end
    local now = getTickCount()
    if lastOpen[player] and now-lastOpen[player] < 300 then return end
    lastOpen[player] = now
    local range,matrix,px,py,reason = distance(trunk,player)
    -- The request can arrive after the player or vehicle has moved, and in co-op the
    -- server's copy of a guest and of an unoccupied car lags their own game a little.
    -- The client already checked the exact spot, so the server only allows some slack.
    if reason then return tell(player,reason) end
    if not range then return end
    if range > T.openRadius+T.serverSlack
        or not T.isBehind(matrix,trunk.spec,px,py,T.serverSlack) then
        return tell(player,"Stand right behind the vehicle to open the trunk.")
    end
    if trunk.locked then return tell(player,"The trunk is locked.") end
    if trunk.player then return tell(player,"Someone is already using this trunk.") end

    nextSession = nextSession+1
    trunk.player,trunk.token,trunk.openedAt,trunk.origin = player,nextSession,now,matrix[4]
    trunk.playerStart = {px,py}
    sessions[player] = trunk
    local x,y = T.world(matrix,0,-trunk.spec.rear,0)
    setElementRotation(player,0,0,math.deg(math.atan2(px-x,y-py))%360,"default",true)
    setPedAnimation(player,"ped","CAR_open_LHS",400,false,false,true,false)
    moveLid(trunk,1,T.openDuration)
    triggerClientEvent(player,"dyom:trunkOpened",resourceRoot,vehicle,trunk.token)
    sendSlots(trunk)
    return true
end

remote("trunkClose",function(player, token)
    local trunk = sessions[player]
    if trunk and trunk.token == token then release(trunk,true) end
end)

local function accessibleSlot(player, token, index)
    local trunk = sessions[player]
    if not trunk or trunk.token ~= token or getTickCount()-trunk.openedAt < T.openDuration then return end
    local slot = trunk.slots[index]
    if not slot then return end
    local range,_,x,y = distance(trunk,player)
    if not range then release(trunk); return end
    if outOfReach(trunk,range,x,y) then release(trunk,true); return end
    return trunk,slot
end

local function changedSlot(trunk, slot, player)
    slot.revision = slot.revision+1
    setPedAnimation(player,"ped","CAR_close_LHS",320,false,false,true,false)
    visibleState(trunk)
    sendSlots(trunk)
end

remote("trunkStore",function(player, token, index, expectedWeapon)
    local trunk,slot = accessibleSlot(player,token,index)
    if not slot or contents(slot) then return end
    local weaponSlot = getPedWeaponSlot(player)
    local weapon = getPedWeapon(player,weaponSlot)
    if weapon ~= expectedWeapon or not T.weaponModel(weapon) then return end
    local amount = T.weaponUsesAmmo(weaponSlot) and (getPedTotalAmmo(player,weaponSlot) or 0) or 1
    if not amount or amount < 1 then return tell(player,"The equipped weapon has no ammo.") end
    if not takeWeapon(player,weapon) then return tell(player,"Could not store this weapon.") end
    local item=T.equippedItem(player,weapon,T.variants[player])
    T.replaceVariant(player,weaponSlot)
    slot.stored = {item=item,amount=amount}
    changedSlot(trunk,slot,player)
    tell(player,T.itemName(item).." stored.")
end)

remote("trunkTake",function(player, token, index, replacement, revision)
    local trunk,slot = accessibleSlot(player,token,index)
    local entry = slot and contents(slot)
    if not entry or slot.revision ~= revision then return end
    local item, amount = entry.item,entry.amount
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
        item=T.base(item)
        local weaponSlot = getSlotFromWeapon(item)
        if not weaponSlot then return tell(player,"This weapon has no usable inventory slot.") end
        local previous = getPedWeapon(player,weaponSlot)
        local expected=T.replacement(player,previous,entry.item,T.variants[player])
        if expected and expected~=replacement then
            return tell(player,"Confirm the weapon replacement.")
        end
        local hasAmmo = T.weaponUsesAmmo(weaponSlot)
        local total = amount
        if hasAmmo and previous == item then
            total = (getPedTotalAmmo(player,weaponSlot) or 0)+amount
            if slot.stored and total > 65535 then return tell(player,"You cannot carry that much ammo.") end
        end
        granted = giveWeapon(player,item,math.min(amount,9999),true)
        if granted and hasAmmo and (amount > 9999
            or (previous ~= 0 and previous ~= item and weaponSlot >= 3 and weaponSlot <= 5)) then
            setWeaponAmmo(player,item,total)
        end
        if granted and (previous~=item or type(entry.item)=="string") then
            T.replaceVariant(player,weaponSlot,entry.item)
        end
        message = T.itemName(entry.item)
        if hasAmmo then message = ("%s: %d ammo"):format(message,amount) end
    end
    if not granted then return tell(player,"Could not take this item.") end

    if slot.stored then
        slot.stored = nil
    else
        slot.ready = false
        slot.refillAt = trunk.refill > 0 and getTickCount()+trunk.refill*1000 or nil
    end
    changedSlot(trunk,slot,player)
    tell(player,message)
end)

setTimer(function()
    local now = getTickCount()
    for player,trunk in pairs(sessions) do
        local range,_,x,y = distance(trunk,player)
        if not range then release(trunk)
        elseif outOfReach(trunk,range,x,y) then release(trunk,true) end
    end
    for _,trunk in pairs(trunks) do
        local changed = false
        for _,slot in ipairs(trunk.slots) do
            if not slot.stored and slot.refillAt and now >= slot.refillAt then
                slot.ready,slot.refillAt,changed = true,nil,true
                slot.revision = slot.revision+1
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
