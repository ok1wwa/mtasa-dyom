-- Run from the repository root. Custom weapons: the muzzle-flash part of a weapon .dff is taken out before the
-- held weapon's object model is loaded (an object model keeps one part and took the flash).
dofile("client/dff_strip.lua")
local function u32(n) return string.char(n%256,math.floor(n/256)%256,math.floor(n/65536)%256,math.floor(n/16777216)%256) end
local function chunk(kind,body) return u32(kind)..u32(#body)..u32(0x1803FFFF)..body end
local function frame(parent,x) -- rotation (identity), position, parent, flags
    local rot = ""
    for _,v in ipairs({1,0,0,0,1,0,0,0,1}) do rot = rot..(v == 1 and u32(0x3F800000) or u32(0)) end
    return rot..u32(0)..u32(0)..u32(0)..u32(parent < 0 and 0xFFFFFFFF or parent)..u32(0)
end
-- a weapon clump like a GTA weapon: frame 0 "Python" (the gun), frame 1 "gunflash"; two geometries, two atomics
local function weapon(flashName)
    local frames = chunk(0x01,u32(2)..frame(-1)..frame(0))
        ..chunk(0x03,chunk(0x253F2FE,"Python"))..chunk(0x03,chunk(0x253F2FE,flashName))
    local geometries = chunk(0x01,u32(2))..chunk(0x0F,"GUN-GEOMETRY")..chunk(0x0F,"FLASH-GEOMETRY")
    local function atomic(frameIndex,geometry) return chunk(0x14,chunk(0x01,u32(frameIndex)..u32(geometry)..u32(5)..u32(0))..chunk(0x03,"")) end
    return chunk(0x10,chunk(0x01,u32(2)..u32(0)..u32(0))..chunk(0x0E,frames)..chunk(0x1A,geometries)
        ..atomic(0,0)..atomic(1,1)..chunk(0x03,""))
end
local function atomics(data)
    local list, at = {}, 13
    local stop = 12 + (data:byte(5)+data:byte(6)*256+data:byte(7)*65536)
    while at < stop do
        local kind = data:byte(at)+data:byte(at+1)*256+data:byte(at+2)*65536+data:byte(at+3)*16777216
        local size = data:byte(at+4)+data:byte(at+5)*256+data:byte(at+6)*65536
        if kind == 0x14 then list[#list+1] = data:byte(at+24) end -- the atomic's frame index
        at = at + 12 + size
    end
    return list, data:byte(25)
end

local original = weapon("gunflash")
local stripped, removed = DyomDff.withoutFlash(original)
assert(stripped and removed == 1, "the flash part is taken out")
local list, count = atomics(stripped)
assert(#list == 1 and list[1] == 0 and count == 1, "the gun (frame 0) is left, the clump counts one part")
assert(#stripped == #original - 52, "exactly the flash atomic's bytes are gone (a 52-byte chunk)")
assert(DyomDff.withoutFlash(weapon("Muzzle_01")), "a frame named muzzle... is a flash too")
assert(DyomDff.withoutFlash(weapon("sight")) == nil, "nothing to take out: the file is used as it is")
assert(DyomDff.withoutFlash("not a dff") == nil and DyomDff.withoutFlash(original:sub(1,60)) == nil, "damaged data is left alone")
print("DFF strip: weapon muzzle flashes taken out, the gun kept, other files untouched passed.")

local rhino = weapon("wheel_lm_dummy\0") .. "wheel_rm_dummy"
local fixed = assert(DyomDff.withoutRhinoMiddleWheels(rhino))
assert(#fixed == #rhino and fixed == rhino:gsub("wheel_lm_dummy","spare_lm_dummy"))
assert(DyomDff.withoutRhinoMiddleWheels(weapon("wheel_rm_dummy")))
assert(not DyomDff.withoutRhinoMiddleWheels(weapon("wheel_rf_dummy")))
assert(not DyomDff.withoutRhinoMiddleWheels(rhino:sub(1,80)))
print("Rhino middle wheel frame names changed without touching other data.")
