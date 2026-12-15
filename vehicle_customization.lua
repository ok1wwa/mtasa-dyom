local D = DyomOptions

local lastPaintjob = {
    [483]=0,[534]=2,[535]=2,[536]=2,[558]=2,[559]=2,[560]=2,
    [561]=2,[562]=2,[565]=2,[567]=2,[575]=1,[576]=2,
}

function D.vehiclePaintjobs(model)
    local choices = {-1}
    for id=0,(lastPaintjob[model] or -1) do choices[#choices+1] = id end
    return choices
end

function D.vehicleUpgradeCatalog(vehicle)
    local bySlot,slotByID = {},{}
    for slot=0,16 do
        local choices = getVehicleCompatibleUpgrades(vehicle,slot)
        if type(choices) == "table" and #choices > 0 then
            table.sort(choices)
            bySlot[slot] = choices
            for _,id in ipairs(choices) do slotByID[id] = slot end
        end
    end
    return bySlot,slotByID
end

function D.readVehicleUpgrades(raw,slotByID)
    if raw == nil then return {} end
    if type(raw) ~= "table" or #raw > 17 then return nil end
    local bySlot,count = {},0
    for key,id in pairs(raw) do
        if type(key) ~= "number" or key%1 ~= 0 or key < 1 or key > #raw
            or type(id) ~= "number" then return nil end
        local slot = slotByID[id]
        if slot == nil or bySlot[slot] then return nil end
        bySlot[slot],count = id,count+1
    end
    if count ~= #raw then return nil end
    return D.vehicleUpgradeList(bySlot)
end

function D.vehicleUpgradeList(bySlot)
    local result = {}
    for slot=0,16 do
        if bySlot[slot] then result[#result+1] = bySlot[slot] end
    end
    return result
end

function D.readOpenVehiclePanels(raw)
    local open = {}
    if type(raw) == "string" then
        for door in raw:gmatch("[0-5]") do open[tonumber(door)] = true end
    end
    return open
end

function D.writeOpenVehiclePanels(open)
    local doors = {}
    for door=0,5 do
        if open[door] then doors[#doors+1] = tostring(door) end
    end
    return table.concat(doors,",")
end

function D.applyVehicleParts(vehicle,row)
    if row.paintjob and row.paintjob >= 0 then setVehiclePaintjob(vehicle,row.paintjob) end
    if not row.customModel then
        if row.rims and row.rims > 0 then addVehicleUpgrade(vehicle,row.rims) end
        for _,id in ipairs(row.upgrades or {}) do addVehicleUpgrade(vehicle,id) end
    end
    if row.plateText and row.plateText ~= "" then setVehiclePlateText(vehicle,row.plateText) end
    if row.openDoors ~= nil then
        local open = D.readOpenVehiclePanels(row.openDoors)
        for door=0,5 do setVehicleDoorOpenRatio(vehicle,door,open[door] and 1 or 0) end
    end
end
