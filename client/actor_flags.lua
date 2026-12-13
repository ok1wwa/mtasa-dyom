-- Actor property: headshot handling.
--   "immune"  head hits from firearms do nothing
--   "instant" any firearm head hit kills at once (the shooter's client reports it to the server)

addEvent("dyom:headshotKill", true)

addEventHandler("onClientPedDamage", resourceRoot, function(attacker, weapon, bodypart)
    local mode = getElementData(source, "dyom:headshot")
    if not mode or bodypart ~= 9 or isPedDead(source) then return end
    weapon = tonumber(weapon) or 0
    if weapon < 22 or weapon > 34 then return end
    if mode == "immune" then
        cancelEvent()
    elseif mode == "instant" and isElement(attacker) and getElementType(attacker) == "player" then
        cancelEvent()
        if attacker == localPlayer then
            triggerServerEvent("dyom:headshotKill", resourceRoot, source, weapon)
        end
    end
end)
