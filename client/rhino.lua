-- GTA keys tank controls and the extra suspension lines to model 432.
-- Keep the network vehicle stock. Only the local, non-colliding skin and
-- editor previews use the allocated vehicle ID.
DyomRhino = {}
local R = DyomRhino
local models, skins, pending = {}, {}, {}
local visuals = {}
local turretParts = {"misc_a", "misc_b", "misc_c"}

function R.register(id, variant)
    local name = variant:lower():gsub("^432[_%- ]*", ""):gsub("[_%- ]", "")
    models[id] = {t34 = name == "t34"}
end

function R.unregister(id)
    models[id] = nil
end

-- Wheel mesh offsets need not match their dummy positions. The T-34
-- already has track geometry, so suppress the four car wheel copies even
-- when the dummies are inside the hull. Never change the native 432.
local wheelIndex = {lf=1, lb=2, rf=3, rb=4}
local masked = {}
local function prepare(vehicle, model)
    local original = masked[vehicle] or {getVehicleWheelStates(vehicle)}
    local states = model.t34 and {2, 2, 2, 2} or {unpack(original)}
    local changed = model.t34
    for name in pairs(getVehicleComponents(vehicle) or {}) do
        local side = name:lower():match("^wheel_([lr][fbm])") or name:lower():match("^spare_([lr]m)_dummy$")
        if side then
            local index = wheelIndex[side]
            local hide = model.t34
            if not hide and index then
                local x, y = getVehicleComponentPosition(vehicle, name, "root")
                hide = x and (math.abs(x) > 2.3 or math.abs(y) > 4.5)
            end
            if hide then
                setVehicleComponentVisible(vehicle, name, false)
                if index then states[index], changed = 2, true end
            end
        end
    end
    if changed then
        masked[vehicle] = original
        setVehicleWheelStates(vehicle, unpack(states))
    end
end

local function queue()
    if getElementType(source) ~= "vehicle" then return end
    if eventName == "onClientElementModelChange" and masked[source] then
        -- The editor can reuse one vehicle when switching variants.
        setVehicleWheelStates(source, unpack(masked[source]))
        masked[source] = nil
    end
    if models[getElementModel(source)] then pending[source] = true end
end
addEventHandler("onClientElementStreamIn", root, queue)
addEventHandler("onClientElementModelChange", root, queue)

-- The stock front seat can extend beyond a shorter hull. Hide only the
-- seated driver, preserving their previous alpha across changes of tank.
local hidden = {}
-- Record a single logical tank and its original opacity. The attached
-- visual is temporary and its local model ID expires after the mission.
function R.isVisual(vehicle)
    return visuals[vehicle]
end

function R.originalAlpha(e)
    local state = skins[e] or hidden[e]
    return state and state.alpha or getElementAlpha(e)
end

local function driverFor(skin, driver)
    local old = skin.driver
    if old and old ~= driver and hidden[old] and hidden[old].owner == skin then
        if isElement(old) and getElementAlpha(old) == 0 then setElementAlpha(old, hidden[old].alpha) end
        hidden[old] = nil
    end
    skin.driver = driver
    if driver then
        local alpha = getElementAlpha(driver)
        hidden[driver] = hidden[driver] or {alpha=alpha}
        hidden[driver].owner = skin
        if alpha ~= 0 then
            hidden[driver].alpha = alpha
            setElementAlpha(driver, 0)
        end
    end
end

function R.remove(tank)
    local skin = skins[tank]
    if not skin then return end
    skins[tank] = nil
    visuals[skin.vehicle] = nil
    driverFor(skin, nil)
    if isElement(tank) then setElementAlpha(tank, skin.alpha) end
    if isElement(skin.vehicle) then destroyElement(skin.vehicle) end
end

local function leave()
    pending[source] = nil
    if eventName == "onClientElementDestroy" then masked[source] = nil end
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
    visuals[vehicle] = true
    skins[tank] = {vehicle=vehicle, alpha=getElementAlpha(tank)}
    pending[vehicle] = true
    return true
end

addEventHandler("onClientPreRender", root, function()
    for vehicle in pairs(pending) do
        pending[vehicle] = nil
        local model = isElement(vehicle) and models[getElementModel(vehicle)]
        if model and isElementStreamedIn(vehicle) then
            prepare(vehicle, model)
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
            local driver = visible and getVehicleOccupant(tank, 0)
            driverFor(skin, driver and isPedInVehicle(driver) and driver or nil)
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
