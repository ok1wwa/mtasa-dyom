-- Mission files from Google Drive (or Dropbox) links, next to the usual way of copying them into the folders.
--
-- Mission files > Links adds them: the server downloads each file once into the right folder of the mission
-- (actors/, vehicles/, weapons/, images/, audio/, animations/) and the mission remembers link, folder and name. A
-- mission that arrives somewhere else without its files (only mission.json) downloads what is missing when it is
-- started. Pictures of "Show picture" objectives given as a link are fetched at the same time, and the players get
-- all of it in the download phase before the mission begins.
DyomLinks = {}
local L = DyomLinks
local D = DyomOptions
local P = DyomPackages

L.MAX = 64                  -- links in a mission
L.PARALLEL = 3              -- downloads at a time
L.MAX_BYTES = 2*1024*1024   -- a file from a link may have this many bytes
L.FILE_TIMEOUT = 45000      -- a download that takes longer is given up
L.TIMEOUT = 90000           -- the mission starts without the files that are not here by then
local MODELS = {actors = true, vehicles = true, weapons = true}
local FOLDERS = {actors = true, vehicles = true, weapons = true, images = true, audio = true, animations = true}
-- (the author's choice only matters for DFF and TXD files; the others go by their type)
local TYPES = {ifp = "animations", png = "images", jpg = "images", jpeg = "images", gif = "images",
    mp3 = "audio", ogg = "audio", wav = "audio"}

-- the address the server downloads from, or nil and the reason
function L.address(link)
    link = tostring(link or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if link:find("^https?://drive%.google%.com/drive/") or link:find("^https?://drive%.google%.com/.*folders/") then
        return nil, "That is a link to a Drive folder. Share each file on its own."
    end
    local url, reason = D.musicUrl(link)
    if not url or url == "" then return nil, reason and "Paste a Google Drive or Dropbox link." or "Paste a link." end
    if url:find("^https://drive%.google%.com/uc%?export=download&id=[%w_%-]+$") or url:find("^https?://www%.dropbox%.com/") then
        return url
    end
    return nil, "Use a Google Drive or Dropbox link."
end

-- where a file of this name belongs; models need the folder chosen by the author
function L.folder(name, choice)
    local ext = type(name) == "string" and name:lower():match("%.(%w+)$")
    if ext == "dff" or ext == "txd" then return MODELS[choice] and choice or nil, "Choose actor skin, vehicle or weapon for DFF and TXD files." end
    local folder = ext and TYPES[ext]
    if not folder then return nil, "Use DFF, TXD, IFP, PNG, JPG, GIF, MP3, OGG or WAV files." end
    return folder
end

local function validName(name)
    return D.assetName(name) and (not name:find("[^%w%s%._%-%(%)&'!+,]") or not name:find("[%c\"]")) and name or nil
end

-- the list as it is kept in the mission
function L.clean(list)
    if list == nil then return {} end
    if type(list) ~= "table" or #list > L.MAX then return nil, ("Use up to %d file links."):format(L.MAX) end
    local result, seen = {}, {}
    for i, row in ipairs(list) do
        local url, reason = L.address(type(row) == "table" and row.url)
        if not url then return nil, ("File link %d: %s"):format(i, reason) end
        local name = validName(row.name)
        if not name or not FOLDERS[row.dir] or L.folder(name, row.dir) ~= row.dir then
            return nil, ("File link %d has an invalid name or folder."):format(i)
        end
        local key = row.dir .. "/" .. name:lower()
        if not seen[key] then
            seen[key] = true
            result[#result + 1] = {url = url, dir = row.dir, name = name}
        end
    end
    return result
end

local function headerName(headers)
    for key, value in pairs(type(headers) == "table" and headers or {}) do
        if tostring(key):lower() == "content-disposition" then
            local name = tostring(value):match("filename%*=[Uu][Tt][Ff]%-8''([^;]+)")
            if name then return (name:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)) end
            return tostring(value):match('filename="([^"]+)"') or tostring(value):match("filename=([^;%s]+)")
        end
    end
end

-- callback(data, name) or callback(nil, reason); always exactly once
function L.download(url, answer)
    local request, watch
    local answered = false
    local function callback(data, detail)
        if answered then return end
        answered = true
        if watch and isTimer(watch) then killTimer(watch) end
        answer(data, detail)
    end
    local tooBig = ("The file is larger than %d MB, the most a link may have."):format(L.MAX_BYTES / 1048576)
    if not hasObjectPermissionTo(getThisResource(), "function.fetchRemote", false) then
        return callback(nil, ("The server may not download files. In the server console: aclrequest allow %s function.fetchRemote")
            :format(getResourceName(getThisResource())))
    end
    request = fetchRemote(url, {queueName = "dyomLinks", connectionAttempts = 2, connectTimeout = 15000, maxRedirects = 8,
        headers = {["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) MTA-DYOM"}}, function(data, info)
        info = type(info) == "table" and info or {}
        local status = tonumber(info.statusCode) or 0
        if not info.success or type(data) ~= "string" then
            return callback(nil, status < 100 and "The server cannot reach the internet." or "The website answered with status " .. status .. ".")
        end
        local start = data:sub(1, 200):lower()
        if start:find("<!doctype html", 1, true) or start:find("<html", 1, true) then
            return callback(nil, "The link gives a web page instead of the file. Share it with \"Anyone with the link\".")
        end
        if #data > L.MAX_BYTES then return callback(nil, tooBig) end
        callback(data, headerName(info.headers))
    end)
    if not request then return callback(nil, "The download could not be started.") end
    if answered then return end
    -- a file that is too big is stopped on the way, and nothing waits forever
    local began = getTickCount()
    watch = setTimer(function()
        local state = getRemoteRequestInfo(request)
        local received, total = 0, 0
        if type(state) == "table" then received, total = tonumber(state.bytesReceived) or 0, tonumber(state.bytesTotal) or 0 end
        local reason = (received > L.MAX_BYTES or total > L.MAX_BYTES) and tooBig
            or getTickCount() - began > L.FILE_TIMEOUT and "The download took too long."
        if reason then
            abortRemoteRequest(request)
            callback(nil, reason)
        end
    end, 250, 0)
end

-- downloads one file into the mission's folder: callback(row) or callback(nil, reason)
local function store(folder, link, choice, name, callback)
    local url, reason = L.address(link)
    if not url then return callback(nil, reason) end
    L.download(url, function(data, found)
        if not data then return callback(nil, found) end
        name = name or found
        local head = data:sub(1, 4)
        if head == "ANP3" or head == "ANP2" or head == "ANPK" then
            -- an animation file is one whatever it is called ("beach" or "beach.txt" becomes beach.ifp)
            name = name or "animations.ifp"
            if name:lower():sub(-4) ~= ".ifp" then name = name:gsub("%.%w+$", "") .. ".ifp" end
        elseif name and choice == "animations" and not name:find("%.%w+$") then
            name = name .. ".ifp"
        end
        if not name then return callback(nil, "The website gave no file name. Write it after the link: link | name.dff") end
        name = name:gsub("[/\\:<>|?*\"%c]", "_")
        if not validName(name) then return callback(nil, "Unsupported file name: " .. tostring(name)) end
        local dir, problem = L.folder(name, choice)
        if not dir then return callback(nil, name .. ": " .. problem) end
        local bad = P.checkFile(dir, name, data)
        if bad then return callback(nil, name .. ": " .. bad) end
        if not P.write(P.root(folder) .. dir .. "/" .. name, data) then return callback(nil, "Could not write " .. dir .. "/" .. name .. ".") end
        callback({url = url, dir = dir, name = name})
    end)
end

-- the file is in its folder already (whatever the case of its letters)
local function present(folder, row)
    local names = pathListDir(P.root(folder) .. row.dir)
    for _, name in ipairs(type(names) == "table" and names or {}) do
        if name:lower() == row.name:lower() then return true end
    end
    return false
end

-- several jobs at once: run(job, done) for each, then finished()
local function each(jobs, run, finished)
    local index, active = 0, 0
    local function step()
        while active < L.PARALLEL and index < #jobs do
            index, active = index + 1, active + 1
            local once = false
            run(jobs[index], function()
                if once then return end
                once, active = true, active - 1
                step()
            end)
        end
        if index >= #jobs and active == 0 and finished then
            local fn = finished
            finished = nil
            fn()
        end
    end
    step()
end

-------------------------------------------------------------------------------
-- the editor: Mission files > Links
-------------------------------------------------------------------------------
local busy = setmetatable({}, {__mode = "k"})
addEvent("dyom:addMissionLinks", true)
DyomGame.on("dyom:addMissionLinks", resourceRoot, function(key, choice, lines)
    local p = client
    if source ~= resourceRoot or not p then return end
    if busy[p] then
        return triggerClientEvent(p, "dyom:missionLinks", resourceRoot, key, {}, {"The files before these are still downloading. Try again in a moment."})
    end
    local folder, reason = DyomCore.editingFolder(p, key)
    if not folder then return triggerClientEvent(p, "dyom:missionLinks", resourceRoot, key, {}, {reason}) end
    if type(lines) ~= "table" or #lines < 1 or #lines > 16 then return end
    local jobs, issues, added = {}, {}, {}
    for _, line in ipairs(lines) do
        if type(line) == "string" and #line <= 500 then
            local link, name = line:match("^%s*(%S+)%s*|%s*(.-)%s*$")
            jobs[#jobs + 1] = {link or line, name ~= "" and name or nil}
        end
    end
    busy[p] = true
    each(jobs, function(job, done)
        store(folder, job[1], choice, job[2], function(row, problem)
            if row then added[#added + 1] = row else issues[#issues + 1] = problem end
            if isElement(p) then triggerClientEvent(p, "dyom:missionLinksProgress", resourceRoot, key, #added + #issues, #jobs) end
            done()
        end)
    end, function()
        busy[p] = nil
        P.refresh(folder)
        if isElement(p) then triggerClientEvent(p, "dyom:missionLinks", resourceRoot, key, added, issues) end
    end)
end)

-------------------------------------------------------------------------------
-- starting a mission: what is missing comes first
-------------------------------------------------------------------------------
-- s.package is ready (or stays nil) when launch() is called; called at once when there is nothing to fetch.
function L.prepare(s, launch)
    local m = s.m
    local jobs, seen, issues = {}, {}, {}
    if s.package and s.package.linked then return launch() end      -- a retry: everything is here
    if m.packageFolder then
        for _, row in ipairs(m.links or {}) do
            if not present(m.packageFolder, row) then jobs[#jobs + 1] = {row = row} end
        end
    end
    local files = #jobs
    for _, o in ipairs(m.objectives or {}) do
        if o.type == "picture" and type(o.image) == "string" and o.image:find("^https?://") and not seen[o.image] then
            seen[o.image] = true
            jobs[#jobs + 1] = {picture = o.image}
        end
    end
    if #jobs == 0 then return launch() end

    local pictures, finished, count = {}, false, 0
    local function finish()
        if finished then return end
        finished = true
        s.pendingAssets = nil
        if s.failed or s.done or DyomCore.running[s.player] ~= s then return end
        if files > 0 then
            P.refresh(m.packageFolder)
            s.package = P.prepare(m, s.guestSkins)
        end
        if next(pictures) then
            s.package = s.package or {tracks = {}, used = {}, texts = {}}
            P.addPictures(s.package, pictures)
        end
        if s.package then s.package.linked = true end
        for _, line in ipairs(issues) do
            DyomCore.eachParticipant(s, function(player) outputChatBox("[DYOM] " .. line, player, 255, 190, 110) end)
        end
        launch()
    end
    local function progress()
        triggerClientEvent(DyomCore.audience(s), "dyom:fetchingFiles", resourceRoot, count, #jobs)
    end
    s.pendingAssets = {}
    progress()
    DyomCore.after(s, L.TIMEOUT, function()
        if not finished then issues[#issues + 1] = "Some mission files took too long to download."; finish() end
    end)
    each(jobs, function(job, done)
        local function ready()
            count = count + 1
            if not finished then progress() end
            done()
        end
        if job.picture then
            DyomPictures.fetch(job.picture, function(data)
                -- (not reachable from the server: shown the old way, each game downloads it)
                if data then pictures[job.picture] = data
                elseif not finished then DyomPictures.preload(DyomCore.audience(s), job.picture) end
                ready()
            end)
        else
            store(m.packageFolder, job.row.url, job.row.dir, job.row.name, function(row, reason)
                if not row then issues[#issues + 1] = "Mission file missing: " .. reason end
                ready()
            end)
        end
    end, finish)
end
