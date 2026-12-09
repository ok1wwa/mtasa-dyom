-------------------------------------------------------------------------------
-- DYOM Legacy: random mission (port of Rainbomizer's "DYOM Randomizer")
--
-- How Rainbomizer does it (SA.Rainbomizer.asi, DYOMRandomizer): it adds "Random Mission" to the DYOM menu. When
-- chosen it opens the mission list on dyom.gtagames.nl, reads the number of pages from the page links, opens a
-- random page, picks one of the "show/<id>" mission links, opens that mission page, follows its
-- "download for slot 1" link and saves the file as DYOM9.dat (save slot 9), which DYOM then loads and plays.
--
-- Here the server does the same with fetchRemote, saves the file as legacy/random_<id>.dat and starts it with the
-- legacy player (so retry, co-op invites and the /dyomlegacy list work with it too). When the website cannot be
-- reached or a mission cannot be converted, another mission is tried; after that a random local .dat is played.
-- Untested against the live website: its pages may have changed since Rainbomizer 3.2 (2021).
-------------------------------------------------------------------------------

local RANDOM = {
    SITES = {"https://dyom.gtagames.nl/","http://dyom.gtagames.nl/"},
    LISTS = {"list","list_d"},     -- the two list pages Rainbomizer uses
    ATTEMPTS = 3,                  -- missions tried before falling back to a local file
    MAX_BYTES = 2*1024*1024,
    TIMEOUT = 15000,
    KEEP = 20,                     -- downloaded missions kept in the legacy folder (oldest are deleted)
}

local busy = {}

local function say(p,text,r,g,b)
    if isElement(p) then outputChatBox("[Legacy] " .. text,p,r or 255,g or 220,b or 120) end
end

-- GET a page; callback(data) with nil on failure. Tries every site address in turn.
local function fetch(path,callback,siteIndex)
    siteIndex = siteIndex or 1
    local base = RANDOM.SITES[siteIndex]
    if not base then return callback(nil) end
    local url = path:match("^https?://") and path or (base .. path)
    local started = fetchRemote(url,{queueName="dyomRandom",connectionAttempts=2,connectTimeout=RANDOM.TIMEOUT,
        maxRedirects=4},function(data,info)
        if type(info) == "table" and info.success and type(data) == "string" and #data > 0 and #data <= RANDOM.MAX_BYTES then
            return callback(data,base)
        end
        if path:match("^https?://") then return callback(nil) end
        fetch(path,callback,siteIndex+1)
    end)
    if not started then
        if path:match("^https?://") then return callback(nil) end
        fetch(path,callback,siteIndex+1)
    end
end

-- Highest page number linked from a list page ("... <span class=pagelink>" + "?page=N" links)
local function lastPage(html)
    local best = 1
    for n in html:gmatch("[%?&]page=(%d+)") do best = math.max(best,tonumber(n) or 1) end
    return math.min(best,5000)
end

local function missionIds(html)
    local ids,seen = {},{}
    for id in html:gmatch("href=['\"]show/(%d+)") do
        if not seen[id] then seen[id] = true; ids[#ids+1] = id end
    end
    return ids
end

local function downloadLink(html)
    return html:match("download for slot 1['\"]%s*href=['\"]([^'\"]+)['\"]")
        or html:match("href=['\"](download/[^'\"]+)['\"]")
end

-- keep the folder small: delete the oldest random_*.dat files beyond RANDOM.KEEP
local downloaded = {}
local function remember(key)
    downloaded[#downloaded+1] = key
    while #downloaded > RANDOM.KEEP do
        local old = table.remove(downloaded,1)
        local path = "legacy/" .. old .. ".dat"
        if fileExists(path) then fileDelete(path) end
    end
end

local function saveMission(key,data)
    local path = "legacy/" .. key .. ".dat"
    if fileExists(path) then fileDelete(path) end
    local f = fileCreate(path)
    if not f then return false end
    fileWrite(f,data)
    fileClose(f)
    return true
end

local function playLocal(p,reason)
    local files = {}
    for _,name in ipairs(pathListDir("legacy") or {}) do
        local stem = name:match("^(.+)%.[dD][aA][tT]$")
        if stem and stem:match("^[%w_%-]+$") then files[#files+1] = stem end
    end
    if #files == 0 then return say(p,reason .. " No local .dat missions to play instead.") end
    for _ = 1,#files do
        local key = table.remove(files,math.random(#files))
        local mission = DyomLegacy.load(key)
        if mission then
            say(p,reason .. " Playing a random local mission instead: " .. mission.name)
            return DyomCore.start(p,mission,false)
        end
    end
    say(p,reason .. " No local .dat mission could be loaded.")
end

local function finish(p)
    busy[p] = nil
end

-- one attempt: list page -> random page -> random mission -> mission page -> download -> play
local function attempt(p,tries)
    if not isElement(p) then return finish(p) end
    if tries > RANDOM.ATTEMPTS then
        finish(p)
        return playLocal(p,"Could not get a playable mission from the DYOM website.")
    end
    local function retry() attempt(p,tries+1) end
    local list = RANDOM.LISTS[math.random(#RANDOM.LISTS)]
    fetch(list,function(first)
        if not first then
            finish(p)
            return playLocal(p,"The DYOM website could not be reached.")
        end
        local page = math.random(lastPage(first))
        fetch(list .. "?page=" .. page,function(html)
            local ids = html and missionIds(html) or {}
            if #ids == 0 then ids = missionIds(first) end
            if #ids == 0 then return retry() end
            local id = ids[math.random(#ids)]
            fetch("show/" .. id,function(show)
                local link = show and downloadLink(show)
                if not link then return retry() end
                fetch(link,function(data)
                    if not isElement(p) then return finish(p) end
                    -- a .dat starts with a small version number (1-6, sometimes negative); reject HTML error pages
                    if not data or #data < 64 or data:sub(1,1) == "<" then return retry() end
                    local key = "random_" .. id
                    if not saveMission(key,data) then
                        finish(p)
                        return say(p,"Could not save the downloaded mission (legacy folder not writable).")
                    end
                    local mission,reason,entry = DyomLegacy.load(key)
                    if not mission then
                        outputServerLog("[DYOM Legacy] random mission " .. id .. ": " .. tostring(reason))
                        fileDelete("legacy/" .. key .. ".dat")
                        return retry()
                    end
                    remember(key)
                    finish(p)
                    if DyomCore.running[p] then return say(p,"Finish your current mission first.") end
                    say(p,("Random DYOM mission #%s: %s by %s"):format(id,mission.name,tostring(entry.author or "?")),120,255,120)
                    if #entry.skipped > 0 then
                        say(p,("%d feature(s) of this mission are not supported yet (/dyomlegacycheck lists them)."):format(#entry.skipped))
                    end
                    DyomCore.start(p,mission,false)
                end)
            end)
        end)
    end)
end

function DyomLegacy.playRandom(p)
    if not isElement(p) or busy[p] then return end
    if DyomCore.running[p] then return say(p,"Finish your current mission first.") end
    if isPedInVehicle(p) then return say(p,"Exit your vehicle before starting a mission.") end
    if not hasObjectPermissionTo(getThisResource(),"function.fetchRemote",false) then
        local name = getResourceName(getThisResource())
        outputServerLog(("[DYOM Legacy] /dyomrandom needs internet access. Run in the server console: aclrequest allow %s function.fetchRemote"):format(name))
        return playLocal(p,"The server has not allowed this resource to download missions yet (an admin must run: aclrequest allow "
            .. name .. " function.fetchRemote).")
    end
    busy[p] = true
    say(p,"Looking for a random mission on the DYOM website...")
    attempt(p,1)
end

addEvent("dyom:legacyRandom",true)
addEventHandler("dyom:legacyRandom",resourceRoot,function()
    if source ~= resourceRoot or not client then return end
    DyomLegacy.playRandom(client)
end)

addCommandHandler("dyomrandom",function(p) DyomLegacy.playRandom(p) end)

addEventHandler("onPlayerQuit",root,function() busy[source] = nil end)

-- downloads from earlier server sessions count towards the limit too
for _,name in ipairs(pathListDir("legacy") or {}) do
    local key = name:match("^(random_%d+)%.dat$")
    if key then downloaded[#downloaded+1] = key end
end
