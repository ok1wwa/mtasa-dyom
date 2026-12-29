-- Audio backend shared by mission music, objective sounds and 3D sound objects.
-- Direct links (mp3 / ogg, Drive and Dropbox links are converted by DyomOptions.musicUrl) use MTA sounds.
-- YouTube links cannot be streamed as a sound, so they play inside a small hidden in-game browser
-- (MTA asks the player once to allow the YouTube domains).
DyomAudio = {}
local A = DyomAudio

A.globalMuted = false          -- /dyommusic: silences all mission audio (not editor previews)

local YOUTUBE_DOMAINS = {"www.youtube.com","youtube.com","www.youtube-nocookie.com","youtube-nocookie.com",
    "i.ytimg.com","ytimg.com","googlevideo.com","www.google.com","google.com","www.gstatic.com","gstatic.com"}
local MAX_BROWSERS = 3
local handles = {}
local doorGain = 1

local function clamp01(value) return math.max(0,math.min(1,value)) end

local function say(text)
    outputChatBox("[Audio] "..text,255,170,90)
end

function A.isYoutube(url)
    return DyomOptions.youtubeId(url) ~= nil
end

-- volume (0..1) a handle should currently have
local function effective(h)
    if h.silenced or h.muted or (A.globalMuted and not h.preview) then return 0 end
    local volume = h.volume
    if h.pos and h.browser then
        -- browsers have no 3D sound, so the distance falloff is done here
        local cx,cy,cz = getCameraMatrix()
        local distance = getDistanceBetweenPoints3D(cx,cy,cz,h.pos[1],h.pos[2],h.pos[3])
        volume = volume*clamp01(1-distance/h.radius)
    end
    return volume
end

-- Keep transient doorway attenuation out of stored volumes and replay cues.
local function outputVolume(h,volume)
    return h.pos and not h.preview and volume*doorGain or volume
end

local function apply(h)
    if isElement(h.sound) then
        local volume=effective(h)
        setSoundVolume(h.sound,outputVolume(h,volume))
        if DyomReplay and DyomReplay.missionSoundChanged then
            DyomReplay.missionSoundChanged(h,volume)
        end
    elseif isElement(h.browser) and setBrowserVolume then
        setBrowserVolume(h.browser,outputVolume(h,effective(h)))
    end
end

function A.setDoorGain(gain)
    gain=clamp01(gain)
    if gain==doorGain then return end
    doorGain=gain
    for h in pairs(handles) do
        if h.pos and not h.preview then apply(h) end
    end
end

function A.stop(h)
    if not h or h.stopped then return end
    if DyomReplay and DyomReplay.missionSoundChanged then DyomReplay.missionSoundChanged(h,0) end
    h.stopped = true
    handles[h] = nil
    if isElement(h.sound) then destroyElement(h.sound) end
    if isElement(h.browser) then destroyElement(h.browser) end
    h.sound,h.browser = nil,nil
end

function A.isActive(h)
    return h ~= nil and not h.stopped and (h.loading or h.kind == "youtube" or isElement(h.sound))
end

function A.stopAll()
    for h in pairs(handles) do A.stop(h) end
end

function A.setVolume(h,percent)
    if not h or h.stopped then return end
    h.volume = clamp01((tonumber(percent) or 0)/100)
    apply(h)
end

function A.setMuted(h,state)
    if not h or h.stopped then return end
    h.muted = state and true or false
    apply(h)
end

function A.setSilenced(h,state)
    if not h or h.stopped then return end
    h.silenced = state and true or false
    apply(h)
end

function A.refreshAll()
    for h in pairs(handles) do apply(h) end
end

local function fail(h,reason)
    if h.stopped then return end
    local callback = h.onFail
    A.stop(h)
    if callback then callback(reason) end
end

local function openDirect(h)
    local sound
    if h.pos then
        sound = playSound3D(h.url,h.pos[1],h.pos[2],h.pos[3],h.loop)
        if isElement(sound) then
            -- 3D sounds start in dimension 0; missions run in their own dimension
            setElementDimension(sound,getElementDimension(localPlayer))
            if h.interior then setElementInterior(sound,h.interior) end
            setSoundMaxDistance(sound,h.radius)
            setSoundMinDistance(sound,math.max(2,h.radius*0.12))
        end
    else
        sound = playSound(h.url,h.loop)
    end
    if not isElement(sound) then return false end
    h.sound = sound
    addEventHandler("onClientSoundStream",sound,function(success,_,_,reason)
        if not success then fail(h,tostring(reason or "no reason given")) end
    end,false)
    -- a sound that played once to its end is let go
    addEventHandler("onClientSoundStopped",sound,function(reason)
        if reason == "finished" and not h.loop and h.sound == sound then A.stop(h) end
    end,false)
    apply(h)
    if h.onReady then h.onReady() end
    return true
end

-- YouTube: ask once for the browser domains, then run the embedded player in a hidden browser
local waiting,asking = {},false
local function withYoutubeDomains(callback)
    local blocked = {}
    for _,domain in ipairs(YOUTUBE_DOMAINS) do
        if isBrowserDomainBlocked(domain,false) then blocked[#blocked+1] = domain end
    end
    if #blocked == 0 then return callback(true) end
    waiting[#waiting+1] = callback
    if asking then return end
    asking = true
    requestBrowserDomains(blocked,false,function(accepted)
        asking = false
        local list = waiting
        waiting = {}
        for _,pending in ipairs(list) do pending(accepted) end
    end)
end

local function countBrowsers()
    local count = 0
    for h in pairs(handles) do if h.kind == "youtube" then count = count+1 end end
    return count
end

local function openYoutube(h)
    if not (createBrowser and requestBrowserDomains and isBrowserDomainBlocked) then return false end
    if countBrowsers() >= MAX_BROWSERS then
        fail(h,"too many YouTube sounds at once (the limit is "..MAX_BROWSERS..")")
        return true
    end
    local id,start = DyomOptions.youtubeId(h.url)
    local url = "https://www.youtube.com/embed/"..id.."?autoplay=1&controls=0&disablekb=1&playsinline=1&rel=0&modestbranding=1"
    if h.loop then url = url.."&loop=1&playlist="..id end
    if start > 0 then url = url.."&start="..start end
    h.kind = "youtube"
    withYoutubeDomains(function(accepted)
        if h.stopped then return end
        if not accepted then return fail(h,"YouTube was not allowed. Accept the domain request to hear YouTube audio") end
        local browser = createBrowser(320,180,false,false)
        if not isElement(browser) then return fail(h,"the YouTube player could not be created") end
        h.browser = browser
        addEventHandler("onClientBrowserCreated",browser,function()
            if h.stopped or h.browser ~= browser then return end
            loadBrowserURL(browser,url)
            apply(h)
        end,false)
        addEventHandler("onClientBrowserDocumentReady",browser,function() apply(h) end,false)
        addEventHandler("onClientBrowserLoadingFailed",browser,function(failedUrl,code,description)
            fail(h,"YouTube did not load ("..tostring(description or code or "unknown error")..")")
        end,false)
    end)
    return true
end

-- spec: url, volume (0-100), loop, x/y/z/radius (3D position, optional), preview (ignores /dyommusic), muted, onFail(reason)
-- Returns a handle (pass it to the A.* functions) or nil, reason.
function A.open(spec)
    local h = {url = spec.url,volume = clamp01((tonumber(spec.volume) or 50)/100),loop = spec.loop and true or false,
        muted = spec.muted and true or false,silenced = spec.silenced and true or false,preview = spec.preview and true or false,onFail = spec.onFail,onReady = spec.onReady}
    if spec.x and spec.y and spec.z then
        h.pos = {spec.x,spec.y,spec.z}
        h.radius = math.max(5,tonumber(spec.radius) or 40)
        h.interior = spec.interior
    end
    handles[h] = true
    if DyomOptions.audioFileId(h.url) and h.preview then
        local token = DyomMissionPackageEditor.token(h.url)
        if not token then A.stop(h); return nil,"Select or refresh the mission audio file first." end
        h.url = token
    end
    if type(h.url) == "string" and h.url:sub(1,6) == "asset:" then
        h.kind,h.loading = "local",true
        local onProgress
        if spec.onProgress then
            onProgress = function(received,total)
                if not h.stopped then spec.onProgress(received,total) end
            end
        end
        DyomMissionAssets.fetch(h.url,function(path,reason)
            if h.stopped then return end
            h.loading = false
            if not path then return fail(h,reason) end
            h.url = path
            if not openDirect(h) then fail(h,"The downloaded audio could not be decoded.") end
        end,onProgress)
        return h
    end
    local opened
    if A.isYoutube(h.url) then
        opened = openYoutube(h)
        if not opened then A.stop(h); return nil,"YouTube links are not supported by this MTA version" end
    else
        opened = openDirect(h)
        if not opened then A.stop(h); return nil,"The link could not be opened" end
    end
    return h
end

-- browsers have no 3D sound and may report their volume late: keep their volume current
setTimer(function()
    local dimension = getElementDimension(localPlayer)
    for h in pairs(handles) do
        if h.browser then apply(h) end
        if h.pos and isElement(h.sound) and getElementDimension(h.sound) ~= dimension then
            setElementDimension(h.sound,dimension)
        end
    end
end,200,0)

-- /dyomaudiostatus: what this player's game is playing (to find out why a co-op partner hears nothing)
addCommandHandler("dyomaudiostatus",function()
    local say = function(text) outputChatBox("[Audio] "..text,120,220,255) end
    local count = 0
    for h in pairs(handles) do
        count = count+1
        local state
        if h.kind == "youtube" then
            state = isElement(h.browser) and "YouTube player running" or "waiting for the YouTube domain permission"
        else
            state = isElement(h.sound) and ("playing, sound volume "..math.floor(getSoundVolume(h.sound)*100).."%") or "not started"
        end
        say(("%s - %s%s%s%s"):format(tostring(h.url):sub(1,45),state,h.muted and ", muted by the mission" or "",
            h.silenced and ", silenced (other interior)" or "",(A.globalMuted and not h.preview) and ", muted by /dyommusic" or ""))
    end
    if count == 0 then say("No mission audio is playing in your game.") end
    if isBrowserDomainBlocked then
        say("YouTube allowed: "..(isBrowserDomainBlocked("www.youtube.com",false) and "no (accept the domain request)" or "yes"))
    end
end)

addEventHandler("onClientResourceStop",resourceRoot,A.stopAll)

-- GTA's world mixer is separate from playSound and /dyommusic. Only reset
-- per-client filters on request, since other resources may own those filters.
local worldEvents
local function countWorldSound()
    worldEvents = worldEvents + 1
end

addCommandHandler("dyomsfx",function(_,action)
    if worldEvents then return say("World sound test already running.") end
    if action=="reset" then
        local world = resetWorldSounds()
        local ambient = resetAmbientSounds()
        say(("Reset GTA sound filters: world=%s, ambient=%s"):format(tostring(world),tostring(ambient)))
    end
    say(("GTA archives: GENRL=%s, FEET=%s. Walk or drive for 5 seconds."):format(
        tostring(getSFXStatus("genrl")),tostring(getSFXStatus("feet"))))
    worldEvents = 0
    addEventHandler("onClientWorldSound",root,countWorldSound)
    setTimer(function()
        removeEventHandler("onClientWorldSound",root,countWorldSound)
        say(("GTA world sound events in 5 s: %d"):format(worldEvents))
        worldEvents = nil
    end,5000,1)
end)
