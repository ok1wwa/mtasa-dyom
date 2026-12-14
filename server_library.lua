DyomLibrary = {}
local L = DyomLibrary
local main = "mission_library_v2.json"
local backup = main .. ".recovery"
local blocked

-- Preserve the existing byte limit without splitting a multibyte character.
function L.truncate(s,limit)
    while limit>0 and s:byte(limit+1) and s:byte(limit+1)>=128 and s:byte(limit+1)<192 do
        limit=limit-1
    end
    return s:sub(1,limit)
end

local function decode(raw)
    if type(raw)~="string" then return end
    local index=fromJSON(raw)
    if type(index)~="table" then return end
    for key,row in pairs(index) do
        if type(key)~="string" or type(row)~="table" then return end
        if not row.hiddenLegacy and (type(row.name)~="string" or type(row.author)~="string") then return end
    end
    return index
end

function L.load(read)
    local exists=fileExists(main) or fileExists(main..".bak")
    local raw=read(main)
    local index=decode(raw)
    if not index then
        local copy=read(main..".bak") or false
        if not decode(copy) then copy=read(backup) end
        index=decode(copy)
        if index then
            if raw and not DyomPackages.write(main..".damaged",raw) then
                outputServerLog("[DYOM] Could not archive damaged index.")
            elseif DyomPackages.write(main,copy) then
                outputServerLog("[DYOM] Restored the mission library from backup.")
            end
        elseif not exists and not fileExists(backup) and not fileExists(backup..".bak") then
            index=decode(read("index.json"))
            if not index and not fileExists("index.json") then index={} end
        end
    elseif not fileExists(backup) then
        DyomPackages.write(backup,raw)
    end
    if not index and not blocked then
        outputServerLog("[DYOM] Invalid mission index. Writes blocked. Restore a backup or run dyomrebuild in the server console.")
    end
    blocked=not index
    return index or {},blocked
end

function L.save(index)
    if blocked then return false end
    local raw=toJSON(index,false,"spaces")
    if not decode(raw) or not DyomPackages.write(main,raw) then return false end
    if not DyomPackages.write(backup,raw) then outputServerLog("[DYOM] Could not update mission library backup.") end
    return true
end

function L.rebuild(read,scan)
    local _,damaged=L.load(read)
    if not damaged then return scan() end
    if type(pathListDir("missions"))~="table" then return {},0,0,"Missions directory unavailable." end
    for _,path in ipairs({main,main..".bak",backup}) do
        if fileExists(path) then
            local raw=read(path)
            if not raw or not DyomPackages.write(path..".damaged",raw) then return {},0,0,"Could not archive "..path end
        end
    end
    blocked=false
    local index,count,skipped,err=scan(decode(read("index.json")) or {})
    blocked=err~=nil
    return index,count,skipped,err
end
