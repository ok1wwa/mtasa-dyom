DyomMissionZip = {}

local crcTable = {}
for value=0,255 do
    local crc = value
    for _=1,8 do
        crc = bitTest(crc,1) and bitXor(bitRShift(crc,1),0xEDB88320) or bitRShift(crc,1)
    end
    crcTable[value] = crc
end

local function crc32(data,pause)
    local crc = 0xFFFFFFFF
    for i=1,#data do
        crc = bitXor(bitRShift(crc,8),crcTable[bitAnd(bitXor(crc,data:byte(i)),255)])
        if pause and i % 65536 == 0 then pause() end
    end
    return bitXor(crc,0xFFFFFFFF)
end

local function little(value,bytes)
    local out = {}
    for i=1,bytes do
        out[i] = string.char(value % 256)
        value = math.floor(value/256)
    end
    return table.concat(out)
end

-- Store ZIP entries without compression. Audio is normally already compressed.
function DyomMissionZip.build(folder,entries,pause)
    local files,central,offset = {},{},0
    local attributes = little(20,2) .. little(0x800,2) .. little(0,2) .. little(0,2) .. little(33,2)
    for _,entry in ipairs(entries) do
        local name = folder .. "/" .. entry.name
        local sizes = little(crc32(entry.data,pause),4) .. little(#entry.data,4) .. little(#entry.data,4)
        local fields = attributes .. sizes .. little(#name,2) .. little(0,2)
        local header = "PK\003\004" .. fields .. name
        files[#files+1] = header
        files[#files+1] = entry.data
        central[#central+1] = "PK\001\002" .. little(20,2) .. fields
            .. string.rep("\000",10) .. little(offset,4) .. name
        offset = offset + #header + #entry.data
    end
    local directory = table.concat(central)
    files[#files+1] = directory
    files[#files+1] = "PK\005\006" .. string.rep("\000",4) .. little(#entries,2) .. little(#entries,2)
        .. little(#directory,4) .. little(offset,4) .. little(0,2)
    return table.concat(files)
end
