-------------------------------------------------------------------------------
-- On-screen pictures (server): the "Show picture" objective and /dyompicture previews.
-- The server downloads each picture once (png / jpg, up to 2 MB), caches it and sends it to every participant in
-- the background, so players do not have to allow the website themselves. When the server cannot download it
-- (no internet, or no ACL right function.fetchRemote), only the link is sent and each player's game downloads it
-- after MTA's one-time permission prompt (client/pictures.lua).
-------------------------------------------------------------------------------
DyomPictures = {}
local P = DyomPictures

local MAX_BYTES = 2*1024*1024
local CACHE_SIZE = 12
local cache,order = {},{}      -- [url] = data, oldest first
local waiting = {}             -- [url] = {callbacks} while a download runs
local offline                  -- the server could not reach the internet: let the games download

local function isPicture(data)
    return type(data) == "string" and (data:sub(1,8) == "\137PNG\r\n\26\n" or data:sub(1,3) == "\255\216\255")
end
P.isPicture = isPicture

local function remember(url,data)
    if not cache[url] then order[#order+1] = url end
    cache[url] = data
    while #order > CACHE_SIZE do cache[table.remove(order,1)] = nil end
end

-- callback(data) or callback(nil, reason, clientShouldTry)
local function download(url,callback)
    if cache[url] then return callback(cache[url]) end
    if offline or not hasObjectPermissionTo(getThisResource(),"function.fetchRemote",false) then
        return callback(nil,"server offline",true)
    end
    if waiting[url] then table.insert(waiting[url],callback); return end
    waiting[url] = {callback}
    local function finish(data,reason,clientTry)
        local list = waiting[url] or {}
        waiting[url] = nil
        if data then remember(url,data) end
        for _,cb in ipairs(list) do cb(data,reason,clientTry) end
    end
    local started = fetchRemote(url,{queueName="dyomPictures",connectionAttempts=1,connectTimeout=10000,maxRedirects=5,
        headers={["User-Agent"]="Mozilla/5.0 (Windows NT 10.0; Win64; x64) MTA-DYOM"}},function(data,info)
        local status = type(info) == "table" and tonumber(info.statusCode) or 0
        if type(info) == "table" and info.success and type(data) == "string" then
            if #data > MAX_BYTES then return finish(nil,"the picture is larger than 2 MB") end
            if not isPicture(data) then return finish(nil,"the link does not give a png or jpg picture (is it a direct / shared link?)") end
            return finish(data)
        end
        if status < 100 then
            offline = true
            outputServerLog("[DYOM] pictures: the server cannot reach the internet (status "..status.."); players' games will download them")
            return finish(nil,"server offline",true)
        end
        finish(nil,"the website answered with status "..status)
    end)
    if not started then finish(nil,"server offline",true) end
end

-- to: a player or a list of players; settings: pos, size, seconds, fade, bound (hide with the objective), objective
function P.show(to,url,settings)
    download(url,function(data,reason,clientTry)
        if data then
            triggerLatentClientEvent(to,"dyom:picture",200000,false,resourceRoot,url,encodeString("base64",data),settings)
        elseif clientTry then
            triggerClientEvent(to,"dyom:picture",resourceRoot,url,false,settings)
        else
            local list = type(to) == "table" and to or {to}
            for _,p in ipairs(list) do
                if isElement(p) then outputChatBox("[Picture] Could not show the picture: "..tostring(reason)..".",p,255,170,90) end
            end
        end
    end)
end

-- start downloading a mission's pictures when it starts, so they are ready in time
function P.prefetch(m)
    for _,o in ipairs(m.objectives or {}) do
        if o.type == "picture" and o.image then download(o.image,function() end) end
    end
end

-- /dyompicture <link>: preview a picture (5 s, centre) for yourself
addEvent("dyom:picturePreview",true)
local lastPreview = {}
addEventHandler("dyom:picturePreview",resourceRoot,function(link,options)
    if source ~= resourceRoot or not client then return end
    local now = getTickCount()
    if lastPreview[client] and now-lastPreview[client] < 3000 then return end
    lastPreview[client] = now
    local url,err = DyomOptions.pictureUrl(link)
    if not url then return outputChatBox("[Picture] "..tostring(err),client,255,170,90) end
    options = type(options) == "table" and options or {}
    local pos = options.pos
    local known = false
    for _,name in ipairs(DyomOptions.picturePositions) do if name == pos then known = true end end
    P.show(client,url,{pos=known and pos or "center",size=math.max(5,math.min(100,tonumber(options.size) or 40)),
        seconds=math.max(1,math.min(10,tonumber(options.seconds) or 5)),fade=options.fade ~= false,preview=true})
end)
addEventHandler("onPlayerQuit",root,function() lastPreview[source] = nil end)
