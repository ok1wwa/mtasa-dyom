-- Legacy DYOM missions: the .dat files do not agree on heights (some store the ground, some the player's centre),
-- so an actor, pick-up or checkpoint can come out under the ground or floating. When the player comes close (the
-- world's collision is loaded then), this game looks for the ground under each such element the server marked
-- ("dyom:snap", server.lua track) and asks the server to move it there.

local RANGE = 70
-- kind = {height above the ground, lowest / highest height that is fine, largest gap that counts as floating}
local RULES = {
    ped    = {1.0, 0.4, 2.2, 8},
    pickup = {0.7, 0.0, 2.2, 6},
    marker = {0.0, -0.6, 1.4, 6},
}
local checked = setmetatable({}, {__mode = "k"})

local function surface(x, y, fromZ, toZ)
    local hit, _, _, gz = processLineOfSight(x, y, fromZ, x, y, toZ, true, true, false, true, false, false, false, false)
    return hit and gz or nil
end

-- the floor under the element; under the ground: the surface above it
local function ground(x, y, z)
    return surface(x, y, z + 1.5, z - 40) or surface(x, y, z + 80, z - 1.5)
end

local function check(el, kind)
    local rule = RULES[kind]
    if not rule then return end
    local x, y, z = getElementPosition(el)
    local gz = ground(x, y, z)
    if not gz then return end
    local height = z - gz
    local fix
    if height < rule[2] then fix = true                                   -- in the ground
    elseif height > rule[3] and height <= rule[4] then fix = true end     -- floating a little (not a flying checkpoint)
    if fix then triggerServerEvent("dyom:snapGround", resourceRoot, el, gz + rule[1]) end
end

setTimer(function()
    local px, py, pz = getElementPosition(localPlayer)
    local dim, int = getElementDimension(localPlayer), getElementInterior(localPlayer)
    for _, kind in ipairs({"ped", "pickup", "marker"}) do
        for _, el in ipairs(getElementsByType(kind, root, true)) do
            if not checked[el] then
                local snap = getElementData(el, "dyom:snap")
                if snap and getElementDimension(el) == dim and getElementInterior(el) == int and not isElementAttached(el)
                    and not (kind == "ped" and isPedInVehicle(el)) then
                    local x, y, z = getElementPosition(el)
                    if getDistanceBetweenPoints3D(px, py, pz, x, y, z) <= RANGE then
                        checked[el] = true
                        check(el, snap)
                    end
                end
            end
        end
    end
end, 700, 0)
