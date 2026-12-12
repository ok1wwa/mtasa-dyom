-- Glue to a vehicle (anywhere, in or out of a mission): stand on a vehicle - a partner's car, a truck bed,
-- a boat - and press J (command "dyomglue", can be rebound in the MTA binds) to stick to it; press it again
-- to let go. Handy in co-op when one player drives and the others ride on the roof.

local KEY = "j"

local function standingOn()
    local contact = getPedContactElement(localPlayer)
    if isElement(contact) and getElementType(contact) == "vehicle" then return contact end
    -- just jumped / bounced: look straight down for a vehicle
    local x, y, z = getElementPosition(localPlayer)
    local hit, _, _, _, element = processLineOfSight(x, y, z, x, y, z - 2.2, false, true, false, false, false,
        false, false, false, localPlayer)
    if hit and isElement(element) and getElementType(element) == "vehicle" then return element end
end

addCommandHandler("dyomglue", function()
    if isPedInVehicle(localPlayer) or isPedDead(localPlayer) or isCursorShowing() then return end
    if isElementAttached(localPlayer) then
        triggerServerEvent("dyom:vehicleGlue", resourceRoot, false)
        return
    end
    local vehicle = standingOn()
    if not vehicle then
        outputChatBox("[DYOM] Stand on a vehicle to glue yourself to it.", 255, 220, 120)
        return
    end
    triggerServerEvent("dyom:vehicleGlue", resourceRoot, vehicle)
end)
bindKey(KEY, "down", "dyomglue")
