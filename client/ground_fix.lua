-- Legacy DYOM missions: the .dat files do not agree on heights (some store the ground, some the player's centre),
-- so an actor, pick-up or checkpoint can come out under the ground or floating, and a pick-up in a wall. When the player comes close (the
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

-- a mission object close by (maybe not solid yet in this game): it may stand on it
local function objectNear(x, y, z, below)
    for _, object in ipairs(getElementsByType("object", resourceRoot)) do
        local ox, oy, oz = getElementPosition(object)
        if math.abs(ox - x) <= 4 and math.abs(oy - y) <= 4 and oz <= z + 0.5 and oz >= below - 1 then return true end
    end
    return false
end

-- The floor under the element. The ray starts just above the element's centre: starting 1.5 m up began above
-- porch roofs, awnings and low ceilings, found those first and put the actor or pick-up on top of them.
-- Nothing below it: it sank into the ground, and the surface just above it (at most 3.5 m: higher up is a roof
-- or a bridge, not the ground it sank into) is the ground, unless a mission object it may stand on is near.
local function ground(x, y, z)
    local floor = surface(x, y, z + 0.9, z - 40)
    if floor then return floor end
    if objectNear(x, y, z, z - 40) then return nil end
    return surface(x, y, z + 3.5, z - 1.5)
end

-- a mission object under it: then it is not floating, it stands on that
local function objectBelow(x, y, z, gz) return objectNear(x, y, z, gz) end

-- A pick-up DYOM placed 1.5 m in front of the author can be in a wall or behind it: pushed out of walls
-- that are closer than 0.6 m (rays around it at its height), at most 0.8 m.
local function outOfWalls(x, y, z)
    local px, py = 0, 0
    for i = 0, 7 do
        local a = i * math.pi / 4
        local dx, dy = math.cos(a), math.sin(a)
        local hit, hx, hy = processLineOfSight(x, y, z, x + dx * 0.6, y + dy * 0.6, z, true, true, false, true, false, false, false, false)
        if hit then
            local d = math.sqrt((hx - x) ^ 2 + (hy - y) ^ 2)
            px, py = px - dx * (0.6 - d), py - dy * (0.6 - d)
        end
    end
    local len = math.sqrt(px * px + py * py)
    if len < 0.05 then return nil end
    if len > 0.8 then px, py = px / len * 0.8, py / len * 0.8 end
    return x + px, y + py
end

local function check(el, kind)
    local rule = RULES[kind]
    if not rule then return end
    local x, y, z = getElementPosition(el)
    local nx, ny
    if kind == "pickup" then nx, ny = outOfWalls(x, y, z) end
    local gz = ground(nx or x, ny or y, z)
    local newZ
    if kind=="marker" and getMarkerType(el)=="cylinder" then
        -- A doorway can stream before the stairs. Retry until collision is ready.
        if not gz then return false end
        if z-gz>=-1.5 and z-gz<=1.4 and math.abs(z-gz)>0.05 then
            newZ=gz
        end
    end
    if gz and not newZ then
        local height = z - gz
        if height < rule[2] then newZ = gz + rule[1]                          -- in the ground
        elseif height > rule[3] and height <= rule[4] and not objectBelow(x, y, z, gz) then
            newZ = gz + rule[1]                                               -- floating a little (not a flying checkpoint)
        end
    end
    if newZ or nx then triggerServerEvent("dyom:snapGround", resourceRoot, el, newZ or z, nx, ny) end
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
                        checked[el] = check(el, snap) ~= false
                    end
                end
            end
        end
    end
end, 700, 0)
