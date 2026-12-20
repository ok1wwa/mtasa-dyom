-- Custom weapons: a weapon .dff is a clump of two parts, the gun and its muzzle flash (a part on a frame named
-- "gunflash", sometimes "muzzle..."). The held weapon is an object model, and an object model takes a single
-- part from the clump; it took the flash, so actors and the player held nothing but a muzzle flash. The flash
-- parts (atomics) are taken out of the clump before the model is loaded, which leaves the gun.
-- Plain Lua 5.1 (no bit library): the RenderWare stream is read and rebuilt as byte strings.
DyomDff = {}
local CLUMP, STRUCT, EXTENSION, FRAMELIST, ATOMIC, FRAMENAME = 0x10, 0x01, 0x03, 0x0E, 0x14, 0x253F2FE

local function u32(data, at)
    local a, b, c, d = data:byte(at, at + 3)
    if not d then return nil end
    return a + b * 256 + c * 65536 + d * 16777216
end

local function pack32(n)
    return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256)
end

-- the chunks directly inside [first, last]: {type, size, version, start, bodyStart, stop}
local function chunks(data, first, last)
    local list, at = {}, first
    while at + 11 <= last do
        local kind, size, version = u32(data, at), u32(data, at + 4), u32(data, at + 8)
        if not kind or not size or at + 11 + size > last then return nil end
        list[#list + 1] = {kind, size, version, at, at + 12, at + 11 + size}
        at = at + 12 + size
    end
    return at == last + 1 and list or nil
end

-- frame index -> name (FrameName extensions, one extension per frame after the frame list's struct)
local function frameNames(data, frameList, visit)
    local names, inner = {}, chunks(data, frameList[5], frameList[6])
    if not inner then return names end
    local index = 0
    for _, c in ipairs(inner) do
        if c[1] == EXTENSION then
            for _, e in ipairs(chunks(data, c[5], c[6]) or {}) do
                if e[1] == FRAMENAME then
                    names[index] = data:sub(e[5], e[6]):lower()
                    if visit then visit(names[index], e[5]) end
                end
            end
            index = index + 1
        end
    end
    return names
end

local function isFlash(name) return name and (name:find("flash", 1, true) or name:find("muzzle", 1, true)) ~= nil end

-- Returns the clump without its muzzle-flash atomics and how many were taken out; nil when it cannot tell
-- (not a clump, damaged, or nothing would be left).
function DyomDff.withoutFlash(data)
    if type(data) ~= "string" or #data < 12 or u32(data, 1) ~= CLUMP then return nil end
    local size = u32(data, 5)
    if 12 + size > #data then return nil end
    local parts = chunks(data, 13, 12 + size)
    if not parts or not parts[1] or parts[1][1] ~= STRUCT then return nil end
    local names = {}
    for _, c in ipairs(parts) do
        if c[1] == FRAMELIST then names = frameNames(data, c) end
    end
    local kept, removed, atomics = {}, 0, 0
    for _, c in ipairs(parts) do
        local drop = false
        if c[1] == ATOMIC then
            atomics = atomics + 1
            local inner = chunks(data, c[5], c[6])
            local frame = inner and inner[1] and inner[1][1] == STRUCT and u32(data, inner[1][5])
            drop = frame ~= nil and isFlash(names[frame])
        end
        if drop then removed = removed + 1 else kept[#kept + 1] = data:sub(c[4], c[6]) end
    end
    if removed == 0 or removed >= atomics then return nil, 0 end
    -- the clump's struct starts with its atomic count
    local struct = parts[1]
    kept[1] = data:sub(struct[4], struct[5] - 1) .. pack32(u32(data, struct[5]) - removed) .. data:sub(struct[5] + 4, struct[6])
    local body = table.concat(kept)
    return data:sub(1, 4) .. pack32(#body) .. data:sub(9, 12) .. body .. data:sub(13 + size), removed
end

local function modelData(path, transform)
    local file = fileOpen(path, true)
    if not file then return path end
    local data = fileRead(file, fileGetSize(file))
    fileClose(file)
    return transform(data) or path
end

function DyomDff.weaponData(path)
    return modelData(path, DyomDff.withoutFlash)
end

-- GTA clones the road wheel onto wheel_lm_dummy and wheel_rm_dummy, then
-- hides both only on ID 432. A dynamic skin must not request those clones.
-- Rename just the two frame tags, preserving all offsets and track meshes.
function DyomDff.withoutRhinoMiddleWheels(data)
    if type(data) ~= "string" or #data < 12 or u32(data, 1) ~= CLUMP then return end
    local last = 12 + u32(data, 5)
    if last > #data then return end
    local result, first = {}, 1
    for _, part in ipairs(chunks(data, 13, last) or {}) do
        if part[1] == FRAMELIST then
            frameNames(data, part, function(name, at)
                if name:match("^wheel_[lr]m_dummy%z*$") then
                    result[#result+1] = data:sub(first, at-1) .. "spare"
                    first = at+5
                end
            end)
        end
    end
    if first == 1 then return end
    result[#result+1] = data:sub(first)
    return table.concat(result)
end

function DyomDff.rhinoData(path)
    return modelData(path, DyomDff.withoutRhinoMiddleWheels)
end
