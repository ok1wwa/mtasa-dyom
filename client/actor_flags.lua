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

-- Must-survive actors (and actors the mission protects for now) take 35% of the damage that actors, their cars
-- and explosions deal; GTA's own ped damage let a few enemies kill them in seconds, ending the mission. Players
-- still hurt them fully. Health is the syncer's to change; every game cancels its own copy of the hit.
DYOM_GUARDED_DAMAGE = 0.35
addEventHandler("onClientPedDamage", resourceRoot, function(attacker, weapon, bodypart, loss)
    if DyomCombat and DyomCombat.damageRejected(source,attacker,weapon) then return end
    if not getElementData(source, "dyom:guarded") or isPedDead(source) then return end
    -- wasEventCancelled() describes the previous completed event. Honour
    -- the current headshot rule before manually changing protected health.
    if bodypart==9 and weapon and weapon>=22 and weapon<=34
        and getElementData(source,"dyom:headshot")=="immune" then return end
    local who = attacker
    if isElement(who) and getElementType(who) == "vehicle" then who = getVehicleController(who) end
    if isElement(who) and getElementType(who) == "player" then return end
    loss = tonumber(loss) or 0
    if loss <= 0 then return end
    local health = getElementHealth(source) - loss * DYOM_GUARDED_DAMAGE
    if health <= 1 then return end -- a hit that kills anyway stays GTA's
    cancelEvent()
    if isElementSyncer(source) then setElementHealth(source, health) end
end)
