-- On-screen pictures (client): draws pictures sent by the server (server_pictures.lua).
-- settings: pos (D.picturePositions), size (% of screen width), seconds, fade, bound (hide when the objective
-- changes), objective (its number), preview (editor preview)
local sw,sh = guiGetScreenSize()
local FADE_MS = 400
local MARGIN = 0.03
local shown = {}          -- list of {texture, w, h, settings, started, ends}
local textures = {}       -- [url] = texture (kept while the resource runs, max 12)
local textureOrder = {}

local currentObjective    -- number of the objective running now (dyom:objective)

local function say(text) outputChatBox("[Picture] "..text,255,170,90) end

local function textureFor(url,data)
    if textures[url] and isElement(textures[url]) then return textures[url] end
    local texture = dxCreateTexture(data,"argb",false,"clamp")
    if not texture then return nil end
    textures[url] = texture
    textureOrder[#textureOrder+1] = url
    while #textureOrder > 12 do
        local old = table.remove(textureOrder,1)
        local stillShown = false
        for _,item in ipairs(shown) do if item.texture == textures[old] then stillShown = true end end
        if not stillShown and isElement(textures[old]) then destroyElement(textures[old]) end
        textures[old] = nil
    end
    return texture
end

local function display(url,data,settings)
    local texture = textureFor(url,data)
    if not texture then return say("The picture could not be read (only png and jpg pictures work).") end
    local tw,th = dxGetMaterialSize(texture)
    if not tw or tw <= 0 or th <= 0 then return end
    local now = getTickCount()
    settings = type(settings) == "table" and settings or {}
    local seconds = math.max(1,math.min(120,tonumber(settings.seconds) or 5))
    shown[#shown+1] = {texture=texture,tw=tw,th=th,settings=settings,started=now,ends=now+seconds*1000}
end

-- a picture the server could not download: this game downloads it (MTA asks once to allow the website)
local function downloadHere(url,settings)
    local domain = url:match("^https?://([^/:%?]+)")
    if not domain then return end
    local function fetch()
        fetchRemote(url,{queueName="dyomPictures",connectionAttempts=1,connectTimeout=10000},function(data,info)
            if type(info) == "table" and info.success and type(data) == "string" and #data <= 2*1024*1024
                and (data:sub(1,8) == "\137PNG\r\n\26\n" or data:sub(1,3) == "\255\216\255") then
                display(url,data,settings)
            else
                say("Could not download the picture from "..domain..".")
            end
        end)
    end
    if not (isBrowserDomainBlocked and requestBrowserDomains) or not isBrowserDomainBlocked(domain,false) then return fetch() end
    requestBrowserDomains({domain},false,function(accepted)
        if accepted and not isBrowserDomainBlocked(domain,false) then fetch()
        else say("Pictures from "..domain.." were not allowed.") end
    end)
end

-- pictures the server sends ahead of time (when the mission starts); a "show" that came first waits here
local generation=0
local waiting = {}        -- [url] = list of settings to show once the picture is here

addEvent("dyom:picturePreload",true)
addEventHandler("dyom:picturePreload",resourceRoot,function(url,encoded)
    if type(url) ~= "string" or type(encoded) ~= "string" then return end
    local data = decodeString("base64",encoded)
    if not data or not textureFor(url,data) then
        waiting[url] = nil
        return say("The picture could not be read (only png and jpg pictures work).")
    end
    triggerServerEvent("dyom:pictureReady",resourceRoot,url)
    local list = waiting[url]
    waiting[url] = nil
    local now = getTickCount()
    for _,item in ipairs(list or {}) do
        -- a picture bound to an objective that is already over is not shown late
        if not (item.settings.bound and item.objective ~= currentObjective) and now-item.at < 60000 then
            display(url,nil,item.settings)
        end
    end
end)

addEvent("dyom:picture",true)
addEventHandler("dyom:picture",resourceRoot,function(url,state,settings)
    if type(url) ~= "string" then return end
    if textures[url] and isElement(textures[url]) then return display(url,nil,settings) end
    if state=="local" then
        local ticket=generation
        return DyomMissionAssets.fetch(url,function(path)
            if generation~=ticket or not path then return end
            if settings.bound and currentObjective and settings.objective~=currentObjective then return end
            display(url,path,settings)
        end)
    end
    if state == "ready" or state == "sending" then
        settings = type(settings) == "table" and settings or {}
        waiting[url] = waiting[url] or {}
        table.insert(waiting[url],{settings=settings,objective=settings.objective,at=getTickCount()})
        -- the server thinks this game has it, but it was dropped: ask for it again
        if state == "ready" then triggerServerEvent("dyom:pictureNeed",resourceRoot,url) end
        return
    end
    downloadHere(url,settings)
end)

-- where a picture goes on screen
local function placement(item)
    local s = item.settings
    local pos = s.pos or "center"
    if (tonumber(s.size) or 40) >= 100 then return 0,0,sw,sh,true end
    if pos == "fullscreen" then
        local scale = math.min(sw/item.tw,sh/item.th)
        local w,h = item.tw*scale,item.th*scale
        return (sw-w)/2,(sh-h)/2,w,h,true
    end
    local w = sw*math.max(5,math.min(100,tonumber(s.size) or 40))/100
    local h = w*item.th/item.tw
    if h > sh*0.9 then h = sh*0.9; w = h*item.tw/item.th end
    local mx,my = sw*MARGIN,sh*MARGIN
    local x,y = (sw-w)/2,(sh-h)/2
    if pos:find("left") then x = mx elseif pos:find("right") then x = sw-w-mx end
    if pos:find("top") then y = my elseif pos:find("bottom") then y = sh-h-my*3 end   -- clear of the objective text
    return x,y,w,h,false
end

addEventHandler("onClientRender",root,function()
    if #shown == 0 then return end
    local now = getTickCount()
    for i = #shown,1,-1 do
        if now >= shown[i].ends then table.remove(shown,i) end
    end
    for _,item in ipairs(shown) do
        local alpha = 255
        if item.settings.fade ~= false then
            alpha = 255*math.min(1,(now-item.started)/FADE_MS,(item.ends-now)/FADE_MS)
        end
        local x,y,w,h,full = placement(item)
        if full then dxDrawRectangle(0,0,sw,sh,tocolor(0,0,0,math.floor(alpha))) end
        -- editor previews draw over the editor window
        dxDrawImage(x,y,w,h,item.texture,0,0,0,tocolor(255,255,255,math.floor(math.max(0,alpha))),item.settings.preview == true)
    end
end)

local function clear(keepPreview)
    generation=generation+1
    currentObjective=nil
    for i = #shown,1,-1 do
        if not (keepPreview and shown[i].settings.preview) then table.remove(shown,i) end
    end
end

-- pictures that wait for their objective disappear when the next objective starts (fading out quickly)
addEvent("dyom:objective",true)
addEventHandler("dyom:objective",resourceRoot,function(_,_,index)
    currentObjective = index
    local now = getTickCount()
    for _,item in ipairs(shown) do
        if item.settings.bound and item.settings.objective ~= index then
            item.ends = math.min(item.ends,now+(item.settings.fade ~= false and FADE_MS or 0))
        end
    end
end)
for _,name in ipairs({"dyom:started","dyom:ended","dyom:banner"}) do
    addEvent(name,true)
    addEventHandler(name,resourceRoot,function() clear(true) end)
end

-- /dyompicture <link>: preview a picture for 5 seconds
addCommandHandler("dyompicture",function(_,link)
    if not link or link == "" then return say("Usage: /dyompicture <link to a png or jpg picture>") end
    triggerServerEvent("dyom:picturePreview",resourceRoot,link)
end)

addEventHandler("onClientResourceStop",resourceRoot,function()
    for _,texture in pairs(textures) do if isElement(texture) then destroyElement(texture) end end
end)
