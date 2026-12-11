DyomMissionAssets = {}
local A = DyomMissionAssets
local queue,pending,verified = {},{},{}
local active,timeout
local chunkSize = 512 * 1024
local audioLimit = DyomOptions.audioLimits.fileBytes
local formats = {mp3=true,ogg=true,wav=true,jpg=true}

local function tokenParts(token)
    if type(token) ~= "string" then return nil end
    local ext,digest = token:match("^asset:([a-z0-9]+):([a-f0-9]+)$")
    if formats[ext] and #digest == 64 then return ext,digest end
end

local function cachePath(ext,digest)
    return "mission_asset_cache/" .. digest .. "." .. ext
end

local function valid(data,ext,digest)
    local limit = ext == "jpg" and chunkSize or audioLimit
    return type(data) == "string" and #data > 0 and #data <= limit and hash("sha256",data) == digest
end

local function lookup(token,ext,digest)
    local path = cachePath(ext,digest)
    if verified[token] and fileExists(path) then return path end
    if not fileExists(path) then return nil end
    local file = fileOpen(path,true)
    if not file then return nil end
    local size = fileGetSize(file)
    local data = size > 0 and size <= audioLimit and fileRead(file,size)
    fileClose(file)
    if valid(data,ext,digest) then verified[token] = true; return path end
    fileDelete(path)
end

local pump
local function finish(token,path,reason)
    if not active or active.token ~= token then return end
    if isTimer(timeout) then killTimer(timeout) end
    local callbacks = pending[token]
    pending[token],active,timeout = nil,nil,nil
    for _,callback in ipairs(callbacks.done) do callback(path,reason) end
    setTimer(pump,150,1)
end

local function request()
    if active then triggerServerEvent("dyom:requestMissionAsset",resourceRoot,active.token,active.offset) end
end

pump = function()
    if active or #queue == 0 then return end
    local token = table.remove(queue,1)
    active = {token=token,offset=0,chunks={}}
    timeout = setTimer(function()
        finish(token,nil,"The mission file transfer timed out.")
    end,45000,1)
    request()
end

function A.fetch(token,callback,onProgress)
    local ext,digest = tokenParts(token)
    if not ext then if callback then callback(nil,"Invalid mission file.") end; return end
    local path = lookup(token,ext,digest)
    if path then if callback then callback(path) end; return end
    if not pending[token] then
        pending[token] = {done={},progress={}}
        queue[#queue+1] = token
    end
    local callbacks = pending[token]
    if callback then callbacks.done[#callbacks.done+1] = callback end
    if onProgress then
        callbacks.progress[#callbacks.progress+1] = onProgress
        if active and active.token == token and active.total then onProgress(active.offset,active.total) end
    end
    pump()
end

addEvent("dyom:missionAsset",true)
addEventHandler("dyom:missionAsset",resourceRoot,function(token,offset,total,encoded)
    if not active or active.token ~= token or active.offset ~= offset then return end
    local ext,digest = tokenParts(token)
    local limit = ext == "jpg" and chunkSize or audioLimit
    if not ext or type(total) ~= "number" or total % 1 ~= 0 or total <= offset or total > limit
        or active.total and total ~= active.total or type(encoded) ~= "string" or #encoded > math.ceil(chunkSize/3)*4 then
        return finish(token,nil,"Invalid mission file.")
    end
    local chunk = decodeString("base64",encoded)
    if type(chunk) ~= "string" or #chunk ~= math.min(chunkSize,total-offset) then
        return finish(token,nil,"Invalid mission file.")
    end
    active.total = total
    active.chunks[#active.chunks+1] = chunk
    active.offset = offset+#chunk
    for _,callback in ipairs(pending[token].progress) do callback(active.offset,total) end
    if active.offset < total then return request() end
    local data = table.concat(active.chunks)
    if not valid(data,ext,digest) then return finish(token,nil,"Invalid mission file.") end
    local path = cachePath(ext,digest)
    local file = fileCreate(path)
    if not file then return finish(token,nil,"The mission file could not be cached.") end
    local size = fileWrite(file,data)
    fileClose(file)
    if size ~= #data then
        fileDelete(path)
        return finish(token,nil,"The mission file could not be cached.")
    end
    verified[token] = true
    finish(token,path)
end)

addEvent("dyom:missionAssetFailed",true)
addEventHandler("dyom:missionAssetFailed",resourceRoot,function(token)
    finish(token,nil,"The mission file is unavailable. Refresh the mission catalog if it was replaced.")
end)

addEvent("dyom:missionAssetBusy",true)
addEventHandler("dyom:missionAssetBusy",resourceRoot,function(token,offset)
    if not active or active.token ~= token or active.offset ~= offset then return end
    setTimer(function()
        if active and active.token == token and active.offset == offset then request() end
    end,400,1)
end)

addEvent("dyom:preloadMissionAudio",true)
addEventHandler("dyom:preloadMissionAudio",resourceRoot,function(tokens,opening,dimension)
    for _,token in ipairs(tokens) do
        if token == opening then
            A.fetch(token,function()
                triggerServerEvent("dyom:openingAudioReady",resourceRoot,dimension,token)
            end)
        else
            A.fetch(token)
        end
    end
end)

local settings = "@dyom_mission_language.xml"
local language = "auto"
local xml = fileExists(settings) and xmlLoadFile(settings,true)
if xml then
    language = xmlNodeGetAttribute(xml,"language") or "auto"
    xmlUnloadFile(xml)
end

function A.translate(fallback,translations,prefix)
    if type(translations) ~= "table" then return fallback end
    local selected = language
    if selected == "auto" then
        local localization = getLocalization and getLocalization()
        selected = localization and (localization.code or ""):sub(1,2):lower()
    end
    local line = selected and translations[selected]
    return line and (prefix or "") .. line or fallback
end

addCommandHandler("dyomlanguage",function(_,code)
    code = (code or ""):lower()
    if code ~= "auto" and not code:match("^[a-z][a-z]$") then
        return outputChatBox("[DYOM] /dyomlanguage pl | en | auto",255,190,110)
    end
    language = code
    local file = xmlLoadFile(settings) or xmlCreateFile(settings,"mission")
    if file then
        xmlNodeSetAttribute(file,"language",language)
        xmlSaveFile(file)
        xmlUnloadFile(file)
    end
    outputChatBox("[DYOM] Mission language: " .. language,120,220,255)
end)
