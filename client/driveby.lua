-- Drive-by: in a vehicle, press the right mouse button to lean out with a gun (left mouse button fires), press it
-- again to sit back. Passengers can use pistols, sub-machine guns, shotguns and rifles; drivers only the
-- sub-machine guns (as in single player). Works in and out of missions.

local PASSENGER = {22,23,24,25,26,28,29,30,31,32,33}
local DRIVER = {28,29,32}
local active = false

local function usable(list, weapon)
    for _, id in ipairs(list) do if id == weapon then return true end end
    return false
end

-- the gun to use: the one in hand if it fits, otherwise the best one carried
local function pickWeapon(list)
    local current = getPedWeapon(localPlayer)
    if usable(list, current) and getPedTotalAmmo(localPlayer) > 0 then return getPedWeaponSlot(localPlayer) end
    for _, slot in ipairs({4, 5, 3, 2, 6}) do
        local weapon = getPedWeapon(localPlayer, slot)
        if weapon and usable(list, weapon) and getPedTotalAmmo(localPlayer, slot) > 0 then return slot end
    end
end

local function stop()
    if not active then return end
    active = false
    if isPedInVehicle(localPlayer) then setPedDoingGangDriveby(localPlayer, false) end
end

local function toggle()
    if active then return stop() end
    local vehicle = getPedOccupiedVehicle(localPlayer)
    if not vehicle or isCursorShowing() or isMTAWindowActive() or dyomCutsceneActive then return end
    if dyomReleaseFirstPerson then dyomReleaseFirstPerson() end
    if getCameraTarget() ~= localPlayer and getCameraTarget() ~= vehicle then return end   -- free camera, cutscene
    local driver = getVehicleOccupant(vehicle, 0) == localPlayer
    local kind = getVehicleType(vehicle)
    -- pilots keep the mouse for their own weapons
    if driver and (kind == "Plane" or kind == "Helicopter") then return end
    local slot = pickWeapon(driver and DRIVER or PASSENGER)
    if not slot then
        outputChatBox(driver and "[DYOM] Drive-by: drivers need a sub-machine gun (Uzi, MP5, Tec-9)."
            or "[DYOM] Drive-by: you have no gun to shoot with.", 255, 220, 120)
        return
    end
    setPedWeaponSlot(localPlayer, slot)
    if setPedDoingGangDriveby(localPlayer, true) then active = true end
end

bindKey("mouse2", "down", toggle)

addEventHandler("onClientPlayerVehicleExit", localPlayer, function() active = false end)
addEventHandler("onClientPlayerWasted", localPlayer, function() active = false end)
-- the game may end it on its own (out of ammo, seat change)
setTimer(function()
    if active and (not isPedInVehicle(localPlayer) or not isPedDoingGangDriveby(localPlayer)) then active = false end
end, 500, 0)
