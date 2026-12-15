-------------------------------------------------------------------------------
-- DYOM Legacy: random mission (port of Rainbomizer's "DYOM Randomizer")
--
-- How Rainbomizer does it (SA.Rainbomizer.asi, DYOMRandomizer): it adds "Random Mission" to the DYOM menu. When
-- chosen it opens the mission list on dyom.gtagames.nl, reads the number of pages from the page links, opens a
-- random page, picks one of the "show/<id>" mission links, opens that mission page, follows its
-- "download for slot 1" link and saves the file as DYOM9.dat (save slot 9), which DYOM then loads and plays.
--
-- Here the server downloads a random mission directly (download/<id>?slot=1, the same file the "download for slot 1"
-- link gives; the list page is only used to learn the newest ID), saves the file as legacy/random_<id>.dat and starts it with the
-- legacy player (so retry, co-op invites and the /dyomlegacy list work with it too). When the website cannot be
-- reached or a mission cannot be converted, another mission is tried; after that a random local .dat is played.
-- Untested against the live website: its pages may have changed since Rainbomizer 3.2 (2021).
-------------------------------------------------------------------------------

local RANDOM = {
    SITES = {"https://dyom.gtagames.nl/","http://dyom.gtagames.nl/"},
    LISTS = {"list","list_d"},     -- the two list pages Rainbomizer uses (only to learn the newest mission ID)
    ATTEMPTS = 10,                 -- mission IDs tried (some are deleted) before falling back to a local file
    NEWEST_ID = 90000,             -- used when the list page cannot be read (mission 89378 is from 2025)
    MAX_BYTES = 2*1024*1024,
    TIMEOUT = 10000,
    KEEP = 20,                     -- downloaded missions kept in the legacy folder (oldest are deleted)
    KEEP_MINUTES = 60,             -- a downloaded mission is deleted this long after it was downloaded (not while played)
}

local busy = {}
local notify = DyomCore.randomStatus

local function say(p,text,r,g,b)
    if isElement(p) then outputChatBox("[Legacy] " .. text,p,r or 255,g or 220,b or 120) end
end

-- GET a page; callback(data) with nil on failure. Tries every site address in turn.
-- callback(data) on success, callback(nil,status) on failure: status 0 / nil = no connection at all.
local function fetch(path,callback,siteIndex,lastStatus,queue)
    siteIndex = siteIndex or 1
    local base = RANDOM.SITES[siteIndex]
    if not base then return callback(nil,lastStatus) end
    local url = path:match("^https?://") and path or (base .. path)
    local started = fetchRemote(url,{queueName=queue or "dyomRandom",connectionAttempts=1,connectTimeout=RANDOM.TIMEOUT,
        maxRedirects=4,headers={["User-Agent"]="Mozilla/5.0 (Windows NT 10.0; Win64; x64) MTA-DYOM",Accept="*/*"}},function(data,info)
        if type(info) == "table" and info.success and type(data) == "string" and #data > 0 and #data <= RANDOM.MAX_BYTES then
            return callback(data,base)
        end
        outputServerLog(("[DYOM Legacy] random mission: %s failed (status %s, %d bytes)"):format(url,
            tostring(type(info) == "table" and info.statusCode or info),type(data) == "string" and #data or 0))
        local status = type(info) == "table" and tonumber(info.statusCode) or 0
        if path:match("^https?://") then return callback(nil,status) end
        fetch(path,callback,siteIndex+1,math.max(status,lastStatus or 0),queue)
    end)
    if not started then
        outputServerLog("[DYOM Legacy] random mission: fetchRemote refused " .. url)
        if path:match("^https?://") then return callback(nil,lastStatus) end
        fetch(path,callback,siteIndex+1,lastStatus,queue)
    end
end

-- keep the folder small: random_*.dat files are deleted RANDOM.KEEP_MINUTES after the download, and the oldest
-- go early when there are more than RANDOM.KEEP. A mission someone is playing is kept until it is over.
local downloaded = {}   -- {key=, at=tick of the download}, oldest first
local function removeDownload(key)
    local path = "legacy/" .. key .. ".dat"
    if fileExists(path) then fileDelete(path) end
    DyomLegacy.forget(key)
end

local function sweep()
    local now = getTickCount()
    local excess = #downloaded-RANDOM.KEEP
    local i = 1
    while i <= #downloaded do
        local entry = downloaded[i]
        local old = now-entry.at > RANDOM.KEEP_MINUTES*60000
        if (old or excess > 0) and not DyomLegacy.inUse(entry.key) then
            table.remove(downloaded,i)
            removeDownload(entry.key)
            excess = excess-1
        else
            i = i+1
        end
    end
end

local function remember(key)
    for i,entry in ipairs(downloaded) do
        if entry.key == key then table.remove(downloaded,i); break end
    end
    downloaded[#downloaded+1] = {key=key,at=getTickCount()}
    sweep()
end
setTimer(sweep,60000,0)

local function launch(p,mission)
    (DyomCore.startForLobby or DyomCore.start)(p,mission,false)
    if not DyomCore.running[p] then notify(p,"unavailable") end
end

local function playLocal(p,reason)
    notify(p,"fallback")
    local files = {}
    for _,name in ipairs(pathListDir("legacy") or {}) do
        local stem = name:match("^(.+)%.[dD][aA][tT]$")
        if stem and stem:match("^[%w_%-]+$") then files[#files+1] = stem end
    end
    if #files == 0 then
        notify(p,"failed")
        return say(p,reason .. " No local .dat missions to play instead.")
    end
    for _ = 1,#files do
        local key = table.remove(files,math.random(#files))
        local mission = DyomLegacy.load(key)
        if mission then
            say(p,reason .. " Playing a random local mission instead: " .. mission.name)
            return launch(p,mission)
        end
    end
    notify(p,"failed")
    say(p,reason .. " No local .dat mission could be loaded.")
end

local function finish(p)
    busy[p] = nil
end

-- The website keeps every mission at download/<id>?slot=1 (same link as "download for slot 1" on its page), so a
-- random ID is downloaded directly; deleted IDs return a web page instead of a .dat and the next ID is tried.
-- The list page (Rainbomizer's first step) is only read to learn the newest mission ID.
local newestId
local serverOffline     -- the server itself cannot reach the website: let the player's game download
local clientJobs = {}   -- each client download owns its timeout

-- checks, saves and plays a downloaded .dat; returns false when it is not a playable mission (try another one)
local function useMission(p,id,data)
    local key = "random_" .. id
    if DyomLegacy.inUse(key) then return false end
    local mission,reason,entry = DyomLegacy.convert(data,key)
    if not mission then
        outputServerLog("[DYOM Legacy] random mission " .. id .. ": " .. tostring(reason))
        return false
    end
    if not DyomPackages.write("legacy/"..key..".dat",data) then
        finish(p)
        notify(p,"save")
        say(p,"Could not save the downloaded mission (legacy folder not writable).")
        return nil
    end
    DyomLegacy.remember(key,entry)
    remember(key)
    finish(p)
    if DyomCore.running[p] then
        notify(p,"unavailable")
        say(p,"Finish your current mission first.")
        return true
    end
    say(p,("Random DYOM mission #%s: %s by %s"):format(id,mission.name,tostring(entry.author or "?")),120,255,120)
    if #entry.skipped > 0 then
        say(p,("%d feature(s) of this mission are not supported yet (/dyomlegacycheck lists them)."):format(#entry.skipped))
    end
    -- a co-op lobby plays the random mission together
    launch(p,mission)
    return true
end

-- hand the download to the player's game (MTA asks the player once to allow the website)
local function askClient(p)
    local token = {}
    clientJobs[p] = token
    busy[p] = true
    notify(p,"loading")
    triggerClientEvent(p,"dyom:legacyRandomClient",resourceRoot,newestId or RANDOM.NEWEST_ID)
    -- the game may never answer (closed, prompt ignored): free the player after two minutes
    setTimer(function()
        if clientJobs[p] == token then
            clientJobs[p] = nil
            finish(p)
            triggerClientEvent(p,"dyom:legacyRandomDone",resourceRoot)
            notify(p,"timeout")
            say(p,"The random mission download timed out.")
        end
    end,120000,1)
end

local function tryMission(p,tries)
    if not isElement(p) then return finish(p) end
    if tries > RANDOM.ATTEMPTS then
        finish(p)
        return playLocal(p,"Could not get a playable mission from the DYOM website.")
    end
    notify(p,"download",tries,RANDOM.ATTEMPTS)
    local id = tostring(math.random(1,newestId or RANDOM.NEWEST_ID))
    fetch("download/" .. id .. "?slot=1",function(data,status)
        if not isElement(p) then return finish(p) end
        if not data and (status or 0) < 100 then
            serverOffline = true
            outputServerLog("[DYOM Legacy] the server cannot reach the DYOM website; random missions are downloaded by the players' games")
            return askClient(p)
        end
        -- a .dat starts with a small version number; a deleted mission returns an HTML page
        if not data or #data < 64 or data:find("<html",1,true) or data:sub(1,1) == "<" then return tryMission(p,tries+1) end
        local ok = useMission(p,id,data)
        if ok == false then return tryMission(p,tries+1) end
    end)
end

-- The list page is large and slow (it timed out on a live server), so it is not read before playing; the
-- newest ID is learned from it in the background once, for later picks.
local listRequested
local function attempt(p)
    if not newestId and not listRequested then
        listRequested = true
        fetch(RANDOM.LISTS[1],function(html)
            local best = 0
            for id in (html or ""):gmatch("show/(%d+)") do best = math.max(best,tonumber(id) or 0) end
            if best > 1000 then newestId = best else listRequested = nil end
        end,nil,nil,"dyomRandomList")   -- own queue: never delays the download
    end
    tryMission(p,1)
end

function DyomLegacy.playRandom(p)
    if not isElement(p) or busy[p] then return end
    if DyomCore.running[p] then
        notify(p,"unavailable")
        return say(p,"Finish your current mission first.")
    end
    if isPedInVehicle(p) then
        notify(p,"vehicle")
        return say(p,"Exit your vehicle before starting a mission.")
    end
    local waiting,hasLobby = DyomCore.lobbyPending(p)
    if waiting then
        notify(p,"waiting")
        return say(p,"Waiting for " .. waiting .. " to accept the invitation (/dyomjoin) - or cancel with /dyomdecline.")
    end
    if not hasLobby and #getElementsByType("player") > 1 then
        say(p,"Playing alone. To play together: /dyomlegacy, pick a player, Invite (no mission selected = random), they /dyomjoin, then press Random or /dyomstart.")
    end
    -- without the ACL right, or without internet on the server, the player's game downloads the mission
    if serverOffline or not hasObjectPermissionTo(getThisResource(),"function.fetchRemote",false) then
        return askClient(p)
    end
    busy[p] = true
    say(p,"Looking for a random mission on the DYOM website...")
    attempt(p)
end

addEvent("dyom:legacyRandom",true)
DyomGame.on("dyom:legacyRandom",resourceRoot,function()
    if source ~= resourceRoot or not client then return end
    DyomLegacy.playRandom(client)
end)

DyomGame.command("dyomrandom",function(p) DyomLegacy.playRandom(p) end)

-- /dyomnettest: can this server reach the internet, and the DYOM website? Prints the status of each request.
DyomGame.command("dyomnettest",function(p)
    local tests = {
        {"Internet (example.com)","https://example.com/"},
        {"DYOM website, HTTPS","https://dyom.gtagames.nl/download/89378?slot=1"},
        {"DYOM website, HTTP","http://dyom.gtagames.nl/download/89378?slot=1"},
    }
    say(p,"Testing the server's internet access (up to 10 s per test)...")
    for _,test in ipairs(tests) do
        local started = getTickCount()
        local ok = fetchRemote(test[2],{queueName="dyomNetTest"..test[1],connectionAttempts=1,connectTimeout=10000,
            headers={["User-Agent"]="Mozilla/5.0 (Windows NT 10.0; Win64; x64) MTA-DYOM"}},function(data,info)
            local status = type(info) == "table" and info.statusCode or "?"
            local good = type(info) == "table" and info.success
            local text = ("%s: %s - status %s, %d bytes, %d ms"):format(test[1],good and "OK" or "FAILED",tostring(status),
                type(data) == "string" and #data or 0,getTickCount()-started)
            outputServerLog("[DYOM Legacy] nettest " .. text)
            say(p,text,good and 120 or 255,good and 255 or 120,120)
        end)
        if not ok then say(p,test[1] .. ": fetchRemote refused (check the ACL right function.fetchRemote)") end
    end
end)

-- a mission downloaded by the player's game
addEvent("dyom:legacyRandomData",true)
DyomGame.on("dyom:legacyRandomData",resourceRoot,function(id,encoded)
    if source ~= resourceRoot or not client or not clientJobs[client] then return end
    id = tonumber(id)
    if not id or id < 1 or id % 1 ~= 0 or type(encoded) ~= "string" or #encoded > RANDOM.MAX_BYTES*4/3+8 then return end
    local data = decodeString("base64",encoded)
    local p = client
    if not data or #data < 64 or data:sub(1,1) == "<" then return triggerClientEvent(p,"dyom:legacyRandomRetry",resourceRoot) end
    local ok = useMission(p,tostring(id),data)
    if ok == false then return triggerClientEvent(p,"dyom:legacyRandomRetry",resourceRoot) end
    clientJobs[p] = nil
    triggerClientEvent(p,"dyom:legacyRandomDone",resourceRoot)
end)

addEvent("dyom:legacyRandomFailed",true)
DyomGame.on("dyom:legacyRandomFailed",resourceRoot,function(reason)
    if source ~= resourceRoot or not client or not clientJobs[client] then return end
    local p = client
    clientJobs[p] = nil
    finish(p)
    playLocal(p,type(reason) == "string" and reason:sub(1,160) or "The download failed.")
end)

addEventHandler("onPlayerQuit",root,function() busy[source] = nil; clientJobs[source] = nil end)

-- downloads from earlier server sessions count towards the limit too; their time starts now (the file's age is unknown)
for _,name in ipairs(pathListDir("legacy") or {}) do
    local key = name:match("^(random_%d+)%.dat$")
    if key then downloaded[#downloaded+1] = {key=key,at=getTickCount()} end
end
