-- GTA keys tank controls and the extra suspension lines to model 432.
-- Keep the network vehicle stock. Only the local, non-colliding skin and
-- editor previews use the allocated vehicle ID.
DyomRhino = {}
local R = DyomRhino
local models, skins, pending = {}, {}, {}
local turretParts = {"misc_a", "misc_b", "misc_c"}

function R.register(id)
    models[id] = true
end

function R.unregister(id)
    models[id] = nil
end

-- Some conversions park the normal car wheels outside the tracks. Only
-- suppress wheels outside a Rhino hull, keeping real road wheels intact.
local function prepare(vehicle)
    local parts = getVehicleComponents(vehicle)
    if not parts then return end
    local states = {0, 0, 0, 0}
    local changed = false
    for i, side in ipairs({"lf", "lb", "rf", "rb"}) do
        local name = "wheel_" .. side .. "_dummy"
        if parts[name] then
            local x, y = getVehicleComponentPosition(vehicle, name, "root")
            if x and (math.abs(x) > 2.3 or math.abs(y) > 4.5) then
                states[i], changed = 2, true
            end
        end
    end
    if changed then setVehicleWheelStates(vehicle, unpack(states)) end
end

local function queue()
    if getElementType(source) == "vehicle" and models[getElementModel(source)] then
        pending[source] = true
    end
end
addEventHandler("onClientElementStreamIn", root, queue)
addEventHandler("onClientElementModelChange", root, queue)

function R.remove(tank)
    local skin = skins[tank]
    if not skin then return end
    skins[tank] = nil
    if isElement(tank) then setElementAlpha(tank, skin.alpha) end
    if isElement(skin.vehicle) then destroyElement(skin.vehicle) end
end

local function leave()
    pending[source] = nil
    R.remove(source)
end
addEventHandler("onClientElementStreamOut", root, leave)
addEventHandler("onClientElementDestroy", root, leave)

function R.apply(tank, id)
    if skins[tank] and isElement(skins[tank].vehicle) and getElementModel(skins[tank].vehicle) == id then return true end
    R.remove(tank)
    if not isElementStreamedIn(tank) then return true end
    local x, y, z = getElementPosition(tank)
    local vehicle = createVehicle(id, x, y, z)
    if not vehicle then return false end
    setElementInterior(vehicle, getElementInterior(tank))
    setElementDimension(vehicle, getElementDimension(tank))
    setVehicleDamageProof(vehicle, true)
    setVehicleLocked(vehicle, true)
    setVehicleColor(vehicle, getVehicleColor(tank, true))
    if not setElementCollisionsEnabled(vehicle, false) or not attachElements(vehicle, tank) then
        destroyElement(vehicle)
        return false
    end
    skins[tank] = {vehicle=vehicle, alpha=getElementAlpha(tank)}
    pending[vehicle] = true
    return true
end

addEventHandler("onClientPreRender", root, function()
    for vehicle in pairs(pending) do
        pending[vehicle] = nil
        if isElement(vehicle) and models[getElementModel(vehicle)] and isElementStreamedIn(vehicle) then
            prepare(vehicle)
        end
    end
    for tank, skin in pairs(skins) do
        local vehicle = skin.vehicle
        if not isElement(tank) or not isElement(vehicle) or getElementModel(tank) ~= 432 then
            R.remove(tank)
        else
            local dim, interior = getElementDimension(tank), getElementInterior(tank)
            if getElementDimension(vehicle) ~= dim then setElementDimension(vehicle, dim) end
            if getElementInterior(vehicle) ~= interior then setElementInterior(vehicle, interior) end
            -- Never hide the playable tank while its skin is still streaming.
            -- Show the native wreck after an explosion, until repaired.
            local visible = isElementStreamedIn(vehicle) and not isVehicleBlown(tank)
            local alpha = visible and 0 or skin.alpha
            if getElementAlpha(tank) ~= alpha then setElementAlpha(tank, alpha) end
            local skinAlpha = visible and skin.alpha or 0
            if getElementAlpha(vehicle) ~= skinAlpha then setElementAlpha(vehicle, skinAlpha) end
            if visible then
                skin.parts = skin.parts or getVehicleComponents(vehicle)
                for _, name in ipairs(turretParts) do
                    if skin.parts and skin.parts[name] then
                        local x, y, z = getVehicleComponentRotation(tank, name, "parent")
                        if x then setVehicleComponentRotation(vehicle, name, x, y, z, "parent") end
                    end
                end
            end
        end
    end
end)
