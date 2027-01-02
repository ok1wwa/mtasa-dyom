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
local lastStatus = setmetatable({},{__mode="k"})
local function notify(p,code,attempt,total)
    lastStatus[p] = code
    return DyomCore.randomStatus(p,code,attempt,total)
end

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
    say(p,("%s DYOM mission #%s: %s by %s"):format(busy[p] == "chosen" and "Online" or "Random",id,mission.name,
        tostring(entry.author or "?")),120,255,120)
    if #entry.skipped > 0 then
        say(p,("%s (/dyomlegacycheck lists them)."):format(DyomLegacy.summary(entry.skipped)))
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
    if busy[p] == "chosen" then return end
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

-- for the tester: is a download running, how the last one ended, and whether the player's game does it
function DyomLegacy.randomState(p) return busy[p] ~= nil,lastStatus[p],clientJobs[p] ~= nil end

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
    local job = clientJobs[p]
    if job.id then
        -- a mission chosen in the online browser: that one or nothing
        if id ~= job.id then return end
        clientJobs[p] = nil
        triggerClientEvent(p,"dyom:legacyRandomDone",resourceRoot)
        local ok = DyomSite.isMissionFile(data) and useMission(p,tostring(id),data)
        if ok == false or ok == nil and busy[p] then
            finish(p)
            notify(p,"unplayable")
            say(p,"That mission could not be loaded (deleted, or not a DYOM mission).")
        end
        return
    end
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
    local job = clientJobs[p]
    clientJobs[p] = nil
    finish(p)
    reason = type(reason) == "string" and reason:sub(1,160) or "The download failed."
    if job.id then
        -- a chosen mission: no random local one instead
        notify(p,"unplayable")
        return say(p,reason)
    end
    playLocal(p,reason)
end)

addEventHandler("onPlayerQuit",root,function() busy[source] = nil; clientJobs[source] = nil end)

-- downloads from earlier server sessions count towards the limit too; their time starts now (the file's age is unknown)
for _,name in ipairs(pathListDir("legacy") or {}) do
    local key = name:match("^(random_%d+)%.dat$")
    if key then downloaded[#downloaded+1] = {key=key,at=getTickCount()} end
end

-------------------------------------------------------------------------------
-- Online browser: the mission names of the website's list pages (modules/dyom_site.lua reads them); choosing one
-- downloads that mission and plays it like a random one (a co-op lobby plays it together).
-------------------------------------------------------------------------------
local LIST_TTL = 10*60000       -- a list page is read again after this long
local LIST_TIMEOUT = 25000      -- the list pages are large and slow
local listCache = {}            -- [page] = {rows=, at=}
local listTemplate, listPages   -- learned from the first page
local listWaiting = {}          -- [page] = {players waiting for it}
local searchForm                -- the website's search form, learned from the first page (modules/dyom_site.lua)
local searchCache = {}          -- [key] = {rows=, at=}

local function sendList(p,page,rows,err)
    if isElement(p) then
        triggerClientEvent(p,"dyom:legacyOnlineRows",resourceRoot,page,rows or {},listPages,err,listTemplate)
    end
end

local function readList(page,html,from)
    local rows = DyomSite.missions(html)
    if page == 1 then
        local template,pages = DyomSite.pages(html)
        if template then listTemplate,listPages = template,pages end
        searchForm = DyomSite.searchForm(html) or searchForm
    end
    if #rows > 0 then listCache[page] = {rows=rows,at=getTickCount()} end
    return rows
end
DyomLegacy._readList = readList

local function fetchList(page)
    local path = DyomSite.pagePath(listTemplate,page)
    local started = fetchRemote(RANDOM.SITES[1] .. path,{queueName="dyomOnlineList",connectionAttempts=1,
        connectTimeout=LIST_TIMEOUT,maxRedirects=4,
        headers={["User-Agent"]="Mozilla/5.0 (Windows NT 10.0; Win64; x64) MTA-DYOM",Accept="text/html"}},function(data,info)
        local waiting = listWaiting[page] or {}
        listWaiting[page] = nil
        local ok = type(info) == "table" and info.success and type(data) == "string"
        local status = type(info) == "table" and tonumber(info.statusCode) or 0
        if not ok and status < 100 then serverOffline = true end
        local rows = ok and readList(page,data) or {}
        for _,p in ipairs(waiting) do
            if not ok and status < 100 then
                -- the server has no internet: the player's game reads the page (same parser)
                triggerClientEvent(p,"dyom:legacyOnlineFetch",resourceRoot,page,path)
            else
                sendList(p,page,rows,(not ok or #rows == 0) and "empty" or nil)
            end
        end
    end)
    if not started then
        local waiting = listWaiting[page] or {}
        listWaiting[page] = nil
        for _,p in ipairs(waiting) do triggerClientEvent(p,"dyom:legacyOnlineFetch",resourceRoot,page,path) end
    end
end

addEvent("dyom:legacyOnlineList",true)
DyomGame.on("dyom:legacyOnlineList",resourceRoot,function(page)
    if source ~= resourceRoot or not client then return end
    page = math.floor(tonumber(page) or 1)
    if page < 1 or page > 100000 or (page > 1 and not listTemplate) then page = 1 end
    local cached = listCache[page]
    if cached and getTickCount()-cached.at < LIST_TTL then return sendList(client,page,cached.rows) end
    if serverOffline or not hasObjectPermissionTo(getThisResource(),"function.fetchRemote",false) then
        return triggerClientEvent(client,"dyom:legacyOnlineFetch",resourceRoot,page,DyomSite.pagePath(listTemplate,page))
    end
    local waiting = listWaiting[page]
    if waiting then waiting[#waiting+1] = client; return end
    listWaiting[page] = {client}
    fetchList(page)
end)

-- a list page read by a player's game (the server has no internet): learn the page links from it too
addEvent("dyom:legacyOnlinePage",true)
local function validForm(form)
    return type(form) == "table" and type(form.path) == "string" and #form.path < 120 and not form.path:find("%a+://")
        and not form.path:find("..",1,true) and type(form.field) == "string" and form.field:match("^[%w_%-%[%]]+$")
        and (form.method == "GET" or form.method == "POST") and (form.extra == nil or type(form.extra) == "string"
        and #form.extra < 200 and not form.extra:find("[\r\n]"))
end

DyomGame.on("dyom:legacyOnlinePage",resourceRoot,function(page,template,pages,form)
    if source ~= resourceRoot or not client then return end
    if tonumber(page) == 1 and validForm(form) then
        searchForm = {path=form.path,field=form.field,method=form.method,extra=form.extra or ""}
    end
    page,pages = tonumber(page),tonumber(pages)
    if page == 1 and type(template) == "string" and #template < 120 and template:find("%d",1,true)
        and not template:find("%%[^d%%]") and pages and pages >= 1 and pages < 100000 then
        listTemplate,listPages = template,math.floor(pages)
    end
end)

-- play a mission chosen in the browser
addEvent("dyom:legacyOnlinePlay",true)
DyomGame.on("dyom:legacyOnlinePlay",resourceRoot,function(id)
    if source ~= resourceRoot or not client then return end
    local p = client
    id = tonumber(id)
    if not id or id < 1 or id > 10000000 or id % 1 ~= 0 or busy[p] then return end
    if DyomCore.running[p] then
        notify(p,"unavailable")
        return say(p,"Finish your current mission first.")
    end
    if isPedInVehicle(p) then
        notify(p,"vehicle")
        return say(p,"Exit your vehicle before starting a mission.")
    end
    local waiting = DyomCore.lobbyPending(p)
    if waiting then
        notify(p,"waiting")
        return say(p,"Waiting for " .. waiting .. " to accept the invitation (/dyomjoin) - or cancel with /dyomdecline.")
    end
    busy[p] = "chosen"
    notify(p,"fetching")
    if serverOffline or not hasObjectPermissionTo(getThisResource(),"function.fetchRemote",false) then
        local token = {id=id}
        clientJobs[p] = token
        triggerClientEvent(p,"dyom:legacyOnlineClient",resourceRoot,id)
        setTimer(function()
            if clientJobs[p] == token then
                clientJobs[p] = nil
                finish(p)
                triggerClientEvent(p,"dyom:legacyRandomDone",resourceRoot)
                notify(p,"timeout")
            end
        end,120000,1)
        return
    end
    fetch("download/" .. id .. "?slot=1",function(data,status)
        if not isElement(p) then return finish(p) end
        if not data and (status or 0) < 100 then
            serverOffline = true
            local token = {id=id}
            clientJobs[p] = token
            return triggerClientEvent(p,"dyom:legacyOnlineClient",resourceRoot,id)
        end
        local ok = DyomSite.isMissionFile(data) and useMission(p,tostring(id),data)
        if ok == false or (ok == nil and busy[p]) then
            finish(p)
            notify(p,"unplayable")
            say(p,"That mission could not be loaded (deleted, or not a DYOM mission).")
        end
    end)
end)

-- Search by name: the website's own search (its form, learned from the first list page) when it has one; otherwise
-- the names of the list pages read so far. Results come back like a list page, under the key "s:<query>".
addEvent("dyom:legacyOnlineSearch",true)
DyomGame.on("dyom:legacyOnlineSearch",resourceRoot,function(query)
    if source ~= resourceRoot or not client then return end
    local key
    query,key = DyomSite.searchKey(query)
    if not query then return end
    local p = client
    local cached = searchCache[key]
    if cached and getTickCount()-cached.at < LIST_TTL then return sendList(p,key,cached.rows) end
    if not searchForm then
        local pages = {}
        for _,entry in pairs(listCache) do pages[#pages+1] = entry.rows end
        return sendList(p,key,DyomSite.filter(pages,query),"local")
    end
    local path,body = DyomSite.searchRequest(searchForm,query)
    if serverOffline or not hasObjectPermissionTo(getThisResource(),"function.fetchRemote",false) then
        return triggerClientEvent(p,"dyom:legacyOnlineFetch",resourceRoot,key,path,body)
    end
    local started = fetchRemote(RANDOM.SITES[1] .. path,{queueName="dyomOnlineSearch",connectionAttempts=1,
        connectTimeout=LIST_TIMEOUT,maxRedirects=4,postData=body,
        headers={["User-Agent"]="Mozilla/5.0 (Windows NT 10.0; Win64; x64) MTA-DYOM",Accept="text/html",
            ["Content-Type"]=body and "application/x-www-form-urlencoded" or nil}},function(data,info)
        local ok = type(info) == "table" and info.success and type(data) == "string"
        local rows = ok and DyomSite.missions(data) or {}
        if #rows > 0 then searchCache[key] = {rows=rows,at=getTickCount()} end
        sendList(p,key,rows,not ok and "offline" or nil)
    end)
    if not started then triggerClientEvent(p,"dyom:legacyOnlineFetch",resourceRoot,key,path,body) end
end)
