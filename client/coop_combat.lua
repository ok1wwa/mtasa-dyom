-- Client-side Co-op Enemy Damage Sync
-- Ensures shots, melee hits, explosions, and vehicle impacts from ANY co-op player
-- (host or guest) register reliably on mission actors without double-damage.

-- mission actors and police (police have "dyom:police" instead of a group; without them here a teammate's shots on
-- a cop synced by another player were dropped and cops seemed unkillable)
local function isMissionPed(ped)
    return isElement(ped) and getElementType(ped) == "ped"
        and getElementDimension(ped) ~= 0
        and (getElementData(ped, "dyom:group") ~= false or getElementData(ped, "dyom:police") ~= false)
end

local function attackingPlayerOf(attacker)
    if not isElement(attacker) then return nil end
    local kind = getElementType(attacker)
    if kind == "player" then return attacker end
    if kind == "vehicle" then
        local driver = getVehicleController(attacker)
        if isElement(driver) and getElementType(driver) == "player" then
            return driver
        end
    end
    return nil
end

addEventHandler("onClientPedDamage", resourceRoot, function(attacker, weapon, bodypart, loss)
    if not isMissionPed(source) or isPedDead(source) then return end
    local shooter = attackingPlayerOf(attacker)
    if not shooter then return end -- NPC vs NPC or environment damage: leave to native syncer

    -- actor_flags.lua handles instant and immune hits, including zero-loss hits.
    if bodypart == 9 and weapon and weapon >= 22 and weapon <= 34 then
        local mode = getElementData(source,"dyom:headshot")
        if mode == "immune" or mode == "instant" then return end
    end
    if shooter == localPlayer then
        -- If we are NOT this ped's syncer, relay our hit directly to the server
        -- so the host/syncer cannot overwrite or drop our damage.
        if not isElementSyncer(source) and (tonumber(loss) or 0) > 0 then
            triggerServerEvent("dyom:coopPedHit", resourceRoot, source, weapon or 0, bodypart or 3, loss)
        end
    else
        -- A remote co-op teammate hit a ped that we happen to sync:
        -- cancel duplicate local damage so their authoritative relay applies damage once,
        -- but let the AI know who attacked it (it turns on the shooter).
        if isElementSyncer(source) then
            if dyomProvokePed then dyomProvokePed(source, shooter) end
            cancelEvent()
        end
    end
end)

-- The syncer may never see a distant teammate's local damage event.
addEvent("dyom:pedProvoked",true)
addEventHandler("dyom:pedProvoked",resourceRoot,function(ped,shooter)
    if isMissionPed(ped) and isElementSyncer(ped) then dyomProvokePed(ped,shooter) end
end)
