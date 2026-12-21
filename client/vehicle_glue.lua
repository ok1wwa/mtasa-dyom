-- Glue to a vehicle (anywhere, in or out of a mission): stand on a vehicle - a partner's car, a truck bed,
-- a boat - and press G (command "dyomglue", can be rebound in the MTA binds) to stick to it; press it again
-- to let go. Handy in co-op when one player drives and the others ride on the roof.

local KEY = "g"

local function standingOn()
    local contact = getPedContactElement(localPlayer)
    if isElement(contact) and getElementType(contact) == "vehicle" then return contact end
    -- just jumped / bounced: look straight down for a vehicle
    local x, y, z = getElementPosition(localPlayer)
    local hit, _, _, _, element = processLineOfSight(x, y, z, x, y, z - 2.2, false, true, false, false, false,
        false, false, false, localPlayer)
    if hit and isElement(element) and getElementType(element) == "vehicle" then return element end
end

local function toggleGlue()
    if isPedInVehicle(localPlayer) or isPedDead(localPlayer) or isCursorShowing()
        or dyomObjectEditorBusy() or dyomCarrecBusy() or dyomCameraBusy() then return end
    local vehicle = false
    if not isElementAttached(localPlayer) then
        vehicle = standingOn()
        if not vehicle then return end
    end
    triggerServerEvent("dyom:vehicleGlue", resourceRoot, vehicle)
    return true
end
addCommandHandler("dyomglue", toggleGlue)
bindKey(KEY, "down", "dyomglue")

-- G also runs MTA's enter_passenger. Consume both binds only when Glue
-- handles the press, leaving passenger entry and custom bindings intact.
addEventHandler("onClientKey", root, function(key, down)
    if not down or key ~= KEY or isChatBoxInputActive() or isMTAWindowActive() or guiGetInputEnabled()
        or dyomInputUses(key) then return end
    local commands = getCommandsBoundToKey(key, "down")
    if commands.dyomglue and commands.enter_passenger and toggleGlue() then cancelEvent() end
end, true, "low")
