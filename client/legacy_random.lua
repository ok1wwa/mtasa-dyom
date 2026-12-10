-- Random DYOM mission, downloaded by the player's game instead of the server (for servers without internet access).
-- MTA only lets a client download from a website the player has allowed: the first time, a one-time prompt asks to
-- allow dyom.gtagames.nl (the same kind of prompt as YouTube audio). The file is sent to the server, which checks
-- and plays it exactly like a mission it downloaded itself (server_legacy_random.lua).
local DOMAIN = "dyom.gtagames.nl"
local TRIES = 10
local job

local function say(text,r,g,b) outputChatBox("[Legacy] "..text,r or 255,g or 220,b or 120) end

local function allowed(callback)
    if not (requestBrowserDomains and isBrowserDomainBlocked) then return callback(false) end
    if not isBrowserDomainBlocked(DOMAIN,false) then return callback(true) end
    say("Allow "..DOMAIN.." in the prompt to download a random mission.")
    requestBrowserDomains({DOMAIN},false,function(accepted)
        callback(accepted and not isBrowserDomainBlocked(DOMAIN,false))
    end)
end

local function giveUp(reason)
    if not job then return end
    job = nil
    triggerServerEvent("dyom:legacyRandomFailed",resourceRoot,reason)
end

local function nextMission()
    if not job then return end
    job.tries = job.tries+1
    if job.tries > TRIES then return giveUp("Could not get a playable mission from the DYOM website.") end
    local id = math.random(1,job.newest)
    local url = ("https://%s/download/%d?slot=1"):format(DOMAIN,id)
    local started = fetchRemote(url,{queueName="dyomRandomClient",connectionAttempts=1,connectTimeout=10000},function(data,info)
        if not job then return end
        local success = type(info) == "table" and info.success
        local status = type(info) == "table" and tonumber(info.statusCode) or 0
        if not success and status < 100 then
            return giveUp(("The DYOM website could not be reached from your game either (status %d)."):format(status))
        end
        -- a deleted mission returns a web page instead of a .dat
        if not success or type(data) ~= "string" or #data < 64 or #data > 2*1024*1024 or data:sub(1,1) == "<" then
            return nextMission()
        end
        say(("Downloaded mission #%d, sending it to the server..."):format(id))
        triggerLatentServerEvent("dyom:legacyRandomData",50000,false,resourceRoot,id,encodeString("base64",data))
    end)
    if not started then giveUp("Your game refused the download (is "..DOMAIN.." allowed?).") end
end

addEvent("dyom:legacyRandomClient",true)
addEventHandler("dyom:legacyRandomClient",resourceRoot,function(newest)
    if job then return end
    job = {tries=0,newest=math.max(1000,tonumber(newest) or 90000)}
    allowed(function(ok)
        if not job then return end
        if not ok then return giveUp("Downloading from "..DOMAIN.." was not allowed.") end
        say("Looking for a random mission on the DYOM website (from your game)...")
        nextMission()
    end)
end)

-- the server could not use the file (not a valid mission): try another one
addEvent("dyom:legacyRandomRetry",true)
addEventHandler("dyom:legacyRandomRetry",resourceRoot,function() nextMission() end)

addEvent("dyom:legacyRandomDone",true)
addEventHandler("dyom:legacyRandomDone",resourceRoot,function() job = nil end)
