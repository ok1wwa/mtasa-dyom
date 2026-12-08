-- Actors glued to a vehicle (actor option "Glue to vehicle"):
--  * a ped attached to a vehicle keeps its own world heading when the vehicle turns, so it is turned every frame to
--    the vehicle's heading plus its glue rotation Z, except while it fights (the combat AI turns it towards its target)
--  * the weapon is kept in hand (attaching a ped can put it away)
local lastFight = {}
local FIGHT_GRACE = 1500

addEventHandler("onClientPreRender",root,function()
    local now = getTickCount()
    for _,ped in ipairs(getElementsByType("ped",root,true)) do
        local glue = getElementData(ped,"dyom:glued")
        if type(glue) == "table" and isElement(glue.vehicle) and not isPedDead(ped) then
            if getPedControlState(ped,"fire") or getPedControlState(ped,"aim_weapon") then lastFight[ped] = now end
            if not lastFight[ped] or now-lastFight[ped] > FIGHT_GRACE then
                local m = getElementMatrix(glue.vehicle)
                if m then
                    local heading = (math.deg(math.atan2(-m[2][1],m[2][2]))+(glue.rz or 0))%360
                    setElementRotation(ped,0,0,heading,"default",true)
                end
            end
            local weapon = tonumber(glue.weapon) or 0
            if weapon > 0 and getPedWeapon(ped) ~= weapon and getPedTotalAmmo(ped,getSlotFromWeapon(weapon)) > 0 then
                setPedWeaponSlot(ped,getSlotFromWeapon(weapon))
            end
        end
    end
end)

addEventHandler("onClientElementDestroy",root,function()
    if getElementType(source) == "ped" then lastFight[source] = nil end
end)
