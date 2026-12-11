DyomPackages = {}
local P = DyomPackages

local audioLimits = DyomOptions.audioLimits
local audioLimit = audioLimits.fileBytes
local coverLimit = 512 * 1024
local textLimit = 64 * 1024
local packageLimit = audioLimits.totalBytes
local maxTracks = audioLimits.files
local chunkSize = 512 * 1024
local formats = {mp3=true,ogg=true,wav=true}
local grants = setmetatable({},{__mode="k"})
local transfers = setmetatable({},{__mode="k"})
local blobs = setmetatable({},{__mode="v"})

local function list(path)
    if not pathIsDirectory(path) then
        if pathIsFile(path) then return nil,"Expected a directory at " .. path .. "." end
        return {}
    end
    local entries = pathListDir(path)
    if type(entries) ~= "table" then return nil,"Could not read " .. path .. "." end
    return entries
end

function P.root(folder)
    return "missions/" .. folder .. "/"
end

local function read(path,limit,remaining)
    if not fileExists(path) then return nil,"file is unavailable" end
    local file = fileOpen(path,true)
    if not file then return nil,"server could not open the file" end
    local size = fileGetSize(file)
    local reason
    if not size or size <= 0 then
        reason = "file is empty or its size could not be read"
    elseif size > limit then
        reason = ("file is %.2f MiB (limit: %g MiB)"):format(size/1048576,limit/1048576)
    elseif remaining and size > remaining then
        reason = ("mission audio would exceed %g MiB"):format(packageLimit/1048576)
    end
    local data = not reason and fileRead(file,size)
    fileClose(file)
    if type(data) == "string" and #data == size then return data end
    return nil,reason or "server could not read the entire file"
end

function P.write(path,data)
    if type(data) ~= "string" then return false end
    local temp,backup = path .. ".tmp",path .. ".bak"
    if fileExists(temp) and not fileDelete(temp) then return false end
    local file = fileCreate(temp)
    if not file then return false end
    local size = fileWrite(file,data)
    fileClose(file)
    if size ~= #data then fileDelete(temp); return false end
    if not fileExists(path) and fileExists(backup) and not fileRename(backup,path) then
        fileDelete(temp)
        return false
    end
    local replacing = fileExists(path)
    if fileExists(backup) and not fileDelete(backup) or replacing and not fileRename(path,backup) then
        fileDelete(temp)
        return false
    end
    if not fileRename(temp,path) then
        if replacing then fileRename(backup,path) end
        fileDelete(temp)
        return false
    end
    if replacing then fileDelete(backup) end
    return true
end

local function asset(path,ext,data)
    return {path=path,ext=ext,size=#data,token="asset:" .. ext .. ":" .. hash("sha256",data)}
end

local function xmlEscape(text)
    return (text:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"):gsub('"',"&quot;"):gsub("'","&apos;"))
end

local function compatible(data,ext)
    if ext == "ogg" then return data:sub(1,4) == "OggS" end
    if ext == "wav" then return data:sub(1,4) == "RIFF" and data:sub(9,12) == "WAVE" end
    local first,second = data:byte(1,2)
    return data:sub(1,3) == "ID3" or first == 255 and second and second >= 224
end

local function scan(folder)
    local audioPath = P.root(folder) .. "audio"
    local files,reason = list(audioPath)
    if not files then return nil,reason end
    local dir = audioPath .. "/"
    table.sort(files)
    local rows,issues,seen,total = {},{},{},0
    for _,name in ipairs(files) do
        local ext = name:lower():match("%.([a-z0-9]+)$")
        local id = DyomOptions.audioFileId("audio:" .. name:lower())
        local path = dir .. name
        if formats[ext] and not pathIsDirectory(path) then
            local data,reason
            if not id then
                reason = "unsupported file name"
            elseif seen[id] then
                reason = "another file has the same name when case is ignored"
            elseif #rows >= maxTracks then
                reason = ("catalog supports up to %d audio files"):format(maxTracks)
            else
                data,reason = read(path,audioLimit,packageLimit-total)
                if data and not compatible(data,ext) then
                    reason = ("file header does not match .%s"):format(ext)
                end
            end
            if reason then
                issues[#issues+1] = ("Skipped audio file: %s (%s)"):format(name,reason)
            else
                local entry = asset(path,ext,data)
                entry.name,entry.id = name,id
                rows[#rows+1],seen[id] = entry,true
                total = total + #data
            end
        end
    end
    local xml = {'<?xml version="1.0" encoding="UTF-8"?>','<audio version="1">'}
    for _,entry in ipairs(rows) do
        xml[#xml+1] = ('  <track id="%s" file="%s" size="%d" asset="%s" />'):format(
            xmlEscape(entry.id),xmlEscape(entry.name),entry.size,entry.token)
    end
    xml[#xml+1] = "</audio>\n"
    return rows,issues,table.concat(xml,"\n")
end

function P.refresh(folder)
    local rows,issues,xml = scan(folder)
    if not rows then return nil,issues end
    if not P.write(P.root(folder) .. "audio/audio.xml",xml) then
        return nil,"Could not update audio/audio.xml."
    end
    return rows,issues
end

function P.catalog(folder)
    local dir = P.root(folder) .. "audio/"
    local path = dir .. "audio.xml"
    if not fileExists(path) and fileExists(path .. ".bak") then path = path .. ".bak" end
    local xml = read(path,512*1024) and xmlLoadFile(path,true)
    local rows = {}
    if not xml then return rows end
    if xmlNodeGetName(xml) == "audio" then
        for _,node in ipairs(xmlNodeGetChildren(xml)) do
            local id,name = xmlNodeGetAttribute(node,"id"),xmlNodeGetAttribute(node,"file")
            local token,size = xmlNodeGetAttribute(node,"asset"),tonumber(xmlNodeGetAttribute(node,"size"))
            local ext,digest
            if token then ext,digest = token:match("^asset:([a-z0-9]+):([a-f0-9]+)$") end
            if #rows >= maxTracks then break end
            if name and id == DyomOptions.audioFileId("audio:" .. name:lower()) and id and formats[ext]
                and name:lower():sub(-#ext-1) == "." .. ext and #digest == 64 and size and size > 0 and size <= audioLimit
                and pathIsFile(dir .. name) then
                rows[#rows+1] = {id=id,name=name,token=token,ext=ext,size=size,path=dir .. name}
            end
        end
    end
    xmlUnloadFile(xml)
    return rows
end

function P.cover(folder)
    local path = P.root(folder) .. "cover.jpg"
    local data = read(path,coverLimit)
    if data and data:sub(1,2) == "\255\216" then return asset(path,"jpg",data) end
end

function P.texts(folder)
    local translations = {}
    for _,name in ipairs(list(P.root(folder) .. "text") or {}) do
        local language = name:match("^([a-z][a-z])%.json$")
        local raw = language and read(P.root(folder) .. "text/" .. name,textLimit)
        local data = raw and fromJSON((raw:gsub("^\239\187\191","")))
        if type(data) == "table" then
            local lines = {}
            for key,line in pairs(data) do
                if DyomOptions.subtitleKey(key) and type(line) == "string" and #line <= 500 then lines[key] = line end
            end
            translations[language] = lines
        end
    end
    return translations
end

function P.references(mission)
    local ids = {}
    local function use(source,where)
        local id = DyomOptions.audioFileId(source)
        if not id then return end
        local locations = ids[id] or {}
        ids[id] = locations
        locations[#locations+1] = where
    end
    use(mission.music,"Music")
    for i,obj in ipairs(mission.objectives) do use(obj.sound,("Objective %d"):format(i)) end
    for i,obj in ipairs(DyomObjects.decode(mission.player.mapObjects) or {}) do
        if obj.sound then use(obj.sound.url,("Sound object %d"):format(i)) end
    end
    return ids
end

function P.grant(player,scope,rows)
    local scopes = grants[player] or {}
    grants[player] = scopes
    local allowed = {}
    for _,entry in ipairs(rows or {}) do allowed[entry.token] = entry end
    scopes[scope] = allowed
end

function P.clear(player,scope)
    if grants[player] then grants[player][scope] = nil end
end

local function pin(entry)
    local blob = blobs[entry.token]
    if not blob then
        local data = read(entry.path,entry.size)
        if not data or #data ~= entry.size or asset(entry.path,entry.ext,data).token ~= entry.token then return false end
        blob = {data=data}
        blobs[entry.token] = blob
    end
    entry.blob = blob
    return true
end

function P.prepare(mission)
    local rows = mission.packageFolder and P.catalog(mission.packageFolder) or {}
    local refs = P.references(mission)
    local tracks,used,total = {},{},0
    for _,entry in ipairs(rows) do
        if refs[entry.id] and not tracks[entry.id] and total+entry.size <= packageLimit and pin(entry) then
            tracks[entry.id] = entry.token
            used[#used+1] = entry
            total = total+entry.size
        end
    end
    return {tracks=tracks,used=used,texts=mission.packageFolder and P.texts(mission.packageFolder) or {}}
end

function P.source(package,source)
    local id = DyomOptions.audioFileId(source)
    if not id then return source end
    return package and package.tracks[id] or ""
end

function P.subtitle(package,key)
    if not package or not key or key == "" then return nil end
    local lines = {}
    for language,texts in pairs(package.texts) do lines[language] = texts[key] end
    return lines
end

function P.check(folder,mission,rows)
    local issues,available = {},{}
    for _,entry in ipairs(rows) do available[entry.id] = entry end
    for id,locations in pairs(P.references(mission)) do
        local entry = available[id]
        local data = entry and read(entry.path,entry.size)
        local where = table.concat(locations,", ")
        if not entry then
            issues[#issues+1] = where .. ": missing " .. id
        elseif not data or #data ~= entry.size or asset(entry.path,entry.ext,data).token ~= entry.token then
            issues[#issues+1] = where .. ": refresh audio for " .. entry.name
        end
    end
    local translations = P.texts(folder)
    for i,objective in ipairs(mission.objectives) do
        local key = objective.subtitleKey
        if key and key ~= "" then
            local found = false
            for _,lines in pairs(translations) do if lines[key] then found = true; break end end
            if not found then issues[#issues+1] = ("%d: missing subtitle %s"):format(i,key) end
        end
    end
    table.sort(issues)
    return issues
end

function P.files(folder,manifest)
    local root = P.root(folder)
    local entries = {{name="mission.json",data=manifest}}
    local total = #manifest
    local function add(name,limit)
        local data = read(root .. name,limit)
        if not data then return false end
        total = total + #data
        if total > packageLimit then return false end
        entries[#entries+1] = {name=name,data=data}
        return true
    end
    if P.cover(folder) then add("cover.jpg",coverLimit) end
    local textFiles,reason = list(root .. "text")
    if not textFiles then return nil,reason end
    for _,name in ipairs(textFiles) do
        if name:match("^[a-z][a-z]%.json$") and not add("text/" .. name,textLimit) then
            return nil,"Could not include text/" .. name
        end
    end
    local rows,issues,xml = scan(folder)
    if not rows then return nil,issues end
    if #issues > 0 then return nil,issues[1] .. ". Check the source files before exporting or copying." end
    entries[#entries+1] = {name="audio/audio.xml",data=xml}
    total = total + #xml
    for _,entry in ipairs(rows) do
        if not add("audio/" .. entry.name,audioLimit) then return nil,"Could not include " .. entry.name end
    end
    return entries
end

addEvent("dyom:requestMissionAsset",true)
addEventHandler("dyom:requestMissionAsset",resourceRoot,function(token,offset)
    local p = client
    if source ~= resourceRoot or not p or type(token) ~= "string" or #token > 80
        or type(offset) ~= "number" or offset < 0 or offset % chunkSize ~= 0 then return end
    local scopes = grants[p] or {}
    local entry
    for _,allowed in pairs(scopes) do
        if allowed[token] then entry = allowed[token]; break end
    end
    local function fail()
        triggerClientEvent(p,"dyom:missionAssetFailed",resourceRoot,token)
    end
    if not entry or offset >= entry.size then return fail() end
    local transfer = transfers[p]
    if transfer and getLatentEventStatus(p,transfer) then
        return triggerClientEvent(p,"dyom:missionAssetBusy",resourceRoot,token,offset)
    end
    if not pin(entry) then return fail() end
    local chunk = entry.blob.data:sub(offset+1,offset+chunkSize)
    local known = {}
    for _,handle in ipairs(getLatentEventHandles(p) or {}) do known[handle] = true end
    if not triggerLatentClientEvent(p,"dyom:missionAsset",768*1024,false,resourceRoot,
        token,offset,entry.size,encodeString("base64",chunk)) then
        return fail()
    end
    for _,handle in ipairs(getLatentEventHandles(p) or {}) do
        if not known[handle] then transfers[p] = handle; break end
    end
end)
