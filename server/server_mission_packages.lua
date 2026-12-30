DyomPackages = {}
local P = DyomPackages

local audioLimits = DyomOptions.audioLimits
local audioLimit = audioLimits.fileBytes
local coverLimit = 512 * 1024
local textLimit = 64 * 1024
local packageLimit = audioLimits.totalBytes
local maxTracks = audioLimits.files
local chunkSize = DyomOptions.assetChunkBytes
local transferRate = 4 * 1024 * 1024
local formats = {mp3=true,ogg=true,wav=true}
local grants = setmetatable({},{__mode="k"})
local runWait = setmetatable({},{__mode="k"})
local transfers = setmetatable({},{__mode="k"})
local blobs = setmetatable({},{__mode="v"})

local function list(path)
    if not pathIsDirectory(path) then
        if pathIsFile(path) then return nil,"Expected a directory at " .. path .. "." end
        return {}
    end
    local entries = pathListDir(path)
    if type(entries) ~= "table" then return nil,"Could not read " .. path .. "." end
    return entries
end

function P.root(folder)
    return "missions/" .. folder .. "/"
end

local function read(path,limit,remaining)
    if not fileExists(path) then return nil,"file is unavailable" end
    local file = fileOpen(path,true)
    if not file then return nil,"server could not open the file" end
    local size = fileGetSize(file)
    local reason
    if not size or size <= 0 then
        reason = "file is empty or its size could not be read"
    elseif size > limit then
        reason = ("file is %.2f MiB (limit: %g MiB)"):format(size/1048576,limit/1048576)
    elseif remaining and size > remaining then
        reason = ("mission assets would exceed %g MiB"):format(packageLimit/1048576)
    end
    local data = not reason and fileRead(file,size)
    fileClose(file)
    if type(data) == "string" and #data == size then return data end
    return nil,reason or "server could not read the entire file"
end

function P.write(path,data)
    if type(data) ~= "string" then return false end
    local temp,backup = path .. ".tmp",path .. ".bak"
    if fileExists(temp) and not fileDelete(temp) then return false end
    local file = fileCreate(temp)
    if not file then return false end
    local size = fileWrite(file,data)
    fileClose(file)
    if size ~= #data then fileDelete(temp); return false end
    if not fileExists(path) and fileExists(backup) and not fileRename(backup,path) then
        fileDelete(temp)
        return false
    end
    local replacing = fileExists(path)
    if fileExists(backup) and not fileDelete(backup) or replacing and not fileRename(path,backup) then
        fileDelete(temp)
        return false
    end
    if not fileRename(temp,path) then
        if replacing then fileRename(backup,path) end
        fileDelete(temp)
        return false
    end
    if replacing then fileDelete(backup) end
    return true
end

local function asset(path,ext,data)
    return {path=path,ext=ext,size=#data,token="asset:" .. ext .. ":" .. hash("sha256",data)}
end

local function xmlEscape(text)
    return (text:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"):gsub('"',"&quot;"):gsub("'","&apos;"))
end

local function compatible(data,ext)
    if ext == "ogg" then return data:sub(1,4) == "OggS" end
    if ext == "wav" then return data:sub(1,4) == "RIFF" and data:sub(9,12) == "WAVE" end
    local first,second = data:byte(1,2)
    return data:sub(1,3) == "ID3" or first == 255 and second and second >= 224
end

local function scan(folder)
    local audioPath = P.root(folder) .. "audio"
    local files,reason = list(audioPath)
    if not files then return nil,reason end
    local dir = audioPath .. "/"
    table.sort(files)
    local rows,issues,seen,total = {},{},{},0
    for _,name in ipairs(files) do
        local ext = name:lower():match("%.([a-z0-9]+)$")
        local id = DyomOptions.audioFileId("audio:" .. name:lower())
        local path = dir .. name
        if formats[ext] and not pathIsDirectory(path) then
            local data,reason
            if not id then
                reason = "unsupported file name"
            elseif seen[id] then
                reason = "another file has the same name when case is ignored"
            elseif #rows >= maxTracks then
                reason = ("catalog supports up to %d audio files"):format(maxTracks)
            else
                data,reason = read(path,audioLimit,packageLimit-total)
                if data and not compatible(data,ext) then
                    reason = ("file header does not match .%s"):format(ext)
                end
            end
            if reason then
                issues[#issues+1] = ("Skipped audio file: %s (%s)"):format(name,reason)
            else
                local entry = asset(path,ext,data)
                entry.name,entry.id = name,id
                rows[#rows+1],seen[id] = entry,true
                total = total + #data
            end
        end
    end
    local xml = {'<?xml version="1.0" encoding="UTF-8"?>','<audio version="1">'}
    for _,entry in ipairs(rows) do
        xml[#xml+1] = ('  <track id="%s" file="%s" size="%d" asset="%s" />'):format(
            xmlEscape(entry.id),xmlEscape(entry.name),entry.size,entry.token)
    end
    xml[#xml+1] = "</audio>\n"
    return rows,issues,table.concat(xml,"\n")
end

function P.refresh(folder)
    local rows,issues,xml = scan(folder)
    if not rows then return nil,issues end
    if not P.write(P.root(folder) .. "audio/audio.xml",xml) then
        return nil,"Could not update audio/audio.xml."
    end
    return rows,issues
end

function P.catalog(folder)
    local dir = P.root(folder) .. "audio/"
    local path = dir .. "audio.xml"
    if not fileExists(path) and fileExists(path .. ".bak") then path = path .. ".bak" end
    local xml = read(path,512*1024) and xmlLoadFile(path,true)
    local rows = {}
    if not xml then return rows end
    if xmlNodeGetName(xml) == "audio" then
        for _,node in ipairs(xmlNodeGetChildren(xml)) do
            local id,name = xmlNodeGetAttribute(node,"id"),xmlNodeGetAttribute(node,"file")
            local token,size = xmlNodeGetAttribute(node,"asset"),tonumber(xmlNodeGetAttribute(node,"size"))
            local ext,digest
            if token then ext,digest = token:match("^asset:([a-z0-9]+):([a-f0-9]+)$") end
            if #rows >= maxTracks then break end
            if name and id == DyomOptions.audioFileId("audio:" .. name:lower()) and id and formats[ext]
                and name:lower():sub(-#ext-1) == "." .. ext and #digest == 64 and size and size > 0 and size <= audioLimit
                and pathIsFile(dir .. name) then
                rows[#rows+1] = {id=id,name=name,token=token,ext=ext,size=size,path=dir .. name}
            end
        end
    end
    xmlUnloadFile(xml)
    return rows
end

function P.cover(folder)
    local path = P.root(folder) .. "cover.jpg"
    local data = read(path,coverLimit)
    if data and data:sub(1,2) == "\255\216" then return asset(path,"jpg",data) end
end

function P.texts(folder)
    local translations = {}
    for _,dir in ipairs({"text","subtitles"}) do
        for _,name in ipairs(list(P.root(folder) .. dir) or {}) do
            local language = name:match("^([a-z][a-z])%.json$")
            local raw = language and read(P.root(folder) .. dir .. "/" .. name,textLimit)
            local data = raw and fromJSON((raw:gsub("^\239\187\191","")))
            if type(data) == "table" then
                local lines = translations[language] or {}
                for key,line in pairs(data) do
                    if DyomOptions.subtitleKey(key) and type(line) == "string" and #line <= 500 then lines[key] = line end
                end
                translations[language] = lines
            end
        end
    end
    return translations
end

function P.references(mission)
    local ids = {}
    local function use(source,where)
        local id = DyomOptions.audioFileId(source)
        if not id then return end
        local locations = ids[id] or {}
        ids[id] = locations
        locations[#locations+1] = where
    end
    use(mission.music,"Music")
    for i,obj in ipairs(mission.objectives) do
        use(obj.sound,("Objective %d"):format(i))
        use(obj.song,("Objective %d song"):format(i))
    end
    for i,obj in ipairs(DyomObjects.decode(mission.player.mapObjects) or {}) do
        if obj.sound then use(obj.sound.url,("Sound object %d"):format(i)) end
    end
    return ids
end

function P.grant(player,scope,rows)
    local scopes = grants[player] or {}
    grants[player] = scopes
    local allowed = {}
    for _,entry in ipairs(rows or {}) do allowed[entry.token] = entry end
    scopes[scope] = allowed
end

function P.clear(player,scope)
    if scope=="run" then runWait[player]=nil end
    if grants[player] then
        grants[player][scope] = nil
        if scope=="editor" then grants[player].visual=nil end
    end
end

local function pin(entry)
    local blob = blobs[entry.token]
    if not blob then
        local data = read(entry.path,entry.size)
        if not data or #data ~= entry.size or asset(entry.path,entry.ext,data).token ~= entry.token then return false end
        blob = {data=data}
        blobs[entry.token] = blob
    end
    entry.blob = blob
    return true
end

function P.prepare(mission,guestSkins)
    -- Original .dat files have no package. Only build a transfer for a
    -- Legacy run if a participant actually chose a shared server skin.
    if not mission.packageFolder then
        for _,pick in pairs(guestSkins or {}) do
            if mission.legacy and type(pick)=="table" then
                local result={tracks={},used={},texts={}}
                P.prepareVisuals(nil,mission,result,nil,nil,guestSkins)
                return result
            end
        end
        return
    end
    local rows = P.catalog(mission.packageFolder)
    local refs = P.references(mission)
    local tracks,used,total = {},{},0
    for _,entry in ipairs(rows) do
        if refs[entry.id] and not tracks[entry.id] and total+entry.size <= packageLimit and pin(entry) then
            tracks[entry.id] = entry.token
            used[#used+1] = entry
            total = total+entry.size
        end
    end
    local result = {tracks=tracks,used=used,texts=P.texts(mission.packageFolder)}
    P.prepareVisuals(mission.packageFolder,mission,result,nil,nil,guestSkins)
    return result
end

function P.source(package,source)
    local id = DyomOptions.audioFileId(source)
    if not id then return source end
    return package and package.tracks[id] or ""
end

function P.subtitle(package,key)
    if not package or not key or key == "" then return nil end
    local lines = {}
    for language,texts in pairs(package.texts) do lines[language] = texts[key] end
    return lines
end

function P.check(folder,mission,rows)
    local issues,available = {},{}
    for _,entry in ipairs(rows) do available[entry.id] = entry end
    for id,locations in pairs(P.references(mission)) do
        local entry = available[id]
        local data = entry and read(entry.path,entry.size)
        local where = table.concat(locations,", ")
        if not entry then
            issues[#issues+1] = where .. ": missing " .. id
        elseif not data or #data ~= entry.size or asset(entry.path,entry.ext,data).token ~= entry.token then
            issues[#issues+1] = where .. ": refresh audio for " .. entry.name
        end
    end
    local translations = P.texts(folder)
    for i,objective in ipairs(mission.objectives) do
        local key = objective.subtitleKey
        if key and key ~= "" then
            local found = false
            for _,lines in pairs(translations) do if lines[key] then found = true; break end end
            if not found then issues[#issues+1] = ("%d: missing subtitle %s"):format(i,key) end
        end
    end
    P.prepareVisuals(folder,mission,nil,issues)
    table.sort(issues)
    return issues
end

function P.files(folder,manifest,mission)
    local root = P.root(folder)
    local entries = {{name="mission.json",data=manifest}}
    local total = #manifest
    local function add(name,limit)
        local data = read(root .. name,limit)
        if not data then return false end
        total = total + #data
        if total > packageLimit then return false end
        entries[#entries+1] = {name=name,data=data}
        return true
    end
    if P.cover(folder) then add("cover.jpg",coverLimit) end
    for _,dir in ipairs({"text","subtitles"}) do
        local textFiles,reason = list(root .. dir)
        if not textFiles then return nil,reason end
        for _,name in ipairs(textFiles) do
            if name:match("^[a-z][a-z]%.json$") and not add(dir.."/" .. name,textLimit) then
                return nil,"Could not include "..dir.."/" .. name
            end
        end
    end
    local rows,issues,xml = scan(folder)
    if not rows then return nil,issues end
    if #issues > 0 then return nil,issues[1] .. ". Check the source files before exporting or copying." end
    entries[#entries+1] = {name="audio/audio.xml",data=xml}
    total = total + #xml
    for _,entry in ipairs(rows) do
        if not add("audio/" .. entry.name,audioLimit) then return nil,"Could not include " .. entry.name end
    end
    return P.exportVisuals(folder,entries,mission)
end

addEvent("dyom:requestMissionAsset",true)
DyomGame.on("dyom:requestMissionAsset",resourceRoot,function(token,offset)
    local p = client
    if source ~= resourceRoot or not p or type(token) ~= "string" or #token > 80
        or type(offset) ~= "number" or offset < 0 or offset % chunkSize ~= 0 then return end
    local scopes = grants[p] or {}
    local entry
    for _,allowed in pairs(scopes) do
        if allowed[token] then entry = allowed[token]; break end
    end
    local function fail()
        triggerClientEvent(p,"dyom:missionAssetFailed",resourceRoot,token)
    end
    if not entry or offset >= entry.size then return fail() end
    local transfer = transfers[p]
    if transfer and getLatentEventStatus(p,transfer) then
        return triggerClientEvent(p,"dyom:missionAssetBusy",resourceRoot,token,offset)
    end
    if not pin(entry) then return fail() end
    local chunk = entry.blob.data:sub(offset+1,offset+chunkSize)
    local known = {}
    for _,handle in ipairs(getLatentEventHandles(p) or {}) do known[handle] = true end
    if not triggerLatentClientEvent(p,"dyom:missionAsset",transferRate,false,resourceRoot,
        token,offset,entry.size,chunk) then
        return fail()
    end
    -- Only a new chunk of a granted run file counts as progress. Retries,
    -- editor downloads and repeated requests cannot keep a stalled run alive.
    local wait=runWait[p]
    if wait and scopes.run and scopes.run[token] then
        local nextOffset=wait[token] or 0
        if offset==nextOffset then
            wait[token],wait.last=offset+#chunk,getTickCount()
        end
    end
    for _,handle in ipairs(getLatentEventHandles(p) or {}) do
        if not known[handle] then transfers[p] = handle; break end
    end
end)

-- Plain text guides are part of a portable package, never part of a download grant.
local guides = {
    ["README.txt"] = [[MTA:SA DYOM - Mission package

Keep mission.json in this folder. All additional resources are optional.
See the README.txt in each folder for examples.

audio/       Music, dialogue and sound effects
actors/      Actor and player skins
vehicles/    Vehicle models
weapons/     Weapon variants for actors and players
images/      Pictures for Show picture
animations/  Animation files (.ifp) for actors and players
subtitles/   Translations

Use Mission files to check your mission or export a ZIP. Only include files
you have permission to share. Only install packages from trusted authors.
]],
    ["audio/README.txt"] = [[MTA:SA DYOM - Mission audio

1. Place MP3, OGG or WAV files in this folder.
2. Open Mission files and click Refresh audio.
3. Pick a track for music, dialogue, a cutscene or a 3D sound object.

Examples: intro.mp3, dialogue_01.ogg, traffic.wav
The editor generates audio.xml. Do not edit it manually.
]],
    ["actors/README.txt"] = [[MTA:SA DYOM - Custom skins

1. Place matching DFF and TXD files in this folder.
2. Open the skin browser in Actors or Player.
3. Select Mission skins, click Refresh and choose Use skin.

Example: detective.dff and detective.txd
No skin ID is needed. Use models made for GTA San Andreas.
Random guest skins still come from GTA. The editor generates actors.xml.
]],
    ["weapons/README.txt"] = [[MTA:SA DYOM - Weapon appearances

Place matching pairs in this folder, e.g. 24_Red.dff and 24_Red.txd,
24_Blue.dff and 24_Blue.txd. Start each name with the weapon ID.
Click Mission files > Check mission files. In Actors > Combat settings
or Player > Main weapon, choose a variant for each character.
The standard entry keeps the original appearance. All co-op players
share the Player selection. Only the held model changes.
]],
    ["vehicles/README.txt"] = [[MTA:SA DYOM - Custom vehicles

1. Place matching DFF and TXD files in this folder.
2. Open the vehicle catalogue and select Mission vehicles.
3. Click Refresh, check the base vehicle and choose Use vehicle.

Examples: 411_Ferrari.dff and 411_Ferrari.txd
          411_Lamborghini.dff and 411_Lamborghini.txd
The prefix selects the GTA base vehicle. Several models can share one base.
Without a prefix, select a compatible base in the browser. The base controls
seating and driving. Visual upgrades are disabled. The editor generates vehicles.xml.
]],
    ["images/README.txt"] = [[MTA:SA DYOM - Mission images

1. Place PNG or JPG files in this folder (up to 4 MiB each).
2. Edit a Show picture objective and click Files next to the picture link.
3. Choose an image. Set its position, size, duration and fade as usual.

Example: photograph.jpg (stored as image:photograph.jpg)
]],
    ["animations/README.txt"] = [[MTA:SA DYOM - Custom animations

1. Place .ifp files in this folder. The name may have up to 40 characters.
2. Open any animation list (Actors, sequences, objectives) and click Browse.
3. Each file is a new block at the top, e.g. ifp:dance for dance.ifp.

Use animation files made for GTA San Andreas or Vice City. Files can also be
downloaded from Google Drive: Mission files > Links.
]],
    ["subtitles/README.txt"] = [[MTA:SA DYOM - Translations

1. Place UTF-8 JSON files in this folder. Use a two-letter language code.
2. Set the translation key on the objective, for example intro.
3. Test with /dyomlanguage pl. Use /dyomlanguage auto to reset.

Example file pl.json
{"intro":"Witaj!"}

Missing keys use the original text. Keys here override matching keys in text/.
]],
}

-- Only upgrade untouched templates. A mission author may keep notes here.
local previous={["README.txt"]=guides["README.txt"]:gsub("weapons/ +Weapon variants for actors and players\n","")}
previous["images/README.txt"]=guides["images/README.txt"]
guides["images/README.txt"]=guides["images/README.txt"]:gsub("PNG or JPG","PNG, JPG or GIF")
local function appendIDs(dir,header,rows)
    local path=dir.."/README.txt"
    previous[path]=guides[path]
    guides[path]=guides[path].."\n"..header.."\n"..table.concat(rows,"\n").."\n"
end

do
    local actors,vehicles,weapons={},{},{"0    -    Unarmed"}
    local skins=getValidPedModels(false)
    table.sort(skins)
    for _,id in ipairs(skins) do
        actors[#actors+1]=("%3d  %s"):format(id,DyomSkinNames[id] or "Skin "..id)
    end
    for id=400,611 do
        local name=getVehicleNameFromModel(id)
        if name then vehicles[#vehicles+1]=("%3d  %s"):format(id,name) end
    end
    for id=1,46 do
        local model=DyomOptions.weaponModel(id)
        if model then weapons[#weapons+1]=("%2d  %3d  %s"):format(id,model,getWeaponNameFromID(id) or "-") end
    end
    appendIDs("actors","Skin ID and model name (reference only) - https://wiki.multitheftauto.com/wiki/All_Skins_Page",actors)
    appendIDs("vehicles","Base ID and vehicle name - https://wiki.multitheftauto.com/wiki/Vehicle_IDs",vehicles)
    appendIDs("weapons","ID  Model  Name - https://wiki.multitheftauto.com/wiki/Weapons",weapons)
end

function P.ensureGuides(folder)
    for name,data in pairs(guides) do
        local path = P.root(folder)..name
        local old=previous[name]
        if not fileExists(path) or old and read(path,#old)==old then
            if not P.write(path,data) then return false,name end
        end
    end
    return true
end

local limits = DyomOptions.visualLimits
local function headerOK(data,ext)
    if ext=="gif" then return DyomOptions.gifSize(data)~=nil end
    if ext=="png" then return data:sub(1,8)=="\137PNG\r\n\26\n" and data:sub(13,16)=="IHDR" end
    if ext=="ifp" then return DyomIfpFile.clips(data)~=nil end
    if ext=="jpg" or ext=="jpeg" then return data:sub(1,3)=="\255\216\255" end
    -- A DFF can have a UV animation dictionary before the RenderWare clump.
    -- Follow declared lengths only. Reject truncated chunks and unknown prefixes.
    local pos=1
    local expected=ext=="dff" and 0x10 or 0x16
    for _=1,2 do
        if pos+11>#data then return false end
        local kind,b,c,d,a1,a2,a3,a4=data:byte(pos,pos+7)
        local length=a1+256*(a2+256*(a3+256*a4))
        pos=pos+12+length
        if b+c+d~=0 or length==0 or pos>#data+1 then return false end
        if kind==expected then return true end
        if ext~="dff" or kind~=0x2B then return false end
    end
    return false
end

local function modelXML(dir,rows)
    local xml={'<?xml version="1.0" encoding="UTF-8"?>','<'..dir..' version="1">'}
    for _,row in ipairs(rows) do
        if not row.error then
            xml[#xml+1]=('  <model id="%s" dff="%s" txd="%s" />'):format(xmlEscape(row.customModel),row.dff,row.txd)
        end
    end
    xml[#xml+1]="</"..dir..">\n"
    return table.concat(xml,"\n")
end

-- A downloaded file (server_mission_links.lua): the reason it cannot be used, or nil when it is fine.
function P.checkFile(dir,name,data)
    local ext=name:lower():match("%.(%w+)$")
    local limit=dir=="images" and limits.imageBytes or dir=="audio" and audioLimit or limits.fileBytes
    if #data==0 then return "the file is empty" end
    if #data>limit then return ("the file is %.1f MiB (limit: %g MiB)"):format(#data/1048576,limit/1048576) end
    local fine
    if dir=="audio" then fine=formats[ext] and compatible(data,ext) else fine=headerOK(data,ext) end
    if not fine and ext=="ifp" then
        return "MTA cannot use this animation file. It needs a GTA San Andreas (ANP3), Vice City or GTA III (ANPK) IFP file"
    end
    if not fine then return "this is not a valid "..tostring(ext):upper().." file" end
    if dir=="animations" and #name-4>40 then return "use a name of up to 40 characters" end
    if dir=="weapons" and not DyomOptions.weaponVariant(name:match("^(.+)%.")) then
        return "start the name with the weapon ID, e.g. 24_Red.dff"
    end
end

-- Pictures given as a link ([url]=data): sent with the mission's other files, before it starts.
function P.addPictures(package,pictures)
    package.pictures=package.pictures or {}
    local urls={}
    for url in pairs(pictures) do urls[#urls+1]=url end
    table.sort(urls)
    for i,url in ipairs(urls) do
        local data=pictures[url]
        local ext=DyomOptions.gifSize(data) and "gif" or data:sub(1,4)=="\137PNG" and "png" or "jpg"
        local entry=asset("",ext,data)
        entry.blob=blobs[entry.token] or {data=data}
        blobs[entry.token]=entry.blob
        entry.name,entry.dir="Picture "..i,"images"
        package.used[#package.used+1]=entry
        package.pictures[url]=entry.token
    end
end

-- Catalog rows go to the editor. Paths and file data stay on the server.
function P.visuals(folder,update,refs,retain,actorsOnly)
    local catalog,entries,issues,total,count={actors={},vehicles={},weapons={},images={},animations={}},{},{},0,0
    local base=folder and P.root(folder) or "legacy/"
    local dirs=(actorsOnly or not folder) and {"actors"} or {"actors","vehicles","weapons","images","animations"}
    for _,dir in ipairs(dirs) do
        local path=base..dir
        local names,reason=list(path)
        if not names then return nil,reason end
        table.sort(names)
        local rows,byID={},{}
        catalog[dir]=rows
        for _,name in ipairs(names) do
            local stem,ext=name:match("^(.+)%.(%w+)$")
            ext=ext and ext:lower()
            local image=dir=="images"
            local anim=dir=="animations"
            if ((anim and ext=="ifp") or (image and (ext=="gif" or ext=="png" or ext=="jpg" or ext=="jpeg"))
                or (not image and not anim and (ext=="dff" or ext=="txd"))) and pathIsFile(path.."/"..name) then
                count=count+1
                if count>limits.files then return nil,"Too many model and image files (maximum "..limits.files..")." end
                local id=DyomOptions.assetName(image and name or stem)
                if anim and id and #id>40 then id=nil end
                if not id then
                    issues[#issues+1]="Unsupported file name in "..dir..": "..name
                elseif not refs or refs[dir][id] then
                    local row=byID[id]
                    if not row then
                        row={name=image and name or stem:gsub("_"," "),id=id,size=0}
                        if not image and not anim then row.customModel=id; row.model=7 end
                        if dir=="weapons" then
                            local _,weapon=DyomOptions.weaponVariant(id)
                            row.weapon=weapon
                            row.model=weapon and DyomOptions.weaponModel(weapon)
                            if not row.model then row.error="Use a GTA weapon ID, e.g. 24_Red.dff and 24_Red.txd." end
                        elseif dir=="vehicles" then
                            local prefix,label=stem:match("^(%d%d%d)_(.+)$")
                            row.model=tonumber(prefix)
                            if prefix then
                                row.name=label:gsub("_"," ")
                                if not getVehicleNameFromModel(row.model) then row.error="Invalid base vehicle ID." end
                            end
                        end
                        rows[#rows+1],byID[id]=row,row
                    end
                    local data,err=read(path.."/"..name,image and limits.imageBytes or limits.fileBytes,limits.totalBytes-total)
                    if row[ext] then row.error="Duplicate file name."
                    elseif not data then row.error=err
                    elseif not headerOK(data,ext) then row.error="Invalid "..ext:upper().." header."
                    else
                        local entry=asset(path.."/"..name,ext,data)
                        -- Runs and exports already have the bytes. Keep this exact
                        -- snapshot instead of reading and hashing it a second time.
                        if retain then
                            entry.blob=blobs[entry.token] or {data=data}
                            blobs[entry.token]=entry.blob
                        end
                        entry.name,entry.dir,entry.id=name,dir,id
                        entries[#entries+1]=entry
                        row[ext]=entry.token
                        if image or anim then row.token=entry.token end
                        if anim then row.clips=DyomIfpFile.clips(data) end
                        row.size,total=row.size+entry.size,total+entry.size
                    end
                end
            end
        end
        for _,row in ipairs(rows) do
            if dir~="images" and dir~="animations" then
                row.error=row.error or (not row.dff and "Missing DFF file.") or (not row.txd and "Missing TXD file.") or nil
            end
            if row.error then issues[#issues+1]=dir.."/"..row.id..": "..row.error end
        end
        if update and dir~="images" and dir~="animations" then
            local file,xml=path.."/"..dir..".xml",modelXML(dir,rows)
            if read(file,#xml)~=xml and not P.write(file,xml) then
                return nil,"Could not write "..dir..".xml."
            end
        end
    end
    return catalog,entries,issues
end

function P.exportVisuals(folder,files,mission)
    local catalog,entries,issues=P.visuals(folder,false,nil,true)
    if not catalog then return nil,entries end
    if mission then P.prepareVisuals(folder,mission,nil,issues,catalog) end
    if #issues>0 then return nil,issues[1] end
    for _,entry in ipairs(entries) do
        if not pin(entry) then return nil,"Could not include "..entry.name end
        files[#files+1]={name=entry.dir.."/"..entry.name,data=entry.blob.data}
    end
    for _,dir in ipairs({"actors","vehicles","weapons"}) do
        if #catalog[dir]>0 then files[#files+1]={name=dir.."/"..dir..".xml",data=modelXML(dir,catalog[dir])} end
    end
    for name,default in pairs(guides) do
        local path=P.root(folder)..name
        local data=read(path,textLimit) or default
        if data==previous[name] then data=default end
        files[#files+1]={name=name,data=data}
    end
    return files
end

function P.prepareVisuals(folder,m,result,issues,catalog,guestSkins)
    local refs={actors={},vehicles={},weapons={},images={},animations={}}
    local bases={}
    local function use(dir,id,model)
        if id then refs[dir][id]=model or true end
    end
    -- clips from the mission's own .ifp files: block "ifp:<file name>"
    local function clip(row)
        local id=type(row.block)=="string" and row.block:match("^ifp:(.+)$")
        if id then use("animations",id:lower()) end
        for _,step in ipairs(row.actions or {}) do
            local own=type(step.block)=="string" and step.block:match("^ifp:(.+)$")
            if own then use("animations",own:lower()) end
        end
    end
    clip(m.player)
    for _,row in ipairs(m.peds or {}) do clip(row) end
    for _,row in ipairs(m.objectives) do clip(row) end
    local function team(text)
        for _,row in pairs(DyomCoopPlayers.read(text) or {}) do use("actors",row.customModel) end
    end
    use("actors",m.player.customModel)
    team(m.player.coopPlayers)
    for _,skin in pairs(guestSkins or {}) do
        if type(skin)=="table" then use("actors",skin.customModel) end
    end
    use("weapons",m.player.customWeapon)
    for _,id in pairs(m.player.equipmentVariants or {}) do use("weapons",id) end
    for _,pk in ipairs(m.pickups or {}) do use("weapons",pk.customWeapon) end
    for _,p in ipairs(m.peds or {}) do
        if not p.randomSkin then use("actors",p.customModel) end
        if not p.randomWeapon then use("weapons",p.customWeapon) end
    end
    for _,v in ipairs(m.vehicles or {}) do
        if v.trunkEnabled then
            for i=1,DyomTrunk.slotCount do
                local id=DyomOptions.weaponVariant(v["trunkItem"..i])
                use("weapons",id)
            end
        end
        if v.customModel then
            use("vehicles",v.customModel,v.model)
            local set=bases[v.customModel] or {}
            bases[v.customModel]=set
            set[tostring(v.model)]=true
        end
    end
    for _,o in ipairs(m.objectives) do
        if o.type=="picture" then use("images",DyomOptions.imageId(o.image))
        elseif o.type=="teleport" then use("actors",o.customModel); team(o.coopPlayers) end
    end
    if result and not (next(refs.actors) or next(refs.vehicles) or next(refs.images) or next(refs.weapons) or next(refs.animations)) then return end
    local entries,errors={},{}
    if not catalog then catalog,entries,errors=P.visuals(folder,false,result and refs,result~=nil) end
    issues=issues or {}
    if result then result.issues=issues end
    if not catalog then issues[#issues+1]=entries; return end
    if not result then for _,err in ipairs(errors) do issues[#issues+1]=err end end
    local tokens,selected={}, {actors={},vehicles={},weapons={},images={},animations={}}
    for dir,ids in pairs(refs) do
        for _,row in ipairs(catalog[dir]) do
            if ids[row.id] and not row.error and (dir~="vehicles" or not row.model or row.model==ids[row.id]) then
                if dir=="vehicles" then row.bases=bases[row.id] end
                selected[dir][row.id]=row
                ids[row.id]=nil
                if row.token then tokens[row.token]=true else tokens[row.dff],tokens[row.txd]=true,true end
            end
        end
        for id in pairs(ids) do issues[#issues+1]="Missing or invalid asset: "..dir.."/"..id end
    end
    if result then
        result.visuals=selected
        for _,entry in ipairs(entries) do
            if tokens[entry.token] then
                tokens[entry.token]=nil
                if pin(entry) then result.used[#result.used+1]=entry
                else issues[#issues+1]="Could not load "..entry.name end
            end
        end
    end
end

function P.sendRunAssets(s,player,wait)
    P.grant(player,"run",s.package.used)
    runWait[player]=wait
    local files,seen={},{}
    for _,entry in ipairs(s.package.used) do
        if not seen[entry.token] then
            files[#files+1]={token=entry.token,name=entry.name,size=entry.size,dir=entry.dir or "audio"}
            seen[entry.token]=true
        end
    end
    triggerClientEvent(player,"dyom:runAssets",resourceRoot,s.dim,files,s.package.visuals or {},s.assetRun,wait.ticket)
end
