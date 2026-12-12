-- Legacy DYOM missions: the .dat files do not agree on heights (some store the ground, some the player's centre),
-- so an actor, pick-up or checkpoint can come out under the ground or floating. When the player comes close (the
-- world's collision is loaded then), this game looks for the ground under each such element the server marked
-- ("dyom:snap", server.lua track) and asks the server to move it there.

local RANGE = 70
-- kind = {height above the ground, lowest / highest height that is fine, largest gap that counts as floating}
-- (actors only get the "under the ground" fix: one floating falls by itself, and one standing on a mission
-- object whose collision has not loaded yet must not be pulled down into it)
local RULES = {
    ped    = {1.0, 0.4, 2.2, 0},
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

-- a mission object under it (maybe not solid yet in this game): then it is not floating, it stands on that
local function objectBelow(x, y, z, gz)
    for _, object in ipairs(getElementsByType("object", resourceRoot)) do
        local ox, oy, oz = getElementPosition(object)
        if math.abs(ox - x) <= 4 and math.abs(oy - y) <= 4 and oz <= z + 0.5 and oz >= gz - 1 then return true end
    end
    return false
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
    elseif height > rule[3] and height <= rule[4] and not objectBelow(x, y, z, gz) then
        fix = true                                                        -- floating a little (not a flying checkpoint)
    end
    if fix then triggerServerEvent("dyom:snapGround", resourceRoot, el, gz + rule[1]) end
end

-- actors the server holds on a mission object (server.lua holdOnObjects): let go once the object is solid here
local holdReported = setmetatable({}, {__mode = "k"})
local function checkHeld(px, py, pz)
    local now = getTickCount()
    for _, ped in ipairs(getElementsByType("ped", root, true)) do
        if getElementData(ped, "dyom:hold") and now - (holdReported[ped] or 0) > 2000 then
            local x, y, z = getElementPosition(ped)
            if getDistanceBetweenPoints3D(px, py, pz, x, y, z) <= 150 then
                local hit = processLineOfSight(x, y, z, x, y, z - 2.5, true, true, false, true, false, false, false, false, ped)
                if hit then
                    holdReported[ped] = now
                    triggerServerEvent("dyom:holdRelease", resourceRoot, ped)
                end
            end
        end
    end
end

setTimer(function()
    local px, py, pz = getElementPosition(localPlayer)
    checkHeld(px, py, pz)
    local dim, int = getElementDimension(localPlayer), getElementInterior(localPlayer)
    for _, kind in ipairs({"ped", "pickup", "marker"}) do
        for _, el in ipairs(getElementsByType(kind, root, true)) do
            if not checked[el] then
                local snap = getElementData(el, "dyom:snap")
                if snap and not getElementData(el, "dyom:hold") and getElementDimension(el) == dim and getElementInterior(el) == int and not isElementAttached(el)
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
