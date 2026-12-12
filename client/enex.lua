-- Entrances and exits (server_enex.lua): standing in a yellow arrow, press E to go in or out.

local sw, sh = guiGetScreenSize()
local current      -- the arrow the player stands in

local function inside(marker)
    return isElement(marker) and getElementDimension(marker) == getElementDimension(localPlayer)
        and getElementInterior(marker) == getElementInterior(localPlayer) and isElementWithinMarker(localPlayer, marker)
end

addEventHandler("onClientMarkerHit", resourceRoot, function(player, sameDimension)
    if player == localPlayer and sameDimension and getElementData(source, "dyom:enex") then current = source end
end)
addEventHandler("onClientMarkerLeave", resourceRoot, function(player)
    if player == localPlayer and source == current then current = nil end
end)

local function usable()
    return current and inside(current) and not isPedInVehicle(localPlayer) and not isPedDead(localPlayer)
        and not dyomCutsceneActive and not isCursorShowing() and not isMTAWindowActive() and not guiGetInputEnabled()
end

addEventHandler("onClientKey", root, function(key, down)
    if key ~= "e" or not down or not usable() then return end
    cancelEvent()
    triggerServerEvent("dyom:enexUse", resourceRoot, current)
end, true, "high+2")

addEventHandler("onClientRender", root, function()
    if not current then return end
    if not usable() then
        if not inside(current) then current = nil end
        return
    end
    local text = getElementData(current, "dyom:enex") == "exit" and "Press E to go out" or "Press E to go in"
    local x, y, w, h = 0, sh * 0.72, sw, 30
    dxDrawText(text, x + 1, y + 1, x + w + 1, y + h + 1, tocolor(0, 0, 0, 220), 1.4, "default-bold", "center", "center")
    dxDrawText(text, x, y, x + w, y + h, tocolor(255, 220, 40, 255), 1.4, "default-bold", "center", "center")
end)
