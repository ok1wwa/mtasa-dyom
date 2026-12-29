-- Animation files (.ifp) of a mission: checks the file and lists its animation names for the animation browser.
-- GTA San Andreas (ANP3, ANP2) and Vice City / III style (ANPK) libraries, the formats MTA can load.
DyomIfpFile = {MAX_CLIPS = 1000}
local I = DyomIfpFile

local function int(data, at)
    local a, b, c, d = data:byte(at, at + 3)
    if not d then return nil end
    return a + 256 * (b + 256 * (c + 256 * d))
end

local function text(data, at, length)
    if at + length - 1 > #data then return nil end
    local value = data:sub(at, at + length - 1):match("^[^%z]*")
    if value and #value > 0 and #value <= 40 and not value:find("[%c\127-\255]") then return value end
end

local FRAME = {[1] = 20, [2] = 32, [3] = 10, [4] = 16}   -- bytes of one key frame by its type

-- ANP3 / ANP2: name, count, then every animation with its bones and their key frames
-- header: bytes after the bone count (ANP3 has the frames' size and a flag there); sized: go by that size. Some
-- tools write a wrong size, so the frames themselves are followed as well.
local function modern(data, header, sized)
    local count = int(data, 33)
    if not count or count < 1 or count > I.MAX_CLIPS then return nil end
    local clips, at = {}, 37
    for _ = 1, count do
        local name, bones = text(data, at, 24), int(data, at + 24)
        if not name or not bones or bones > 128 then return nil end
        at = at + 28
        local ending
        local bytes = int(data, at)
        if not bytes then return nil end
        at = at + header
        if sized then
            ending = at + bones * 36 + bytes
        end
        if ending then at = ending
        else
            for _ = 1, bones do
                local kind, frames = int(data, at + 24), int(data, at + 28)
                if not frames or not FRAME[kind] then return nil end
                at = at + 36 + FRAME[kind] * frames
            end
        end
        if at > #data + 1 then return nil end
        clips[#clips + 1] = name
    end
    return clips
end

-- ANPK: sections of a four letter name, a length and the content, each padded to four bytes
local function classic(data)
    if data:sub(9, 12) ~= "INFO" then return nil end
    local length, count = int(data, 13), int(data, 17)
    if not count or count < 1 or count > I.MAX_CLIPS then return nil end
    local function padded(n) return math.ceil(n / 4) * 4 end
    local clips, at = {}, 17 + padded(length)
    for _ = 1, count do
        local size = data:sub(at, at + 3) == "NAME" and int(data, at + 4)
        local name = size and size > 0 and size <= 64 and text(data, at + 8, size)
        if not name then return nil end
        at = at + 8 + padded(size)
        size = data:sub(at, at + 3) == "DGAN" and int(data, at + 4)
        if not size then return nil end
        at = at + 8 + padded(size)
        if at > #data + 4 then return nil end
        clips[#clips + 1] = name
    end
    return clips
end

-- the animation names in the file, or nil when it is not an animation library
function I.clips(data)
    if type(data) ~= "string" or #data < 40 then return nil end
    local kind = data:sub(1, 4)
    if kind == "ANP3" or kind == "ANP2" then return modern(data, 8, true) or modern(data, 8, false) or modern(data, 0, false) end
    if kind == "ANPK" then return classic(data) end
end
