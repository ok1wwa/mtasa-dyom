-- Random DYOM mission, downloaded by the player's game instead of the server (for servers without internet access).
-- MTA only lets a client download from a website the player has allowed: the first time, a one-time prompt asks to
-- allow dyom.gtagames.nl (the same kind of prompt as YouTube audio). The file is sent to the server, which checks
-- and plays it exactly like a mission it downloaded itself (server_legacy_random.lua).
local DOMAIN = "dyom.gtagames.nl"
local TRIES = 10
local job

-- Progress survives closing and reopening the Legacy browser while the request runs.
DyomRandom={}
local R=DyomRandom
local messages={
    loading={"Loading random mission...","Ładowanie losowej misji..."},
    download={"Downloading mission  ·  Attempt %d/%d","Pobieranie misji  ·  Próba %d/%d"},
    permission={"Allow dyom.gtagames.nl to download","Zezwól na pobieranie z dyom.gtagames.nl"},
    sending={"Sending mission to server...","Wysyłanie misji na serwer..."},
    fallback={"Loading local mission...","Ładowanie lokalnej misji..."},
    failed={"No playable mission found. Try again.","Nie znaleziono misji. Spróbuj ponownie."},
    timeout={"Download timed out. Try again.","Upłynął czas pobierania. Spróbuj ponownie."},
    save={"Server could not save the mission.","Serwer nie mógł zapisać misji."},
    vehicle={"Exit your vehicle first.","Najpierw wysiądź z pojazdu."},
    waiting={"Wait for guests to accept the invite.","Poczekaj na przyjęcie zaproszeń."},
    unavailable={"Cannot start the mission right now.","Nie można teraz rozpocząć misji."},
    fetching={"Downloading mission...","Pobieranie misji..."},
    unplayable={"That mission could not be loaded.","Nie udało się wczytać tej misji."}
}

local function update(code,attempt,total)
    R.loading=code=="loading" or code=="download" or code=="permission" or code=="sending" or code=="fallback"
        or code=="fetching"
    R.message=code and R.translate(code,attempt,total)
end

function R.translate(code,attempt,total)
    local text=DyomMenuUI.tr(unpack(messages[code]))
    return code=="download" and text:format(attempt,total) or text
end

function R.dismissError()
    if not R.loading then R.message=nil end
end

function R.request()
    if R.loading then return end
    update("loading")
    if not triggerServerEvent("dyom:legacyRandom",resourceRoot) then update("unavailable") end
end

addEvent("dyom:legacyRandomStatus",true)
addEventHandler("dyom:legacyRandomStatus",resourceRoot,function(host,code,attempt,total)
    if host==localPlayer then update(code,attempt,total) end
end)
addEventHandler("dyom:started",resourceRoot,function() update(nil) end)

local function say(text,r,g,b) outputChatBox("[Legacy] "..text,r or 255,g or 220,b or 120) end

local function allowed(callback)
    if not (requestBrowserDomains and isBrowserDomainBlocked) then return callback(false) end
    if not isBrowserDomainBlocked(DOMAIN,false) then return callback(true) end
    update("permission")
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
    if job.chosen then return giveUp("That mission could not be loaded.") end
    job.tries = job.tries+1
    if job.tries > TRIES then return giveUp("Could not get a playable mission from the DYOM website.") end
    local current=job
    update("download",job.tries,TRIES)
    local id = math.random(1,job.newest)
    local url = ("https://%s/download/%d?slot=1"):format(DOMAIN,id)
    local started = fetchRemote(url,{queueName="dyomRandomClient",connectionAttempts=1,connectTimeout=10000},function(data,info)
        if job~=current then return end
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
        update("sending")
        if not triggerLatentServerEvent("dyom:legacyRandomData",50000,false,resourceRoot,id,encodeString("base64",data)) then
            giveUp("Could not send the downloaded mission to the server.")
        end
    end)
    if not started then giveUp("Your game refused the download (is "..DOMAIN.." allowed?).") end
end

addEvent("dyom:legacyRandomClient",true)
addEventHandler("dyom:legacyRandomClient",resourceRoot,function(newest)
    if job then return end
    job = {tries=0,newest=math.max(1000,tonumber(newest) or 90000)}
    local current=job
    allowed(function(ok)
        if job~=current then return end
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

-------------------------------------------------------------------------------
-- Online browser (gamemode/library.lua): when the server has no internet, this game reads the website's list pages
-- and downloads the chosen mission. The page is parsed here with the same code as on the server.
-------------------------------------------------------------------------------
addEvent("dyom:legacyOnlineRows",true)

addEvent("dyom:legacyOnlineFetch",true)
addEventHandler("dyom:legacyOnlineFetch",resourceRoot,function(page,path,body)
    if type(path)~="string" or path:find("^%a+://") or path:find("%.%.") then return end
    if body~=nil and type(body)~="string" then return end
    local function fail()
        triggerEvent("dyom:legacyOnlineRows",resourceRoot,page,{},nil,"offline")
    end
    allowed(function(ok)
        if not ok then return fail() end
        local started=fetchRemote(("https://%s/%s"):format(DOMAIN,path),{queueName="dyomOnlineListClient",
            connectionAttempts=1,connectTimeout=25000,postData=body,
            headers=body and {["Content-Type"]="application/x-www-form-urlencoded"} or nil},function(data,info)
            if not (type(info)=="table" and info.success and type(data)=="string") then return fail() end
            local rows=DyomSite.missions(data)
            local template,pages
            if page==1 then
                template,pages=DyomSite.pages(data)
                local form=DyomSite.searchForm(data)
                if template or form then triggerServerEvent("dyom:legacyOnlinePage",resourceRoot,1,template,pages,form) end
            end
            triggerEvent("dyom:legacyOnlineRows",resourceRoot,page,rows,pages,#rows==0 and "empty" or nil,template)
        end)
        if not started then fail() end
    end)
end)

addEvent("dyom:legacyOnlineClient",true)
addEventHandler("dyom:legacyOnlineClient",resourceRoot,function(id)
    id=tonumber(id)
    if not id or job then return end
    job={tries=0,newest=0,chosen=id}
    local current=job
    allowed(function(ok)
        if job~=current then return end
        if not ok then return giveUp("Downloading from "..DOMAIN.." was not allowed.") end
        update("fetching")
        local started=fetchRemote(("https://%s/download/%d?slot=1"):format(DOMAIN,id),{queueName="dyomRandomClient",
            connectionAttempts=1,connectTimeout=15000},function(data,info)
            if job~=current then return end
            if not (type(info)=="table" and info.success) or not DyomSite.isMissionFile(data) then
                return giveUp("That mission could not be downloaded (deleted, or the website is unreachable).")
            end
            update("sending")
            if not triggerLatentServerEvent("dyom:legacyRandomData",50000,false,resourceRoot,id,encodeString("base64",data)) then
                giveUp("Could not send the downloaded mission to the server.")
            end
        end)
        if not started then giveUp("Your game refused the download (is "..DOMAIN.." allowed?).") end
    end)
end)
