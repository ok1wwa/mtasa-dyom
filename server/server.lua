local Packages = DyomPackages
-- Mission Creator (DYOM-style) for MTA:SA  |  SERVER
-- Stores missions as JSON in the resource folder and runs them in a private
-- dimension per session, so many people can play/test at the same time.

local MAX_PEDS, MAX_VEHS, MAX_OBJS = 100, 50, 100
local retryTicket,objectiveTicket = 0,0
local running = {}   -- [player] = mission state
local guests = {} -- host sessions alone own the objective timers
local MAX_GUESTS = 3
local Assets = {sequence=0,ticket=0,returning={}}
local freeGlue = {}   -- [player] = vehicle the player glued themselves to (key G, see dyom:vehicleGlue)
local INVITE_TIMEOUT_MS = 60000
local invitations, lobbies = {}, {}
local inviteId = 0
local LobbySkins = {catalogs=setmetatable({},{__mode="k"})}
local legacySnow = {} -- per login, independent of the lobby a player joins

setElementData(resourceRoot,"dyom:version",getResourceInfo(getThisResource(),"version"))

local function sendLobby(host,recipient)
    local incoming=invitations[host]
    if incoming and incoming.accepted then host=incoming.host end
    if not isElement(host) then return end
    local rows = {}
    local lobby = lobbies[host]
    if lobby then
        for player,invite in pairs(lobby.members) do
            rows[#rows+1] = {player=player,name=getPlayerName(player),joined=invite.accepted == true,id=invite.id,
                skin=invite.skin}
        end
        table.sort(rows,function(a,b) return a.id < b.id end)
        local number = 1
        for _,row in ipairs(rows) do
            if row.joined then
                number = number + 1
                row.number = number
                lobby.members[row.player].number = number
            end
        end
    end
    local info=lobby and {host=host,key=lobby.key,name=lobby.name,assignments=lobby.assignments,randomSkins=lobby.randomSkins==true,
        snowMode=legacySnow[host]==true} or false
    triggerClientEvent(recipient or host,"dyom:lobby",resourceRoot,rows,info,legacySnow[recipient or host]==true)
    if not recipient then
        for _,row in ipairs(rows) do
            if row.joined then triggerClientEvent(row.player,"dyom:lobby",resourceRoot,rows,info) end
        end
    end
end

local function busy(p)
    return running[p] or guests[p]
end

-- A returning guest is reserved for this run but has no access to gameplay yet.
local function occupied(p)
    return busy(p) or Assets.returning[p]
end

local function closeInvitePrompt(p,invite)
    if isElement(p) then triggerClientEvent(p,"dyom:closeInvitePrompt",resourceRoot,invite.id) end
end

local function removeInvite(p)
    local invite = invitations[p]
    if not invite then return end
    invitations[p] = nil
    invite.lobby.members[p] = nil
    if next(invite.lobby.members) == nil then lobbies[invite.host] = nil end
    if invite.timer and isTimer(invite.timer) then killTimer(invite.timer) end
    if not invite.accepted then closeInvitePrompt(p,invite)
    elseif isElement(p) then triggerClientEvent(p,"dyom:lobby",resourceRoot,{},false) end
    sendLobby(invite.host)
    return invite
end

local function clearLobby(p)
    local lobby = lobbies[p]
    if lobby then
        for member in pairs(lobby.members) do removeInvite(member) end
    end
    return removeInvite(p)
end

local function audience(s)
    local players = {s.player}
    for _,guest in ipairs(s.members or {}) do players[#players+1] = guest end
    return #players == 1 and s.player or players
end

-- Mission element data goes only to the mission's own players (server/server_data.lua): a player's data to the
-- players of their mission, anything else to the players of the mission whose dimension it is in.
DyomData.setAudience(function(el)
    local s
    if getElementType(el) == "player" then
        s = busy(el)
    else
        local dim = getElementDimension(el)
        for _,r in pairs(running) do
            if r.dim == dim then s = r; break end
        end
    end
    if not s or not isElement(s.player) then return nil end
    local players = {s.player}
    for _,guest in ipairs(s.members or {}) do players[#players+1] = guest end
    return players
end)

local function shareMarker(s,el,visible)
    for _,guest in ipairs(s.members or {}) do setElementVisibleTo(el,guest,visible) end
end

local editorSessions = {}
local D = DyomOptions

local captureRetryPoint, restoreRetryPoint, refreshRescue, closeRescue
local function activeMember(s, player)
    return isElement(player) and busy(player) == s and not s.downed[player]
        and not isPedDead(player) and getElementDimension(player) == s.dim
end

local pedModels = getValidPedModels()
local validPed = {}
for _, id in ipairs(pedModels) do validPed[id] = true end

local MAX_PICKUPS = 20

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
local function msg(p, text) outputChatBox("[Missions] " .. text, p, 255, 220, 120) end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function num(v, default, limit)
    v = tonumber(v)
    if not v or v ~= v or math.abs(v) > (limit or 8000) then return default end
    return v
end

local function int(v, default, limit) return math.floor(num(v, default, limit)) end

local function str(v, maxLen)
    local s = (type(v) == "string" and v or ""):gsub("%c", " ")
    return DyomLibrary.truncate(s,maxLen or 80)
end

local function keyOf(name)
    local k = str(name, 32):gsub("[^%w_%-]", "_")
    return k
end

local function readFile(path,maxBytes)
    if not fileExists(path) and fileExists(path .. ".bak") then path = path .. ".bak" end
    if not fileExists(path) then return nil end
    local f = fileOpen(path, true)
    if not f then return nil end
    local size = fileGetSize(f)
    if maxBytes and size > maxBytes then
        fileClose(f)
        return nil,"File is too large."
    end
    local data = fileRead(f,size)
    fileClose(f)
    return data
end

local writeFile = Packages.write

local function loadIndex()
    return DyomLibrary.load(readFile)
end

local MAX_MISSION_FILE = 1024*1024
local function encodeMission(data)
    local manifest=toJSON(data,false,"spaces")
    if type(manifest)~="string" or manifest=="" then return nil,"Could not encode the mission." end
    if #manifest>MAX_MISSION_FILE then
        return nil,("Mission file is too large (%d bytes, limit %d). Shorten recordings before saving."):format(#manifest,MAX_MISSION_FILE)
    end
    return manifest
end

local saveIndex = DyomLibrary.save

local function missionPath(key) return "missions/__dyom_v2_" .. key .. ".json" end
local function legacyMissionPath(key) return "missions/" .. key .. ".json" end

local polishFilenameLetters = {
    ["ą"]="a",["ć"]="c",["ę"]="e",["ł"]="l",["ń"]="n",["ó"]="o",["ś"]="s",["ź"]="z",["ż"]="z",
    ["Ą"]="A",["Ć"]="C",["Ę"]="E",["Ł"]="L",["Ń"]="N",["Ó"]="O",["Ś"]="S",["Ź"]="Z",["Ż"]="Z",
}

local function filenamePart(name)
    local ascii = str(name,80):gsub("[\194-\244][\128-\191]+",polishFilenameLetters)
    return keyOf(ascii):gsub("_+","_"):gsub("^_",""):gsub("_$","")
end

local function accountFolderPrefix(author)
    local account = filenamePart(author)
    return (account ~= "" and account or "account") .. "_"
end

local function accountMissionFolder(author,name)
    local mission = filenamePart(name)
    return accountFolderPrefix(author) .. (mission ~= "" and mission or "mission")
end

local function validLibraryKey(key)
    return type(key) == "string" and #key <= 65 and key:match("^[%w_%-]+$") ~= nil
end

local function splitMissionFilename(filename)
    if type(filename) ~= "string" or filename:sub(-5):lower() ~= ".json" then return nil end
    local stem = filename:sub(1,-6)
    local versioned = stem:sub(1,10) == "mtasadyom_"
    local key = versioned and stem:sub(11) or stem
    if not validLibraryKey(key) then return nil end
    return key,versioned
end

local function findLibraryKey(index,key)
    local folded = key:lower()
    for existing in pairs(index) do
        if type(existing) == "string" and existing:lower() == folded then return existing end
    end
end

local function importedPath(info,key)
    if validLibraryKey(info.folder) then return Packages.root(info.folder) .. "mission.json" end
    local fileKey = splitMissionFilename(info.file)
    if fileKey and (fileKey:lower() == key:lower()
        or (info.managed and info.file:lower() == (accountMissionFolder(info.author,info.name) .. ".json"):lower())) then
        return "missions/" .. info.file
    end
end

local function libraryMissionPath(info,key)
    local imported = importedPath(info,key)
    if imported then return imported end
    local path = missionPath(key)
    if fileExists(path) or fileExists(path .. ".bak") then return path end
    return legacyMissionPath(key)
end

local function folderTaken(folder)
    for _,entry in ipairs(pathListDir("missions") or {}) do
        if entry:lower() == folder:lower() then
            local manifest = Packages.root(entry) .. "mission.json"
            return entry ~= folder or not pathIsDirectory("missions/" .. entry)
                or fileExists(manifest) or fileExists(manifest .. ".bak")
        end
    end
    return false
end

local function accountOf(p)
    local acc = getPlayerAccount(p)
    if not acc or isGuestAccount(acc) then return nil end
    return getAccountName(acc)
end

local function canManageLibrary(p)
    local author,admin = accountOf(p),aclGetGroup("Admin")
    return author and admin and isObjectInACLGroup("user." .. author,admin)
end

local function weaponAllowed(id)
    return (id >= 1 and id <= 18) or (id >= 22 and id <= 46)
end

-------------------------------------------------------------------------------
-- Validation: never trust the client. Rebuild the mission from whitelisted
-- fields with clamped values.
-------------------------------------------------------------------------------
local compatibleUpgrades = {}
local function readVehicleUpgrades(model,raw)
    if raw == nil or (type(raw) == "table" and next(raw) == nil) then return {} end
    if type(raw) ~= "table" then return nil end
    if not compatibleUpgrades[model] then
        local vehicle = createVehicle(model,0,0,-1000)
        if not vehicle then return nil end
        local _,slotByID = D.vehicleUpgradeCatalog(vehicle)
        destroyElement(vehicle)
        compatibleUpgrades[model] = slotByID
    end
    return D.readVehicleUpgrades(raw,compatibleUpgrades[model])
end

-- legacyLimits is only passed by the legacy player (server_legacy.lua), never from client data: DYOM 8.1 missions
-- may hold 50 pick-ups, and their kill / car objectives add actors and cars on top of the placed ones.
-- Converted DYOM missions can therefore point at actor 101-200 and vehicle 51-100 (D.legacyFields).
local function widened(list,legacyLimits)
    if not legacyLimits then return list end
    return D.legacyFields(list)
end

local function cleanMission(m,legacyLimits)
    if type(m) ~= "table" or type(m.start) ~= "table" then
        return nil, "Place a start position first."
    end
    local MAX_PEDS = legacyLimits and 200 or MAX_PEDS
    local MAX_VEHS = legacyLimits and 100 or MAX_VEHS
    local MAX_OBJS = MAX_OBJS
    local MAX_PICKUPS = legacyLimits and 50 or MAX_PICKUPS
    for key, limit in pairs({peds=MAX_PEDS,vehicles=MAX_VEHS,pickups=MAX_PICKUPS,objectives=MAX_OBJS}) do
        local list = m[key]
        if type(list) == "table" and #list > limit then return nil,"Too many " .. key .. "." end
    end
    local passed = D.read(D.endingText,m.passedText)
    local failed = D.read(D.endingText,m.failedText)
    if not passed or not failed then return nil,"Use up to 3 lines and 180 characters per mission ending." end
    local description = D.read(D.description,m.description)
    if description == nil then return nil,"Invalid mission description." end
    local c = {
        name = str(m.name, 32),
        reward = clamp(int(m.reward, 0, 1000000), 0, 1000000),
        description = description,
        passedText = passed, failedText = failed,
        weather = clamp(int(m.weather, 0, 22), 0, 22),
        snowMode = (m.snowMode=="enabled" or m.snowMode=="disabled") and m.snowMode or "default",
        hour = clamp(int(m.hour, 12, 23), 0, 23),
        timerMode = (m.timerMode == "countdown" or m.timerMode == "stopwatch") and m.timerMode or "off",
        timerSeconds = clamp(int(m.timerSeconds, 600, 86400), 5, 86400),
        showMissionTime = m.showMissionTime == true,
        riotMode = m.riotMode == true,
        combatMode = m.combatMode=="Classic" and "Classic" or "Enhanced",
        meleeLimit = clamp(int(m.meleeLimit,0,6),0,6),
        peds = {}, vehicles = {}, pickups = {}, objectives = {},
    }
    if keyOf(c.name) == "" then return nil, "Give the mission a name." end
    local music,musicError = D.musicUrl(m.music)
    if not music then return nil,musicError end
    c.music = music
    if DyomLinks then
        local links,linkError = DyomLinks.clean(m.links)
        if not links then return nil,linkError end
        c.links = links
    end
    c.musicVolume = clamp(int(m.musicVolume,60,100),0,100)
    c.musicMuteFrom = clamp(int(m.musicMuteFrom,0,100),0,100)
    c.musicMuteTo = clamp(int(m.musicMuteTo,0,100),0,100)
    if c.musicMuteTo > 0 and c.musicMuteTo <= c.musicMuteFrom then
        return nil,"The music must stay muted at least one objective: \"Resume at\" has to be higher than \"Mute from\"."
    end

    local s = m.start
    c.start = {
        x = num(s.x, 0), y = num(s.y, 0), z = num(s.z, 0),
        rot = num(s.rot, 0, 360), int = clamp(int(s.int, 0, 255), 0, 255),
    }
    local pl = type(m.player) == "table" and m.player or {}
    local skin = int(pl.skin ~= nil and pl.skin or s.skin, 0, 400)      -- s.* = older saves
    local pw = int(pl.weapon ~= nil and pl.weapon or s.weapon, 0, 46)
    c.player = {
        skin = validPed[skin] and skin or 0,
        weapon = weaponAllowed(pw) and pw or 0,
        ammo = clamp(int(pl.ammo, 100, 16383), 0, 16383),
        health = clamp(int(pl.health, 100, 200), 1, 200),
    }
    if pl.customWeapon then
        local id,base=D.weaponVariant(pl.customWeapon)
        if not id or base~=c.player.weapon then return nil,"Invalid player weapon variant." end
        c.player.customWeapon=id
    end
    if pl.customModel then
        c.player.customModel=D.assetName(pl.customModel)
        if not c.player.customModel then return nil,"Invalid mission skin." end
        c.player.skin=7
    end
    local ok, err = D.apply(D.player,pl,c.player)
    if not ok then return nil,err end
    ok, err = D.apply(D.equipment,pl,c.player)
    if not ok then return nil,err end
    c.player.coopPlayers = DyomCoopPlayers.clean(c.player.coopPlayers,function(id) return validPed[id] end)
    if not c.player.coopPlayers then return nil,"Invalid co-op starting points. Set them again." end
    c.player.actions, err = D.readActorActions(pl.actions,D.playerActionFields)
    if not c.player.actions then return nil,"Player sequence. "..err end
    local equipment = D.equipmentWeapons(c.player.weapons)
    if not equipment then return nil,"Invalid equipment. Use weapon ID,ammo separated by semicolons." end
    local usedSlots = {}
    if c.player.weapon > 0 then usedSlots[getSlotFromWeapon(c.player.weapon)] = true end
    for _,weapon in ipairs(equipment) do
        local slot=getSlotFromWeapon(weapon[1])
        if not slot or usedSlots[slot] then return nil,"Choose at most one weapon for each weapon slot." end
        usedSlots[slot]=true
        local variant=type(pl.equipmentVariants)=="table" and pl.equipmentVariants[tostring(weapon[1])]
        if variant then
            local id,base=D.weaponVariant(variant)
            if not id or base~=weapon[1] then return nil,"Invalid equipment weapon variant." end
            c.player.equipmentVariants=c.player.equipmentVariants or {}
            c.player.equipmentVariants[tostring(base)]=id
        end
    end
    c.player.equippedWeapon = D.initialEquipped({weapon=c.player.weapon,ammo=c.player.ammo,
        weapons=c.player.weapons,equippedWeapon=pl.equippedWeapon})
    c.player.minute = math.floor(c.player.minute)
    if legacyLimits and pl.clothes==nil then c.player.clothes="" end
    local clothes = D.clothing(c.player.clothes)
    if not clothes then
        return nil,"Invalid CJ outfit."
    end
    if not D.walks[c.player.walk] then return nil,"Walking style must be 0, 54–70 or 118–138." end

    for i, p in ipairs(type(m.peds) == "table" and m.peds or {}) do
        if i > MAX_PEDS then break end
        if type(p) ~= "table" then p = {} end
        local model = int(p.model, 0, 400)
        local w = int(p.weapon, 0, 46)
        local row = {x=num(p.x,0),y=num(p.y,0),z=num(p.z,0),rot=num(p.rot,0,360),
            interior=clamp(int(p.interior,c.start.int,255),0,255)}
        if p.group == "enemy" then p.group = "enemy1" end
        if p.group == "follow" then
            p.group = "friend"
            if not p.behaviour or p.behaviour == "Legacy" then p.behaviour = "ALLY_FOLLOW" end
        end
        local ok, err = D.apply(widened(D.peds,legacyLimits),p,row)
        if not ok then return nil,("Actor #%d. %s"):format(i,err) end
        if legacyLimits and p.clothes==nil then row.clothes="" end
        if not D.clothing(row.clothes) then return nil,("Actor #%d. Invalid CJ outfit."):format(i) end
        row.model = validPed[model] and model or 0
        if D.specialSkin[row.special or "None"] and validPed[D.specialSkin[row.special]] then row.model = D.specialSkin[row.special] end
        if p.customModel then
            row.customModel=D.assetName(p.customModel)
            if not row.customModel then return nil,"Invalid actor skin." end
            row.special,row.model="None",7
        end
        row.weapon = weaponAllowed(w) and w or 0
        if p.customWeapon then
            local id,base=D.weaponVariant(p.customWeapon)
            if not id or base~=row.weapon then return nil,"Invalid actor weapon variant." end
            row.customWeapon=id
        end
        if p.group == nil and p.hostile == true then row.group = "enemy1" end
        row.group = D.enemy(row.group) or row.group
        if row.dual and not D.dualStats[row.weapon] then return nil,"Akimbo needs weapon 22, 26, 28 or 32." end
        if (row.block == "") ~= (row.anim == "") then return nil,"Enter both actor animation fields." end
        row.actions,err = D.readActorActions(p.actions)
        if not row.actions then return nil,("Actor #%d. %s"):format(i,err) end
        c.peds[i] = row
    end

    for i, v in ipairs(type(m.vehicles) == "table" and m.vehicles or {}) do
        if i > MAX_VEHS then break end
        if type(v) ~= "table" then v = {} end
        local model = int(v.model, 400, 700)
        local row = {x=num(v.x,0),y=num(v.y,0),z=num(v.z,0),rot=num(v.rot,0,360),
            interior=clamp(int(v.interior,c.start.int,255),0,255)}
        local ok, err = D.apply(D.vehicles,v,row)
        if not ok then return nil,("Vehicle #%d. %s"):format(i,err) end
        row.model = getVehicleNameFromModel(model) and model or (v.model == nil and 411 or nil)
        if not row.model then return nil,("Vehicle #%d has an unknown model."):format(i) end
        ok,err = DyomTrunk.validate(row)
        if not ok then return nil,("Vehicle #%d. %s"):format(i,err) end
        if v.customModel then
            row.customModel=D.assetName(v.customModel)
            local base=row.customModel and tonumber(row.customModel:match("^(%d%d%d)_.+"))
            if not row.customModel or (base and base~=row.model) then return nil,"Invalid custom vehicle or base ID." end
            row.rims,row.upgrades=0,{}
        else
            row.upgrades = readVehicleUpgrades(row.model,v.upgrades)
        end
        if not row.upgrades then return nil,("Vehicle #%d has incompatible or duplicate upgrades."):format(i) end
        if v.plateText ~= nil and (type(v.plateText) ~= "string" or #v.plateText > 8
            or v.plateText:find("[^A-Za-z0-9 %-]")) then
            return nil,("Vehicle #%d has an invalid plate. Use up to 8 letters, digits, spaces or hyphens."):format(i)
        end
        row.plateText = v.plateText or ""
        row.openDoors = D.writeOpenVehiclePanels(D.readOpenVehiclePanels(row.openDoors))
        if type(v.actions)=="table" and v.actions[1] then
            row.actions,err = D.readVehicleActions(v.actions,row)
            if not row.actions then return nil,("Vehicle #%d sequence. %s"):format(i,err) end
        end
        c.vehicles[i] = row
    end

    for i, pk in ipairs(type(m.pickups) == "table" and m.pickups or {}) do
        if i > MAX_PICKUPS then break end
        if type(pk) ~= "table" then return nil,"Invalid pick-up." end
        local row = {x=num(pk.x,0),y=num(pk.y,0),z=num(pk.z,0),
            interior=clamp(int(pk.interior,c.start.int,255),0,255)}
        local ok, err = D.apply(D.pickups,pk,row)
        if not ok then return nil,("Pick-up #%d. %s"):format(i,err) end
        if row.kind == "weapon" and not weaponAllowed(row.weapon) then return nil,"Invalid pick-up weapon." end
        if row.kind=="weapon" and pk.customWeapon then
            local id,base=D.weaponVariant(pk.customWeapon)
            if not id or base~=row.weapon then return nil,"Invalid pick-up weapon variant." end
            row.customWeapon=id
        end
        c.pickups[i] = row
    end

    for i, o in ipairs(type(m.objectives) == "table" and m.objectives or {}) do
        if i > MAX_OBJS then break end
        if type(o) ~= "table" or type(o.type) ~= "string" or not D.names[o.type] then
            return nil,("Unknown objective #%d."):format(i)
        end
        if o.type == "cutscene" and o.cx == nil and o.cy == nil and o.cz == nil
            and o.x ~= nil and o.y ~= nil and o.z ~= nil and o.lx ~= nil and o.ly ~= nil and o.lz ~= nil then
            local legacy = {}
            for key,value in pairs(o) do legacy[key] = value end
            legacy.cx,legacy.cy,legacy.cz = o.x,o.y,o.z
            legacy.cameraInterior = o.cameraInterior or o.interior
            o = legacy
        end
        local row = {type=o.type}
        local ok, err = D.apply(widened(D.objective(o.type),legacyLimits),o,row)
        if not ok then return nil,("Objective #%d. %s"):format(i,err) end
        row.timeLimit = row.timeLimit or 0
        -- before "Show on minimap", an invisible marker was left off the minimap too
        if row.blip and o.blip == nil and o.marker == "invisible" then row.blip = false end
        if row.type == "teleport" and o.customModel then
            row.customModel = D.assetName(o.customModel)
            if not row.customModel then return nil,("Objective #%d. Invalid player skin."):format(i) end
            row.skin = 7
        end
        if row.type == "teleport" then
            row.coopPlayers = DyomCoopPlayers.clean(row.coopPlayers,function(id) return validPed[id] end)
            if not row.coopPlayers then return nil,("Objective #%d. Invalid co-op players. Set them again."):format(i) end
            if row.coopPlayers == "" then row.coopPlayers = nil end
        elseif row.type == "picture" then
            local image,imageError = D.pictureUrl(row.image)
            if not image then return nil,("Objective #%d. %s"):format(i,imageError) end
            row.image = image
        end
        if row.subtitleKey == "" then row.subtitleKey = nil end
        if row.subtitleKey and not D.subtitleKey(row.subtitleKey) then
            return nil,("Objective #%d has an invalid translation key."):format(i)
        end
        local sound,soundError = D.musicUrl(row.sound)
        if not sound then return nil,("Objective #%d. %s"):format(i,soundError) end
        row.sound = sound ~= "" and sound or nil
        if not row.sound then row.soundVolume,row.soundLoop = nil,nil end
        if row.song then
            local song,songError = D.musicUrl(row.song)
            if not song then return nil,("Objective #%d. %s"):format(i,songError) end
            row.song = song
        end
        if row.interior == -1 then row.interior = c.start.int end
        if o.type == "collect" and row.weapon > 0 and not weaponAllowed(row.weapon) then
            return nil,("Objective #%d has an invalid weapon."):format(i)
        end
        c.objectives[i] = row
    end
    if #c.objectives == 0 then return nil, "Add at least one objective." end
    -- a converted DYOM mission may hold more objects (modules/objects.lua); only the legacy player passes legacyLimits
    if legacyLimits then c.legacy = true end
    local valid, reason = D.checkMission(c)
    if not valid then return nil, reason end
    return c
end

DyomCore = {clean=cleanMission}

local function decodeMissionFile(path)
    local data,reason = readFile(path,MAX_MISSION_FILE)
    if not data or data == "" then return nil,reason or "The mission file could not be read." end
    local raw = fromJSON((data:gsub("^\239\187\191","")))
    if type(raw) ~= "table" then return nil,"Invalid mission JSON." end
    local mission,err = cleanMission(raw)
    return mission,err,raw
end

local reportedImports = {}
local function syncLibrary(seed)
    local index,blocked = seed,false
    if not seed then index,blocked = loadIndex() end
    if blocked then return index,0,0,"Library damaged. Ask the server administrator to restore it." end
    local files = pathListDir("missions")
    if type(files) ~= "table" then
        return index,0,0,"For automatic imports, use the unpacked resource with a missions directory."
    end
    local count,skipped,changed = 0,0,seed ~= nil
    local keys, indexedFiles, indexedFolders = {}, {}, {}
    local removed = {}
    for key,info in pairs(index) do
        if type(key) == "string" and type(info) == "table" then
            local path = importedPath(info,key)
            local present = not path or fileExists(path) or fileExists(path .. ".bak")
            if info.managed and validLibraryKey(info.folder) then
                if not present and not info.missing then
                    info.missing,changed = true,true
                    removed[key]=info
                elseif present and info.missing then
                    local mission,reason,raw = decodeMissionFile(path)
                    if mission then
                        local author = str(raw.author,40)
                        if info.author ~= author then
                            removed[key]=info
                            index[key] = DyomLibrary.imported(mission,author,nil,info.folder)
                        else
                            info.name,info.objectives,info.missing = mission.name,#mission.objectives,nil
                        end
                        count,changed = count+1,true
                        reportedImports[path] = nil
                    else
                        skipped = skipped+1
                        if reportedImports[path] ~= reason then
                            outputServerLog(("[DYOM] Skipped mission '%s'. %s"):format(path,reason))
                            reportedImports[path] = reason
                        end
                    end
                end
            elseif not present then
                removed[key]=info
                index[key] = nil
                changed = true
            end
            if index[key] then
                keys[key:lower()] = key
                if path and info.folder then indexedFolders[info.folder:lower()] = info.folder
                elseif path then indexedFiles[info.file:lower()] = true end
            end
        end
    end
    table.sort(files)
    local candidates = {}
    for _,filename in ipairs(files) do
        local key,versioned = splitMissionFilename(filename)
        local manifest = Packages.root(filename) .. "mission.json"
        local folded = filename:lower()
        if validLibraryKey(filename) and indexedFolders[folded] ~= filename
            and pathIsDirectory("missions/" .. filename) and pathIsFile(manifest) then
            local existing = keys[folded] and index[keys[folded]]
            local previous = indexedFolders[folded] or candidates[folded] and candidates[folded].folder
            local reason = previous and "mission folder differs only in case"
                or existing and not existing.hiddenLegacy and "mission ID already exists"
            if reason then
                if reportedImports[manifest] ~= reason then outputServerLog("[DYOM] " .. manifest .. ": " .. reason) end
                reportedImports[manifest] = reason
                skipped = skipped+1
            else
                candidates[folded] = {key=filename,folder=filename,path=manifest,versioned=true}
            end
        elseif key and not indexedFiles[filename:lower()] and pathIsFile("missions/" .. filename) then
            local folded = key:lower()
            local candidate = candidates[folded]
            if not candidate or (versioned and not candidate.versioned) then
                candidates[folded] = {key=key,file=filename,path="missions/" .. filename,versioned=versioned}
            end
        end
    end
    for folded,candidate in pairs(candidates) do
        local key = keys[folded] or candidate.key
        local entry = index[key]
        if not entry or (entry.hiddenLegacy and candidate.versioned) then
            local mission,reason,raw = decodeMissionFile(candidate.path)
            if mission then
                local author = str(raw.author,40)
                index[key] = DyomLibrary.imported(mission,author,candidate.file,candidate.folder)
                count,changed = count+1,true
                reportedImports[candidate.path] = nil
            else
                skipped = skipped+1
                if reportedImports[candidate.path] ~= reason then
                    outputServerLog(("[DYOM] Skipped mission '%s'. %s"):format(candidate.path,reason))
                    reportedImports[candidate.path] = reason
                end
            end
        end
    end
    if changed and not saveIndex(index) then
        return loadIndex(),0,skipped,"Could not update the mission library."
    end
    for key,info in pairs(removed) do DyomCore.withdrawMission(key,info) end
    return index,count,skipped
end

local lastLibraryScan
local function refreshLibrary()
    local now = getTickCount()
    if lastLibraryScan and now-lastLibraryScan < 750 then
        local index,blocked=loadIndex()
        return index,0,0,blocked and "Library damaged. Ask the server administrator to restore it." or nil
    end
    lastLibraryScan = now
    return syncLibrary()
end

addEventHandler("onResourceStart",resourceRoot,function()
    local _,_,_,reason = refreshLibrary()
    if reason then outputServerLog("[DYOM] " .. reason) end
end)
setTimer(refreshLibrary,10000,0)
DyomGame.command("dyomrebuild",function(player)
    if isElement(player) and getElementType(player)~="console" then return end
    local _,count,skipped,err=DyomLibrary.rebuild(readFile,syncLibrary)
    outputServerLog(err or ("[DYOM] Imported %d missions, skipped %d."):format(count,skipped))
end)

-------------------------------------------------------------------------------
-- Mission runtime
-------------------------------------------------------------------------------
local startMission, stopMission, advance, beginObjective, failMission, finishMission

-- Actor animations. setPedAnimation stores the clip on the actor for players who see it later ("dyom:anim",
-- server_ped_sync.lua; client/anim_sync.lua plays it for them).
local function actorAnimation(ped,block,name,duration,loop,update,interrupt,freeze)
    if not block then return setPedAnimation(ped) end
    return setPedAnimation(ped,block,name,duration,loop,update,interrupt,freeze)
end

-- An actor's group can change during the run (the "Change group" sequence step). The mission data keeps the
-- group it starts with (a retry or a new run starts from that); s.groupNow holds the change.
local function actorGroup(s,id)
    local row = s.m.peds[id]
    return s.groupNow and s.groupNow[id] or (row and row.group)
end

local function setActorGroup(s,actor,group)
    for id,ped in pairs(s.peds) do
        if ped == actor then
            local row = s.m.peds[id]
            s.groupNow[id] = (row and row.group ~= group) and group or nil
            break
        end
    end
    DyomData.set(actor,"dyom:group",group)
    -- an enemy now: it notices players nearby (and drops the rest of its sequence) like any enemy
    s.alerted[actor] = nil
end

local function clearActorStep(actor,state)
    if not state.current then return end
    if state.current.kind=="animation" then actorAnimation(actor) end
    DyomData.remove(actor,"dyom:actionStep")
    state.current,state.points,state.point,state.deadline,state.watch = nil,nil,nil,nil,nil
end

local function stopActorActions(mission,actor)
    local state = mission.actorActions[actor]
    if not state then return end
    if isElement(actor) then clearActorStep(actor,state) end
    mission.actorActions[actor] = nil
end

-- The whole route goes to the actor's game at once, with how many points the server has seen it pass. It used to
-- get one point at a time: the actor stopped at each point until the server (which sees the actor's position only
-- a few times a second) noticed and sent the next one. Now it walks through the points without stopping; the
-- count only matters when another game takes the actor over (it carries on from there).
local function publishActorPoint(actor,state)
    local loop = state.current.loop and #state.points>1 and true or false
    local tights,interior = {},getElementInterior(actor)
    for i=1,#state.points do tights[i] = D.tightActorPoint(state.points,i,loop,interior) end
    DyomData.set(actor,"dyom:actionStep",{kind="move",path=state.points,passed=state.passed or 0,loop=loop,
        speed=state.current.speed,continues=loop,tights=tights,id=state.stepId})
    state.sentPoint = state.points[state.point]
end

local function updateActorActions(mission,actor,state,now)
    if not isElement(actor) or isPedDead(actor) then return stopActorActions(mission,actor) end
    if DyomPedSync.isExiting(actor) then return end
    -- "Start at objective": the sequence (or the actor's animation) waits for that objective
    if state.startAt then
        if (mission.idx or 0) < state.startAt then return end
        state.startAt = nil
        if state.idle then
            actorAnimation(actor,state.idle[1],state.idle[2],-1,true,false,false,true)
            return stopActorActions(mission,actor)
        end
    end
    -- Timed steps that can run while seated.
    local current = state.current
    if current and current.kind == "group" then
        if now < (state.deadline or 0) then return end
        setActorGroup(mission,actor,current.group)
        state.current,state.deadline = nil,nil
    end
    if isElementFrozen(actor) then return end
    if current and current.kind == "exitVehicle" then
        local car = getPedOccupiedVehicle(actor)
        if car then
            if now < state.deadline then return end
            -- Put each occupant beside their own door, even on simultaneous exits.
            local seat = getPedOccupiedVehicleSeat(actor) or 0
            local m = getElementMatrix(car)
            setPedDoingGangDriveby(actor,false)
            if not removePedFromVehicle(actor) then return end
            if m then
                local side = seat%2 == 0 and -1.6 or 1.6
                local row = 0.6 - math.floor(seat/2)*1.3
                setElementPosition(actor,m[4][1]+side*m[1][1]+row*m[2][1],
                    m[4][2]+side*m[1][2]+row*m[2][2],m[4][3]+0.5)
                setElementRotation(actor,0,0,DyomDoors.heading(m),"default",true)
            end
            DyomPedSync.animateExit(actor,car,seat)
            if DyomPedSync.isExiting(actor) then return end
        end
        state.current,state.deadline = nil,nil
    end
    if isPedInVehicle(actor) then
        local nextStep = state.steps[state.index+1]
        if state.current or not nextStep or (nextStep.kind ~= "exitVehicle" and nextStep.kind ~= "group") then return end
    end
    if state.deadline and now>=state.deadline then clearActorStep(actor,state) end
    if state.points then
        local x,y,z = getElementPosition(actor)
        local point = state.points[state.point]
        state.watch = state.watch or {}
        local interior = getElementInterior(actor)
        while point and (D.actorPointReached(x,y,z,point,state.current.speed,
            D.tightActorPoint(state.points,state.point,state.current.loop,interior))
            or D.waypointStuck(state.watch,point,getDistanceBetweenPoints2D(x,y,point[1],point[2]),now,8000)) do
            state.point = state.point+1
            state.passed = (state.passed or 0)+1
            point = state.points[state.point]
        end
        if not point and state.current.loop and #state.points>1 then
            state.point = 1
            point = state.points[1]
        end
        if not point then
            clearActorStep(actor,state)
        elseif point~=state.sentPoint then
            publishActorPoint(actor,state)
        end
    end
    if state.current then return end
    -- "Start at objective" of the next step: it waits (the actor stays as the step before left it)
    local upcoming = state.steps[state.index+1]
    if upcoming and (tonumber(upcoming.objective) or 0) > (mission.idx or 0) then return end
    -- An animation or a jump after a walk waits until the actor has really stopped (at most 0.8 s): the server
    -- sees the actor's position a little late, and an animation started while it still ran played on top of the
    -- walk (partial clips such as talking or smoking even let it walk on) or was cut by it.
    if upcoming and (upcoming.kind == "animation" or upcoming.kind == "jump") and state.walked then
        local vx,vy = getElementVelocity(actor)
        if (vx*vx+vy*vy)*2500 > 0.36 and now < (state.settleBy or now+800) then
            state.settleBy = state.settleBy or now+800
            return
        end
        setElementVelocity(actor,0,0,0)
    end
    state.settleBy,state.walked = nil,nil
    state.index = state.index+1
    local step = state.steps[state.index]
    if not step then return stopActorActions(mission,actor) end
    state.current,state.sentPoint = step,nil
    if step.kind=="group" or step.kind=="exitVehicle" then
        state.deadline = now+math.floor((step.seconds or 0)*1000+0.5)
        return updateActorActions(mission,actor,state,now)
    elseif step.kind=="jump" then
        -- the syncing client presses the jump control once (client/actors.lua); the step ends after the landing
        actorAnimation(actor)
        DyomData.set(actor,"dyom:actionStep",{kind="jump",forward=step.forward and true or false,id=now})
        state.deadline = now+1600
    elseif step.kind=="animation" then
        local duration = math.floor(step.seconds*1000+0.5)
        if actorAnimation(actor,step.block,step.anim,duration,step.loop,false,false,false) then
            -- the clip goes with the step: the actor's game checks it really plays (client/actors.lua)
            DyomData.set(actor,"dyom:actionStep",{kind="animation",block=step.block,anim=step.anim,
                loop=step.loop and true or false,ms=duration,id=now})
            state.deadline = now+duration
        else
            msg(mission.player,("Could not play animation %s / %s. Skipping action %d."):format(step.block,step.anim,state.index))
            clearActorStep(actor,state)
        end
    else
        state.points,state.point,state.passed = D.waypoints(step.path),1,0
        state.walked = true
        mission.walkSerial = (mission.walkSerial or 0)+1
        state.stepId = now*1000+mission.walkSerial%1000   -- a new walk (a retry starts new ones too)
        if step.timeout>0 then state.deadline = now+step.timeout*1000 end
        publishActorPoint(actor,state)
    end
end

local function alertActor(mission,actor)
    -- A sight report during a drive-by must not cancel a scheduled exit.
    local state = mission.actorActions[actor]
    local step = state and (state.current or state.steps[state.index+1])
    if DyomPedSync.isExiting(actor) or (step and step.kind == "exitVehicle" and isPedInVehicle(actor)) then return end
    if mission.alerted[actor] then return end
    mission.alerted[actor] = true
    -- What the author scheduled for an objective still to come (a step with "Start at objective", or a whole
    -- sequence that starts later) is kept, with the steps after it: the enemy fights now and does those when
    -- their objective begins. Only the walk / animation it was doing (and the unscheduled steps up to the next
    -- scheduled one) are dropped. It used to drop the whole sequence, so scheduled steps played or not
    -- depending on whether a player had come near.
    local keepFrom
    if state then
        if state.startAt and state.startAt > (mission.idx or 0) then
            keepFrom = state.index+1
        else
            for i = state.index+1,#state.steps do
                if (tonumber(state.steps[i].objective) or 0) > (mission.idx or 0) then keepFrom = i; break end
            end
        end
    end
    if keepFrom and state.steps[keepFrom] then
        clearActorStep(actor,state)
        state.index,state.idle,state.walked,state.settleBy = keepFrom-1,nil,nil,nil
    else
        stopActorActions(mission,actor)
    end
    actorAnimation(actor)
end
DyomCore.alertActor = alertActor

setTimer(function()
    for _, mission in pairs(running) do
        if not mission.failed and not mission.done then
            local now = getTickCount()
            for actor,state in pairs(mission.actorActions) do updateActorActions(mission,actor,state,now) end
            for id, actor in pairs(mission.peds) do
                local data = mission.m.peds[id]
                -- enemies drop idle animations and action sequences the moment someone enters their sight radius
                if data and D.enemy(actorGroup(mission,id)) and isElement(actor) and not isPedDead(actor) and not isPedInVehicle(actor)
                    and not mission.alerted[actor] and mission.animationActor ~= actor
                    and data.sightMode ~= "cone" and (mission.actorActions[actor] or data.block ~= "") then
                    local radius = tonumber(data.attackRadius) or D.attackRadius.default
                    -- route / animation first: only a player close by makes it stop (or a shot, see dyom:actorNoticed)
                    if data.routeFirst then radius = math.min(radius,D.routeBreakRadius) end
                    local x,y,z = getElementPosition(actor)
                    local function seen(player)
                        if not isElement(player) or isPedDead(player) or getElementDimension(player)~=getElementDimension(actor)
                            or getElementInterior(player)~=getElementInterior(actor) then return false end
                        local px,py,pz = getElementPosition(player)
                        if getDistanceBetweenPoints3D(x,y,z,px,py,pz) > radius then return false end
                        return true
                    end
                    local noticed = seen(mission.player)
                    for _,member in ipairs(mission.members or {}) do noticed = noticed or seen(member) end
                    if noticed then
                        alertActor(mission,actor)
                    end
                end
                -- (not an actor glued to a vehicle: it goes where the vehicle goes, and putting it back by its
                -- editor position made it jump between there and the vehicle several times a second)
                -- A supportive ally may be covering the player far from its
                -- post. The host walks it back when combat ends.
                local support = data.behaviour == "ALLY_HOLD" and data.combatStyle == "supportive"
                    and mission.m.combatMode ~= "Classic"
                if (data.behaviour == "GUARD" or (data.behaviour == "ALLY_HOLD" and not support))
                    and isElement(actor) and not isPedDead(actor) and not isPedInVehicle(actor)
                    and not isElementAttached(actor) and not mission.actorActions[actor] then
                    local x,y,z = getElementPosition(actor)
                    local dx,dy = x-data.x,y-data.y
                    local distance = math.sqrt(dx*dx+dy*dy)
                    -- only a real break-out (pushed far, or a lost sync) is put back: the actor's own AI
                    -- keeps it inside the radius, and a teleport at the edge looked like a snap back
                    if distance > D.holdRadius+6 then
                        local scale = (D.holdRadius-0.5)/distance
                        setElementPosition(actor,data.x+dx*scale,data.y+dy*scale,z)
                        setElementVelocity(actor,0,0,0)
                    end
                end
            end
        end
    end
end,150,0)

local function nextDim()
    local used = {}
    for _, s in pairs(running) do used[s.dim] = true end
    for _, player in ipairs(getElementsByType("player")) do used[getElementDimension(player)] = true end
    local d = DyomGame.reserve(used)
    while used[d] do d = d + 1 end
    return d
end

local function after(s, ms, fn, list)
    -- durations come in fractions of a second (2.35 s): whole milliseconds for the timer
    local t = setTimer(function()
        if running[s.player] == s then fn() end
    end, math.max(50, math.floor(ms+0.5)), 1)
    list = list or s.timers
    list[#list + 1] = t
end

-- Releases the player from a vehicle they were glued to (objective "Glue player to vehicle").
local function releaseGlue(s)
    local glue = s.glue
    if not glue then return end
    s.glue = nil
    local p = glue.player
    if not isElement(p) then return end
    detachElements(p)
    if glue.locked then toggleAllControls(p,true,true,false) end
    if glue.animated then setPedAnimation(p) end
    if glue.gunner then
        triggerClientEvent(p,"dyom:gunnerEnd",resourceRoot)
        setElementAlpha(p,glue.alpha or 255)
    end
    if isElement(glue.anchor) then destroyElement(glue.anchor) end
end

local function clearCur(s)
    s.cutsceneLoaded=nil
    s.seatDeadline,s.shotSeat,s.shotEnding=nil,nil,nil
    s.pickupPointers, s.markDrop, s.objectiveInteract = {}, nil, nil
    if isElement(s.animationActor) then
        actorAnimation(s.animationActor)
        DyomData.remove(s.animationActor,"dyom:scriptedAnim")
    end
    s.animationActor = nil
    if isElement(s.routeActor) then DyomData.remove(s.routeActor,"dyom:route") end
    s.routeActor = nil
    if isElement(s.boardActor) then DyomData.remove(s.boardActor,"dyom:board") end
    s.boardActor = nil
    for _, el in ipairs(s.cur) do if isElement(el) then destroyElement(el) end end
    for _, t in ipairs(s.objTimers) do if isTimer(t) then killTimer(t) end end
    s.cur, s.objTimers = {}, {}
end

local function track(s, list, el, interior)
    if not isElement(el) then return nil end
    if s.members and #s.members > 0 then
        local kind = getElementType(el)
        if kind == "marker" or kind == "blip" then shareMarker(s,el,true) end
    end
    list[#list+1] = el
    setElementDimension(el,s.dim)
    setElementInterior(el,interior)
    -- legacy missions: DYOM files do not agree on heights, so the players' games put actors, pick-ups and
    -- checkpoints that came out under the ground or floating onto the ground (client/ground_fix.lua)
    if s.legacy then
        local kind = getElementType(el)
        local snap = kind == "ped" and "ped" or kind == "pickup" and "pickup"
            or (kind == "marker" and (getMarkerType(el) == "cylinder" or getMarkerType(el) == "checkpoint") and "marker") or nil
        if snap then DyomData.set(el,"dyom:snap",snap) end
    end
    return el
end

local function arrow(s, list, el, offset, r, g, b, size)
    if not isElement(el) then return nil end
    local x,y,z = getElementPosition(el)
    local marker = track(s,list,createMarker(x,y,z+offset,"arrow",size or 1,r,g,b,210,s.player),getElementInterior(el))
    if marker and getElementType(el) ~= "colshape" then
        attachElements(marker,el,0,0,offset)
        DyomData.set(marker,"dyom:arrowOffset",offset)
    end
    return marker
end

local function eachParticipant(s,fn)
    fn(s.player)
    for _,guest in ipairs(s.members or {}) do fn(guest) end
end

-- Scripted placement can finish without a separate onVehicleEnter event.
-- A pending manual entry alone must never qualify as a confirmed seat.
function DyomCore.warpPlayer(s,player,car,seat)
    if not warpPedIntoVehicle(player,car,seat) or getPedOccupiedVehicle(player) ~= car
        or getPedOccupiedVehicleSeat(player) ~= seat or getVehicleOccupant(car,seat) ~= player then
        return false
    end
    s.enteredVehicles[player] = car
    if seat == 0 then DyomCore.releaseAircraft(car) end   -- a warp has no onVehicleStartEnter
    return true
end

-- "Place player in vehicle" in co-op: the host takes the chosen seat, every
-- guest a free PASSENGER seat, the one closest to the host's. A guest is never put in the driver's
-- seat (only the host's own choice can do that); guests left without a seat stand next to the vehicle.
local function seatGuests(s, car, hostSeat, onlyOnFoot)
    if not s.members or #s.members == 0 or not isElement(car) then return end
    local seats = {}
    for seat=1,(getVehicleMaxPassengers(car) or 0) do
        if seat ~= hostSeat and not getVehicleOccupant(car,seat) then
            seats[#seats+1] = seat
        end
    end
    table.sort(seats,function(a,b)
        local da,db = math.abs(a-hostSeat),math.abs(b-hostSeat)
        if da ~= db then return da < db end
        return a < b
    end)
    local x,y,z = getElementPosition(car)
    for i,guest in ipairs(s.members) do
        if activeMember(s,guest) and getPedOccupiedVehicle(guest) ~= car and not (onlyOnFoot and isPedInVehicle(guest)) then
            if isPedInVehicle(guest) then removePedFromVehicle(guest) end
            setElementInterior(guest,getElementInterior(car))
            local seat = table.remove(seats,1)
            if not seat or not DyomCore.warpPlayer(s,guest,car,seat) then
                setElementPosition(guest,x+2+i,y,z+0.5)
            end
        end
    end
end

-- Players who can currently act in the mission (alive, not downed, in the mission dimension).
local function activePlayers(s)
    local list = {}
    eachParticipant(s,function(player)
        if activeMember(s,player) then list[#list+1] = player end
    end)
    return list
end

-- One of the active players, chosen at random (the host when playing alone).
local function randomPlayer(s)
    local list = activePlayers(s)
    if #list == 0 then return s.player end
    return list[math.random(#list)]
end

-- The active player closest to an element, and the distance.
local function nearestPlayer(s, element)
    if not isElement(element) then return s.player,math.huge end
    local x,y,z = getElementPosition(element)
    local best,range = nil,math.huge
    for _,player in ipairs(activePlayers(s)) do
        if getElementInterior(player) == getElementInterior(element) then
            local px,py,pz = getElementPosition(player)
            local d = getDistanceBetweenPoints3D(x,y,z,px,py,pz)
            if d < range then best,range = player,d end
        end
    end
    return best or s.player,range
end

local pickupModels = {bribe=1247,jetpack=370}

-- Weapon pick-ups are taken with TAB (client/weapon_pickup.lua), not by walking over them: running over a gun
-- in a fight used to switch the player's weapon. Walking onto one shows the hint; TAB sends dyom:takeWeapon.
local weaponOffers = {}   -- [pickup or col shape] = {s=mission, weapon=id, take=function(player)}
local function offerWeapon(s,element,weapon,take)
    weaponOffers[element] = {s=s,weapon=weapon,take=take}
end
local function hintWeapon(player,element)
    local offer = weaponOffers[element]
    if offer and isElement(player) and getElementType(player) == "player" then
        triggerClientEvent(player,"dyom:weaponNear",resourceRoot,element,offer.weapon)
    end
end
addEvent("dyom:takeWeapon",true)
DyomGame.on("dyom:takeWeapon",resourceRoot,function(element)
    if source ~= resourceRoot or not client or not isElement(element) then return end
    local offer = weaponOffers[element]
    if not offer or busy(client) ~= offer.s or isPedDead(client) or isPedInVehicle(client) then return end
    if getElementDimension(client) ~= getElementDimension(element) then return end
    local x,y,z = getElementPosition(client)
    local ex,ey,ez = getElementPosition(element)
    if getDistanceBetweenPoints3D(x,y,z,ex,ey,ez) > 2.5 then return end
    offer.take(client)
end)
addEventHandler("onElementDestroy",root,function() weaponOffers[source] = nil end)
local function pickupEffect(s,player,dataKind)
    if dataKind == "jetpack" then
        return isPedWearingJetpack(player) or setPedWearingJetpack(player,true)
    elseif dataKind == "bribe" and DyomWanted and DyomWanted.bribe then
        DyomWanted.bribe(s.player)
    end
end

local function personalPickup(s,list,data,onCollect)
    local shape = track(s,list,createColSphere(data.x,data.y,data.z,1.35),data.interior)
    if not shape then return nil end
    local kind = ({health=0,armour=1,weapon=2,object=3,bribe=3,jetpack=3})[data.kind]
    local amount = kind == 3 and (pickupModels[data.kind] or data.model) or (kind == 2 and data.weapon or data.amount)
    -- A returning guest has a new element but keeps the same mission slot.
    local claimed = data.claimed or {}
    local function slot(player) return s.playerNumbers and s.playerNumbers[player] or player end
    local function visuals(player,visible)
        triggerClientEvent(player,"dyom:personalPickup",resourceRoot,shape,visible,kind,amount,data.rot,data.scale,data.customWeapon)
        local mark = s.marks.pickups[data.index]
        if isElement(mark) then setElementVisibleTo(mark,player,visible) end
        if not visible then
            for _,pointer in ipairs(s.pickupPointers[shape] or {}) do
                if isElement(pointer) then setElementVisibleTo(pointer,player,false) end
            end
        end
    end
    local function collect(player)
        local number = slot(player)
        if claimed[number] or not activeMember(s,player) or s.failed or s.done
            or isPedInVehicle(player)
            or getElementInterior(player) ~= data.interior then return end
        if kind == 2 then
            if not giveWeapon(player,amount,data.ammo,true) then return end
            DyomTrunk.replaceVariant(player,getSlotFromWeapon(amount),data.customWeapon)
        elseif kind == 1 then setPedArmor(player,math.min(100,getPedArmor(player)+amount))
        elseif kind == 0 then
            local maxHealth = D.healthLimit(player)
            setElementHealth(player,math.max(getElementHealth(player),math.min(maxHealth,getElementHealth(player)+amount)))
        end
        -- Keep the item available if the game refused to equip it.
        if pickupEffect(s,player,data.kind) == false then return end
        if onCollect and onCollect(player) == false then return end
        claimed[number] = true
        visuals(player,false)
        if data.respawn and data.respawn > 0 then
            after(s,data.respawn*1000,function()
                if not isElement(shape) or s.failed or s.done then return end
                claimed[number] = nil
                eachParticipant(s,function(current)
                    if slot(current) ~= number or busy(current) ~= s then return end
                    visuals(current,true)
                    if isElementWithinColShape(current,shape) then
                        if kind == 2 then hintWeapon(current,shape) else collect(current) end
                    end
                end)
            end,list == s.cur and s.objTimers or nil)
        end
    end
    if kind == 2 then offerWeapon(s,shape,amount,collect) end
    addEventHandler("onColShapeHit",shape,function(player,matching)
        if not matching or getElementType(player) ~= "player" then return end
        if kind == 2 then
            if not claimed[slot(player)] then hintWeapon(player,shape) end
        else collect(player) end
    end)
    local function sync(player)
        if not isElement(shape) then return end
        local seen = data.index and s.collected[data.index]
        local number = slot(player)
        if data.respawn == 0 and (seen == true or seen and seen[player]) then claimed[number] = true end
        visuals(player,not claimed[number])
    end
    eachParticipant(s,sync)
    s.joinHooks = s.joinHooks or {}
    s.joinHooks[#s.joinHooks+1] = sync
    after(s,100,function()
        if not isElement(shape) then return end
        eachParticipant(s,function(player)
            if isElementWithinColShape(player,shape) then
                if kind == 2 then hintWeapon(player,shape) else collect(player) end
            end
        end)
    end,list == s.cur and s.objTimers or nil)
    return shape
end

local function startPickup(s, data, index)
    -- Jetpacks, scaled pickups and custom weapons use a separate visual and collection zone even in solo.
    if s.personalPickups or data.kind == "jetpack" or data.customWeapon or (data.scale or 1) ~= 1 then
        local row = {scale=data.scale,x=data.x,y=data.y,z=data.z,interior=data.interior,kind=data.kind,model=data.model,
            weapon=data.weapon,customWeapon=data.customWeapon,amount=data.amount,ammo=data.ammo,rot=data.rot,respawn=data.respawn,index=index}
        return personalPickup(s,s.all,row,function(player)
            if not s.personalPickups then
                s.collected[index] = true
                return
            end
            s.collected[index] = s.collected[index] or {}
            s.collected[index][player] = true
        end)
    end
    local kind = ({object=3,weapon=2,health=0,armour=1,bribe=3,jetpack=3})[data.kind]
    local amount = kind == 3 and (pickupModels[data.kind] or data.model) or (kind == 2 and data.weapon or data.amount)
    local pk = track(s,s.all,createPickup(data.x,data.y,data.z,kind,amount,
        data.respawn > 0 and data.respawn * 1000 or 3600000,data.ammo),data.interior)
    if not pk then return nil end
    setElementRotation(pk,0,0,data.rot or 0)
    local shape = getElementColShape(pk)
    if shape then
        setElementInterior(shape,data.interior)
        setElementDimension(shape,s.dim)
    end
    local function allowed(player)
        return activeMember(s,player) and not (data.respawn == 0 and s.collected[index]) and not s.failed and not s.done
            and getElementInterior(player) == data.interior and not isPedInVehicle(player)
    end
    local taken
    if kind == 2 then
        offerWeapon(s,pk,data.weapon,function(player)
            if allowed(player) and usePickup(pk,player) ~= false then
                DyomTrunk.replaceVariant(player,getSlotFromWeapon(data.weapon))
                taken(player)
            end
        end)
    end
    addEventHandler("onPickupHit",pk,function(player)
        if not allowed(player) then
            cancelEvent()
            return
        end
        if kind == 2 then
            cancelEvent()
            hintWeapon(player,pk)
            return
        end
        taken(player)
    end)
    taken = function(player)
        s.collected[index] = true
        pickupEffect(s,player,data.kind)
        for _,pointer in ipairs(s.pickupPointers[pk] or {}) do
            if isElement(pointer) then destroyElement(pointer) end
        end
        s.pickupPointers[pk] = nil
        local mark = s.marks.pickups[index]
        if isElement(mark) then
                setElementVisibleTo(mark,player,false)
                shareMarker(s,mark,false)
            end
        if data.respawn == 0 then
            after(s,100,function() if isElement(pk) then destroyElement(pk) end end)
        end
    end
    if data.respawn > 0 then
        addEventHandler("onPickupSpawn",pk,function()
            local mark = s.marks.pickups[index]
            if isElement(mark) then
                setElementVisibleTo(mark,s.player,true)
                shareMarker(s,mark,true)
            end
        end)
    end
    return pk
end

local function setStartHealth(ped, amount)
    setPedStat(ped,24,math.floor(569 + math.max(0,amount - 100)*4.31))
    setElementHealth(ped,amount)
end

local function dropActorWeapon(s,ped,row)
    if running[s.player] ~= s or s.failed or s.done then return end
    local weapon = getPedWeapon(ped)
    if not weaponAllowed(weapon or 0) and row.ammo > 0 then weapon = row.weapon end
    if not weaponAllowed(weapon or 0) then return end
    local x,y,z = getElementPosition(ped)
    local interior = getElementInterior(ped)
    local ammo = math.max(1,getPedTotalAmmo(ped,getSlotFromWeapon(weapon)) or 0)
    local variant=not row.randomWeapon and weapon==row.weapon and row.customWeapon or nil
    if s.personalPickups or variant then
        personalPickup(s,s.all,{x=x,y=y,z=z,interior=interior,kind="weapon",weapon=weapon,customWeapon=variant,ammo=ammo})
        return
    end
    local pickup = track(s,s.all,createPickup(x,y,z,2,weapon,3600000,ammo),interior)
    if not pickup then return end
    local shape = getElementColShape(pickup)
    if shape then
        setElementInterior(shape,interior)
        setElementDimension(shape,s.dim)
    end
    local claimed = false
    local function allowed(player)
        return not claimed and busy(player) == s and not s.failed and not s.done and not isPedInVehicle(player)
            and getElementDimension(player) == s.dim and getElementInterior(player) == interior
    end
    offerWeapon(s,pickup,weapon,function(player)
        if not allowed(player) or usePickup(pickup,player) == false then return end
        DyomTrunk.replaceVariant(player,getSlotFromWeapon(weapon))
        claimed = true
        after(s,100,function() if isElement(pickup) then destroyElement(pickup) end end)
    end)
    addEventHandler("onPickupHit",pickup,function(player)
        cancelEvent()
        if allowed(player) then hintWeapon(player,pickup) end
    end)
end

local function removeRouteDriver(s, vehicle)
    local driver = s.routeDrivers[vehicle]
    s.routeDrivers[vehicle] = nil
    if isElement(driver) then destroyElement(driver) end
end

-- Legacy .dat files have no CJ wardrobe. Pick only wearable pieces, excluding
-- bare body textures and underwear. Player numbers survive co-op reconnects.
local function cjOutfit(s,key,clothes,ped)
    if not s.legacy or (clothes and clothes~="") then return D.clothing(clothes or "") end
    s.cjOutfits=s.cjOutfits or {}
    if not s.cjOutfits[key] then
        local function pick(slot,choices)
            local piece=choices[math.random(#choices)]
            return {slot,piece[1],piece[2]}
        end
        local outfit={
            pick(0,{{"vest","vest"},{"vestblack","vest"},{"tshirtwhite","tshirt"},
                {"tshirtblunts","tshirt"},{"tshirtprored","tshirt"},{"shirtbplaid","shirtb"},
                {"shirtablue","shirta"},{"hoodyarockstar","hoodya"},{"denimfade","denim"},
                {"bballjackrstar","bbjack"},{"sweatrstar","sweat"},{"shirtbgang","shirtb"}}),
            pick(2,{{"jeansdenim","jeans"},{"denimsgang","jeans"},{"worktrgrey","worktr"},
                {"worktrkhaki","worktr"},{"chinosblack","chinosb"},{"chinosblue","chinosb"},
                {"tracktr","tracktr"},{"tracktrwhstr","tracktr"}}),
            pick(3,{{"sneakerbincblk","sneaker"},{"sneakerprowht","sneaker"},
                {"sneakerbincblu","sneaker"},{"convproblk","conv"},{"hitop","bask1"},{"bask1eris","bask1"}})
        }
        -- Use MTA's matching texture/model pairs. Skip full costumes (17)
        -- and use the default hair under hats to avoid clipping.
        local function accessory(slot)
            local choices={}
            for index=0,255 do
                local texture,model=getClothesByTypeIndex(slot,index)
                if not texture or not model then break end
                choices[#choices+1]={slot,texture,model}
            end
            if #choices>0 then outfit[#outfit+1]=choices[math.random(#choices)] end
        end
        accessory(math.random(3)==1 and 16 or 1)
        for slot=13,15 do
            if math.random(2)==1 then accessory(slot) end
        end
        local build=math.random(4)
        outfit.fat=(build==2 or build==4) and 700+math.random(300) or math.random(180)-1
        outfit.muscle=(build==3 or build==4) and 700+math.random(300) or math.random(180)-1
        s.cjOutfits[key]=outfit
    end
    local outfit=s.cjOutfits[key]
    setPedStat(ped,21,outfit.fat)
    setPedStat(ped,23,outfit.muscle)
    return outfit
end

local function dressPlayer(s,p)
    for slot=0,17 do if getPedClothes(p,slot) then removePedClothes(p,slot) end end
    for _,item in ipairs(cjOutfit(s,s.playerNumbers[p],s.m.player.clothes,p)) do
        if not addPedClothes(p,item[2],item[3],item[1]) then return false end
    end
    return true
end

local randomActorWeapons = {22,24,25,29,30,31,32,33}
local function startActor(s, data, id)
    if data.randomSkin or data.randomWeapon then
        local copy = {}
        for key,value in pairs(data) do copy[key] = value end
        data = copy
        if data.randomSkin then
            for _ = 1,20 do
                local skin = pedModels[math.random(#pedModels)]
                if skin and skin ~= 0 then data.model = skin; break end
            end
        end
        if data.randomWeapon then
            data.weapon = randomActorWeapons[math.random(#randomActorWeapons)]
            data.ammo = math.max(data.ammo or 0,100)
        end
    end
    -- a glued actor is created at its spot on the vehicle, not where it was placed in the editor: anything that
    -- falls back to the ped's own position (streaming in, a hand-over) then shows it on the vehicle
    local px,py,pz,prot = data.x,data.y,data.z,data.rot
    local carrier = (data.glue or 0) > 0 and s.vehs[data.glue]
    if isElement(carrier) then
        local m = getElementMatrix(carrier)
        local gx,gy,gz = tonumber(data.glueX) or 0,tonumber(data.glueY) or 0,tonumber(data.glueZ) or 0
        if m then
            px = m[4][1]+gx*m[1][1]+gy*m[2][1]+gz*m[3][1]
            py = m[4][2]+gx*m[1][2]+gy*m[2][2]+gz*m[3][2]
            pz = m[4][3]+gx*m[1][3]+gy*m[2][3]+gz*m[3][3]
            local _,_,vrz = getElementRotation(carrier)
            prot = ((vrz or 0)+(tonumber(data.glueRz) or 0))%360
        end
    end
    local ped = track(s,s.all,createPed(data.model,px,py,pz,prot),data.interior)
    if not ped then return nil end
    if data.model==0 then
        for _,item in ipairs(cjOutfit(s,s.playerNumbers[s.player],data.clothes,ped)) do
            addPedClothes(ped,item[2],item[3],item[1])
        end
    end
    if data.customWeapon and not data.randomWeapon then
        DyomData.set(ped,"dyom:weaponVariant",{s.dim,data.customWeapon})
    end
    if data.customModel and not data.randomSkin then
        DyomData.set(ped,"dyom:missionModel",{s.dim,data.customModel,data.model})
    end
    DyomPedSync.initial(ped,s)
    setStartHealth(ped,data.health)
    -- actors deal reduced damage to players (client/legacy_player.lua applies it): legacy missions use their own
    -- scale (server_legacy.lua), missions from the editor D.actorDamage
    local damageScale = s.m.legacyInfo and tonumber(s.m.legacyInfo.damageScale) or D.actorDamage
    if damageScale and damageScale < 1 then DyomData.set(ped,"dyom:damageScale",damageScale) end
    -- must-survive actors take less damage from actors (client/actor_flags.lua)
    if data.mustSurvive or (tonumber(data.survive) or 0) > 0 then DyomData.set(ped,"dyom:guarded",true) end
    if data.weapon > 0 and data.ammo > 0 then
        giveWeapon(ped,data.weapon,data.ammo,true)
        setPedWeaponSlot(ped,getSlotFromWeapon(data.weapon))
    end
    for _, stat in ipairs(D.statSkills) do setPedStat(ped,stat,D.skillPresets[data.shootPreset] or data.shoot) end
    if data.dual then setPedStat(ped,D.dualStats[data.weapon],1000) end
    DyomData.set(ped,"dyom:group",data.group)
    DyomData.set(ped,"dyom:ai",{behaviour=data.behaviour,fightRivals=data.fightRivals,
        combatMode=s.m.combatMode or "Enhanced",meleeLimit=s.m.meleeLimit or 0,
        combatStyle=data.combatStyle or "balanced",meleeHard=data.meleeDifficulty=="hard" or nil,
        meleeDamage=(data.meleeDamage or 100)~=100 and data.meleeDamage or nil,health=data.health,imported=s.m.legacy or nil,
        attackRadius=data.attackRadius,sightMode=data.sightMode,coneAngle=data.coneAngle,alertSeconds=data.alertSeconds,patrolLoop=data.patrolLoop,patrolSpeed=data.patrolSpeed,
        driveMode=data.driveMode,followDistance=data.followDistance,actorId=id,
        routeFirst=data.routeFirst or nil,routeSight=data.routeSight or nil,
        home={data.x,data.y,data.z},path=data.behaviour=="PATROL" and D.waypoints(data.patrolPath) or nil})
    if data.meleeDifficulty=="hard" then setPedFightingStyle(ped,D.fightingStyles[data.fightStyle] or 4) end
    DyomData.set(ped,"dyom:accuracy",data.accuracy)
    if data.headshot and data.headshot ~= "normal" then DyomData.set(ped,"dyom:headshot",data.headshot) end
    DyomData.set(ped,"dyom:vehicleFire",data.vehicleFire)
    DyomData.set(ped,"dyom:follow",data.follow)
    if data.bar then DyomData.set(ped,"dyom:healthbar",{data.name,data.health}) end
    if (data.flavourText or "") ~= "" then
        DyomData.set(ped,"dyom:flavour",{data.flavourText,data.flavourRadius or 8,data.flavourUntil or 0})
    end
    -- the sequence or the animation may start later, at a chosen objective
    local startAt = tonumber(data.actionStart) or 0
    local waiting = startAt > (s.idx or 0)
    if data.actions and #data.actions>0 then
        s.actorActions[ped] = {steps=data.actions,index=0,startAt=waiting and startAt or nil}
    elseif data.block ~= "" then
        if waiting then
            s.actorActions[ped] = {steps={},index=0,startAt=startAt,idle={data.block,data.anim}}
        elseif not actorAnimation(ped,data.block,data.anim,-1,true,false,false,true) then return nil end
    end
    if data.vehicle > 0 then
        local vehicle = s.vehs[data.vehicle]
        local seated
        if isElement(vehicle) and not isVehicleBlown(vehicle) then
            if data.seat == 0 then removeRouteDriver(s,vehicle) end
            local interior = getElementInterior(ped)
            setElementInterior(ped,getElementInterior(vehicle))
            seated = warpPedIntoVehicle(ped,vehicle,data.seat)
            -- its seat taken (a player, a follower) or missing on this model: another free passenger seat. With
            -- none it stays on foot where it was placed; it used to be dropped, and the stage failed with it.
            if not seated and data.seat > 0 then
                for seat = 1,(getVehicleMaxPassengers(vehicle) or 0) do
                    if not getVehicleOccupant(vehicle,seat) and warpPedIntoVehicle(ped,vehicle,seat) then seated = true; break end
                end
            end
            if not seated then setElementInterior(ped,interior) end
        end
        -- a driver that chases the player steers from one player's game, and that game must also move the car:
        -- driver and car always go to the host's game (two different games left the car standing)
        if seated and data.seat == 0 and data.driveMode and data.driveMode ~= "off" and isElement(s.player) then
            setElementSyncer(vehicle,s.player,true)
            setElementSyncer(ped,s.player,true)
        end
    end
    if (data.glue or 0) > 0 then
        local vehicle = s.vehs[data.glue]
        if isElement(vehicle) then
            setElementInterior(ped,getElementInterior(vehicle))
            attachElements(ped,vehicle,data.glueX,data.glueY,data.glueZ,data.glueRx,data.glueRy,data.glueRz)
            -- attaching can put the weapon away: equip it again
            if data.weapon > 0 and data.ammo > 0 then setPedWeaponSlot(ped,getSlotFromWeapon(data.weapon)) end
            DyomData.set(ped,"dyom:glued",{vehicle=vehicle,rz=data.glueRz,weapon=data.weapon})
        elseif not s.restoring then
            return nil
        end
    end
    return ped
end

-- Used by the placed-object runtime: the live vehicle with this mission ID for the player's run.
function DyomRunVehicle(host,id)
    local s = running[host]
    local vehicle = s and s.vehs[id]
    if isElement(vehicle) then return vehicle end
end

-- true while a player animation objective plays on this player
local function animatedPlayer(s, player)
    if not s.playerAnimation then return false end
    for _,animated in ipairs(s.animatedPlayers or {s.player}) do
        if animated == player then return true end
    end
    return false
end

local function canUseTrunk(s, player)
    local objective = s.m.objectives[s.idx]
    local kind = objective and objective.type
    return activeMember(s,player) and not (s.failed or s.done or s.restoring or s.cutsceneElement
        or isElementFrozen(player) or animatedPlayer(s,player)
        or kind == "cutscene" or kind == "playerRoute")
end

local function startVehicle(s, data, id)
    -- Let the track determine a train's orientation, as in the placement preview.
    local heading=D.isTrain(data.model) and 0 or data.rot
    local vehicle = track(s,s.all,createVehicle(data.model,data.x,data.y,data.z,0,0,heading),data.interior)
    if not vehicle then return nil end
    if data.customModel then
        DyomData.set(vehicle,"dyom:missionModel",{s.dim,data.customModel,data.model})
    end
    setElementHealth(vehicle,D.vehicleHealth(data.hp))
    if data.bar then DyomData.set(vehicle,"dyom:healthbar",{data.name,D.vehicleHealth(data.hp)}) end
    setVehicleLocked(vehicle,data.locked)
    setVehicleDamageProof(vehicle,data.proof)
    if data.explosions then setVehicleFuelTankExplodable(vehicle,false) end
    if data.bullets or data.explosions or data.tyres or data.proof then
        DyomData.set(vehicle,"dyom:protection",{data.bullets,data.explosions,data.tyres,data.proof})
    end
    D.applyVehiclePaint(vehicle,data)
    D.applyVehicleParts(vehicle,data)
    DyomTrunk.register(s,vehicle,data,canUseTrunk)
    if D.isTrain(data.model) and DyomTrains then DyomTrains.start(s,vehicle,data,id) end
    return vehicle
end


local function stopVehicleRoute(s,vehicle,brake)
    local route = s.vehicleRoutes and s.vehicleRoutes[vehicle]
    if route then
        s.vehicleRoutes[vehicle] = nil
        if isElement(vehicle) then
            DyomData.remove(vehicle,"dyom:vehiclePath")
            if brake and not isVehicleBlown(vehicle) then
                local _,_,vertical = getElementVelocity(vehicle)
                setElementVelocity(vehicle,0,0,vertical)
            end
        end
    end
    removeRouteDriver(s,vehicle)
end

local function stopVehicleRoutes(s)
    for vehicle in pairs(s.vehicleRoutes or {}) do stopVehicleRoute(s,vehicle,true) end
    if DyomCore.clearActorExits then DyomCore.clearActorExits(s) end
end

local function publishVehicleSegment(vehicle,route)
    local index = route.index
    if route.robot and route.chase then
        return DyomData.set(vehicle,"dyom:vehiclePath",{robot=true,chase=route.chase,target=route.target,
            limit=route.limit,air=route.air})
    end
    if route.robot then
        -- legacy missions: the vehicle itself is moved along the whole path by its syncer client
        return DyomData.set(vehicle,"dyom:vehiclePath",{robot=true,points=route.points,loop=route.loop,startedAt=route.startedAt,
            limit=route.limit,air=route.air,drive=route.drive,reportLap=route.reportLap,unseen=route.unseen})
    end
    -- The sentinel excludes recorded routes from the legacy waypoint
    -- controller. Bind the actual playback directly to this vehicle.
    if not route.recording then return false end
    if not DyomData.set(vehicle,"dyom:vehiclePath",{
        goal={DyomCarrec.SENTINEL_X,DyomCarrec.SENTINEL_Y,0},limit=route.limit,air=route.air
    }) then return false end
    return DyomCarrec.startPlayback(vehicle,route.recording)
end

-- An aircraft is held (frozen) where its route ended, because nobody keeps it flying. The next route, chase or pilot
-- lets go of it; a game does not move a frozen vehicle.
function DyomCore.releaseAircraft(vehicle)
    if not getElementData(vehicle,"dyom:airHold") then return end
    removeElementData(vehicle,"dyom:airHold")
    setElementFrozen(vehicle,false)
end

local function setVehicleRoute(s,vehicle,data,wait)
    if not data then
        stopVehicleRoute(s,vehicle,true)
        return true
    end
    local recording
    if data.routeRec and data.routeRec~="" then
        recording={routeRec=data.routeRec,routeScale=data.routeScale,routeLoop=data.routeLoop,groundRoute=data.groundRoute}
    end
    local points = recording and {} or data.drivePoints or D.waypoints(data.drivePath)
    if not recording and (not points or #points == 0) then return false end
    -- Points on one spot count once. For an aircraft the height counts too: straight up or down is a take-off or a landing.
    local distinct,air = {},D.isAircraft(getElementModel(vehicle))
    for _,point in ipairs(points) do
        local previous = distinct[#distinct]
        if not previous or (point[1]-previous[1])^2+(point[2]-previous[2])^2+(air and (point[3]-previous[3])^2 or 0) > 0.04 then
            distinct[#distinct+1] = point
        end
    end
    if data.routeLoop and #distinct > 1 then
        local first,last = distinct[1],distinct[#distinct]
        if (first[1]-last[1])^2+(first[2]-last[2])^2+(air and (first[3]-last[3])^2 or 0) <= 0.04 then table.remove(distinct) end
    end
    local driver = getVehicleOccupant(vehicle,0)
    if driver and (getElementType(driver) ~= "ped" or isPedDead(driver)) then return false end
    if recording and not driver then return false end
    local x,y,z = getElementPosition(vehicle)
    if not driver then
        removeRouteDriver(s,vehicle)
        driver = track(s,s.all,createPed(tonumber(data.driverSkin) or 7,x,y,z+1),getElementInterior(vehicle))
        if not driver then return false end
        if not warpPedIntoVehicle(driver,vehicle,0) then destroyElement(driver); return false end
        if data.driverHidden then setElementAlpha(driver,0) end
        s.routeDrivers[vehicle] = driver
    end
    if DyomCarrec and DyomCarrec.stopPlayback then DyomCarrec.stopPlayback(vehicle,false,false) end
    local route = {points=distinct,index=1,from={x,y,z},loop=data.routeLoop and (recording~=nil or #distinct>1),limit=data.routeSpeed/3.6,
        driverSkin=tonumber(data.driverSkin) or 7,driverHidden=data.driverHidden and true or false,
        air=D.isAircraft(getElementModel(vehicle)) or nil,
        robot=not recording,recording=recording,
        -- Legacy cars driven like the traffic (velocity along the route, client/legacy_robot.lua)
        drive=data.drive and not D.isAircraft(getElementModel(vehicle)) or nil}
    if wait then
        wait.route = route
        route.reportLap = route.loop and route.robot
        -- the mission waits for this car: it has to arrive even when no game has it loaded (server_air_routes.lua)
        route.unseen = route.robot and not route.air and not s.legacy or nil
    end
    if route.robot then route.finish = distinct[#distinct] end
    route.startedAt = getTickCount()
    s.vehicleRoutes[vehicle] = route
    DyomCore.releaseAircraft(vehicle)
    setVehicleEngineState(vehicle,true)
    -- the client that steers the route must be the vehicle's syncer (the driver ped already is)
    DyomPedSync.initial(driver,s)
    DyomPedSync.initial(vehicle,s)
    return publishVehicleSegment(vehicle,route)
end

-- Proximity alone ends U-shaped routes too early when the last point is
-- near the first. Wait for the host to traverse the whole polyline as well.
addEvent("dyom:robotFinished",true)
DyomGame.on("dyom:robotFinished",resourceRoot,function(vehicle,startedAt)
    if source~=resourceRoot or not client or not isElement(vehicle) then return end
    -- the host, or the co-op player whose game drives the car (it goes to the closest player)
    local s=running[client]
    if not s or s.player~=client then
        s=nil
        for _,session in pairs(running) do
            if session.vehicleRoutes and session.vehicleRoutes[vehicle] and getElementSyncer(vehicle)==client then s=session end
        end
    end
    if not s then return end
    local route=s.vehicleRoutes and s.vehicleRoutes[vehicle]
    if route and route.robot and not route.chase and route.startedAt==startedAt then
        if route.reportLap then route.completed=true
        elseif not route.loop then route.finished=true end
    end
end)

-- Only natural completion triggers actor exits. Cancelling a route uses stopVehicleRoute directly.
function DyomCore.finishVehicleRoute(s,vehicle)
    local route = s.vehicleRoutes and s.vehicleRoutes[vehicle]
    if route then route.completed = true end
    stopVehicleRoute(s,vehicle)
    if s.legacy then return DyomLegacy.routeEnded(s,vehicle) end
    if not DyomVehicleSequence.pending(s,vehicle) then DyomCore.leaveAfterRoute(s,vehicle) end
end

function DyomCore.leaveAfterRoute(s,vehicle)
    for id,ped in pairs(s.peds) do
        local row = s.m.peds[id]
        if row and row.leaveAfterRoute and isElement(ped) and not isPedDead(ped)
            and getPedOccupiedVehicle(ped) == vehicle then
            DyomCore.exitActor(s,ped,vehicle)
        end
    end
end

local function advanceVehicleRoute(s,vehicle,route)
    if not isElement(vehicle) or isVehicleBlown(vehicle) then return stopVehicleRoute(s,vehicle) end
    local driver = getVehicleOccupant(vehicle,0)
    if driver and getElementType(driver) == "player" then return stopVehicleRoute(s,vehicle) end

    local x,y = getElementPosition(vehicle)
    if route.robot then
        -- not loaded by the host's game: the server moves an aircraft, or a car the mission waits for (server_air_routes.lua)
        if (route.air or route.unseen) and DyomAirRoutes then DyomAirRoutes.advance(s,vehicle,route) end
        if route.chase then
            local pilot = getVehicleOccupant(vehicle,0)
            if not pilot or isPedDead(pilot) or not isElement(route.target) then stopVehicleRoute(s,vehicle,true) end
            return
        end
        if not route.loop then
            local last = route.points[#route.points]
            -- a driven car brakes to a stop on its last point; physics may leave it a few metres short
            if route.finished and (x-last[1])^2+(y-last[2])^2 <= (route.drive and 49 or 9) then
                if route.air then setElementFrozen(vehicle,true); setElementData(vehicle,"dyom:airHold",true,false) end
                DyomCore.finishVehicleRoute(s,vehicle)
            end
        end
        return
    end
    -- Recorded routes are advanced by server_carrec, including when streamed out.
    if not getElementData(vehicle,"dyom:vehiclePath") then stopVehicleRoute(s,vehicle) end
end

-- MTA reserves the seat while the door is opening. Manual entries require
-- onVehicleEnter. Keep confirmed entries across objectives within this run.
function DyomCore.seatedIn(s,player,vehicle,requiredSeat)
    if s.enteredVehicles[player] ~= vehicle or getPedOccupiedVehicle(player) ~= vehicle then return false end
    local seat = getPedOccupiedVehicleSeat(player)
    return seat and (not requiredSeat or seat == requiredSeat) and getVehicleOccupant(vehicle,seat) == player
end

addEventHandler("onVehicleEnter",root,function(player)
    local s = busy(player)
    if s then s.enteredVehicles[player] = source end
end)

addEventHandler("onVehicleStartEnter",root,function(player)
    local s = busy(player)
    if s then s.enteredVehicles[player] = nil end
    DyomCore.releaseAircraft(source)
end)

setTimer(function()
    for _,s in pairs(running) do
        for vehicle,route in pairs(s.vehicleRoutes or {}) do
            advanceVehicleRoute(s,vehicle,route)
        end
    end
end,100,0)

-- Actors standing on mission objects (a stack of hay bales, a crate, a scaffold): in a player's game the actor can
-- appear a moment before the object's collision does, drop into it and end up stuck inside it. Such actors are
-- held in place until a player's game reports that the ground under them is there (client/ground_fix.lua).
local function holdOnObjects(s,peds)
    if #peds == 0 then return end
    for _,ped in ipairs(peds) do
        if isElement(ped) and not isPedInVehicle(ped) then setElementFrozen(ped,true) end
    end
    after(s,300,function()
        local objects = {}
        for _,object in ipairs(getElementsByType("object",resourceRoot)) do
            if getElementDimension(object) == s.dim then objects[#objects+1] = object end
        end
        for _,ped in ipairs(peds) do
            if isElement(ped) and not isPedInVehicle(ped) then
                local x,y,z = getElementPosition(ped)
                local onObject = false
                for _,object in ipairs(objects) do
                    local ox,oy,oz = getElementPosition(object)
                    if math.abs(ox-x) <= 4 and math.abs(oy-y) <= 4 and oz <= z+0.5 and oz >= z-7
                        and getElementInterior(object) == getElementInterior(ped) then
                        onObject = true
                        break
                    end
                end
                if onObject then DyomData.set(ped,"dyom:hold",true)
                else setElementFrozen(ped,false) end
            end
        end
    end)
end

local function releaseHold(ped)
    if isElement(ped) and getElementData(ped,"dyom:hold") then
        DyomData.remove(ped,"dyom:hold")
        setElementFrozen(ped,false)
    end
end

addEvent("dyom:holdRelease",true)
DyomGame.on("dyom:holdRelease",resourceRoot,function(ped)
    local s = client and (running[client] or guests[client])
    if s and isElement(ped) and getElementType(ped) == "ped" and getElementDimension(ped) == s.dim then releaseHold(ped) end
end)
addEventHandler("onPedDamage",root,function() releaseHold(source) end)

local function copyFields(row)
    local copy = {}
    for key,value in pairs(row) do copy[key] = value end
    return copy
end

local function placeMissionPickup(s,id)
    -- A reserved ID stays hidden until both the carrier is dead and the spawn stage has begun.
    local row = s.pickupDrops[id]
    if row == false then return true end
    row = row or s.m.pickups[id]
    local element = startPickup(s,row,id)
    if not element then return false,("Cannot create pick-up #%d."):format(id) end
    s.pickups[id] = element
    if row.arrow then
        local color = D.arrowColors[row.arrowColor] or {255,220,100}
        local marker = arrow(s,s.all,element,1.2,color[1],color[2],color[3],row.arrowSize)
        s.marks.pickups[id] = marker
        local collected = s.restoring and row.respawn == 0 and s.collected[id]
        if s.personalPickups and collected and isElement(marker) then
            for player,taken in pairs(collected) do
                if taken and isElement(player) then setElementVisibleTo(marker,player,false) end
            end
        end
    end
    if s.markDrop then s.markDrop(id) end
    return true
end

local function dropActorPickup(s,ped,id)
    if s.pickupDrops[id] ~= false or running[s.player] ~= s or s.failed or s.done then return end
    -- Keep the death position even if the actor disappears before the pick-up's spawn stage.
    local row = copyFields(s.m.pickups[id])
    row.x,row.y,row.z = getElementPosition(ped)
    row.interior = getElementInterior(ped)
    s.pickupDrops[id] = row
    if D.inStage(row,s.idx) then
        local ok,reason = placeMissionPickup(s,id)
        if not ok then failMission(s,reason) end
    end
end

-- One wait per car. Consecutive Enter vehicle objectives form a boarding
-- sequence even though the editor runs them one actor at a time.
function DyomCore.updateBoarding(s,index)
    local waiting = {}
    local function expect(car,ped)
        if isElement(car) and isElement(ped) and not isPedDead(ped) and getPedOccupiedVehicle(ped) ~= car then
            waiting[car] = true
        end
    end
    for _,entry in ipairs(s.legacyPending or {}) do
        expect(s.vehs[entry.veh],entry.ped)
    end
    for ped,board in pairs(s.pendingBoard or {}) do expect(board.vehicle,ped) end
    for ped,board in pairs(s.followBoard or {}) do expect(board.vehicle,ped) end
    local objectives = s.m.objectives or {}
    for i=math.max(1,index or s.idx or 0),#objectives do
        local o = objectives[i]
        if o.type ~= "board" then break end
        local car = s.vehs[o.vehicle]
        local ped = s.peds[o.target]
        if ped then expect(car,ped)
        elseif isElement(car) and s.m.peds[o.target] then
            -- The actor may spawn only when its own objective starts.
            waiting[car] = true
        end
    end
    local previous = s.boardingCars or {}
    for car in pairs(previous) do
        if not waiting[car] then DyomData.remove(car,"dyom:boarding") end
    end
    for car in pairs(waiting) do
        if not previous[car] then
            DyomData.set(car,"dyom:boarding",true)
            local driver = getVehicleOccupant(car,0)
            if driver and getElementType(driver) == "ped" then
                local _,_,vz = getElementVelocity(car)
                setElementVelocity(car,0,0,vz)
            end
        end
    end
    s.boardingCars = waiting
    return waiting
end

-- Hook once when the second vehicle appears. A later objective must not
-- undo a deliberate uncoupling. A retry restores the saved hitch instead.
function DyomCore.coupleTrailers(s,index,saved)
    for id,row in ipairs(s.m.vehicles) do
        local front = row.trailerAttach or 0
        local truck, trailer = s.vehs[front], s.vehs[id]
        if front > 0 and isElement(truck) and isElement(trailer)
            and ((saved and saved[id] and saved[id].hitched)
                or (not saved and index == math.max(row.spawn,s.m.vehicles[front].spawn)))
            and not isVehicleBlown(truck) and not isVehicleBlown(trailer) then
            local towing = getVehicleTowedByVehicle(truck)
            if not towing then
                if not saved then D.placeTrailer(truck,trailer,row.model) end
                if attachTrailerToVehicle(truck,trailer) then towing=trailer end
            end
            if towing ~= trailer then
                return false,("Cannot attach trailer #%d to vehicle #%d."):format(id,front)
            end
        end
    end
    return true
end

local function updateStage(s,index,restored)
    local created = {}
    local groups = {
        {"vehicles",s.vehs,startVehicle,2.5,{110,210,255}},
        {"peds",s.peds,startActor,2.4,{255,100,80}},
    }
    for _, group in ipairs(groups) do
        local key, elements, constructor, height, rgb = unpack(group)
        for id, row in ipairs(s.m[key]) do
            local element = elements[id]
            if row.hide > 0 and row.hide < index then
                if key == "vehicles" and isElement(element) and getPedOccupiedVehicle(s.player) == element then
                    setPedDoingGangDriveby(s.player,false)
                    removePedFromVehicle(s.player)
                end
                if key == "vehicles" and isElement(element) then stopVehicleRoute(s,element) end
                if isElement(element) then destroyElement(element) end
                if isElement(s.marks[key][id]) then destroyElement(s.marks[key][id]) end
            elseif (restored and restored[key][id]) or (not restored and row.spawn == index) then
                local spec = row
                if s.legacy and not restored and key=="peds" and DyomLegacy.actorSpec then
                    spec = DyomLegacy.actorSpec(s,row,id)
                end
                if restored and key == "peds" then
                    spec = copyFields(row)
                    spec.vehicle = 0
                end
                element = constructor(s,spec,id)
                if not element then return false, ("Cannot create %s #%d."):format(key,id) end
                elements[id] = element
                if key == "peds" then created[#created+1] = element end
                if row.arrow then
                    local color = D.arrowColors[row.arrowColor] or rgb
                    local marker = arrow(s,s.all,element,height,color[1],color[2],color[3],row.arrowSize)
                    s.marks[key][id] = marker
                end
                if key == "peds" then
                    addEventHandler("onPedWasted",element,function()
                        if isElement(s.marks.peds[id]) then destroyElement(s.marks.peds[id]) end
                        if s.restoring then return end
                        if row.mustSurvive or (row.survive > 0 and s.idx <= row.survive) then
                            failMission(s,"Actor has been killed")
                        else
                            if row.dropWeapon then dropActorWeapon(s,element,row) end
                            if (row.dropPickup or 0)>0 then dropActorPickup(s,element,row.dropPickup) end
                        end
                    end)
                elseif key == "vehicles" and row.survive > 0 then
                    addEventHandler("onVehicleExplode",element,function()
                        if not s.restoring and s.idx <= row.survive then failMission(s,row.name .. " was destroyed.") end
                    end)
                end
            end
        end
    end
    for id,row in ipairs(s.m.peds) do
        if not row.mustSurvive and (row.survive or 0)>0 and index>row.survive
            and (restored or index==row.survive+1) and isElement(s.peds[id]) then
            DyomData.remove(s.peds[id],"dyom:guarded")
        end
    end
    for id,row in ipairs(s.m.pickups) do
        if row.hide > 0 and row.hide < index then
            if isElement(s.pickups[id]) then destroyElement(s.pickups[id]) end
            if isElement(s.marks.pickups[id]) then destroyElement(s.marks.pickups[id]) end
        elseif (restored and restored.pickups[id]) or (not restored and row.spawn == index) then
            local ok,reason = placeMissionPickup(s,id)
            if not ok then return false,reason end
        end
    end
    holdOnObjects(s,created)
    -- train carriages hook on behind their vehicle once both are there (server/server_trains.lua)
    if DyomTrains then DyomTrains.couple(s) end
    if not restored then
        local ok,reason=DyomCore.coupleTrailers(s,index)
        if not ok then return false,reason end
    end
    if not s.legacy then DyomCore.updateBoarding(s,index) end
    if restored then return true end
    for id,row in ipairs(s.m.vehicles) do
        -- (a race rival's car waits for its race: server_race.lua starts it)
        if row.spawn==index and row.drivePath and row.drivePath~="" and not DyomRaceCourse.isRival(s.m,id)
            and not setVehicleRoute(s,s.vehs[id],row) then
            return false,("Cannot start the route for Vehicle ID %d. Seat a living actor as its driver."):format(id)
        end
    end
    if s.legacy and DyomLegacy and DyomLegacy.stageBuilt then DyomLegacy.stageBuilt(s,index) end
    return true
end

local function isCurrent(s, o)
    return running[s.player] == s and not s.failed and not s.done and s.m.objectives[s.idx] == o
end

-- Completion from a module belongs only to the run and stage it observed.
-- Keep it asynchronous so all listeners finish processing the current event.
function DyomCore.finishStage(s,index,delay)
    if s.idx~=index then return end
    local o=s.m.objectives[index]
    after(s,delay,function()
        if s.idx==index and isCurrent(s,o) then advance(s.player) end
    end,s.objTimers)
end

local function targetsDead(s, o)
    for _, id in ipairs(s.targets) do
        local ped = s.peds[id]
        if isElement(ped) and not isPedDead(ped) then return false end
    end
    return true
end

local function countPickups(s, ids, player)
    local count = 0
    for _,id in ipairs(ids) do
        local collected = s.collected[id]
        if collected then
            local taken = not s.personalPickups or collected[player]
            -- false is a deferred team credit. It never grants the item or
            -- replaces a personal collection while the item is available.
            if taken == false then
                local hide = s.m.pickups[id].hide
                taken = hide > 0 and hide < s.idx
            end
            if taken then count = count+1 end
        end
    end
    return count
end

local function hasPickups(s, ids, player)
    return countPickups(s,ids,player) == #ids
end

-- Remember only enough of a teammate's actual choices to cover a completed
-- prerequisite for a player who could not participate. These records travel
-- with the normal pick-up history on retry and reconnect.
function DyomCore.creditAbsent(s,ids,need)
    if not s.personalPickups or need == 0 then return end
    if not next(s.downed) and not next(s.dropped or {}) then return end
    local teammate = activePlayers(s)[1]
    if not teammate then return end
    local function credit(player)
        if not player then return end
        local missing = need
        for _,id in ipairs(ids) do
            local taken = s.collected[id]
            if taken and taken[player] ~= nil then missing = missing-1 end
        end
        for _,id in ipairs(ids) do
            if missing <= 0 then break end
            local taken = s.collected[id]
            if taken and taken[player] == nil and hasPickups(s,{id},teammate) then
                taken[player] = false
                missing = missing-1
            end
        end
    end
    for player in pairs(s.downed) do credit(player) end
    for _,entry in pairs(s.dropped or {}) do credit(entry.oldPlayer) end
end

local function distanceTo(a,b)
    local x,y,z = getElementPosition(a)
    local tx,ty,tz = getElementPosition(b)
    return getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
end

-- Keep the party together. Only redirect followers while the host is incapacitated.
local function assignFollowers(s)
    s.followAssign = s.followAssign or {}
    local leader = activeMember(s,s.player) and s.player or activePlayers(s)[1]
    if not leader then return end
    for id,ped in pairs(s.peds) do
        local row = s.m.peds[id]
        local group = actorGroup(s,id)
        if isElement(ped) and not isPedDead(ped) and row
            and (group == "follow" or (group == "friend" and row.behaviour == "ALLY_FOLLOW")) then
            if s.followAssign[ped] ~= leader then
                s.followAssign[ped] = leader
                DyomData.set(ped,"dyom:followPlayer",leader)
            end
        else
            s.followAssign[ped] = nil
        end
    end
end

local function followedPlayer(s, ped)
    local player = s.followAssign and s.followAssign[ped]
    if player and activeMember(s,player) then return player end
    return s.player
end

local function updateFollowerVehicles(s)
    if s.members and #s.members > 0 and not s.failed and not s.done then assignFollowers(s) end
    local hadFollowers = next(s.followBoard) ~= nil
    local targets, reserved, scripted = {}, {}, {}
    for ped,board in pairs(s.pendingBoard or {}) do
        scripted[ped] = true
        reserved[board.vehicle] = reserved[board.vehicle] or {}
        reserved[board.vehicle][board.seat] = true
    end
    for _,entry in ipairs(s.legacyPending or {}) do
        scripted[entry.ped] = true
        local car = s.vehs[entry.veh]
        if car then
            reserved[car] = reserved[car] or {}
            reserved[car][entry.seat] = true
        end
    end
    for id,ped in pairs(s.peds) do
        local row = s.m.peds[id]
        if isElement(ped) and not isPedDead(ped) and actorGroup(s,id) == "friend"
            and row.behaviour == "ALLY_FOLLOW" and row.followVehicle ~= false then
            local lead = followedPlayer(s,ped)
            local vehicle = not s.failed and not s.done and getPedOccupiedVehicle(lead)
            if vehicle and (isVehicleBlown(vehicle) or getElementDimension(vehicle) ~= s.dim
                or (DyomCore.burning and DyomCore.burning(vehicle))) then vehicle = nil end   -- not into a burning car
            local occupied = getPedOccupiedVehicle(ped)
            local carried = s.followPassengers[ped]
            if carried and (carried ~= occupied or carried ~= vehicle) then
                if carried == occupied and not s.failed and not s.done then
                    DyomCore.exitActor(s,ped,carried,lead)
                else
                    s.followPassengers[ped] = nil
                end
            end
            if vehicle and not occupied and not DyomPedSync.isExiting(ped) and not scripted[ped] and s.boardActor ~= ped and s.animationActor ~= ped
                and not s.actorActions[ped] and not getElementData(ped,"dyom:task")
                and getElementInterior(ped) == getElementInterior(vehicle) and distanceTo(ped,vehicle) <= 24 then
                targets[ped] = vehicle
                reserved[vehicle] = reserved[vehicle] or {}
            end
        end
    end
    -- Honour existing reservations first, even if the order of peds changes.
    for ped,board in pairs(s.followBoard) do
        local car = targets[ped]
        if car == board.vehicle and not reserved[car][board.seat] and not getVehicleOccupant(car,board.seat) then
            reserved[car][board.seat] = true
        else
            s.followBoard[ped] = nil
            DyomPedSync.cancelBoard(ped)
            if isElement(ped) then DyomData.remove(ped,"dyom:followBoard") end
        end
    end
    for ped,car in pairs(targets) do
        local board = s.followBoard[ped]
        if not board then
            for seat=1,(getVehicleMaxPassengers(car) or 0) do
                if not reserved[car][seat] and not getVehicleOccupant(car,seat) then
                    board = {vehicle=car,seat=seat,speed="run"}
                    reserved[car][seat] = true
                    s.followBoard[ped] = board
                    DyomData.set(ped,"dyom:followBoard",board)
                    break
                end
            end
        end
        if board and DyomPedSync.atDoor(ped,car,board.seat)
            and DyomPedSync.readyToBoard(ped,car,board.seat)
            and DyomPedSync.boardActor(ped,car,board.seat) then
            s.followPassengers[ped],s.followBoard[ped] = car,nil
            DyomData.remove(ped,"dyom:followBoard")
        end
    end
    if hadFollowers or next(s.followBoard) then DyomCore.updateBoarding(s) end
end

-- Non-blocking entries outlive clearCur. Keep the vehicle waiting until the door animation ends.
function DyomCore.pollBoarding(s)
    for ped,board in pairs(s.pendingBoard) do
        local car,seat = board.vehicle,board.seat
        local valid = isElement(ped) and not isPedDead(ped) and isElement(car) and not isVehicleBlown(car)
            and not isPedInVehicle(ped) and not getVehicleOccupant(car,seat)
            and getElementInterior(ped) == getElementInterior(car)
        if not valid or (DyomPedSync.atDoor(ped,car,seat) and DyomPedSync.readyToBoard(ped,car,seat)) then
            s.pendingBoard[ped] = nil
            if isElement(ped) then
                DyomData.remove(ped,"dyom:board")
                if valid then DyomPedSync.boardActor(ped,car,seat)
                else DyomPedSync.cancelBoard(ped) end
            end
            DyomCore.updateBoarding(s)
            if board.route and isElement(car) and getVehicleOccupant(car,0) == ped then
                if not setVehicleRoute(s,car,board.route,board.wait) then return failMission(s,"Could not start the vehicle route. Seat a living actor as its driver.") end
            end
        end
    end
end

setTimer(function()
    for _,s in pairs(running) do
        if s.pendingBoard and not s.failed and not s.done then DyomCore.pollBoarding(s) end
        if s.followBoard then updateFollowerVehicles(s) end
    end
end,350,0)

-- where each player / car was at the last check: a fast car can be before a checkpoint at one check and past it at
-- the next (150 ms apart, 6 m at 150 km/h), so the line between the two checks counts too
local function atDestination(s, element, o)
    s.lastSeen = s.lastSeen or setmetatable({}, {__mode = "k"})
    local lastSeen = s.lastSeen
    if getElementDimension(element) ~= s.dim or getElementInterior(element) ~= o.interior then
        lastSeen[element] = nil
        return false
    end
    local x,y,z = getElementPosition(element)
    -- a cylinder: inside its radius and within its height (a little above, for cars and bikes); the height is
    -- the marker's own when it was moved onto the ground (dyom:snapGround)
    local oz = o.z+((s.zFix and s.zFix[o]) or 0)
    local low, high = oz-math.max(2,o.size), oz+math.max(3,o.size)+1
    local now = getTickCount()
    -- per checkpoint (several can be checked in one go); a new checkpoint takes the last sample of any, so one
    -- passed in the moment between two objectives counts as well
    local seen = lastSeen[element] or {}
    lastSeen[element] = seen
    local last = seen[o] or seen.any
    local sample = {x,y,z,now}
    seen[o], seen.any = sample, sample
    return D.crossedMarker(last,sample,o.x,o.y,o.size,low,high)
end
DyomCore.atDestination = atDestination   -- tests

local function monitor(s,o,action,ms)
    local timer = setTimer(function()
        if isCurrent(s,o) and action() and isCurrent(s,o) then advance(s.player) end
    end,ms or 150,0)
    s.objTimers[#s.objTimers+1] = timer
end

local function clearVehicleRules(s,player,finishedIndex)
    for who,rule in pairs(s.vehicleRules or {}) do
        if (not player or who == player) and (not finishedIndex or rule.expires <= finishedIndex) then
            if rule.driveby and isElement(who) then setPedDoingGangDriveby(who,false) end
            s.vehicleRules[who] = nil
        end
    end
end

local function watchVehicle(s,o,vehicle,carry,driver)
    if not o.stay and not o.driveby then return end
    s.vehicleRules = s.vehicleRules or {}
    local rule = s.vehicleRules[driver]
    if not rule or rule.vehicle ~= vehicle then
        if rule then clearVehicleRules(s,driver) end
        rule = {vehicle=vehicle}
        s.vehicleRules[driver] = rule
    end
    if o.stay or (s.legacy and o.driveby) then rule.stay = true end
    if o.driveby then
        setPedDoingGangDriveby(driver,true)
        rule.driveby = true
    end
    rule.expires = s.legacy and o.driveby and math.huge or (carry and s.idx + 1 or s.idx)
end

-- Build the complete move before touching any seat. Assigned players may swap
-- cars, but a passenger assignment must never displace an NPC or become a driver.
local function warpPlayers(s,o)
    if s.legacy then
        if not activeMember(s,s.player) then s.seatDeadline=nil; return false end
        local car = s.vehs[o.target]
        if not isElement(car) or isVehicleBlown(car) then return failMission(s,"The required vehicle was destroyed.") end
        if not DyomLegacy.seatHost(s,car,o.seat) then return false end
        watchVehicle(s,o,car,true,s.player)
        return true
    end
    local mode = o.warpPlayer or 0
    local moves,leaving = {},{}
    eachParticipant(s,function(player)
        -- A guest whose rescue window has closed cannot board until a retry.
        local rescue = s.rescues and s.rescues[player]
        if player ~= s.player and s.downed[player] and rescue and not rescue.deadline then return end
        local number = s.playerNumbers[player]
        local id
        if mode == "separate" then
            id = number == 1 and o.target or o["warpVehicle"..number]
        elseif mode == number or (mode == 0 and number == 1) then
            id = o.target
        end
        if id and id > 0 then
            moves[#moves+1] = {player=player,car=s.vehs[id]}
            leaving[player] = true
        end
    end)
    -- A missing slot is skipped. Wait for a downed participant to be revived.
    for _,move in ipairs(moves) do
        if not activeMember(s,move.player) then return false end
        if not isElement(move.car) or isVehicleBlown(move.car) then
            return failMission(s,"The required vehicle was destroyed.")
        end
        local occupant = getVehicleOccupant(move.car,o.seat)
        if occupant and not leaving[occupant] then
            if mode == 0 and guests[occupant] == s and activeMember(s,occupant) then
                leaving[occupant] = true
            else
                return failMission(s,"The selected seat is occupied.")
            end
        end
        if occupant == move.player and DyomCore.seatedIn(s,occupant,move.car,o.seat) then
            leaving[occupant] = nil
        end
        -- In team mode even a guest already driving this car belongs in a passenger seat.
        if mode == 0 and o.seat ~= 0 then
            local driver = getVehicleOccupant(move.car,0)
            if guests[driver] == s and activeMember(s,driver) then leaving[driver] = true end
        end
    end
    for player in pairs(leaving) do
        if isPedInVehicle(player) then removePedFromVehicle(player) end
    end
    for _,move in ipairs(moves) do
        local player,car = move.player,move.car
        if leaving[player] then
            setElementInterior(player,getElementInterior(car))
            if not DyomCore.warpPlayer(s,player,car,o.seat) then return failMission(s,"Cannot enter this vehicle.") end
        end
        watchVehicle(s,o,car,true,player)
        if player ~= s.player then s.assignedCars[player] = car end
    end
    if mode == 0 then
        s.assignedCars = {}
        seatGuests(s,s.vehs[o.target],o.seat)
    end
    return true
end

local function startTailRoute(s,target,vehicle,distance)
    if distance == 0 then return true end
    if vehicle and s.vehicleRoutes and s.vehicleRoutes[target] then return true end
    local driver = target
    local x,y,z = getElementPosition(target)
    local _,_,heading = getElementRotation(target)
    if vehicle then
        driver = getVehicleOccupant(target,0)
        if not driver then
            driver = track(s,s.cur,createPed(7,x,y,z+1,heading),getElementInterior(target))
            if not driver or not warpPedIntoVehicle(driver,target,0) then return false end
            setElementSyncer(driver,s.player,true)
        end
        if getElementType(driver) ~= "ped" then return false end
        setVehicleEngineState(target,true)
    elseif isPedInVehicle(driver) then
        return false
    end
    local radians = math.rad(heading)
    local goal = {x-math.sin(radians)*distance,y+math.cos(radians)*distance,vehicle}
    s.routeActor = driver
    DyomData.set(driver,"dyom:route",goal)
    return true
end

local function revealGuest(s,guest)
    local hidden = s.hidden[guest]
    if not hidden then return end
    if isElement(guest) then
        setElementAlpha(guest,hidden.alpha)
        setPlayerNametagShowing(guest,hidden.nametag)
        setPedWeaponSlot(guest,hidden.slot)
    end
    if isElement(hidden.body) then setElementFrozen(hidden.body,hidden.frozen) end
    s.hidden[guest] = nil
end

-- Player route in co-op: only the host walks. The other players are hidden and carried
-- along with the host, then put down next to them when the route objective is over.
local function releaseRouteFollower(s, guest)
    local follower = s.routeFollowers and s.routeFollowers[guest]
    if not follower then return end
    s.routeFollowers[guest] = nil
    if not isElement(guest) then return end
    detachElements(guest)
    setElementCollisionsEnabled(guest,true)
    toggleAllControls(guest,true,true,false)
    setElementAlpha(guest,follower.alpha)
    setPlayerNametagShowing(guest,follower.nametag)
    setPedWeaponSlot(guest,follower.slot)
    local host = s.player
    if isElement(host) and busy(guest) == s then
        local x,y,z = getElementPosition(host)
        local _,_,rz = getElementRotation(host)
        local side = math.rad(rz+90+follower.index*35)
        setElementInterior(guest,getElementInterior(host))
        setElementPosition(guest,x+math.cos(side)*1.3,y+math.sin(side)*1.3,z+0.2)
        setElementRotation(guest,0,0,rz,"default",true)
    end
end

local function releaseRouteFollowers(s)
    for guest in pairs(s.routeFollowers or {}) do releaseRouteFollower(s,guest) end
    s.routeFollowers = nil
end

local function attachRouteFollowers(s)
    local host = s.player
    -- Keep an empty table only while the host is on a route, even if everyone disconnected.
    if not isElement(host) or not s.members then return end
    s.routeFollowers = s.routeFollowers or {}
    for i,guest in ipairs(s.members) do
        if activeMember(s,guest) and not s.routeFollowers[guest] then
            local hidden = s.hidden[guest]
            local follower = {index=i,alpha=hidden and hidden.alpha or getElementAlpha(guest),
                nametag=hidden and hidden.nametag or (not hidden and isPlayerNametagShowing(guest)),
                slot=hidden and hidden.slot or getPedWeaponSlot(guest)}
            if hidden then
                -- already hidden by a cutscene: take over, so the reveal does not undo the follow
                if isElement(hidden.body) then setElementFrozen(hidden.body,hidden.frozen) end
                s.hidden[guest] = nil
            end
            if isPedInVehicle(guest) then removePedFromVehicle(guest) end
            s.routeFollowers[guest] = follower
            setPedWeaponSlot(guest,0)
            setElementAlpha(guest,0)
            setPlayerNametagShowing(guest,false)
            setElementCollisionsEnabled(guest,false)
            toggleAllControls(guest,false,true,false)
            setElementInterior(guest,getElementInterior(host))
            attachElements(guest,host,0,0,0)
        end
    end
end

-- Cutscenes in co-op: the other players are hidden AND moved to the camera, so the world around
-- the shot loads in their game too. Preserve explicitly assigned seats across the camera move.
local function parkGuestsAtCamera(s, x, y, z, interior, onlyGuest)
    if not x or not s.members or #s.members == 0 then return end
    s.parked = s.parked or {}
    for i,guest in ipairs(s.members) do
        local hidden = s.hidden[guest]
        if (not onlyGuest or guest == onlyGuest) and hidden and activeMember(s,guest) and not (s.routeFollowers and s.routeFollowers[guest])
            and not (s.glue and s.glue.player == guest) then
            if not s.parked[guest] then
                -- leave a car in place (its freeze undone); the player is unfrozen when revealed
                if isElement(hidden.body) and hidden.body ~= guest then setElementFrozen(hidden.body,hidden.frozen) end
                local vehicle = getPedOccupiedVehicle(guest)
                local park = {}
                if vehicle and (s.legacy or vehicle == s.assignedCars[guest]) then
                    park.vehicle,park.seat = vehicle,getPedOccupiedVehicleSeat(guest)
                end
                s.parked[guest] = park
                if vehicle then removePedFromVehicle(guest) end
                hidden.body,hidden.frozen = guest,false
            end
            setElementCollisionsEnabled(guest,false)
            setElementFrozen(guest,true)
            setElementInterior(guest,interior or 0)
            setElementPosition(guest,x+i*0.5,y,z,true)
            DyomData.set(guest,"dyom:parked",true)   -- actors ignore it (client/actors.lua)
        end
    end
end

-- The host too: GTA loads the world's collision around the player's body, not around the camera, so a cutscene
-- filmed far from the host showed buildings popping in and filmed actors and cars dropping through the ground.
-- When the camera is more than HOST_PARK_RANGE away, the host waits hidden at the camera like the partners and
-- goes back to exactly where they were (back in the car and seat) when the cutscenes end.
local HOST_PARK_RANGE = 80
local function parkHostAtCamera(s, x, y, z, interior)
    local p = s.player
    if not x or not isElement(p) or isPedDead(p) then return false end
    local px,py,pz
    if s.hostPark then px,py,pz = s.hostPark.at[1],s.hostPark.at[2],s.hostPark.at[3]
    else px,py,pz = getElementPosition(p) end
    if not s.hostPark and getDistanceBetweenPoints3D(px,py,pz,x,y,z) < HOST_PARK_RANGE
        and (interior or 0) == getElementInterior(p) then return false end
    local moved = true
    if not s.hostPark then
        local hx,hy,hz = getElementPosition(p)
        local _,_,rz = getElementRotation(p)
        local vehicle = getPedOccupiedVehicle(p)
        s.hostPark = {x=hx,y=hy,z=hz,rot=rz,int=getElementInterior(p),vehicle=vehicle,
            seat=vehicle and getPedOccupiedVehicleSeat(p),alpha=getElementAlpha(p),nametag=isPlayerNametagShowing(p),
            frozen=isElementFrozen(p),slot=getPedWeaponSlot(p),at={x,y,z}}
        if vehicle then
            s.hostPark.rule=s.vehicleRules and s.vehicleRules[p]
            removePedFromVehicle(p)
        end
        setPedWeaponSlot(p,0)
        setElementAlpha(p,0)
        setPlayerNametagShowing(p,false)
        DyomData.set(p,"dyom:parked",true)
    else
        -- the next cutscene films somewhere else: follow the camera (a short hop does not need a reload)
        local at = s.hostPark.at
        moved = getDistanceBetweenPoints3D(at[1],at[2],at[3],x,y,z) >= HOST_PARK_RANGE
        s.hostPark.at = {x,y,z}
    end
    setElementCollisionsEnabled(p,false)
    setElementFrozen(p,true)
    setElementInterior(p,interior or 0)
    setElementPosition(p,x,y,z,true)
    return moved
end

local function returnHost(s)
    local park = s.hostPark
    if not park then return end
    s.hostPark = nil
    local p = s.player
    if not isElement(p) then return end
    DyomData.remove(p,"dyom:parked")
    setElementCollisionsEnabled(p,true)
    setElementInterior(p,park.int)
    setElementAlpha(p,park.alpha or 255)
    setPlayerNametagShowing(p,park.nametag ~= false)
    if isPedDead(p) then return end
    local vehicle = park.vehicle
    if isElement(vehicle) and not isVehicleBlown(vehicle) and park.seat and not getVehicleOccupant(vehicle,park.seat) then
        setElementFrozen(p,false)
        if DyomCore.warpPlayer(s,p,vehicle,park.seat) then
            if park.rule and park.rule.expires>=s.idx then
                s.vehicleRules[p]=park.rule
                if park.rule.driveby then setPedDoingGangDriveby(p,true) end
            end
        else
            setElementPosition(p,park.x,park.y,park.z,true)
        end
    else
        setElementPosition(p,park.x,park.y,park.z,true)
        setElementRotation(p,0,0,park.rot,"default",true)
        -- on foot the cutscene freeze is undone by releaseCutsceneMotion (it runs right after)
        if s.cutsceneElement ~= p then setElementFrozen(p,park.frozen and true or false) end
    end
    if park.slot then setPedWeaponSlot(p,park.slot) end
end

local function returnParkedGuests(s)
    if not s.parked then return end
    local host = s.player
    local hostCar = isElement(host) and getPedOccupiedVehicle(host)
    local i = 0
    for guest,park in pairs(s.parked) do
        s.parked[guest] = nil
        if isElement(guest) then DyomData.remove(guest,"dyom:parked") end
        if isElement(guest) and busy(guest) == s then
            i = i+1
            setElementCollisionsEnabled(guest,true)
            setElementFrozen(guest,false)
            local vehicle = park.vehicle
            if isElement(vehicle) and not isVehicleBlown(vehicle) and not getVehicleOccupant(vehicle,park.seat) then
                setElementInterior(guest,getElementInterior(vehicle))
                DyomCore.warpPlayer(s,guest,vehicle,park.seat)
            end
            if not isPedInVehicle(guest) and isElement(host) then
                local x,y,z = getElementPosition(host)
                local _,_,rz = getElementRotation(host)
                local side = math.rad(rz+90+i*35)
                setElementInterior(guest,getElementInterior(host))
                setElementPosition(guest,x+math.cos(side)*1.5,y+math.sin(side)*1.5,z+0.3,true)
            end
        end
    end
    -- host in a car: the others take its free passenger seats (the rest stand next to it)
    if hostCar and not s.legacy then seatGuests(s,hostCar,getPedOccupiedVehicleSeat(host),true) end
end

local function revealGuests(s)
    for guest in pairs(s.hidden or {}) do revealGuest(s,guest) end
    returnParkedGuests(s)
    releaseRouteFollowers(s)
end

local function hideGuests(s)
    for _,guest in ipairs(s.members or {}) do
        if not s.hidden[guest] then
            local vehicle = getPedOccupiedVehicle(guest)
            local body = not vehicle and guest or nil
            if vehicle and getVehicleController(vehicle) == guest then body = vehicle end
            s.hidden[guest] = {alpha=getElementAlpha(guest),nametag=isPlayerNametagShowing(guest),
                body=body,frozen=body and isElementFrozen(body),slot=getPedWeaponSlot(guest)}
            setPedWeaponSlot(guest,0)
            setElementAlpha(guest,0)
            setPlayerNametagShowing(guest,false)
            if body then setElementFrozen(body,true) end
        end
    end
end

local function releaseCutsceneMotion(s)
    if isElement(s.cutsceneElement) then
        setElementFrozen(s.cutsceneElement,s.cutsceneWasFrozen)
    end
    s.cutsceneElement,s.cutsceneWasFrozen,s.cutsceneBraking = nil,nil,nil
end

local function stopCutsceneMotion(s)
    -- The host waits hidden at the camera (parkHostAtCamera): that freeze belongs to the parking and is undone by
    -- returnHost. Taking the parked, frozen host as the cutscene's element here (the next cutscene after one that
    -- parked a host who was in a car) saved "frozen" as their normal state, and the end of the cutscenes froze
    -- them for good: the player ran on the spot next to their car or bike.
    if s.hostPark then return end
    local vehicle = getPedOccupiedVehicle(s.player)
    local element = s.player
    if vehicle then
        if getVehicleController(vehicle) ~= s.player then return end
        element = vehicle
    end
    if element == s.cutsceneElement then
        if s.cutsceneBraking then
            setElementVelocity(element,0,0,0)
            setElementAngularVelocity(element,0,0,0)
            setElementFrozen(element,true)
            s.cutsceneBraking = nil
        end
        return
    end
    releaseCutsceneMotion(s)
    s.cutsceneElement,s.cutsceneWasFrozen = element,isElementFrozen(element)
    if vehicle and not s.cutsceneWasFrozen then
        local vx,vy,vz = getElementVelocity(vehicle)
        local ax,ay,az = getElementAngularVelocity(vehicle)
        local step = 0
        s.cutsceneBraking = true
        local timer = setTimer(function()
            if running[s.player] ~= s or s.cutsceneElement ~= vehicle or not isElement(vehicle) then return end
            step = step + 1
            local factor = math.max(0,1-step/4)
            setElementVelocity(vehicle,vx*factor,vy*factor,vz*factor)
            setElementAngularVelocity(vehicle,ax*factor,ay*factor,az*factor)
            if step == 4 then
                setElementFrozen(vehicle,true)
                s.cutsceneBraking = nil
            end
        end,50,4)
        s.objTimers[#s.objTimers+1] = timer
        return
    end
    setElementVelocity(element,0,0,0)
    setElementFrozen(element,true)
end

local function failForActor(s,actor)
    if isElement(actor) then
        failMission(s,"Actor has been killed")
    else
        failMission(s,"Actor unavailable.")
    end
end

-- Stops the player animation objective on everyone it was played on.
local function stopPlayerAnimation(s)
    if s.phoneUp then
        if isElement(s.player) then setPedWeaponSlot(s.player,s.phoneSlot) end
        s.phoneUp,s.phoneSlot = nil,nil
    end
    if not s.playerAnimation then return end
    for _,player in ipairs(s.animatedPlayers or {s.player}) do
        if isElement(player) then setPedAnimation(player) end
    end
    s.playerAnimation,s.animatedPlayers,s.carriedAnimation = nil,nil,nil
end

-- Plays a player animation objective on every active player (co-op included).
-- carried: the animation runs into the cutscenes that follow and keeps going until the
-- cutscene sequence ends or another player animation starts (as in DYOM).
local function playPlayerAnimation(s,o,carried)
    stopPlayerAnimation(s)
    local players = activePlayers(s)
    if #players == 0 then players = {s.player} end
    local duration = carried and -1 or o.seconds*1000
    for i,player in ipairs(players) do
        if isPedInVehicle(player) then
            -- an on-foot animation cannot play in a seat; the player keeps sitting
        elseif not setPedAnimation(player,o.block,o.anim,duration,o.animationLoop,false,false,carried and not o.animationLoop) and i == 1 then
            failMission(s,"Animation name or block is invalid.")
            return false
        end
    end
    s.playerAnimation,s.animatedPlayers,s.carriedAnimation = o,players,carried or nil
    if carried then return true end
    after(s,o.seconds*1000,function()
        if s.playerAnimation ~= o then return end
        stopPlayerAnimation(s)
        if o.waitForAnimation and isCurrent(s,o) then advance(s.player) end
    end)
    return true
end

local function startParallel(s,o,mark,destination)
    local tasks = {}
    local function report()
        local lines = {}
        for i,task in ipairs(tasks) do
            lines[i] = ("%s  %s"):format(task.done and "[Done]" or "[  ]",task.label)
        end
        s.lastObjective.parallel = lines
        triggerClientEvent(audience(s),"dyom:parallelStatus",resourceRoot,lines)
    end
    for _,suffix in ipairs({"A","B"}) do
        local name, id = o["task"..suffix],o["ref"..suffix]
        local spec = D.parallelTasks[name]
        local object = spec.group == "objects" and DyomObjects.runEntry(s.player,id)
        local element = spec.group == "objects" and object and object.el or
            (spec.group == "peds" and s.peds[id] or spec.group == "vehicles" and s.vehs[id])
        local task = {spec=spec,object=object,element=element,label=("%s ID %d%s"):format(name,id,
            spec.action == "use" and " (E)" or "")}
        if spec.action=="checkpoint" then
            task.label="Checkpoint "..suffix
            task.point=D.parallelPoint(o,suffix,s.m.start.int)
            task.blip,task.marker=destination(task.point)
        else
            task.blip,task.arrow = mark(element,255,190,80,2.1,0.65)
        end
        tasks[#tasks+1] = task
    end
    local function complete(task)
        task.done = true
        if task.marker and s.snapObjective then s.snapObjective[task.marker]=nil end
        for _,marker in pairs({task.blip,task.arrow,task.marker}) do if isElement(marker) then destroyElement(marker) end end
        report()
    end
    local function nearby(player,element)
        return isElement(element) and getElementInterior(player) == getElementInterior(element)
            and distanceTo(player,element) <= o.size
    end
    s.objectiveInteract = function(player)
        for _,task in ipairs(tasks) do
            if not task.done and task.spec.action == "use" and not isPedInVehicle(player) and nearby(player,task.element) then
                complete(task)
                return true
            end
        end
    end
    report()
    monitor(s,o,function()
        local count = 0
        for _,task in ipairs(tasks) do
            local action,element = task.spec.action,task.element
            if not task.done then
                if task.point then
                    eachParticipant(s,function(player)
                        if not task.done and activeMember(s,player)
                            and atDestination(s,getPedOccupiedVehicle(player) or player,task.point) then complete(task) end
                    end)
                elseif action == "destroy" and ((task.object and task.object.broken)
                    or (isElement(element) and task.spec.group == "peds" and isPedDead(element))) then
                    complete(task)
                elseif not isElement(element) or (task.object and task.object.broken)
                    or (action == "reach" and isPedDead(element)) or (action == "enter" and isVehicleBlown(element)) then
                    failMission(s,"Parallel task target is unavailable: "..task.label)
                    return false
                elseif action == "reach" or action == "enter" then
                    eachParticipant(s,function(player)
                        if not task.done and activeMember(s,player)
                            and (action == "enter" and DyomCore.seatedIn(s,player,element)
                                or action == "reach" and nearby(player,element)) then complete(task) end
                    end)
                end
            end
            if task.done then count = count+1 end
        end
        return count == #tasks
    end)
end

-- Legacy collect objectives encode their effect in the model, in both solo and co-op.
function DyomCore.collectEffect(s,player,model)
    if model == 1240 then
        setElementHealth(player,math.max(getElementHealth(player),D.healthLimit(player)))
    elseif model == 1242 then
        setPedArmor(player,100)
    elseif model == 1247 then
        pickupEffect(s,player,"bribe")
    elseif model == pickupModels.jetpack then
        return pickupEffect(s,player,"jetpack")
    end
end

local function reportInventory(s,recipient)
    local lines = {}
    for id,item in pairs(s.items) do
        lines[#lines+1] = {id=id,name=item.name,carrier=isElement(item.carrier) and getPlayerName(item.carrier) or false}
    end
    table.sort(lines,function(a,b) return a.id < b.id end)
    triggerClientEvent(recipient or audience(s),"dyom:inventory",resourceRoot,lines)
end

local function clearItemDrop(item)
    for _,el in ipairs(item.drop or {}) do if isElement(el) then destroyElement(el) end end
    item.drop = nil
end

local function placeItemDrop(s,item)
    local pos = item.position
    local object = track(s,s.all,createObject(item.model,pos.x,pos.y,pos.z),pos.interior)
    local blip = track(s,s.all,createBlip(pos.x,pos.y,pos.z,0,2,70,220,255,255,0,16383,s.player),pos.interior)
    if isElement(object) then
        setElementFrozen(object,true)
        setElementCollisionsEnabled(object,false)
    end
    item.drop = {}
    if object then item.drop[#item.drop+1] = object end
    if blip then item.drop[#item.drop+1] = blip end
end

local function dropCarriedItems(s,player,position)
    for _,item in pairs(s.items) do
        if item.carrier == player then
            item.carrier, item.position = nil, position
            placeItemDrop(s,item)
        end
    end
    reportInventory(s)
end

-- Whole-mission timer (set in the editor's Settings tab): countdown fails the mission at 0, stopwatch counts up.
local function clockElapsed(s,now)
    local c = s.clock
    if not c then return 0 end
    return ((c.frozen or now or getTickCount()) - c.start) % 4294967296
end

local function clockValue(s)
    local c = s.clock
    if c.mode == "countdown" then return math.max(0,c.total-clockElapsed(s)) end
    return clockElapsed(s)
end

local function sendClock(s)
    local c = s.clock
    if not c then return end
    triggerClientEvent(audience(s),"dyom:missionClock",resourceRoot,c.mode,clockValue(s),c.off and true or false)
end

local function armClock(s)
    local c = s.clock
    if not c then return end
    if isTimer(c.timer) then killTimer(c.timer) end
    c.timer = nil
    if c.mode ~= "countdown" or c.off or c.frozen then return end
    local remaining = c.total-clockElapsed(s)
    if remaining <= 0 then return failMission(s,"The mission time is up.") end
    c.timer = setTimer(function()
        if running[s.player] == s then failMission(s,"The mission time is up.") end
    end,remaining+20,1)
    s.timers[#s.timers+1] = c.timer
end

local function initClock(s,point)
    -- Completion time is independent of the mission's countdown or stopwatch.
    local now = getTickCount()
    if s.m.showMissionTime then s.playStart = now - (point and point.playMs or 0) end
    local saved = point and point.clock
    local m = s.m
    local mode = saved and saved.mode or m.timerMode
    if not mode or mode == "off" then return end
    s.clock = {mode=mode,total=(m.timerSeconds or 600)*1000,off=false,start=now}
    if saved then
        s.clock.total,s.clock.off = saved.total,saved.off
        s.clock.start = now-saved.elapsed
    end
    sendClock(s)
    armClock(s)
end

local function freezeClock(s)
    local c = s.clock
    if not c or c.frozen then return end
    c.frozen = getTickCount()
    if isTimer(c.timer) then killTimer(c.timer) end
end

local function changeClock(s,action,seconds)
    local c = s.clock
    -- "set" starts (or restarts) a countdown with this many seconds left; "stopwatch" starts counting up
    -- when no clock is running. Both work in missions without a timer in Settings (DYOM 8.1 time limit / timer on).
    if action == "set" or action == "stopwatch" then
        if action == "stopwatch" and c and not c.off then return end
        if c and isTimer(c.timer) then killTimer(c.timer) end
        s.clock = {mode=action == "set" and "countdown" or "stopwatch",total=(seconds or 0)*1000,off=false,start=getTickCount()}
        sendClock(s)
        armClock(s)
        return
    end
    if not c or c.mode ~= "countdown" or c.off then return end      -- only affects a countdown mission
    if action == "off" then
        c.off = true
        if isTimer(c.timer) then killTimer(c.timer) end
    elseif action == "add" then
        c.total = c.total+seconds*1000
    elseif action == "remove" then
        c.total = c.total-seconds*1000
    end
    sendClock(s)
    armClock(s)
end

local function missionResult(s)
    local c = s.clock
    local now = c and c.frozen or getTickCount()
    local result = {}
    if s.playStart then result.elapsed = math.floor(((now-s.playStart)%4294967296)/1000) end
    if c and not c.off then
        result[c.mode] = math.floor(clockValue(s)/1000)
    end
    return result
end

function DyomCore.modifyVehicle(car,o)
    if o.integrity >= 0 then setElementHealth(car,D.vehicleHealth(o.integrity)) end
    if o.newPaintjob >= 0 then setVehiclePaintjob(car,o.newPaintjob) end
    if o.lockState ~= "unchanged" then setVehicleLocked(car,o.lockState == "locked") end
    if o.engine ~= "unchanged" then setVehicleEngineState(car,o.engine == "on") end
end

function DyomCore.changeEnvironment(s,o)
    if o.weather >= 0 then s.env.weather = o.weather end
    if o.hour >= 0 then s.env.hour,s.env.minute = o.hour,o.minute end
end

function Assets.subtitle(s,o,duration,prefix)
    local text = (prefix or "")..(o.text or "")
    local translations = Packages.subtitle(s.package,o.subtitleKey)
    s.lastObjective.subtitle = {text=text,translations=translations,prefix=prefix,duration=duration}
    triggerClientEvent(audience(s),"dyom:subtitle",resourceRoot,text,duration,translations,prefix)
end

function beginObjective(s)
    s.objectiveAt = getTickCount()
    local p, m = s.player, s.m
    local o = m.objectives[s.idx]
    if not o or o.type ~= "cutscene" then
        s.cutsceneSequence = nil
        s.filmedWalk = nil
        returnHost(s)
        releaseCutsceneMotion(s)
        revealGuests(s)
        -- an animation carried through the cutscenes ends with the cutscene sequence
        if s.carriedAnimation then stopPlayerAnimation(s) end
    end
    local ok, reason = updateStage(s,s.idx)
    if not ok then return failMission(s,reason) end
    if not o then return finishMission(s) end
    local kind = o.type
    local interior = o.interior or m.start.int
    local car = s.vehs[D.vehicleTargets[kind] and o.target or o.vehicle]
    local actor = s.peds[D.actorTargets[kind] and o.target or nil]
    if isElement(actor) and (kind=="actorTask" or kind=="actorAnimation" or kind=="board"
        or (kind=="stalkActor" and o.route>0)) then
        stopActorActions(s,actor)
        if s.pendingBoard and s.pendingBoard[actor] then
            s.pendingBoard[actor] = nil
            DyomPedSync.cancelBoard(actor)
            DyomData.remove(actor,"dyom:board")
            DyomCore.updateBoarding(s)
        end
    end

    local function cur(el, int)
        return track(s,s.cur,el,int or interior)
    end
    local function mark(el,r,g,b,height,size)
        if not isElement(el) then return end
        if m.legacyInfo and m.legacyInfo.noBlip and m.legacyInfo.noBlip[s.idx] then return end
        local color = D.arrowColors[o.markerColor]
        if color then r,g,b = unpack(color) end
        local blip
        if getElementType(el) == "colshape" then
            local x,y,z = getElementPosition(el)
            blip = createBlip(x,y,z,0,2,r,g,b,255,0,16383,p)
        else
            blip = createBlipAttachedTo(el,0,2,r,g,b,255,0,16383,p)
        end
        blip = cur(blip,getElementInterior(el))
        -- pick-ups decide for themselves who sees their pointers
        if getElementType(el) ~= "colshape" and getElementType(el) ~= "pickup" and DyomEnex then DyomEnex.guide(s,blip) end
        return blip,arrow(s,s.cur,el,height,r,g,b,size)
    end
    local function destination(point)
        local o=point or o
        local legacy = m.legacyInfo
        local hidden = legacy and legacy.noBlip and legacy.noBlip[s.idx] or not legacy and o.blip == false
        local function pointer(r,g,b)
            local blip = cur(createBlip(o.x,o.y,o.z,0,2,r,g,b,255,0,16383,p),o.interior)
            if DyomEnex then DyomEnex.guide(s,blip) end
            return blip
        end
        if o.marker == "invisible" then
            if hidden then return end
            return pointer(255,200,0)
        end
        local marker = o.marker or "cylinder"
        local z = o.z - (marker == "cylinder" and 1 or 0)
        local color = D.arrowColors[o.markerColor] or {255,200,0}
        local made = cur(createMarker(o.x,o.y,z,marker,o.size,color[1],color[2],color[3],145,p),o.interior)
        if isElement(made) then
            s.snapObjective = s.snapObjective or {}
            s.snapObjective[made] = {o=o,z=z}
        end
        if hidden then return nil,made end
        return pointer(color[1],color[2],color[3]),made
    end
    local function liveVehicle()
        if isElement(car) and not isVehicleBlown(car) then return true end
        failMission(s,"The required vehicle was destroyed.")
        return false
    end

    local text = o.text or ""
    local clock = o.timeLimit
    if kind == "countdown" then clock = o.seconds end
    local shown = (kind == "message" or kind == "wait" or kind == "cutscene" or kind == "dialogue" or kind == "playerDialogue" or kind == "phoneCall" or kind == "pager") and "" or text
    triggerClientEvent(audience(s),"dyom:objective",resourceRoot,shown,clock,s.idx,#m.objectives)
    -- Retrying can repeat the same index while a completion message is in flight.
    objectiveTicket = objectiveTicket+1
    s.lastObjective = {ticket=objectiveTicket,text=shown,clock=clock,idx=s.idx,total=#m.objectives,at=getTickCount()}
    if DyomPov then DyomPov.sync(s) end
    if DyomPlayerSequence then DyomPlayerSequence.objective(s) end
    if DyomCarrec and DyomCarrec.timeRate then
        DyomCarrec.timeRate(s.dim,kind=="cutscene" and D.slowRates[o.slowMotion] or 1)
    end
    if (m.music or "") ~= "" and (m.musicMuteFrom or 0) > 0 then
        -- mission music is muted for the objectives from "mute from" up to (not including) "resume at" (0 = to the end)
        local from,to = m.musicMuteFrom,m.musicMuteTo or 0
        s.lastObjective.muted = s.idx >= from and (to == 0 or s.idx < to)
        triggerClientEvent(audience(s),"dyom:musicGate",resourceRoot,s.lastObjective.muted)
    end
    if kind == "retryPoint" then
        triggerClientEvent(audience(s),"dyom:respawnSound",resourceRoot)
    elseif (o.sound or "") ~= "" then
        triggerClientEvent(audience(s),"dyom:objectiveSound",resourceRoot,Packages.source(s.package,o.sound),o.soundVolume or 50,o.soundLoop == true)
    end
    local function markPickups(ids)
        local function markOne(id)
            local pickup = s.pickups[id]
            if isElement(pickup) and (s.personalPickups or not s.collected[id]) then
                local blip,pointer = mark(pickup,0,200,255,0.9,0.35)
                local pointers = {}
                if blip then pointers[#pointers+1] = blip end
                if pointer then pointers[#pointers+1] = pointer end
                s.pickupPointers[pickup] = pointers
                if s.personalPickups then
                    eachParticipant(s,function(player)
                        if hasPickups(s,{id},player) then
                            for _,element in ipairs(pointers) do setElementVisibleTo(element,player,false) end
                        end
                    end)
                end
            end
        end
        for _,id in ipairs(ids) do markOne(id) end
        s.markDrop = function(dropped)
            for _,id in ipairs(ids) do
                if id == dropped then return markOne(id) end
            end
        end
    end
    local lastWaiting
    local function teamReady(ready)
        local waiting,arrived = {},0
        eachParticipant(s,function(player)
            if s.downed and s.downed[player] then return end
            if ready(player) then arrived=arrived+1
            else waiting[#waiting+1] = getPlayerName(player) end
        end)
        if #waiting == 0 then return arrived > 0 end
        local text = arrived > 0 and ("Waiting for: " .. table.concat(waiting,", ")) or ""
        if text ~= lastWaiting and (lastWaiting or text ~= "") then
            s.lastObjective.waiting=text
            triggerClientEvent(audience(s),"dyom:teamWaiting",resourceRoot,text)
        end
        lastWaiting = text
        return false
    end
    if kind=="keyInput" then
        local letters=o.inputMode=="Type letters"
        local input={ticket=s.lastObjective.ticket,letters=letters,value=letters and o.inputLetters or o.inputKey,
            reveal=not letters or o.showLetters}
        s.lastObjective.input=input
        triggerClientEvent(audience(s),"dyom:keyInput",resourceRoot,input)
    elseif kind == "retryPoint" then
        captureRetryPoint(s,o)
        after(s,100,function() advance(p) end,s.objTimers)
    elseif kind == "parallel" then
        startParallel(s,o,mark,destination)
    elseif kind == "missionItemCollect" then
        local object = cur(createObject(o.itemModel,o.x,o.y,o.z))
        if not object then return failMission(s,"Could not create the mission item.") end
        setElementFrozen(object,true)
        setElementCollisionsEnabled(object,false)
        mark(object,70,220,255,0.65,0.3)
        monitor(s,o,function()
            eachParticipant(s,function(player)
                if not s.items[o.itemId] and activeMember(s,player) and not isPedInVehicle(player)
                    and atDestination(s,player,o) then
                    s.items[o.itemId] = {name=o.itemName,model=o.itemModel,carrier=player}
                    reportInventory(s)
                end
            end)
            return s.items[o.itemId] ~= nil
        end)
    elseif kind == "missionItemDeliver" then
        destination()
        monitor(s,o,function()
            local item = s.items[o.itemId]
            if not item then failMission(s,"The required mission item is missing."); return false end
            local carrier = item.carrier
            if not activeMember(s,carrier) or not atDestination(s,carrier,o) then return false end
            if o.consumeItem then s.items[o.itemId] = nil end
            reportInventory(s)
            return true
        end)
    elseif kind == "checkpoint" then
        destination()
        local ids = D.ids(o.pickups,s.legacy and 50 or MAX_PICKUPS)
        markPickups(ids)
        local arrived = {}
        local required = m.legacyInfo and m.legacyInfo.markerCars and m.legacyInfo.markerCars[s.idx]
        local returnBlip,returnArrow,away
        monitor(s,o,function()
            if required and (not isElement(s.vehs[required]) or isVehicleBlown(s.vehs[required])) then
                return failMission(s,"The mission vehicle was destroyed.")
            end
            if required and activeMember(s,p) and not arrived[s.playerNumbers[p]] then
                if not DyomCore.seatedIn(s,p,s.vehs[required]) then
                    if not away then
                        away=true
                        msg(p,"Return to the mission vehicle.")
                        returnBlip,returnArrow=mark(s.vehs[required],100,255,120,2.4)
                    end
                elseif away then
                    away=false
                    if isElement(returnBlip) then destroyElement(returnBlip) end
                    if isElement(returnArrow) then destroyElement(returnArrow) end
                end
            end
            local function reached(player)
                local slot = s.playerNumbers[player]
                if arrived[slot] then return true end
                if not hasPickups(s,ids,player) then return false end
                local subject = getPedOccupiedVehicle(player)
                if required and (player==p or subject==s.vehs[required]) then
                    if subject~=s.vehs[required] or not DyomCore.seatedIn(s,player,subject) then return false end
                elseif o.inVehicle then
                    local driver = subject and getVehicleController(subject)
                    if not driver or busy(driver) ~= s then return false end
                end
                arrived[slot] = atDestination(s,subject or player,o)
                return arrived[slot]
            end
            if required and not activeMember(s,p) then return false end
            if not teamReady(reached) then return false end
            DyomCore.creditAbsent(s,ids,#ids)
            if o.saveRetryPoint then captureRetryPoint(s,o) end
            return true
        end)
    elseif kind == "collectSet" then
        local ids = D.ids(o.pickups,s.legacy and 50 or MAX_PICKUPS)
        markPickups(ids)
        local need = (o.needed or 0) > 0 and math.min(o.needed,#ids) or #ids
        local shown = {}
        local function showCounter(player)
            if o.counter == false then return end
            local text = ("%d/%d"):format(math.min(countPickups(s,ids,player),need),need)
            if shown[player] ~= text then
                shown[player] = text
                triggerClientEvent(player,"dyom:objectiveCounter",resourceRoot,text)
            end
        end
        eachParticipant(s,showCounter)
        monitor(s,o,function()
            eachParticipant(s,showCounter)
            if not teamReady(function(player) return countPickups(s,ids,player) >= need end) then return false end
            DyomCore.creditAbsent(s,ids,need)
            return true
        end)
    elseif kind == "collect" and (s.personalPickups or (o.weapon <= 0 and o.model == pickupModels.jetpack)) then
        local collected = {}
        local shape = personalPickup(s,s.cur,{claimed=collected,x=o.x,y=o.y,z=o.z,interior=interior,
            kind=o.weapon > 0 and "weapon" or "object",model=o.model,weapon=o.weapon,ammo=o.ammo},
            function(player)
                if o.weapon <= 0 then return DyomCore.collectEffect(s,player,o.model) end
            end)
        if not shape then return failMission(s,"Could not create the objective pick-up.") end
        local blip,pointer = mark(shape,0,200,255,0.9,0.35)
        s.pickupPointers[shape] = {}
        if blip then table.insert(s.pickupPointers[shape],blip) end
        if pointer then table.insert(s.pickupPointers[shape],pointer) end
        monitor(s,o,function() return teamReady(function(player) return collected[s.playerNumbers[player]] end) end)
    elseif kind == "collect" then
        local pk
        if o.weapon > 0 then
            pk = cur(createPickup(o.x,o.y,o.z,2,o.weapon,3600000,o.ammo))
        else
            pk = cur(createPickup(o.x,o.y,o.z,3,o.model,3600000))
        end
        if not pk then return failMission(s,"Invalid pick-up model.") end
        local shape = getElementColShape(pk)
        if shape then setElementInterior(shape,interior); setElementDimension(shape,s.dim) end
        mark(pk,0,200,255,0.9,0.35)
        local claimed = false
        local function allowed(player)
            return not claimed and activeMember(s,player) and isCurrent(s,o) and not isPedInVehicle(player)
                and getElementDimension(player) == s.dim and getElementInterior(player) == interior
        end
        if o.weapon > 0 then
            offerWeapon(s,pk,o.weapon,function(player)
                if not allowed(player) or usePickup(pk,player) == false then return end
                DyomTrunk.replaceVariant(player,getSlotFromWeapon(o.weapon))
                claimed = true
                after(s,100,function() if isCurrent(s,o) then advance(p) end end,s.objTimers)
            end)
        end
        addEventHandler("onPickupHit",pk,function(player)
            if o.weapon > 0 then
                cancelEvent()
                if allowed(player) then hintWeapon(player,pk) end
                return
            end
            if allowed(player) then
                claimed = true
                DyomCore.collectEffect(s,player,o.model)
                after(s,100,function() if isCurrent(s,o) then advance(p) end end,s.objTimers)
            else
                cancelEvent()
            end
        end)
    elseif kind == "approach" then
        if not isElement(actor) or isPedDead(actor) then return failForActor(s,actor) end
        mark(actor,255,200,0,2.4)
        monitor(s,o,function()
            if not isElement(actor) or isPedDead(actor) then
                failForActor(s,actor)
                return false
            end
            -- co-op: every standing player has to come close
            local ax,ay,az = getElementPosition(actor)
            return teamReady(function(player)
                if not activeMember(s,player) then return false end
                if getElementInterior(player) ~= getElementInterior(actor) then return false end
                local px,py,pz = getElementPosition(player)
                return getDistanceBetweenPoints3D(px,py,pz,ax,ay,az) <= o.radius
            end)
        end)
    elseif kind == "kill" then
        s.targets = D.ids(o.actors,s.legacy and 200 or MAX_PEDS)
        local pending={}
        if #s.targets == 0 then
            if o.target > 0 then
                s.targets[1] = o.target
            else
                for i,row in ipairs(m.peds) do
                    if D.inStage(row,s.idx) then
                        if D.enemyMatch(actorGroup(s,i),o.enemyGroup) then s.targets[#s.targets+1] = i
                        elseif s.actorActions[s.peds[i]] then pending[i]=true end
                    end
                end
            end
        end
        local function markTarget(id)
            local ped = s.peds[id]
            if isElement(ped) and not isPedDead(ped) then
                local blip, pointer = mark(ped,255,40,40,2.4)
                addEventHandler("onPedWasted",ped,function()
                    if isElement(blip) then destroyElement(blip) end
                    if isElement(pointer) then destroyElement(pointer) end
                end)
            end
        end
        for _,id in ipairs(s.targets) do markTarget(id) end
        monitor(s,o,function()
            -- A delayed change on this very objective must happen before the
            -- empty target list can count as a victory.
            for id in pairs(pending) do
                local state=s.actorActions[s.peds[id]]
                if D.enemyMatch(actorGroup(s,id),o.enemyGroup) then
                    pending[id]=nil
                    s.targets[#s.targets+1]=id
                    markTarget(id)
                elseif not state or (state.startAt or 0)>s.idx or not D.queuedEnemy(state.steps,
                    state.index+(state.current and 0 or 1),o.enemyGroup,s.idx) then
                    pending[id]=nil
                end
            end
            return not next(pending) and targetsDead(s,o)
        end)
    elseif kind == "enter" or kind == "deliver" then
        if not liveVehicle() then return end
        mark(car,100,255,120,2.4)
        if kind == "deliver" then destination() end
        monitor(s,o,function()
            if not liveVehicle() then return false end
            if s.legacy and kind=="enter" then
                if not activeMember(s,p) or not DyomCore.seatedIn(s,p,car) then return false end
                watchVehicle(s,o,car,true,p)
                return true
            end
            local driver = getVehicleController(car)
            if not activeMember(s,driver) or not DyomCore.seatedIn(s,driver,car,0) then return false end
            watchVehicle(s,o,car,kind == "enter",driver)
            return kind == "enter" or atDestination(s,car,o)
        end)
    elseif kind == "destroy" or kind == "damage" then
        if not isElement(car) then return failMission(s,"Vehicle unavailable.") end
        mark(car,255,40,40,2.5)
        monitor(s,o,function()
            if not isElement(car) then return false end
            if kind == "destroy" then return isVehicleBlown(car) end
            return isVehicleBlown(car) or getElementHealth(car) <= D.vehicleHealth(o.threshold)
        end)
    elseif kind == "photo" or kind == "photoDeadActor" then
        local target = kind == "photo" and car or actor
        local function available()
            if kind == "photo" then return liveVehicle() end
            if isElement(target) then return true end
            failMission(s,"The required actor is unavailable.")
            return false
        end
        if not available() then return end
        mark(target,100,210,255,kind == "photo" and 2.5 or 1.2)
        s.photoTaken = nil
        s.lastObjective.photoTarget = target
        s.lastObjective.maximum = o.maximum
        triggerClientEvent(audience(s),"dyom:photoTarget",resourceRoot,target,s.idx,o.maximum)
        monitor(s,o,function() return available() and s.photoTaken == s.idx end)
    elseif kind == "stalkVehicle" or kind == "stalkActor" then
        local target = kind == "stalkVehicle" and car or actor
        local function targetGone()
            if kind == "stalkActor" then
                if isElement(target) and not isPedDead(target) then return false end
                failForActor(s,target)
            else
                if isElement(target) and not isVehicleBlown(target) then return false end
                failMission(s,"The target is gone.")
            end
            return true
        end
        if targetGone() then return end
        if not startTailRoute(s,target,kind == "stalkVehicle",o.route) then
            return failMission(s,"Moving tail targets need a free driver's seat or a pedestrian on foot.")
        end
        mark(target,255,190,70,kind == "stalkVehicle" and 2.5 or 2.4)
        local suspicion, followed, last = 0,0,getTickCount()
        monitor(s,o,function()
            if targetGone() then return false end
            local now = getTickCount()
            local dt = math.min(1000,now-last)
            last = now
            -- co-op: the player closest to the target is the one tailing it
            local tailer,distance = nearestPlayer(s,target)
            if not activeMember(s,tailer) then return false end
            if distance < o.minimum then suspicion = suspicion + dt / 45
            elseif distance > o.maximum then suspicion = suspicion + dt / 65
            else
                followed = followed + dt
                suspicion = math.max(0,suspicion - dt / 70)
            end
            triggerClientEvent(audience(s),"dyom:tail",resourceRoot,math.min(100,suspicion),math.min(1,followed/(o.seconds*1000)),
                distance < o.minimum and "Too close - risk of detection" or (distance > o.maximum and "Too far - risk of losing target" or "Keep this distance"))
            if suspicion >= 100 then failMission(s,"You lost the target or got spotted."); return false end
            return followed >= o.seconds * 1000
        end,250)
    elseif kind == "warp" then
        monitor(s,o,function() return warpPlayers(s,o) end)
    elseif kind == "board" then
        if not liveVehicle() then return end
        local subject = actor
        local function subjectUnavailable()
            if isElement(subject) and not isPedDead(subject) then return false end
            failForActor(s,subject)
            return true
        end
        if subjectUnavailable() then return end
        local function enterVehicle()
            if not isCurrent(s,o) then return end
            if not liveVehicle() then return end
            if subjectUnavailable() then return end
            if getPedOccupiedVehicle(subject) ~= car or getPedOccupiedVehicleSeat(subject) ~= o.seat then
                if getVehicleOccupant(car,o.seat) then failMission(s,"The selected seat is occupied."); return end
                if isPedInVehicle(subject) then removePedFromVehicle(subject) end
                setElementInterior(subject,getElementInterior(car))
                if not DyomPedSync.boardActor(subject,car,o.seat) then failMission(s,"Cannot enter this vehicle."); return end
            end
            advance(p)
        end
        if o.entrySpeed ~= "instant" and getPedOccupiedVehicle(subject) ~= car then
            if isPedInVehicle(subject) then return failMission(s,"Actor must leave their vehicle first.") end
            if getElementInterior(subject) ~= getElementInterior(car) then return failMission(s,"Actor and vehicle are in different interiors.") end
            if getVehicleOccupant(car,o.seat) then return failMission(s,"The selected seat is occupied.") end
            local board = {vehicle=car,speed=o.entrySpeed,seat=o.seat}
            DyomData.set(subject,"dyom:board",board)
            if o.waitForBoarding == false then
                s.pendingBoard = s.pendingBoard or {}
                s.pendingBoard[subject] = {vehicle=car,seat=o.seat,speed=o.entrySpeed}
                return advance(p)
            end
            s.boardActor = subject
            monitor(s,o,function()
                if not liveVehicle() then return false end
                if subjectUnavailable() then return false end
                if getVehicleOccupant(car,o.seat) then return failMission(s,"The selected seat is occupied.") end
                if DyomPedSync.atDoor(subject,car,o.seat)
                    and DyomPedSync.readyToBoard(subject,car,o.seat) then enterVehicle() end
                return false
            end)
        elseif o.waitForBoarding == false then
            enterVehicle()
        else
            after(s,100,enterVehicle,s.objTimers)
        end
    elseif kind == "gunner" then
        releaseGlue(s)
        local g = randomPlayer(s)   -- co-op: a random player mans the gun
        if o.gunnerAction == "mount" then
            local anchor,target
            if o.gunnerAnchor == "ground" then
                -- an invisible, frozen object marks the spot; the player is attached to it
                anchor = createObject(1239,o.gunnerGX,o.gunnerGY,o.gunnerGZ+1)
                if not anchor then return failMission(s,"Cannot create the gunner position.") end
                setElementAlpha(anchor,0)
                setElementCollisionsEnabled(anchor,false)
                setElementFrozen(anchor,true)
                setElementInterior(anchor,getElementInterior(g))
                setElementDimension(anchor,s.dim)
                target = anchor
                if isPedInVehicle(g) then removePedFromVehicle(g) end
                setElementPosition(g,o.gunnerGX,o.gunnerGY,o.gunnerGZ+1)
                if not attachElements(g,anchor,0,0,0,0,0,o.gunnerRz) then
                    destroyElement(anchor)
                    return failMission(s,"Cannot mount the player here.")
                end
            else
                if not liveVehicle() then return end
                target = car
                if isPedInVehicle(g) then removePedFromVehicle(g) end
                setElementInterior(g,getElementInterior(car))
                if not attachElements(g,car,o.gunnerX,o.gunnerY,o.gunnerZ,0,0,o.gunnerRz) then
                    return failMission(s,"Cannot mount the player on this vehicle.")
                end
            end
            if o.gunnerWeapon > 0 then
                giveWeapon(g,o.gunnerWeapon,o.gunnerAmmo,true)
                setPedWeaponSlot(g,getSlotFromWeapon(o.gunnerWeapon))
            end
            s.glue = {player=g,gunner=true,alpha=getElementAlpha(g),anchor=anchor}
            setElementAlpha(g,0)   -- the gunner is invisible; only the aim crosshair and the shots are seen
            triggerClientEvent(g,"dyom:gunner",resourceRoot,target)
        end
        after(s,100,function() advance(p) end,s.objTimers)
    elseif kind == "glue" then
        releaseGlue(s)
        local g = randomPlayer(s)   -- co-op: a random player is glued
        if o.glueAction == "attach" then
            if not liveVehicle() then return end
            if isPedInVehicle(g) then removePedFromVehicle(g) end
            setElementInterior(g,getElementInterior(car))
            if not attachElements(g,car,o.glueX,o.glueY,o.glueZ,o.glueRx,o.glueRy,o.glueRz) then
                return failMission(s,"Cannot glue the player to this vehicle.")
            end
            s.glue = {player=g,locked=o.glueLock}
            if o.glueLock then toggleAllControls(g,false,true,false) end
            if (o.block or "") ~= "" then
                if not setPedAnimation(g,o.block,o.anim,-1,true,false,false,false) then
                    return failMission(s,"Animation name or block is invalid.")
                end
                s.glue.animated = true
            end
        end
        after(s,100,function() advance(p) end,s.objTimers)
    elseif kind == "teleport" then
        -- co-op players with a place or a skin of their own (DyomCoopPlayers in modules/options.lua), by player number
        local team = DyomCoopPlayers.read(o.coopPlayers) or {}
        -- Only spread the team outdoors. Interior spawn points can be right beside a wall.
        local function spot(number)
            local own,i = team[number],number-1
            if own and own.x then return own.x,own.y,own.z,own.rot,own.interior end
            if i == 0 or interior ~= 0 then return o.x,o.y,o.z,o.rot,interior end
            local r = math.rad(o.rot)
            local d = 1.4*math.ceil(i/2)*((i % 2 == 1) and 1 or -1)   -- right of the facing, then left
            return o.x+math.cos(r)*d,o.y+math.sin(r)*d,o.z,o.rot,interior
        end
        local function place(player,i)
            if not isElement(player) then return end
            if s.glue and s.glue.player == player then releaseGlue(s) end
            releaseRouteFollower(s,player)
            if isElementAttached(player) then detachElements(player) end
            if isPedInVehicle(player) then removePedFromVehicle(player) end
            if s.lastSeen then s.lastSeen[player] = nil end
            local x,y,z,rot,interior = spot(i)
            local doorway = getElementInterior(player) ~= interior
            setElementInterior(player,interior,x,y,z)
            setElementPosition(player,x,y,z,true)
            setElementRotation(player,0,0,rot,"default",true)
            if doorway then
                setElementVelocity(player,0,0,0)
                triggerClientEvent(player,"dyom:doorLanding",resourceRoot,x,y,z,interior,s.dim)
            end
        end
        local function placeAll()
            place(p,1)
            for i,guest in ipairs(s.members or {}) do place(guest,s.playerNumbers[guest] or i+1) end
        end
        after(s,150,function()
            if not isCurrent(s,o) then return end
            placeAll()
            -- Keep the same choice format as lobby skins for retries and late rejoins.
            local changeSkin = (o.skin or -1) >= 0
            if changeSkin then s.teleportSkin,s.teleportSkins = o.customModel and {customModel=o.customModel} or o.skin,{} end
            for number,own in pairs(team) do
                if own.skin then
                    s.teleportSkins = s.teleportSkins or {}
                    s.teleportSkins[number] = DyomCoopPlayers.pick(own)
                end
            end
            -- DYOM's teleport also hands out a weapon and sets the health, for every player here
            eachParticipant(s,function(player)
                if not isElement(player) or isPedDead(player) then return end
                local own = team[s.playerNumbers[player]]
                local look = own and own.skin and own or changeSkin and o
                if look then
                    if getElementModel(player) ~= look.skin then
                        setElementModel(player,look.skin)
                        if look.skin==0 then dressPlayer(s,player) end
                    end
                    DyomData.set(player,"dyom:missionModel",look.customModel and {s.dim,look.customModel,look.skin} or nil)
                end
                if (o.teleportWeapon or 0) > 0 then giveWeapon(player,o.teleportWeapon,o.teleportAmmo or 100,true) end
                if (o.teleportHealth or 0) > 0 then setStartHealth(player,o.teleportHealth) end
            end)
            -- a second pass for anyone the first one missed (a player leaving a car can ignore a move
            -- sent in the same moment)
            local following = s.idx+1
            after(s,450,function()
                if s.idx~=following or s.failed or s.done then return end
                for i,guest in ipairs(s.members or {}) do
                    if isElement(guest) and activeMember(s,guest) and not isPedInVehicle(guest)
                        and not isElementAttached(guest) and not s.hidden[guest] then
                        local number = s.playerNumbers[guest] or i+1
                        local x,y,z,_,interior = spot(number)
                        local gx,gy,gz = getElementPosition(guest)
                        if getElementInterior(guest) ~= interior or getDistanceBetweenPoints3D(x,y,z,gx,gy,gz) > 6 then
                            place(guest,number)
                        end
                    end
                end
            end,s.timers)
            advance(p)
        end,s.objTimers)
    elseif kind == "actorAnimation" then
        if not isElement(actor) or isPedDead(actor) then return failForActor(s,actor) end
        if not actorAnimation(actor,o.block,o.anim,o.seconds*1000,o.animationLoop,false,false,o.animationLoop) then
            return failMission(s,"Animation name or block is invalid.")
        end
        DyomData.set(actor,"dyom:scriptedAnim",true)
        s.animationActor = actor
        after(s,o.seconds*1000,function() advance(p) end,s.objTimers)
    elseif kind == "animation" then
        local nextObjective = m.objectives[s.idx+1]
        if not o.waitForAnimation and nextObjective and nextObjective.type == "cutscene" then
            s.cinematicAnimation = o
        elseif not playPlayerAnimation(s,o) then
            return
        end
        if not o.waitForAnimation then after(s,50,function() advance(p) end,s.objTimers) end
    elseif kind == "phoneCall" then
        local who = (o.caller or "") ~= "" and ("~y~"..o.caller.."~s~: ") or ""
        local nextCall = m.objectives[s.idx+1] and m.objectives[s.idx+1].type == "phoneCall"
        local free = not o.phoneLock
        local function talk()
            if isPedInVehicle(p) then return end
            setPedAnimation(p,"ped","phone_talk",-1,true,false,free,false)
        end
        local function finish()
            if not isCurrent(s,o) then return end
            if nextCall then
                -- consecutive phone calls: keep the phone up
                advance(p)
            else
                if isPedInVehicle(p) then
                    stopPlayerAnimation(s)
                    return advance(p)
                end
                setPedAnimation(p,"ped","phone_out",1400,false,false,free,false)
                after(s,1400,function()
                    if s.playerAnimation == o then stopPlayerAnimation(s) end
                    if isCurrent(s,o) then advance(p) end
                end,s.objTimers)
            end
        end
        if isPedInVehicle(p) then
            if s.phoneUp then stopPlayerAnimation(s) end
            Assets.subtitle(s,o,o.seconds*1000,who)
            after(s,o.seconds*1000,function() if isCurrent(s,o) then advance(p) end end,s.objTimers)
        else
            local lead = s.phoneUp and 0 or 1400
            Assets.subtitle(s,o,o.seconds*1000+lead,who)
            if s.animatedPlayers then stopPlayerAnimation(s) end
            s.playerAnimation = o
            if not s.phoneUp then s.phoneSlot = getPedWeaponSlot(p) end
            setPedWeaponSlot(p,0)
            s.phoneUp = true
            if lead > 0 then setPedAnimation(p,"ped","phone_in",lead,false,false,free,true) end
            after(s,lead,function()
                if not isCurrent(s,o) then return end
                talk()
                after(s,o.seconds*1000,finish,s.objTimers)
            end,s.objTimers)
        end
    elseif kind == "missionTimer" then
        changeClock(s,o.timerAction,o.timerSeconds)
        after(s,150,function() advance(p) end,s.objTimers)
    elseif kind == "money" then
        -- The player's own money is never reduced. Gains and costs are summed up and applied to the payout at the end
        -- (only rewarded missions pay anything), so authors cannot drain players and retries cannot farm money.
        local change = (o.moneyAction == "take" and -1 or 1) * o.moneyAmount
        s.moneyNet = (s.moneyNet or 0) + change
        msg(p,("Mission money: %s$%d (total %s$%d%s)"):format(change < 0 and "-" or "+",math.abs(change),
            s.moneyNet < 0 and "-" or "+",math.abs(s.moneyNet),s.pays and ", added to the reward when the mission is passed" or ", test run: nothing is paid"))
        after(s,150,function() advance(p) end,s.objTimers)
    elseif kind == "stripWeapons" then
        eachParticipant(s,function(player) if isElement(player) then takeAllWeapons(player); DyomTrunk.setVariants(player,nil) end end)
        after(s,150,function() advance(p) end,s.objTimers)
    elseif kind == "pager" then
        local pager = {text=text,skin=o.pagerSkin,duration=o.seconds*1000,translations=Packages.subtitle(s.package,o.subtitleKey)}
        s.lastObjective.pager = pager
        triggerClientEvent(audience(s),"dyom:pager",resourceRoot,pager,0)
        after(s,pager.duration,function() advance(p) end,s.objTimers)
    elseif kind == "playerDialogue" then
        triggerClientEvent(audience(s),"dyom:actorDialogue",resourceRoot,p,o.text,o.seconds,Packages.subtitle(s.package,o.subtitleKey))
        after(s,o.seconds*1000,function() advance(p) end,s.objTimers)
    elseif kind == "dialogue" or kind == "actorTask" then
        if not isElement(actor) or isPedDead(actor) then return failForActor(s,actor) end
        if kind == "dialogue" then
            triggerClientEvent(audience(s),"dyom:actorDialogue",resourceRoot,actor,o.text,o.seconds,Packages.subtitle(s.package,o.subtitleKey))
        else
            if tostring(o.task):sub(1,5) == "drive" then
                local car = getPedOccupiedVehicle(actor)
                if car and getVehicleOccupant(car,0) == actor then setElementSyncer(car,s.player,true) end
            end
            if o.task == "clear" then DyomData.remove(actor,"dyom:task")
            else DyomData.set(actor,"dyom:task",{mode=o.task,path=D.waypoints(o.path),objective=s.idx,
                loop=o.patrolLoop,speed=o.patrolSpeed,followDistance=o.followDistance}) end
        end
        after(s,kind == "dialogue" and o.seconds*1000 or 150,function() advance(p) end,s.objTimers)
    elseif kind == "playerRoute" then
        local points = D.waypoints(o.path)
        if not points or #points < 1 then return failMission(s,"The player route has no waypoints.") end
        local last = points[#points]
        local timedOut = false
        if (o.timeout or 0) > 0 then after(s,o.timeout*1000,function() timedOut = true end,s.objTimers) end
        local routeData = {ticket=s.lastObjective.ticket,points=points,speed=o.speed,lock=o.lockPlayer ~= false,objective=s.idx}
        local nextObjective = m.objectives[s.idx+1]
        if not o.waitForRoute and nextObjective and nextObjective.type == "cutscene" then
            -- the walk is filmed: it starts together with the cutscene that follows
            s.cinematicRoute = routeData
            after(s,50,function() advance(p) end,s.objTimers)
            return
        end
        -- co-op: only the host walks the route; the others ride along hidden
        triggerClientEvent(p,"dyom:playerRoute",resourceRoot,routeData)
        attachRouteFollowers(s)
        monitor(s,o,function()
            if timedOut then return true end
            if isPedInVehicle(p) then return true end
            if s.routeArrived == s.idx then return true end   -- the player's game walked the whole route
            if #points > 1 then return false end  -- only the client has seen the intermediate waypoints
            local x,y,z = getElementPosition(p)
            return getDistanceBetweenPoints2D(x,y,last[1],last[2]) <= 2 and math.abs(z-(last[3] or z)) < 3
        end)
    elseif kind == "vehicleRoute" then
        if not liveVehicle() then return end
        local route = o.routeAction == "drive" and o or nil
        -- A generated route driver would take the approaching actor's seat.
        local driver,actor
        for ped,board in pairs(s.pendingBoard or {}) do
            if board.vehicle == car and board.seat == 0 then driver,actor = board,ped; break end
        end
        -- Track this specific run, including a start deferred until the driver boards.
        local wait = route and o.waitForRoute and {}
        if driver then driver.route,driver.wait = route,wait end
        if not (driver and route) and not setVehicleRoute(s,car,route,wait) then
            return failMission(s,"Could not start the vehicle route. Seat a living actor as its driver.")
        end
        if wait then
            monitor(s,o,function()
                if not liveVehicle() then return false end
                local active = wait.route
                if active and active.completed then return true end
                if not active and driver and s.pendingBoard[actor] == driver then return false end
                if not active or s.vehicleRoutes[car] ~= active then
                    failMission(s,"The vehicle route was interrupted.")
                    return false
                end
                return not active.robot and DyomCarrec.completedLap(car)
            end)
        else
            after(s,150,function() advance(p) end,s.objTimers)
        end
    elseif kind == "changeEnvironment" then
        DyomCore.changeEnvironment(s,o)
        triggerClientEvent(audience(s),"dyom:env",resourceRoot,o.weather,o.hour,o.minute)
        after(s,150,function() advance(p) end,s.objTimers)
    elseif kind == "modifyVehicle" then
        if not liveVehicle() then return end
        DyomCore.modifyVehicle(car,o)
        after(s,150,function() advance(p) end,s.objTimers)
    elseif kind == "cutscene" then
        if s.cinematicSeat then
            local action=s.cinematicSeat
            s.cinematicSeat=nil
            s.filmedWalk=true
            releaseCutsceneMotion(s)
            DyomLegacy.startSeat(s,action,p,o)
            if s.failed then return end
        end
        -- a filmed walk must not freeze the player (also in the cutscenes after the one it started with)
        -- (so must a walk or jump of the player's sequence: frozen, the player walked on the spot)
        if s.cinematicRoute or s.filmedWalk or (DyomPlayerSequence and DyomPlayerSequence.moving(s)) then
            releaseCutsceneMotion(s)
        else
            stopCutsceneMotion(s)
        end
        hideGuests(s)
        local subject = D.cameraActorModes[o.mode] and s.peds[o.target] or nil
        -- the other players wait (hidden) at the camera, so their game loads the filmed area
        local playerShot = o.mode == "player first person" or o.mode == "player third person"
        local filmed = subject or (playerShot and p) or nil
        local spot
        if isElement(filmed) then
            local x,y,z = getElementPosition(filmed)
            spot = {x,y,z+2,getElementInterior(filmed)}
        elseif tonumber(o.cx) and (math.abs(o.cx)+math.abs(o.cy or 0)) > 0 then
            spot = {o.cx,o.cy,o.cz,(o.cameraInterior or -1) >= 0 and o.cameraInterior or getElementInterior(p)}
        end
        local loadFirst = false
        if spot then
            parkGuestsAtCamera(s,spot[1],spot[2],spot[3],spot[4])
            -- the host films itself or walks a filmed route: it stays; otherwise it waits at the camera too
            if not playerShot and not s.cinematicRoute and not s.filmedWalk and not (s.glue and s.glue.player == p)
                and not (DyomPlayerSequence and DyomPlayerSequence.playing(s)) then
                loadFirst = parkHostAtCamera(s,spot[1],spot[2],spot[3],spot[4])
            end
        end
        -- A hold can span several short shots. Scope it to this run of consecutive
        -- cutscenes, while a tap still belongs to exactly one objective ticket.
        if not s.cutsceneSequence then
            local tail = s.idx
            while m.objectives[tail+1] and m.objectives[tail+1].type == "cutscene" do tail = tail+1 end
            s.cutsceneSequence = {ticket=s.lastObjective.ticket,last=tail}
        end
        local shot = {ticket=s.lastObjective.ticket,loadFirst=loadFirst or nil,
            sequence=s.cutsceneSequence.ticket,lastShot=s.cutsceneSequence.last,
            mode=o.mode,seconds=o.seconds,fov=o.fov,endFov=o.endFov,cameraPath=o.mode=="linear" and o.cameraPath or nil,
            smooth=o.smooth,bars=o.bars,fade=o.fade,shake=o.shake,shakeSeconds=o.shakeSeconds,slow=D.slowRates[o.slowMotion] or 1,text=o.text,translations=Packages.subtitle(s.package,o.subtitleKey),objective=s.idx,
            cx=o.cx,cy=o.cy,cz=o.cz,lx=o.lx,ly=o.ly,lz=o.lz,
            ex=o.ex,ey=o.ey,ez=o.ez,elx=o.elx,ely=o.ely,elz=o.elz,
        }
        local last = s.lastObjective
        last.shot,last.subject,last.spot,last.shotAt = shot,subject,spot,getTickCount()
        triggerClientEvent(audience(s),"dyom:cutscene",resourceRoot,shot,subject or false,p)
        if s.cinematicRoute then
            local walk = s.cinematicRoute.legacyWalk
            if walk then
                -- legacy DYOM walk / run / sprint / crouch route (server_legacy.lua)
                triggerClientEvent(p,"dyom:legacyWalk",resourceRoot,walk.points,walk.gait,walk.id,walk.timeout,true)
            else
                s.cinematicRoute.cutscene = s.idx
                s.cinematicRoute.cinematic = true
                triggerClientEvent(p,"dyom:playerRoute",resourceRoot,s.cinematicRoute)
            end
            attachRouteFollowers(s)
            s.cinematicRoute = nil
            s.filmedWalk = true
        end
        if s.cinematicAnimation then
            local animation = s.cinematicAnimation
            s.cinematicAnimation = nil
            if not playPlayerAnimation(s,animation,true) then return end
        end
        if loadFirst then
            -- the cutscene's time starts once the host's game has loaded the place (at most 3.5 s later)
            local idx = s.idx
            local started = false
            s.cutsceneLoaded = function()
                if started or s.idx ~= idx or running[p] ~= s then return end
                started = true
                last.shotAt = getTickCount()
                s.cutsceneLoaded = nil
                DyomCore.finishStage(s,idx,o.seconds*1000)
            end
            after(s,3500,s.cutsceneLoaded,s.objTimers)
        else
            DyomCore.finishStage(s,s.idx,o.seconds*1000)
        end
    elseif kind == "picture" then
        -- "wait": the objective ends with the picture; otherwise the next objective starts and the picture stays up
        DyomPictures.show(audience(s),o.image,{pos=o.picturePos,size=o.pictureSize,seconds=o.seconds,
            fade=o.pictureFade,bound=o.pictureWait and true or false,objective=s.idx},s.package)
        after(s,o.pictureWait and o.seconds*1000 or 50,function() advance(p) end,s.objTimers)
    elseif kind == "wait" or kind == "message" or kind == "countdown" then
        if kind ~= "countdown" then Assets.subtitle(s,o,o.seconds*1000) end
        after(s,o.seconds*1000,function() advance(p) end,s.objTimers)
    elseif DyomObjectiveKinds and DyomObjectiveKinds[kind] then
        -- point of view and race (server_pov.lua, server_race.lua)
        DyomObjectiveKinds[kind](s,o,p,cur)
    elseif s.legacy and DyomLegacy and DyomLegacy.objective[kind] then
        DyomLegacy.objective[kind](s,o,p)
    end

    if o.timeLimit > 0 then
        after(s,o.timeLimit*1000,function()
            if isCurrent(s,o) then failMission(s,"You ran out of time.") end
        end,s.objTimers)
    end
end


function advance(p)
    local s = running[p]
    if not s or s.failed or s.done then return end
    if s.shotSeat and not s.shotSeat(true) then
        s.shotEnding=true
        return
    end
    DyomTrunk.closeMission(s)
    clearCur(s)
    clearVehicleRules(s,nil,s.idx)
    -- Finish any filmed Legacy boarding above before fast-forwarding. Apply
    -- spawn/hide stages in order without playing intermediate cameras or sounds.
    local sequence = s.cutsceneSequence
    if sequence and sequence.skipping then
        while s.idx < sequence.last do
            s.idx = s.idx + 1
            local ok,reason = updateStage(s,s.idx)
            if not ok then return failMission(s,reason) end
            if s.failed or s.done then return end
            clearVehicleRules(s,nil,s.idx)
        end
    end
    s.idx = s.idx + 1
    beginObjective(s)
end

function Assets.cancel(p,notify)
    local join=Assets.returning[p]
    if not join then return end
    Assets.returning[p],join.entry.loading=nil,nil
    Packages.clear(p,"run")
    if notify and isElement(p) then
        triggerClientEvent(p,"dyom:ended",resourceRoot)
        DyomGame.finished(p)
    end
end

function Assets.cancelReturns(s)
    for player,join in pairs(Assets.returning) do
        if join.session==s then Assets.cancel(player,true) end
    end
end

function finishMission(s)
    local p = s.player
    s.done = true
    if s.m.ownKey and not s.m.skipped and DyomLibrary.finished then
        local first,author = DyomLibrary.finished(s.m.ownKey,{p,unpack(s.members)})
        if first then msg(author,"You finished your mission once: it can be published now.") end
    end
    Assets.cancelReturns(s)
    DyomTrunk.closeMission(s)
    freezeClock(s)
    local result = missionResult(s)
    stopVehicleRoutes(s)
    stopPlayerAnimation(s)
    releaseGlue(s)
    for actor in pairs(s.actorActions) do stopActorActions(s,actor) end
    local payout = clamp((s.m.reward or 0) + (s.moneyNet or 0),0,1000000)
    -- co-op: every player still in the mission gets the full reward
    if s.pays and payout > 0 then
        eachParticipant(s,function(player) if isElement(player) then givePlayerMoney(player, payout) end end)
        result.reward = (#s.members > 0 and "Reward for each player: $" or "Reward: $") .. payout
    end
    triggerClientEvent(audience(s), "dyom:banner", resourceRoot, "MISSION PASSED!", result, 6000, false, false, false, s.m.passedText)
    after(s,6000,function()
        local players={p,unpack(s.members)}
        stopMission(p,true)
        if s.m.libraryKey then
            for _,member in ipairs(players) do
                if isElement(member) then triggerClientEvent(member,"dyom:reviewPrompt",resourceRoot,s.m.libraryKey,s.m.name) end
            end
        end
    end)
end

function failMission(s, reason)
    if s.failed or s.done then return end
    s.failed = true
    Assets.cancelReturns(s)
    DyomTrunk.closeMission(s)
    freezeClock(s)
    for player in pairs(s.rescues) do closeRescue(s,player) end
    stopVehicleRoutes(s)
    returnHost(s)
    revealGuests(s)
    for actor in pairs(s.actorActions) do stopActorActions(s,actor) end
    releaseCutsceneMotion(s)
    clearCur(s)
    clearVehicleRules(s)
    stopPlayerAnimation(s)
    releaseGlue(s)
    local p = s.player
    retryTicket = retryTicket+1
    s.retryTicket = retryTicket
    triggerClientEvent(audience(s),"dyom:banner",resourceRoot,"MISSION FAILED",reason or "",3500,p,s.retryTicket,s.retryPoint and s.retryPoint.name or false,s.m.failedText)
end

local affectedStats = {21,22,23,24}
for _, group in ipairs({D.statSkills,D.statDriving}) do
    for _, stat in ipairs(group) do affectedStats[#affectedStats+1] = stat end
end

local function snapshot(p)
    local x,y,z = getElementPosition(p)
    local prev = {x=x,y=y,z=z,rot=getPedRotation(p),int=getElementInterior(p),dim=getElementDimension(p),
        skin=getElementModel(p),team=getPlayerTeam(p) or nil,health=getElementHealth(p),armour=getPedArmor(p),walk=getPedWalkingStyle(p),
        frozen=isElementFrozen(p),jetpack=isPedWearingJetpack(p),target=getCameraTarget(p),
        slot=getPedWeaponSlot(p),variants=DyomTrunk.variants[p],weapons={},stats={},clothes={}}
    for _, id in ipairs(affectedStats) do prev.stats[id] = getPedStat(p,id) end
    for slot=0,12 do
        local weapon, ammo = getPedWeapon(p,slot),getPedTotalAmmo(p,slot)
        if weapon and weapon > 0 then prev.weapons[#prev.weapons+1] = {weapon,math.max(ammo or 0,1)} end
    end
    if prev.skin == 0 then
        for slot=0,17 do
            local texture, model = getPedClothes(p,slot)
            if texture and model then prev.clothes[slot] = {texture,model} end
        end
    end
    return prev
end

local function restorePlayer(p,v)
    -- nothing the mission did to the body may outlive it: glue, drive-by pose, a (looping) animation
    if isElementAttached(p) then detachElements(p) end
    if isPedInVehicle(p) then setPedDoingGangDriveby(p,false); removePedFromVehicle(p) end
    if not isPedDead(p) then setPedAnimation(p) end
    if isPedDead(p) then
        spawnPlayer(p,v.x,v.y,v.z,v.rot,v.skin,v.int,v.dim,v.team)
    else
        setElementDimension(p,v.dim)
        setElementInterior(p,v.int,v.x,v.y,v.z)
        setElementPosition(p,v.x,v.y,v.z)
        setElementRotation(p,0,0,v.rot)
        setElementModel(p,v.skin)
    end
    for id, value in pairs(v.stats) do setPedStat(p,id,value) end
    if v.skin == 0 then
        for slot=0,17 do
            local saved = v.clothes[slot]
            local current = getPedClothes(p,slot)
            if saved then addPedClothes(p,saved[1],saved[2],slot)
            elseif current then removePedClothes(p,slot) end
        end
    end
    setElementHealth(p,math.max(1,v.health))
    setPedArmor(p,v.armour)
    setPedWalkingStyle(p,v.walk)
    setElementFrozen(p,v.frozen)
    setPedWearingJetpack(p,v.jetpack)
    takeAllWeapons(p)
    for _, weapon in ipairs(v.weapons) do giveWeapon(p,weapon[1],weapon[2],false) end
    DyomTrunk.setVariants(p,v.variants)
    setPedWeaponSlot(p,v.slot)
    -- Native timed fades also ramp GTA audio. Restore the camera immediately,
    -- even when the previous view was still fading out.
    fadeCamera(p,true,0)
    -- A missing target can be a transient death/respawn view. Never pin the camera there.
    setCameraTarget(p,isElement(v.target) and v.target or p)
end

local function entityState(element)
    local x,y,z = getElementPosition(element)
    return {x=x,y=y,z=z,interior=getElementInterior(element),health=getElementHealth(element),
        rotation={getElementRotation(element)},frozen=isElementFrozen(element)}
end

local function restoreEntity(element,state)
    if not isElementAttached(element) then   -- a glued actor stays where its vehicle has it
        setElementInterior(element,state.interior,state.x,state.y,state.z)
        setElementPosition(element,state.x,state.y,state.z)
        setElementRotation(element,unpack(state.rotation))
    end
    if state.health > 0 then setElementHealth(element,state.health) end
    setElementFrozen(element,state.frozen)
end

local function occupiedSeat(s,ped,state)
    local vehicle = getPedOccupiedVehicle(ped)
    if not vehicle or (s.playerNumbers[ped] and not DyomCore.seatedIn(s,ped,vehicle)) then return end
    for id,existing in pairs(s.vehs) do
        if existing == vehicle then
            state.vehicle,state.seat = id,getPedOccupiedVehicleSeat(ped)
            return
        end
    end
end

captureRetryPoint = function(s,o)
    local now = getTickCount()
    local point = {name=o.retryName ~= "" and o.retryName or ("Objective %d"):format(s.idx),
        index=s.idx,teleportSkin=s.teleportSkin,teleportSkins=s.teleportSkins and copyFields(s.teleportSkins),moneyNet=s.moneyNet,personalPickups=s.personalPickups,players={},vehicles={},peds={},pickups={},items={},collected={},env=copyFields(s.env),
        wanted=DyomWanted and DyomWanted.capture and DyomWanted.capture(s.player),
        pickupDrops=copyFields(s.pickupDrops),objects=DyomObjects.captureRunState(s.player),
        playMs=s.playStart and (now-s.playStart)%4294967296,
        clock=s.clock and {elapsed=clockElapsed(s,now),total=s.clock.total,off=s.clock.off,mode=s.clock.mode} or nil}
    for id,car in pairs(s.vehs) do
        if isElement(car) then
            local state = entityState(car)
            local front = s.vehs[s.m.vehicles[id].trailerAttach or 0]
            if isElement(front) then state.hitched = getVehicleTowedByVehicle(front)==car end
            state.trunk = DyomTrunk.capture(car,now)
            state.blown,state.engine,state.locked = isVehicleBlown(car),getVehicleEngineState(car),isVehicleLocked(car)
            state.paintjob = getVehiclePaintjob(car)
            state.colors = {getVehicleColor(car,true)}
            state.panels,state.doors,state.wheels = {},{}, {getVehicleWheelStates(car)}
            for panel=0,6 do state.panels[panel] = getVehiclePanelState(car,panel) end
            for door=0,5 do state.doors[door] = getVehicleDoorState(car,door) end
            local route = s.vehicleRoutes[car]
            if route then
                state.route = copyFields(route)
                if route.recording then
                    state.route.recording=DyomCarrec.capturePlayback(car)
                    if not state.route.recording then state.route=nil end
                end
            end
            point.vehicles[id] = state
        end
    end
    for id,ped in pairs(s.peds) do
        if isElement(ped) then
            local state = entityState(ped)
            state.dead,state.armour = isPedDead(ped),getPedArmor(ped)
            state.task = getElementData(ped,"dyom:task")
            local board = s.pendingBoard and s.pendingBoard[ped]
            if board then
                for carId,car in pairs(s.vehs) do
                    if board.vehicle==car then
                        state.board={car=carId,seat=board.seat,speed=board.speed,route=board.route}
                        break
                    end
                end
            end
            state.actions = DyomRetry.captureAction(s.actorActions[ped],now)
            state.group = s.groupNow[id]
            state.weapon,state.ammo = getPedWeapon(ped),getPedTotalAmmo(ped)
            occupiedSeat(s,ped,state)
            point.peds[id] = state
        end
    end
    for id,pickup in pairs(s.pickups) do
        if isElement(pickup) and (s.personalPickups or not s.collected[id] or s.m.pickups[id].respawn > 0) then
            point.pickups[id] = true
        end
    end
    for id,item in pairs(s.items) do
        point.items[id] = {name=item.name,model=item.model,carrier=item.carrier,
            position=item.position or entityState(item.carrier)}
    end
    for id,collected in pairs(s.collected) do
        point.collected[id] = type(collected)=="table" and copyFields(collected) or collected
    end
    eachParticipant(s,function(player)
        local rescue = s.rescues[player]
        local state = rescue and copyFields(rescue.state) or snapshot(player)
        if s.downed[player] then
            state.health,state.frozen = 50,false
        else
            occupiedSeat(s,player,state)
            if state.vehicle and s.assignedCars[player] == s.vehs[state.vehicle] then state.assigned = true end
        end
        point.players[player] = state
    end)
    point.carSteps = DyomVehicleSequence.capture(s,now)
    s.retryPoint = point
    triggerClientEvent(audience(s),"dyom:checkpointSet",resourceRoot)
end

restoreRetryPoint = function(s,point)
    s.teleportSkin,s.teleportSkins = point.teleportSkin,point.teleportSkins and copyFields(point.teleportSkins)
    s.idx,s.retryPoint,s.restoring = point.index,point,true
    for id,collected in pairs(point.collected) do
        s.collected[id] = type(collected)=="table" and copyFields(collected) or collected
    end
    local ok,reason = updateStage(s,s.idx,point)
    if not ok then s.restoring = nil; return false,reason end
    local function restoreSeat(ped,state)
        local vehicle = s.vehs[state.vehicle]
        if isElement(vehicle) and not isVehicleBlown(vehicle) and not getVehicleOccupant(vehicle,state.seat) then
            setElementInterior(ped,getElementInterior(vehicle))
            if s.playerNumbers[ped] then
                if DyomCore.warpPlayer(s,ped,vehicle,state.seat) and state.assigned then s.assignedCars[ped] = vehicle end
            else
                warpPedIntoVehicle(ped,vehicle,state.seat)
            end
        end
    end
    local now = getTickCount()
    for id,state in pairs(point.vehicles) do
        local car = s.vehs[id]
        restoreEntity(car,state)
        DyomTrunk.restore(car,state.trunk,now)
        setVehicleColor(car,unpack(state.colors))
        setVehiclePaintjob(car,state.paintjob)
        setVehicleLocked(car,state.locked)
        for panel,value in pairs(state.panels) do setVehiclePanelState(car,panel,value) end
        for door,value in pairs(state.doors) do setVehicleDoorState(car,door,value) end
        setVehicleWheelStates(car,unpack(state.wheels))
        if state.blown then blowVehicle(car,false) else setVehicleEngineState(car,state.engine) end
    end
    local coupled,err=DyomCore.coupleTrailers(s,s.idx,point.vehicles)
    if not coupled then s.restoring=nil; return false,err end
    for id,state in pairs(point.peds) do
        local ped = s.peds[id]
        restoreEntity(ped,state)
        if state.dead then
            killPed(ped)
            if isElement(s.marks.peds[id]) then destroyElement(s.marks.peds[id]) end
            stopActorActions(s,ped)
        else
            setPedArmor(ped,state.armour)
            takeAllWeapons(ped)
            if state.weapon > 0 and state.ammo > 0 then giveWeapon(ped,state.weapon,state.ammo,true) end
            if type(state.task) == "table" then DyomData.set(ped,"dyom:task",state.task) end
            if state.actions then
                s.actorActions[ped] = DyomRetry.resumeAction(state.actions,now)
                if s.actorActions[ped].points then
                    s.walkSerial=(s.walkSerial or 0)+1
                    s.actorActions[ped].stepId=now*1000+s.walkSerial%1000
                end
            else
                s.actorActions[ped] = nil
            end
            setActorGroup(s,ped,state.group or s.m.peds[id].group)
            restoreSeat(ped,state)
            local board=state.board
            if board and isElement(s.vehs[board.car]) and not isPedInVehicle(ped) then
                local car=s.vehs[board.car]
                s.pendingBoard=s.pendingBoard or {}
                s.pendingBoard[ped]={vehicle=car,seat=board.seat,speed=board.speed,route=board.route}
                DyomData.set(ped,"dyom:board",{vehicle=car,seat=board.seat,speed=board.speed})
            end
        end
    end
    DyomCore.updateBoarding(s)
    eachParticipant(s,function(player)
        local saved = point.players[player]
        if not saved then return end
        local state = copyFields(saved)
        state.dim,state.target,state.frozen = s.dim,player,false
        restorePlayer(player,state)
        restoreSeat(player,state)
    end)
    for id,state in pairs(point.vehicles) do
        if state.route and not state.blown then
            local car = s.vehs[id]
            local route = copyFields(state.route)
            local driver = getVehicleOccupant(car,0)
            if not driver and not route.recording then
                local x,y,z = getElementPosition(car)
                driver = track(s,s.all,createPed(route.driverSkin or 7,x,y,z+1),state.interior)
                if driver and route.driverHidden then setElementAlpha(driver,0) end
                if driver and warpPedIntoVehicle(driver,car,0) then s.routeDrivers[car] = driver
                elseif driver then destroyElement(driver); driver = nil end
            end
            if driver and getElementType(driver) == "ped" then
                route.startedAt=now
                s.vehicleRoutes[car] = route
                DyomCore.releaseAircraft(car)
                DyomPedSync.initial(driver,s)
                DyomPedSync.initial(car,s)
                if not publishVehicleSegment(car,route) then
                    s.restoring=nil
                    return false,"Could not restore the vehicle route."
                end
            end
        end
    end
    DyomVehicleSequence.restore(s,point.carSteps,now)
    for id,state in pairs(point.items) do
        local item = copyFields(state)
        if not activeMember(s,item.carrier) then
            item.carrier = nil
            placeItemDrop(s,item)
        end
        s.items[id] = item
    end
    if not DyomObjects.restoreRunState(s.player,point.objects,s.idx) then
        s.restoring = nil
        return false,"Could not restore the mission objects."
    end
    if point.wanted then DyomWanted.restore(s.player,point.wanted) end
    reportInventory(s)
    s.restoring = nil
    return true
end

refreshRescue = function(s)
    local rows, now = {},getTickCount()
    for player,rescue in pairs(s.rescues) do
        if rescue.deadline and isElement(player) then
            rows[#rows+1] = {player=player,name=getPlayerName(player),remaining=math.max(0,rescue.deadline-now)}
        end
    end
    triggerClientEvent(audience(s),"dyom:rescueState",resourceRoot,rows)
end

closeRescue = function(s,player)
    local rescue = s.rescues[player]
    if not rescue then return end
    if isElement(rescue.blip) then destroyElement(rescue.blip) end
    if isTimer(rescue.timer) then killTimer(rescue.timer) end
    rescue.deadline = nil
end

local function availableTeammate(s,except)
    local teammate
    eachParticipant(s,function(p)
        if p ~= except and not teammate and activeMember(s,p) then teammate = p end
    end)
    return teammate
end

local function spectate(s,player)
    local teammate = availableTeammate(s,player)
    if teammate then setCameraTarget(player,teammate) end
    fadeCamera(player,true,0)
end

local function tryRescue(s,helper)
    local closest,dist
    for player,rescue in pairs(s.rescues) do
        if rescue.deadline and getTickCount() < rescue.deadline then
            local position = rescue.state
            local x,y,z = getElementPosition(helper)
            local distance = getDistanceBetweenPoints3D(x,y,z,position.x,position.y,position.z)
            if getElementInterior(helper) == position.int and distance <= 3 and (not dist or distance < dist) then
                closest,dist = player,distance
            end
        end
    end
    if not closest then return false end
    local rescue = s.rescues[closest]
    closeRescue(s,closest)
    s.rescues[closest],s.downed[closest] = nil,nil
    DyomData.remove(closest,"dyom:incapacitated")
    rescue.state.health,rescue.state.armour,rescue.state.frozen,rescue.state.target = 50,0,false,closest
    restorePlayer(closest,rescue.state)
    refreshRescue(s)
    msg(audience(s),getPlayerName(helper).." revived "..getPlayerName(closest)..".")
    return true
end

local function leaveGuest(s,p,restore,notify)
    Packages.clear(p,"run")
    DyomData.remove(p,"dyom:missionModel")
    if isElement(p) then DyomTrunk.setVariants(p,nil) end
    if s.pendingAssets then s.pendingAssets[p]=nil end
    revealGuest(s,p)
    if s.parked and s.parked[p] then
        s.parked[p] = nil
        if isElement(p) then setElementCollisionsEnabled(p,true); setElementFrozen(p,false); DyomData.remove(p,"dyom:parked") end
    end
    if s.glue and s.glue.player == p then releaseGlue(s) end
    if s.routeFollowers then releaseRouteFollower(s,p) end
    if not s.failed and not s.done and isElement(p) then
        local position = s.rescues[p] and s.rescues[p].state
        position = position and {x=position.x,y=position.y,z=position.z,interior=position.int} or entityState(p)
        dropCarriedItems(s,p,position)
    end
    closeRescue(s,p)
    s.downed[p],s.rescues[p] = nil,nil
    if isElement(p) then DyomData.remove(p,"dyom:incapacitated") end
    clearVehicleRules(s,p)
    s.playerNumbers[p] = nil
    s.enteredVehicles[p] = nil
    s.assignedCars[p] = nil
    guests[p] = nil
    for i,guest in ipairs(s.members) do
        if guest == p then table.remove(s.members,i); break end
    end
    DyomData.unsubscribePlayer(p)
    if isElement(p) then
        for _,list in ipairs({s.cur,s.all}) do
            for _,el in ipairs(list) do
                if isElement(el) then
                    local kind = getElementType(el)
                    if kind=="marker" or kind=="blip" then setElementVisibleTo(el,p,false) end
                end
            end
        end
        if restore then restorePlayer(p,s.guestPrevious[p]) end
        if notify then
            triggerClientEvent(p,"dyom:ended",resourceRoot)
            DyomGame.finished(p)
        end
    end
    if running[s.player] == s then
        triggerClientEvent(audience(s),"dyom:partnerLeft",resourceRoot,p)
        if s.pendingAssets then Assets.waiting(s) end
    end
    s.guestPrevious[p] = nil
    if running[s.player] == s and not s.pendingAssets then
        refreshRescue(s)
        if not s.failed and not s.done and not availableTeammate(s) then failMission(s,"No squad members are standing.") end
    end
end

function stopMission(p, restore, silent)
    local s = running[p]
    if not s then return end
    if DyomGame.clearTools then DyomGame.clearTools(p) end
    running[p] = nil
    Assets.cancelReturns(s)
    DyomData.remove(p,"dyom:missionModel")
    if isElement(p) then DyomTrunk.setVariants(p,nil) end
    Packages.clear(p,"run")
    if isElement(p) then DyomData.remove(p,"dyom:incapacitated") end
    returnHost(s)
    releaseCutsceneMotion(s)
    stopVehicleRoutes(s)
    clearVehicleRules(s)
    releaseGlue(s)
    if s.animatedPlayers or s.phoneUp then stopPlayerAnimation(s) end
    for i=#(s.members or {}),1,-1 do leaveGuest(s,s.members[i],true,true) end
    for _, timer in ipairs(s.timers) do if isTimer(timer) then killTimer(timer) end end
    clearCur(s)
    DyomCameras.stop(s)
    if DyomEnex then DyomEnex.stop(s) end
    if isElement(p) and (restore or silent and s.prev) then
        if s.playerAnimation then setPedAnimation(p) end
        if isPedInVehicle(p) then removePedFromVehicle(p) end
    end
    for _, element in ipairs(s.all) do if isElement(element) then destroyElement(element) end end
    if not isElement(p) then return end
    if restore then restorePlayer(p,s.prev) end
    if not silent then
        triggerClientEvent(p,"dyom:ended",resourceRoot)
        DyomGame.finished(p)
    end
end

local function spawnParticipant(s,p,offset)
    if freeGlue[p] then
        if isElementAttached(p) then detachElements(p) end
        freeGlue[p] = nil
    end
    local m = s.m
    local st, pl = m.start,m.player
    local angle = math.rad(st.rot)
    local x,y = st.x + offset*math.cos(angle), st.y + offset*math.sin(angle)
    if st.int ~= 0 then x,y = st.x,st.y end
    local z,rot,int = st.z,st.rot,st.int
    local number = s.playerNumbers[p]
    -- a co-op player with a starting point of their own
    local own = number and (DyomCoopPlayers.read(pl.coopPlayers) or {})[number]
    if own and own.x then x,y,z,rot,int = own.x,own.y,own.z,own.rot,own.interior end
    local pick = s.teleportSkins and s.teleportSkins[number] or s.teleportSkin or s.guestSkins[p]
    local custom = type(pick)=="table" and pick.customModel or not pick and pl.customModel
    local skin = (type(pick)=="table" and 7 or pick) or pl.skin
    if not spawnPlayer(p,x,y,z,rot,skin,int,s.dim,getPlayerTeam(p) or nil) then
        return false,"Could not spawn a mission player."
    end
    DyomGame.playing(p)
    local variants={s.dim,pl.customWeapon}
    for _,id in pairs(pl.equipmentVariants or {}) do variants[#variants+1]=id end
    DyomTrunk.setVariants(p,variants[2] and variants or nil)
    DyomData.set(p,"dyom:missionModel",custom and {s.dim,custom,skin} or nil)
    setElementFrozen(p,false)
    setPedWearingJetpack(p,false)
    setPedArmor(p,pl.armour)
    takeAllWeapons(p)
    fadeCamera(p,true,0)
    setCameraTarget(p,p)
    setStartHealth(p,pl.health)
    setPedStat(p,21,pl.fat)
    setPedStat(p,22,pl.stamina)
    setPedStat(p,23,pl.muscle)
    for _, id in ipairs(D.statDriving) do setPedStat(p,id,D.skillPresets[pl.drivePreset] or pl.drive) end
    for _, id in ipairs(D.statSkills) do setPedStat(p,id,D.skillPresets[pl.shootPreset] or pl.shoot) end
    setPedWalkingStyle(p,pl.walk)
    if skin==0 and not dressPlayer(s,p) then
        return false,"Unknown CJ clothing texture or model."
    end
    if pl.weapon > 0 and pl.ammo > 0 then giveWeapon(p,pl.weapon,pl.ammo,true) end
    for _,weapon in ipairs(D.equipmentWeapons(pl.weapons)) do giveWeapon(p,weapon[1],weapon[2],false) end
    local equipped = D.initialEquipped(pl)
    setPedWeaponSlot(p,equipped>0 and getSlotFromWeapon(equipped) or 0)
    return true
end

-- Only accept failures for model variants in this run's manifest.
function Assets.init(s)
    Assets.sequence=Assets.sequence+1
    s.assetRun=Assets.sequence
    s.modelKeys,s.fallbacks={},{}
    local visuals=s.package.visuals or {}
    for id in pairs(visuals.actors or {}) do s.modelKeys[D.modelKey("actors",id,7)]=true end
    for id,row in pairs(visuals.weapons or {}) do s.modelKeys[D.modelKey("weapons",id,row.model)]=true end
    for id,row in pairs(visuals.vehicles or {}) do
        for base in pairs(row.bases) do s.modelKeys[D.modelKey("vehicles",id,base)]=true end
    end
end

function Assets.report(s,failed)
    if type(failed)~="table" then return end
    local changed=false
    for key in pairs(s.modelKeys) do
        if failed[key]==true and not s.fallbacks[key] then
            s.fallbacks[key]=true
            changed=true
        end
    end
    if changed and not s.pendingAssets then
        triggerClientEvent(audience(s),"dyom:modelFallbacks",resourceRoot,s.assetRun,s.fallbacks)
    end
end

function Assets.ready(s,player)
    triggerClientEvent(player,"dyom:assetsReady",resourceRoot,s.assetRun,s.fallbacks)
end

function Assets.send(s,player)
    -- A player can cancel and rejoin again in the very same run.
    Assets.ticket=Assets.ticket+1
    local wait={last=getTickCount(),ticket=Assets.ticket}
    Packages.sendRunAssets(s,player,wait)
    return wait
end

function Assets.expired(wait)
    return (getTickCount()-wait.last)%4294967296 > 300000
end

function Assets.waiting(s)
    local names={}
    for player in pairs(s.pendingAssets) do names[#names+1]=getPlayerName(player) end
    triggerClientEvent(audience(s),"dyom:assetsWaiting",resourceRoot,s.assetRun,names)
end

function LobbySkins.catalogKey(key)
    if key==DyomCore.RANDOM_KEY or key:sub(1,7)=="legacy:" then return "legacy:" end
    return key
end

-- Resolve fixed picks first, including the existing CJ fallback. Reserve all of
-- them before drawing random skins without replacement, regardless of join order.
function LobbySkins.resolve(lobby,participants,mission,randomAll)
    local hostSkin=mission.player.skin
    local result,draw,used = {},{},{[0]=true}
    if hostSkin then used[hostSkin]=true end
    for i,guest in ipairs(participants) do
        local invite=lobby and lobby.members[guest]
        local pick=randomAll and "random" or lobby and lobby.assignments[i+1] or invite and invite.skin
        -- A host can start a Legacy mission from the library with a native
        -- lobby still open. Never carry folder-specific assets across modes.
        if type(pick)=="table" and (LobbySkins.catalogKey(lobby.key)=="legacy:")~=(mission.legacy==true) then pick=nil end
        if pick=="random" then
            draw[#draw+1]=guest
        else
            -- nobody chose in the lobby: the skin the mission gives this player, if it does
            pick=pick or DyomCoopPlayers.pick((DyomCoopPlayers.read(mission.player.coopPlayers) or {})[i+1])
            if not pick and (tonumber(hostSkin) or 0)==0 then
                local own=getElementModel(guest)
                if own and own~=0 then pick=own end
            end
            if pick then
                result[guest]=pick
                used[type(pick)=="table" and 7 or pick]=true
            end
        end
    end
    if #draw>0 then
        local pool={}
        for _,id in ipairs(getValidPedModels(false)) do
            if not used[id] then pool[#pool+1]=id end
        end
        for _,guest in ipairs(draw) do
            if #pool>0 then result[guest]=table.remove(pool,math.random(#pool)) end
        end
    end
    return result
end

-- Play from selected builds persistent prerequisites without running timers,
-- animations, rewards or other side effects of the skipped objectives.
function DyomCore.prepareTestStage(s,o)
    if o.type == "modifyVehicle" and isElement(s.vehs[o.target]) then
        DyomCore.modifyVehicle(s.vehs[o.target],o)
    elseif o.type == "changeEnvironment" then
        DyomCore.changeEnvironment(s,o)
    elseif o.type == "missionItemCollect" then
        s.items[o.itemId] = {name=o.itemName,model=o.itemModel,carrier=s.player}
    elseif o.type == "missionItemDeliver" and o.consumeItem then
        s.items[o.itemId] = nil
    elseif DyomWanted and DyomWanted.OBJECTIVE_TYPES[o.type] then
        DyomWanted.applyObjective(s.player,o)
    elseif o.type == "checkpoint" or o.type == "collectSet" then
        local ids = D.ids(o.pickups,MAX_PICKUPS)
        local need = (o.needed or 0)>0 and math.min(o.needed,#ids) or #ids
        local missing = need-countPickups(s,ids,s.player)
        -- For a choice, use the first available IDs in the author's list.
        for _,id in ipairs(ids) do
            if missing <= 0 then break end
            local row = s.m.pickups[id]
            if not s.collected[id] and D.inStage(row,s.idx) then
                local available = true
                for _,ped in ipairs(s.m.peds) do
                    if ped.dropPickup == id and (ped.spawn>s.idx or ped.survive>=s.idx) then available=false end
                end
                if available then
                    s.collected[id] = true
                    missing = missing-1
                    if row.respawn == 0 then
                        if isElement(s.pickups[id]) then destroyElement(s.pickups[id]) end
                        if isElement(s.marks.pickups[id]) then destroyElement(s.marks.pickups[id]) end
                    end
                end
            end
        end
    end
end

function startMission(p,m,pays,members,randomSkins,point,startAt,package,draftTest)
    if DyomGame.clearTools then DyomGame.clearTools(p) end
    local participants = {}
    for _,member in ipairs(members or {}) do
        if isElement(member) then participants[#participants+1] = member end
    end
    -- Both lobby start paths collect members with pairs. Use invitation order, as in the lobby.
    local lobby = lobbies[p]
    if lobby and not running[p] then
        table.sort(participants,function(a,b) return lobby.members[a].id < lobby.members[b].id end)
    end
    local playerNumbers = {[p]=1}
    for i,guest in ipairs(participants) do
        playerNumbers[guest] = running[p] and running[p].playerNumbers[guest] or i+1
    end
    local prev,guestPrevious,guestSkins,dropped,cjOutfits
    if running[p] then
        local old = running[p]
        if point then cjOutfits=old.cjOutfits end
        prev,guestPrevious,guestSkins,dropped = old.prev,old.guestPrevious,old.guestSkins,old.dropped
        revealGuests(old)
        for _,guest in ipairs(old.members) do
            Packages.clear(guest,"run")
            DyomData.remove(guest,"dyom:missionModel")
            DyomTrunk.setVariants(guest,nil)
            guests[guest] = nil
            DyomData.remove(guest,"dyom:incapacitated")
        end
        old.members = {}
        stopMission(p,false,true)
    else
        guestSkins = LobbySkins.resolve(lobby,participants,m,randomSkins)
    end
    clearLobby(p)
    -- Keep the resolved value on the run. Legacy missions may be cached and played by multiple hosts.
    local s = {snowMode=D.snowEnabled(m.snowMode,m.legacy,legacySnow[p]),
        legacy=m.legacy,player=p,m=m,package=package or Packages.prepare(m,guestSkins),dim=nextDim(),idx=0,prev=prev or snapshot(p),pays=pays,
        members=participants,playerNumbers=playerNumbers,assignedCars={},guestPrevious=guestPrevious or {},guestSkins=guestSkins or {},
        hidden={},enteredVehicles={},movementTick={},downed={},pickupDrops={},
        personalPickups=#participants > 0 or (dropped and next(dropped)~=nil) or (point and point.personalPickups),pickupPointers={},followBoard={},followPassengers={},
        moneyNet=point and point.moneyNet or 0,items={},rescues={},env=point and copyFields(point.env) or {weather=m.weather,hour=m.hour,minute=m.player.minute},
        all={},cur={},timers={},objTimers={},peds={},vehs={},pickups={},collected={},routeDrivers={},vehicleRoutes={},actorActions={},alerted={},groupNow={},
        marks={peds={},vehicles={},pickups={}},dropped=dropped}   -- a retry keeps the rejoin slots
    if point and point.pickupDrops then
        s.pickupDrops=copyFields(point.pickupDrops)
    else
        for _,ped in ipairs(m.peds) do
            if (ped.dropPickup or 0)>0 then s.pickupDrops[ped.dropPickup]=false end
        end
    end
    s.draftTest=draftTest==true and not pays and #participants==0
    s.introAuthor=str(m.author,40)
    s.cjOutfits=cjOutfits
    s.teleportSkin=point and point.teleportSkin
    s.teleportSkins=point and point.teleportSkins and copyFields(point.teleportSkins)
    running[p] = s
    for _,guest in ipairs(s.members) do
        removeInvite(guest)
        s.guestPrevious[guest] = s.guestPrevious[guest] or snapshot(guest)
        guests[guest] = s
    end
    if DyomEnex then DyomEnex.start(s) end   -- single-player entrances inside the mission's dimension
    eachParticipant(s,DyomGame.loading)
    triggerClientEvent(audience(s),"dyom:started",resourceRoot,p,s.members,m.name,s.snowMode)
    if #participants > 0 then
        eachParticipant(s,function(player) msg(player,"Co-op: you are player "..playerNumbers[player]..".") end)
    end
    local function launch()
        if s.failed or s.done then return end
        local ok,reason = spawnParticipant(s,p,0)
        for i,guest in ipairs(s.members) do
            if not ok then break end
            local offset = (i%2 == 1 and 1 or -1)*math.ceil(i/2)*1.5
            ok,reason = spawnParticipant(s,guest,offset)
        end
        if not ok then return failMission(s,reason) end
        triggerClientEvent(audience(s),"dyom:playStarted",resourceRoot,p,s.members,m.name,s.draftTest,s.introAuthor)
        if (m.music or "") ~= "" then
            triggerClientEvent(audience(s),"dyom:music",resourceRoot,Packages.source(s.package,m.music),m.musicVolume or 60)
        end
        triggerClientEvent(audience(s),"dyom:env",resourceRoot,s.env.weather,s.env.hour,s.env.minute)
        local ready, err
        if point then ready,err = restoreRetryPoint(s,point)
        else ready,err = updateStage(s,0) end
        if not ready then return failMission(s,err) end
        if startAt and not point then
            -- test from a chosen objective: build the world as it is after objectives 1..startAt-1
            for stage=1,startAt-1 do
                s.idx = stage
                local staged,stagedError = updateStage(s,stage)
                if not staged then return failMission(s,stagedError) end
                DyomCore.prepareTestStage(s,m.objectives[stage])
            end
            triggerClientEvent(p,"dyom:env",resourceRoot,s.env.weather,s.env.hour,s.env.minute)
            reportInventory(s)
            for stage=startAt-1,1,-1 do
                local o = m.objectives[stage]
                if o and D.positions[o.type] and o.type ~= "pov" and tonumber(o.x) and tonumber(o.y) and tonumber(o.z) then
                    setElementInterior(p,o.interior or m.start.int)
                    setElementPosition(p,o.x,o.y,o.z+1)
                    break
                end
            end
            s.testFrom = startAt
            msg(p,("Testing from objective %d."):format(startAt))
        end
        after(s,point and 100 or 1200,function()
            if s.failed then return end
            initClock(s,point)
            s.idx = s.idx + 1
            beginObjective(s)
        end)
    end
    -- files the mission links to, and pictures given as links, are downloaded first (server_mission_links.lua)
    DyomLinks.prepare(s,function()
    if not s.package then return launch() end
    if s.package.issues and s.package.issues[1] then
        eachParticipant(s,function(player) msg(player,s.package.issues[1].." Using defaults where necessary.") end)
    end
    if #s.package.used==0 then return launch() end
    Assets.init(s)
    s.pendingAssets={}
    eachParticipant(s,function(player)
        s.pendingAssets[player]=Assets.send(s,player)
    end)
    local function waitForAssets()
        if s.failed or s.done then return end
        for player,wait in pairs(s.pendingAssets) do
            if Assets.expired(wait) then
                msg(audience(s),"Mission file loading stalled for "..getPlayerName(player)..".")
                return stopMission(p,true)
            end
        end
        if next(s.pendingAssets) then return after(s,250,waitForAssets) end
        s.pendingAssets=nil
        Assets.ready(s,audience(s))
        launch()
    end
    waitForAssets()
    end)
end

addEvent("dyom:runAssetsReady",true)
DyomGame.on("dyom:runAssetsReady",resourceRoot,function(run,failed,ticket)
    if source~=resourceRoot or not client or type(run)~="number" then return end
    local join=Assets.returning[client]
    local s=join and join.session or busy(client)
    if not s or s.assetRun~=run or s.failed or s.done or running[s.player]~=s then return end
    local wait=join and join.wait or s.pendingAssets and s.pendingAssets[client]
    if not wait or wait.ticket~=ticket then return end
    if join then
        Assets.report(s,failed)
        Assets.ready(s,client)
        Assets.returning[client],join.entry.loading=nil,nil
        return Assets.admit(s,client,join.entry,join.serial)
    end
    Assets.report(s,failed)
    s.pendingAssets[client]=nil
    Assets.waiting(s)
end)

addEvent("dyom:modelFailed",true)
DyomGame.on("dyom:modelFailed",resourceRoot,function(run,key)
    if source~=resourceRoot or not client or type(key)~="string" or #key>160 then return end
    local s=busy(client)
    if not s or type(run)~="number" or s.assetRun~=run or s.pendingAssets or s.failed or s.done then return end
    if s.modelKeys[key] and not s.fallbacks[key] then Assets.report(s,{[key]=true}) end
end)

addEventHandler("onVehicleStartExit",root,function(player)
    local s = busy(player)
    local rule = s and s.vehicleRules and s.vehicleRules[player]
    if rule and rule.stay and not s.failed and rule.vehicle == source and not isVehicleBlown(source) then
        cancelEvent()
        if not rule.exitWarning or getTickCount()-rule.exitWarning >= 1600 then
            rule.exitWarning = getTickCount()
            msg(player,"Stay in the mission vehicle.")
        end
    end
end)

addEventHandler("onVehicleExit",root,function(player)
    local s = busy(player)
    if s and s.enteredVehicles[player] == source then s.enteredVehicles[player] = nil end
    if s and s.assignedCars[player] == source and not (s.parked and s.parked[player]) then
        s.assignedCars[player] = nil
    end
    local rule = s and s.vehicleRules and s.vehicleRules[player]
    if rule and rule.vehicle == source then clearVehicleRules(s,player) end
end)

addEvent("dyom:photographed",true)
DyomGame.on("dyom:photographed",resourceRoot,function(target,stage)
    if source ~= resourceRoot or not client then return end
    local s = busy(client)
    local o = s and s.m.objectives[s.idx]
    if not o or s.failed or s.done or stage ~= s.idx or not activeMember(s,client)
        or not isElement(target) or getElementDimension(target) ~= s.dim
        or getPedWeapon(client) ~= 43 or getElementInterior(client) ~= getElementInterior(target) then return end
    if o.type == "photoDeadActor" then
        if target ~= s.peds[o.target] or not isPedDead(target) then return end
    elseif o.type == "photo" then
        if target ~= s.vehs[o.target] then return end
    else return end
    if distanceTo(client,target) <= o.maximum then s.photoTaken = s.idx end
end)

addEvent("dyom:pedMovement",true)
DyomGame.on("dyom:pedMovement",resourceRoot,function(movement)
    if source ~= resourceRoot or not client or type(movement) ~= "table" then return end
    local s = busy(client)
    if not s or #s.members == 0 then return end
    local now = getTickCount()
    if s.movementTick[client] and now-s.movementTick[client] < 100 then return end
    s.movementTick[client] = now
    local verified = {}
    local own = {}
    for _,ped in pairs(s.peds) do own[ped] = true end
    local count = 0
    -- value = gait (0 stationary punch, 1 walk, 2 run, 3 sprint) + 10 while swinging fists; police units are mirrored too
    for ped,value in pairs(movement) do
        if count < 64 and type(value) == "number" and value >= 1 and value <= 13
            and isElement(ped) and getElementType(ped) == "ped"
            and (own[ped] or ((getElementData(ped,"dyom:police") or getElementData(ped,"dyom:traffic"))
                and getElementDimension(ped) == s.dim)) then
            local gait = value % 10
            if (value == 10 or gait == 1 or gait == 2 or gait == 3) and not isPedDead(ped) and not isPedInVehicle(ped)
                and getElementSyncer(ped) == client then
                verified[ped] = value
                count = count + 1
            end
        end
    end
    local recipients = {}
    for _,player in ipairs(audience(s)) do
        if player ~= client then recipients[#recipients+1] = player end
    end
    triggerClientEvent(recipients,"dyom:pedMovement",resourceRoot,client,verified)
end)


addEventHandler("onPlayerWasted", root, function()
    local player = source
    local s = busy(player)
    if not s or s.pendingAssets or s.failed or s.done or s.downed[player] then return end
    if #s.members == 0 then return failMission(s,"Wasted") end
    s.downed[player] = true
    local state = snapshot(player)
    state.health = 50
    local pos = {x=state.x,y=state.y,z=state.z,interior=state.int}
    dropCarriedItems(s,player,pos)
    clearVehicleRules(s,player)
    if not availableTeammate(s,player) then return failMission(s,"No squad members are standing.") end
    DyomData.set(player,"dyom:incapacitated",true)
    local rescue = {state=state,deadline=getTickCount()+25000}
    s.rescues[player] = rescue
    rescue.blip = track(s,s.all,createBlip(pos.x,pos.y,pos.z,0,2,255,90,90,255,0,16383,s.player),pos.interior)
    spectate(s,player)
    rescue.timer = setTimer(function()
        if busy(player) ~= s or s.failed or s.done or s.rescues[player] ~= rescue then return end
        closeRescue(s,player)
        refreshRescue(s)
        if player == s.player then failMission(s,"The host could not be revived in time.")
        else msg(audience(s),getPlayerName(player).." will rejoin on retry.") end
    end,25000,1)
    s.timers[#s.timers+1] = rescue.timer
    refreshRescue(s)
end)

addEventHandler("onPlayerSpawn",root,function()
    local s = busy(source)
    if not s or s.failed or s.done or not s.downed[source] then return end
    local player = source
    after(s,50,function()
        local rescue = s.rescues[player]
        if not rescue or not s.downed[player] or not isElement(player) then return end
        local state = rescue.state
        setElementDimension(player,s.dim)
        setElementInterior(player,state.int,state.x,state.y,state.z)
        setElementPosition(player,state.x,state.y,state.z)
        setElementFrozen(player,true)
        takeAllWeapons(player)
        spectate(s,player)
    end)
end)

-------------------------------------------------------------------------------
-- Co-op rejoin: a guest who crashed or lost the connection can come back into the running mission.
-- The slot is kept by the player's serial for REJOIN_MINUTES; they come back next to the host with
-- half health and the weapons they had, and their game is brought up to date with the mission.
-------------------------------------------------------------------------------
local REJOIN_MINUTES = 10

local function keepRejoinSlot(s, p)
    local weapons = {}
    for slot=0,12 do
        local weapon,ammo = getPedWeapon(p,slot),getPedTotalAmmo(p,slot)
        if weapon and weapon > 0 then weapons[#weapons+1] = {weapon,math.max(ammo or 0,1)} end
    end
    s.dropped = s.dropped or {}
    s.dropped[getPlayerSerial(p)] = {account=accountOf(p),oldPlayer=p,name=getPlayerName(p),expires=getTickCount()+REJOIN_MINUTES*60000,weapons=weapons,variants=DyomTrunk.variants[p],
        number=s.playerNumbers[p],skin=s.guestSkins[p],armour=getPedArmor(p)}
end

-- the running mission that kept a slot for this player, if any
local function rejoinSlot(p)
    local serial = getPlayerSerial(p)
    for host,s in pairs(running) do
        local entry = s.dropped and s.dropped[serial]
        if entry and entry.account == accountOf(p) and not entry.loading then
            if getTickCount() > entry.expires or s.done or not isElement(host) then
                s.dropped[serial] = nil
            elseif not s.failed then
                return s,entry,serial
            end
        end
    end
end

function Assets.admit(s,p,entry,serial)
    s.dropped[serial] = nil
    removeInvite(p)
    s.guestPrevious[p] = snapshot(p) -- the old editor dimension may now belong to someone else
    s.guestSkins[p] = entry.skin
    guests[p] = s
    s.members[#s.members+1] = p
    DyomData.subscribePlayer(p)   -- what the mission's elements already carry
    s.playerNumbers[p] = entry.number
    if s.pendingAssets then
        s.pendingAssets[p]=Assets.send(s,p)
        Assets.waiting(s)
        DyomRetry.rebind(s,entry.oldPlayer,p)
        return
    end
    local ok = spawnParticipant(s,p,0)
    if not ok then
        leaveGuest(s,p,true,true)
        s.dropped[serial] = entry
        return msg(p,"Could not bring you back into the mission.")
    end
    DyomRetry.rebind(s,entry.oldPlayer,p)
    -- next to the host, with half health and the weapons from before
    local host = s.player
    local x,y,z = getElementPosition(host)
    local _,_,rz = getElementRotation(host)
    local side = math.rad(rz+90)
    setElementInterior(p,getElementInterior(host))
    setElementDimension(p,s.dim)
    local offset = getElementInterior(host) == 0 and 1.5 or 0
    setElementPosition(p,x+math.cos(side)*offset,y+math.sin(side)*offset,z+0.3)
    setElementRotation(p,0,0,rz,"default",true)
    takeAllWeapons(p)
    for _,w in ipairs(entry.weapons) do giveWeapon(p,w[1],w[2],false) end
    DyomTrunk.setVariants(p,entry.variants)
    setElementHealth(p,math.max(1,D.healthLimit(p)*0.5))
    setPedArmor(p,0)
    triggerClientEvent(p,"dyom:playStarted",resourceRoot,s.player,s.members,s.m.name,s.draftTest,s.introAuthor)
    local last = s.lastObjective
    local o = s.m.objectives[s.idx]
    if (s.m.music or "") ~= "" then
        if last and last.idx == s.idx and last.muted then triggerClientEvent(p,"dyom:musicGate",resourceRoot,true) end
        triggerClientEvent(p,"dyom:music",resourceRoot,Packages.source(s.package,s.m.music),s.m.musicVolume or 60)
    end
    triggerClientEvent(p,"dyom:env",resourceRoot,s.env.weather,s.env.hour,s.env.minute)
    -- what the others already see
    for _,list in ipairs({s.cur,s.all}) do
        for _,el in ipairs(list) do
            if isElement(el) then
                local kind = getElementType(el)
                if kind == "marker" or kind == "blip" then setElementVisibleTo(el,p,true) end
            end
        end
    end
    for _,hook in ipairs(s.joinHooks or {}) do hook(p) end
    if DyomCameras and DyomCameras.syncPlayer then DyomCameras.syncPlayer(s,p) end
    if last and last.idx == s.idx and o then
        local elapsed = (getTickCount()-last.at)%4294967296
        local clock = last.clock
        if clock and clock > 0 then clock = math.max(1,math.ceil(clock-elapsed/1000)) end
        triggerClientEvent(p,"dyom:objective",resourceRoot,last.text,clock,last.idx,last.total)
        if o.type ~= "retryPoint" and o.soundLoop and (o.sound or "") ~= "" then
            triggerClientEvent(p,"dyom:objectiveSound",resourceRoot,Packages.source(s.package,o.sound),o.soundVolume or 50,true)
        end
        local sub = last.subtitle
        if sub and elapsed < sub.duration then
            triggerClientEvent(p,"dyom:subtitle",resourceRoot,sub.text,sub.duration-elapsed,sub.translations,sub.prefix)
        end
        if o.type == "dialogue" or o.type == "playerDialogue" then
            local actor = o.type == "playerDialogue" and host or s.peds[o.target]
            if isElement(actor) and elapsed < o.seconds*1000 then
                triggerClientEvent(p,"dyom:actorDialogue",resourceRoot,actor,o.text,o.seconds-elapsed/1000,Packages.subtitle(s.package,o.subtitleKey))
            end
        end
        if last.shot then
            if not s.routeFollowers then
                hideGuests(s)
                local spot = last.spot
                if spot then parkGuestsAtCamera(s,spot[1],spot[2],spot[3],spot[4],p) end
            end
            local shot = copyFields(last.shot)
            shot.loadFirst = s.cutsceneLoaded and true or nil
            shot.elapsed = shot.loadFirst and 0 or (getTickCount()-last.shotAt)%4294967296
            local heldAt = s.cutsceneSequence.heldAt
            if heldAt then shot.holdElapsed = (getTickCount()-heldAt)%4294967296 end
            triggerClientEvent(p,"dyom:cutscene",resourceRoot,shot,isElement(last.subject) and last.subject or false,host)
        end
        if isElement(last.photoTarget) then
            triggerClientEvent(p,"dyom:photoTarget",resourceRoot,last.photoTarget,last.idx,last.maximum)
        end
        if last.parallel then triggerClientEvent(p,"dyom:parallelStatus",resourceRoot,last.parallel) end
        if last.waiting then triggerClientEvent(p,"dyom:teamWaiting",resourceRoot,last.waiting) end
        if last.race then
            local race=copyFields(last.race)
            if race.countdown then race.countdown=math.max(0,race.countdown-(getTickCount()-last.raceAt)/1000) end
            triggerClientEvent(p,"dyom:race",resourceRoot,race)
        end
        if last.input then triggerClientEvent(p,"dyom:keyInput",resourceRoot,last.input) end
        if last.pager then
            triggerClientEvent(p,"dyom:pager",resourceRoot,last.pager,getTickCount()-last.at)
        end
    end
    -- The objective message resets the client's active object.
    if DyomObjects.syncPlayer then DyomObjects.syncPlayer(s.player,p) end
    sendClock(s)
    reportInventory(s,p)
    if s.routeFollowers then attachRouteFollowers(s) end
    refreshRescue(s)
    triggerClientEvent(audience(s),"dyom:partnerJoined",resourceRoot,p)
    for _,player in ipairs(audience(s)) do
        outputChatBox(("[DYOM] %s rejoined the mission (half health)."):format(getPlayerName(p)),player,120,220,255)
    end
end

function DyomCore.rejoinInfo(p)
    local s,entry = rejoinSlot(p)
    if s then return {name=s.m.name,host=getPlayerName(s.player),remaining=entry.expires-getTickCount()} end
end

function DyomCore.rejoin(p)
    local s,entry,serial = rejoinSlot(p)
    if not s then return msg(p,"There is no mission to rejoin (the slot is kept for " .. REJOIN_MINUTES .. " minutes).") end
    if occupied(p) then return msg(p,"Leave your current mission first.") end
    if isPedInVehicle(p) then removePedFromVehicle(p) end
    if #s.members >= MAX_GUESTS then return msg(p,"The mission is full.") end
    clearLobby(p)
    -- Start only the returning client. Other clients and server modules keep playing.
    local raw=DyomObjects._rawTriggerClientEvent or triggerClientEvent
    local roster={}
    for i,member in ipairs(s.members) do roster[i]=member end
    roster[#roster+1]=p
    DyomGame.loading(p)
    raw(p,"dyom:started",resourceRoot,s.player,roster,s.m.name,s.snowMode)
    msg(p,"Co-op: you are player "..entry.number..".")
    if not s.assetRun or s.pendingAssets then return Assets.admit(s,p,entry,serial) end
    local join={session=s,entry=entry,serial=serial}
    entry.loading,Assets.returning[p]=true,join
    join.wait=Assets.send(s,p)
    local function checkJoin()
        if Assets.returning[p]~=join then return end
        if Assets.expired(join.wait) then
            Assets.cancel(p,true)
            return msg(p,"Mission file loading stalled. Try /dyomrejoin again.")
        end
        after(s,5000,checkJoin)
    end
    after(s,5000,checkJoin)
end
DyomGame.command("dyomrejoin",DyomCore.rejoin)
addEvent("dyom:resume",true)
DyomGame.on("dyom:resume",resourceRoot,function() DyomCore.rejoin(client) end)

-- Glue to a vehicle with a key (client/vehicle_glue.lua), in or out of a mission. Not while a mission's
-- "Glue player to vehicle" objective holds the player (that one ends with the objective).
addEvent("dyom:vehicleGlue",true)
DyomGame.on("dyom:vehicleGlue",resourceRoot,function(vehicle)
    local p = client
    if source ~= resourceRoot or not p then return end
    local s = running[p] or guests[p]
    if s and s.glue and s.glue.player == p then return msg(p,"You are held by the mission right now.") end
    if vehicle == false then
        if freeGlue[p] and isElementAttached(p) then detachElements(p) end
        freeGlue[p] = nil
        return
    end
    if isElementAttached(p) or isPedInVehicle(p) or isPedDead(p) then return end
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    if getElementDimension(vehicle) ~= getElementDimension(p) or getElementInterior(vehicle) ~= getElementInterior(p) then return end
    local x,y,z = getElementPosition(p)
    local vx,vy,vz = getElementPosition(vehicle)
    if getDistanceBetweenPoints3D(x,y,z,vx,vy,vz) > 12 then return end
    -- the player's spot in the vehicle's own axes, so they stay where they stood
    local m = getElementMatrix(vehicle)
    local dx,dy,dz = x-m[4][1],y-m[4][2],z-m[4][3]
    local ox = dx*m[1][1]+dy*m[1][2]+dz*m[1][3]
    local oy = dx*m[2][1]+dy*m[2][2]+dz*m[2][3]
    local oz = dx*m[3][1]+dy*m[3][2]+dz*m[3][3]
    local _,_,prz = getElementRotation(p)
    local _,_,vrz = getElementRotation(vehicle)
    if attachElements(p,vehicle,ox,oy,oz,0,0,prz-vrz) then
        freeGlue[p] = vehicle
        msg(p,"Glued to the vehicle. Press G again to let go.")
    end
end)
addEventHandler("onPlayerQuit",root,function() freeGlue[source] = nil end)
addEventHandler("onPlayerWasted",root,function()
    if freeGlue[source] then
        if isElementAttached(source) then detachElements(source) end
        freeGlue[source] = nil
    end
end)

-- a player's game found a legacy actor / pick-up / checkpoint under the ground or floating (client/ground_fix.lua)
addEvent("dyom:snapGround",true)
DyomGame.on("dyom:snapGround",resourceRoot,function(el,newZ,newX,newY)
    local s = client and (running[client] or guests[client])
    if not s or not isElement(el) or type(newZ) ~= "number" or not getElementData(el,"dyom:snap") then return end
    if getElementDimension(el) ~= s.dim or isElementAttached(el) then return end
    if getElementType(el) == "ped" and isPedInVehicle(el) then return end
    local mine = false
    for _,list in ipairs({s.all,s.cur}) do
        for _,item in ipairs(list) do if item == el then mine = true; break end end
        if mine then break end
    end
    if not mine then return end
    local x,y,z = getElementPosition(el)
    if math.abs(newZ-z) > 85 then return end
    -- a pick-up pushed out of a wall moves a little sideways too
    if getElementType(el) == "pickup" and type(newX) == "number" and type(newY) == "number"
        and math.abs(newX-x) <= 1 and math.abs(newY-y) <= 1 then x,y = newX,newY end
    setElementPosition(el,x,y,newZ)
    DyomData.remove(el,"dyom:snap")
    local snap = s.snapObjective and s.snapObjective[el]
    if snap then
        s.zFix = s.zFix or {}
        s.zFix[snap.o] = newZ-snap.z
    end
end)

-- the host's game loaded the place a cutscene films (client/cutscene.lua)
addEvent("dyom:cutsceneReady",true)
DyomGame.on("dyom:cutsceneReady",resourceRoot,function(objective,ticket)
    local s = client and running[client]
    if source==resourceRoot and s and not s.failed and not s.done and s.idx == objective
        and s.cutsceneLoaded and s.lastObjective.ticket == ticket then s.cutsceneLoaded() end
end)

-- the host's game finished the player route (every point reached or given up as unreachable)
addEvent("dyom:playerRouteArrived",true)
DyomGame.on("dyom:playerRouteArrived",resourceRoot,function(objective,ticket)
    local s = client and running[client]
    if source==resourceRoot and s and not s.failed and not s.done and s.idx == objective
        and s.lastObjective and s.lastObjective.ticket == ticket and s.m.objectives[s.idx].type == "playerRoute" then
        s.routeArrived = s.idx
    end
end)

addEventHandler("onPlayerQuit", root, function(quitType)
    legacySnow[source]=nil
    clearLobby(source)
    Assets.cancel(source,false)
    if guests[source] then
        local s = guests[source]
        local canRejoin = quitType ~= "Kicked" and quitType ~= "Banned" and not s.failed and not s.done
        if canRejoin then keepRejoinSlot(s,source) end
        leaveGuest(s,source,false,false)
        msg(s.player,canRejoin and ("Your partner disconnected. They can rejoin within %d minutes (/dyomrejoin); you can continue the mission."):format(REJOIN_MINUTES)
            or "Your partner disconnected. You can continue the mission.")
    end
    stopMission(source, false, true)
    editorSessions[source] = nil
end)

addEventHandler("onResourceStop", resourceRoot, function()
    for p in pairs(running) do stopMission(p, true) end
end)

-------------------------------------------------------------------------------
-- Client -> server events
-------------------------------------------------------------------------------
for _, e in ipairs({ "dyom:editor", "dyom:test", "dyom:stop", "dyom:save", "dyom:requestList",
                     "dyom:load", "dyom:playSaved", "dyom:delete", "dyom:skipCutscene", "dyom:retryDecision", "dyom:interactMission" }) do
    addEvent(e, true)
end

local function useMissionTarget(s, player)
    if tryRescue(s,player) then return true end
    local x,y,z = getElementPosition(player)
    for _,item in pairs(s.items) do
        local position = item.position
        if not item.carrier and position and position.interior == getElementInterior(player)
            and getDistanceBetweenPoints3D(x,y,z,position.x,position.y,position.z) <= 3 then
            clearItemDrop(item)
            item.carrier,item.position = player,nil
            reportInventory(s)
            return true
        end
    end
    return s.objectiveInteract and s.objectiveInteract(player)
end

-- Only a completed challenge is sent. A delayed result must not finish the
-- next objective, even after retrying the same objective in a new run.
addEvent("dyom:keyInputDone",true)
DyomGame.on("dyom:keyInputDone",resourceRoot,function(ticket,answer)
    local s=busy(client)
    if not s or s.done or s.failed or not activeMember(s,client) then return end
    local last=s.lastObjective
    local input=last and last.idx==s.idx and last.input
    if not input or input.ticket~=ticket or input.value~=answer then return end
    last.input=nil
    advance(s.player)
end)

DyomGame.on("dyom:interactMission",resourceRoot,function(trunk, obstructed)
    if source ~= resourceRoot or not client then return end
    local s = busy(client)
    local current = s and s.m.objectives[s.idx]
    local eligible = current and current.type ~= "cutscene" and not s.failed and not s.done
        and activeMember(s,client) and not isPedInVehicle(client)
    local used = eligible and useMissionTarget(s,client)
    if trunk and (used or not eligible or obstructed == true or not DyomTrunk.open(client,trunk)) then
        triggerClientEvent(client,"dyom:trunkRejected",resourceRoot)
    end
end)

DyomGame.on("dyom:retryDecision",resourceRoot,function(ticket,retry,restart)
    if source ~= resourceRoot or not client or type(retry) ~= "boolean" then return end
    local s = running[client]
    if not s or not s.failed or not s.retryTicket or ticket ~= s.retryTicket then return end
    s.retryTicket = nil
    if retry then
        local pays = s.pays
        -- from the beginning: a new run, also when the failsafe key was used in this one
        if restart or not s.retryPoint then pays,s.m.skipped,s.m.unpaid = pays or s.m.unpaid,nil,nil end
        startMission(client,s.m,pays,s.members,false,not restart and s.retryPoint or nil,nil,s.package,s.draftTest)
    else stopMission(client,true) end
end)

DyomGame.on("dyom:skipCutscene",resourceRoot,function(action,sequenceTicket,shotTicket)
    if source ~= resourceRoot or not client then return end
    -- Only hosts own a running session. Never resolve a guest to their host here.
    local s = running[client]
    if not s or s.player ~= client or s.failed or s.done or s.restoring then return end
    local sequence = s.cutsceneSequence
    if not sequence or sequence.ticket ~= sequenceTicket or sequence.committed then return end
    local last = s.lastObjective
    if not last or last.idx ~= s.idx or not last.shot or s.m.objectives[s.idx].type ~= "cutscene" then return end

    local function hold(active)
        sequence.heldAt = active and getTickCount() or nil
        if #s.members > 0 then
            triggerClientEvent(s.members,"dyom:cutsceneHold",resourceRoot,sequence.ticket,active)
        end
    end
    if action == "hold" and not sequence.heldAt then
        hold(true)
    elseif action == "cancel" and sequence.heldAt then
        hold(false)
    elseif action == "tap" then
        if sequence.heldAt then hold(false) end
        if last.ticket == shotTicket then advance(client) end
    elseif action == "sequence" and sequence.heldAt then
        sequence.committed = true
        local function skip()
            if s.cutsceneSequence ~= sequence then return end
            sequence.skipping = true
            advance(s.player)
        end
        -- The two packets may arrive closer together than the actual key presses.
        local remaining = D.cutsceneSkipMs - (getTickCount()-sequence.heldAt)%4294967296
        if remaining > 0 then after(s,remaining,skip) else skip() end
    end
end)

-- cone-mode enemies are noticed on the client (line of sight is client-side only in MTA)
addEvent("dyom:actorNoticed",true)
DyomGame.on("dyom:actorNoticed",resourceRoot,function(actor)
    if source ~= resourceRoot or not client or not isElement(actor) then return end
    for _,mission in pairs(running) do
        if (mission.player == client or activeMember(mission,client)) and not mission.failed and not mission.done then
            for _,ped in pairs(mission.peds) do
                if ped == actor then
                    local x,y,z = getElementPosition(actor)
                    local px,py,pz = getElementPosition(client)
                    if getDistanceBetweenPoints3D(x,y,z,px,py,pz) <= 130 then alertActor(mission,actor) end
                    return
                end
            end
        end
    end
end)

addEvent("dyom:freecamTeleport",true)
DyomGame.on("dyom:freecamTeleport",resourceRoot,function(x,y,z,interior)
    if source ~= resourceRoot or not client or not editorSessions[client] or occupied(client) or isPedDead(client) or isPedInVehicle(client) then return end
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number"
        or x ~= x or y ~= y or z ~= z or math.abs(x) > 8000 or math.abs(y) > 8000
        or z < -1000 or z > 8000 or interior ~= getElementInterior(client) then return end
    setElementPosition(client,x,y,z)
end)

addEvent("dyom:objectiveTeleport",true)
DyomGame.on("dyom:objectiveTeleport",resourceRoot,function(x,y,z,interior)
    if source ~= resourceRoot or not client or not editorSessions[client] or occupied(client) or isPedDead(client) then return end
    if isPedInVehicle(client) then return msg(client,"Exit your vehicle before jumping to an objective.") end
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number"
        or x ~= x or y ~= y or z ~= z or math.abs(x)>8000 or math.abs(y)>8000 or z< -1000 or z>8000
        or type(interior) ~= "number" or interior%1 ~= 0 or interior<0 or interior>255 then return end
    if getElementInterior(client) ~= interior then setElementInterior(client,interior) end
    setElementPosition(client,x,y,z+1)
end)

DyomGame.on("dyom:editor", resourceRoot, function(state)
    if source ~= resourceRoot or not client or type(state) ~= "boolean" or occupied(client) then return end
    if not state and not editorSessions[client] then return end
    if not state and lobbies[client] and lobbies[client].key==DyomCore.LIVE_KEY then clearLobby(client) end
    DyomGame.editor(client,state)
    editorSessions[client] = DyomGame.editing(client) or nil
end)

local packageEditorKeys = setmetatable({},{__mode="k"})
local function sendPackageCatalog(player,key,rows,issues,action)
    Packages.grant(player,"editor",rows)
    local listed = {}
    for _,row in ipairs(rows) do listed[#listed+1] = {id=row.id,name=row.name,token=row.token,size=row.size} end
    triggerClientEvent(player,"dyom:missionPackageCatalog",resourceRoot,key,listed,issues or {},action)
end

-- A guest invited to edit an unpublished draft needs its assets for that
-- session only. Selecting a library key by itself must not grant access.
local function canReadAssets(p,info)
    if not info or info.hiddenLegacy or info.missing then return false end
    if DyomLibrary.public(info) or DyomLibrary.owns(info,accountOf(p)) then return true end
    local session=DyomDesign and DyomDesign.session(p)
    return session and session.guest==p and DyomLibrary.owns(info,accountOf(session.host))
end

local coverKeys=setmetatable({},{__mode="k"})
function DyomCore.clearEditing(p)
    packageEditorKeys[p]=nil
    Packages.clear(p,"editor")
end

-- Do not keep invitations or package grants alive across a deletion,
-- a change of ownership or the withdrawal of a public mission.
function DyomCore.withdrawMission(key,info,unpublished)
    for host,lobby in pairs(lobbies) do
        if lobby.key==key then clearLobby(host) end
    end
    -- Existing runs can finish, but a reused key must never receive
    -- reviews from a run of the previous mission.
    for _,s in pairs(running) do
        if s.m and s.m.libraryKey==key then s.m.libraryKey=nil end
    end
    local public=unpublished or DyomLibrary.public(info)
    local remaining=unpublished and info
    for _,p in ipairs(getElementsByType("player")) do
        local account=accountOf(p)
        if not DyomLibrary.visible(remaining,account) then
            local catalog=LobbySkins.catalogs[p]
            if catalog and catalog.key==key then
                LobbySkins.catalogs[p]=nil
                Packages.clear(p,"lobby")
            end
            if coverKeys[p]==key then
                coverKeys[p]=nil
                Packages.clear(p,"cover")
            end
            if packageEditorKeys[p]==key and not canReadAssets(p,remaining) then
                DyomCore.clearEditing(p)
                triggerClientEvent(p,"dyom:missionPackageSaved",resourceRoot,false,false)
            end
            if account and (public or DyomLibrary.owns(info,account)) then
                triggerClientEvent(p,"dyom:missionHidden",resourceRoot,key)
            end
        end
    end
end

local function editablePackage(player,info)
    if type(info) ~= "table" or info.hiddenLegacy or info.missing then return false end
    if canManageLibrary(player) then return true end
    local author = accountOf(player)
    if not DyomLibrary.owns(info,author) then return false end
    if info.managed or not info.file and not info.folder then return true end
    -- A returned or exported folder may already have lost its managed index entry.
    -- Permit edits only for its named account and original author-prefixed path.
    if validLibraryKey(info.folder) then
        local prefix = accountFolderPrefix(author)
        return #info.folder > #prefix and info.folder:sub(1,#prefix):lower() == prefix:lower()
    end
    return false
end

-- the folder of the mission this player is editing and may change, or nil and the reason
function DyomCore.editingFolder(p,key)
    if occupied(p) or not validLibraryKey(key) or packageEditorKeys[p]~=key then return nil,"Save the mission in a folder first." end
    local info=loadIndex()[key]
    if not info or info.missing or not validLibraryKey(info.folder) then return nil,"Save the mission in a folder first." end
    if not editablePackage(p,info) then return nil,"Only the author or an admin can add files to this mission." end
    return info.folder
end

-- Only release grants on a committed account change. A cancelled logout
-- (e.g. while editing) must leave the current mission and files intact.
function DyomCore.accountChanged(p)
    legacySnow[p]=nil
    LobbySkins.catalogs[p]=nil
    Packages.clear(p,"lobby")
    clearLobby(p)
    coverKeys[p]=nil
    Packages.clear(p,"cover")
    DyomCore.clearEditing(p)
end

addEvent("dyom:newMissionPackage",true)
DyomGame.on("dyom:newMissionPackage",resourceRoot,function()
    if source ~= resourceRoot or not client or occupied(client) then return end
    DyomCore.clearEditing(client)
end)

DyomGame.on("dyom:test", resourceRoot, function(m,startAt)
    if source ~= resourceRoot or not client or not editorSessions[client] or occupied(client) then return end
    if not DyomGame.ownsEditor(client,getElementDimension(client)) then return end
    if isPedInVehicle(client) and not DyomGame.toolVehicle(client) then return msg(client,"Exit your vehicle before starting a mission.") end
    local c, err = cleanMission(m)
    if not c then return msg(client, err or "Invalid mission.") end
    startAt = math.floor(tonumber(startAt) or 0)
    if startAt < 1 or startAt > #c.objectives then startAt = nil end
    local info = loadIndex()[packageEditorKeys[client] or ""]
    if not canReadAssets(client,info) then info=nil end
    if info and validLibraryKey(info.folder) then c.packageFolder = info.folder end
    c.author=type(info)=="table" and info.author or accountOf(client)
    if info and not startAt then c.ownKey=packageEditorKeys[client] end
    startMission(client,c,false,nil,nil,nil,startAt,nil,true)
end)

DyomGame.on("dyom:stop", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    if Assets.returning[client] then return Assets.cancel(client,true) end
    if guests[client] then
        local s = guests[client]
        leaveGuest(s,client,true,true)
        msg(s.player,"Your partner left. You can continue the mission.")
    else stopMission(client,true) end
end)

DyomGame.on("dyom:save", resourceRoot, function(m,request)
    local p = client
    if source ~= resourceRoot or not p or occupied(p) then return end
    if DyomDesign and DyomDesign.isGuest(p) then return msg(p,"The host saves a mission you design together.") end
    local author = accountOf(p)
    if not author then return msg(p, "Log in to save missions.") end
    local c, err = cleanMission(m)
    if not c then return msg(p, err or "Invalid mission.") end
    c.rewardApproved = c.reward > 0 and hasObjectPermissionTo(p,"resource.dyom_mta.reward",false)
    local index,_,_,reason = refreshLibrary()
    if reason then return msg(p,reason) end
    local key = packageEditorKeys[p]
    local info = key and index[key]
    if info and info.missing then return msg(p,"Restore the mission folder before saving, or use Save copy.") end
    if info and not editablePackage(p,info) then
        return msg(p,"Only the author or an admin can overwrite this mission. Use Save copy to keep your own version.")
    end
    c.author = info and info.author or author
    local folder = info and info.folder or accountMissionFolder(c.author,c.name)
    if not validLibraryKey(folder) then return msg(p,"Invalid mission folder.") end
    if not (info and info.folder) and folderTaken(folder) then
        return msg(p,"That mission folder already exists. Choose a different mission name.")
    end
    key = info and key or folder
    if not info and findLibraryKey(index,key) then return msg(p,"That mission ID already exists.") end
    local path = Packages.root(folder) .. "mission.json"
    if info and info.folder and not fileExists(path) and not fileExists(path .. ".bak") then
        return msg(p,"Restore the mission folder before saving, or use Save copy.")
    end
    local oldPath = info and not info.folder and libraryMissionPath(info,key)
    c.formatVersion = 1
    local manifest,problem=encodeMission(c)
    if not manifest then return msg(p,problem) end
    local previous = readFile(path)
    if not writeFile(path,manifest) then return msg(p,"Could not write mission file.") end
    if not (info and info.folder) then
        local rows,reason = Packages.refresh(folder)
        if not rows then
            fileDelete(path)
            return msg(p,reason)
        end
    end
    index[key] = DyomLibrary.saved(c,folder,info)
    if not saveIndex(index) then
        if previous then writeFile(path,previous) else fileDelete(path) end
        return msg(p,"Could not update the mission library.")
    end
    if oldPath and fileExists(oldPath) and not fileDelete(oldPath) then
        index[key] = info
        if saveIndex(index) then fileDelete(path) end
        return msg(p,"Could not migrate the previous mission file.")
    end
    if oldPath and fileExists(oldPath .. ".bak") then fileDelete(oldPath .. ".bak") end
    local guided,missing=Packages.ensureGuides(folder)
    if not guided then msg(p,"Could not create "..missing) end
    packageEditorKeys[p] = key
    triggerClientEvent(p,"dyom:missionPackageSaved",resourceRoot,key,folder,tonumber(request))
    sendPackageCatalog(p,key,Packages.catalog(folder))
    if DyomDesign then DyomDesign.saved(p,key,folder) end
    outputChatBox(("[Missions] Saved as %s/mission.json."):format(folder),p,120,225,140,false)
    if c.reward > 0 and not c.rewardApproved then msg(p,"Reward saved as a draft. An approved account must save to enable payouts.") end
end)

local function sendList(p,index,eventName)
    local out = {}
    local account=accountOf(p)
    for key, info in pairs(index or loadIndex()) do
        if DyomLibrary.visible(info,account) then
            -- Older indexes can retain names after the standalone JSON files are gone.
            local path = libraryMissionPath(info,key)
            if fileExists(path) or fileExists(path .. ".bak") then
                local row = { key = key, name = info.name, author = info.author, count = info.objectives, folder=info.folder }
                if eventName then DyomLibrary.describe(row,info) end
                if eventName=="dyom:homeList" then
                    row.canDelete=editablePackage(p,info)
                    row.owned=DyomLibrary.owns(info,account)
                end
                out[#out + 1] = row
            end
        end
    end
    table.sort(out, function(a, b) return tostring(a.name):lower() < tostring(b.name):lower() end)
    triggerClientEvent(p, eventName or "dyom:list", resourceRoot, out)
    sendLobby(p,p)
end

DyomLibrary.install({
    load=loadIndex,valid=validLibraryKey,occupied=occupied,account=accountOf,
    path=libraryMissionPath,send=sendList,
    description=function(path)
        local data=readFile(path,MAX_MISSION_FILE)
        if not data then return end
        local raw=fromJSON((data:gsub("^\239\187\191","")))
        if type(raw)=="table" then return D.read(D.description,raw.description) end
    end,
    withdraw=DyomCore.withdrawMission
})

local lastListRequest = setmetatable({},{__mode="k"})
DyomGame.on("dyom:requestList", resourceRoot, function(explicit)
    if source ~= resourceRoot or not client or occupied(client) then return end
    local now = getTickCount()
    local requestKind = explicit=="coop" and "coop" or explicit=="home" and "home" or "library"
    local recent = lastListRequest[client] or {}
    if recent[requestKind] and (now-recent[requestKind])%4294967296 < 350 then return end
    recent[requestKind] = now
    lastListRequest[client] = recent
    local index,count,skipped,reason = refreshLibrary()
    sendList(client,index,explicit == "coop" and "dyom:coopList" or explicit == "home" and "dyom:homeList" or nil)
    if explicit == true then
        if reason then return msg(client,reason) end
        msg(client,("Library refreshed. Imported: %d. Skipped: %d."):format(count,skipped))
    end
end)

local function loadMission(key,p,shared)
    if type(key) == "string" and key:sub(1,7) == "legacy:" then
        if not DyomLegacy then return nil,"Legacy player unavailable." end
        local mission,reason = DyomLegacy.load(key:sub(8))
        return mission,reason,false
    end
    if not validLibraryKey(key) then return nil end
    local info = loadIndex()[key]
    if info and info.missing then info = refreshLibrary()[key] end
    if not DyomLibrary.visible(info,accountOf(p)) or shared and not DyomLibrary.public(info) then return nil end
    local path = libraryMissionPath(info,key)
    local mission,reason,raw = decodeMissionFile(path)
    if mission then
        mission.author = info.author
        if DyomLibrary.public(info) then mission.libraryKey=key end
        if info.author=="External" and str(raw.author,40)=="" then mission.author=nil end
        if validLibraryKey(info.folder) then mission.packageFolder = info.folder end
    end
    return mission,reason,mission and raw.rewardApproved == true and (info.managed == true or not info.file and not info.folder)
end

local lastPackageRequest = setmetatable({},{__mode="k"})
local function packageRequest(player)
    if source ~= resourceRoot or not player or occupied(player) then return false end
    local now = getTickCount()
    if lastPackageRequest[player] and (now-lastPackageRequest[player]) % 4294967296 < 400 then return false end
    lastPackageRequest[player] = now
    return true
end

do
    local scanned=setmetatable({},{__mode="k"})
    addEvent("dyom:scanVisuals",true)
    DyomGame.on("dyom:scanVisuals",resourceRoot,function(key,refresh)
        local p=client
        if source~=resourceRoot or not p or occupied(p) or not validLibraryKey(key) or packageEditorKeys[p]~=key then return end
        local info=loadIndex()[key]
        if not canReadAssets(p,info) or info.missing or not validLibraryKey(info.folder) then return end
        local now=getTickCount()
        if scanned[p] and scanned[p].key==key and (now-scanned[p].time)%4294967296<800 then
            return triggerClientEvent(p,"dyom:visualCatalog",resourceRoot,key,false,"Please refresh again in a moment.")
        end
        scanned[p]={key=key,time=now}
        local rows,entries=Packages.visuals(info.folder,refresh==true and editablePackage(p,info))
        if rows then Packages.grant(p,"visual",entries) end
        triggerClientEvent(p,"dyom:visualCatalog",resourceRoot,key,rows or false,not rows and entries or nil)
    end)
end

addEvent("dyom:missionPackageFiles",true)
DyomGame.on("dyom:missionPackageFiles",resourceRoot,function(key,action,draft)
    local p = client
    if not packageRequest(p) or not validLibraryKey(key) or packageEditorKeys[p] ~= key then return end
    local index = action == "refresh" and refreshLibrary() or loadIndex()
    local info = index[key]
    if not canReadAssets(p,info) or not validLibraryKey(info.folder) then return end
    local folder = info.folder
    local manifest = Packages.root(folder) .. "mission.json"
    if info.missing or not fileExists(manifest) and not fileExists(manifest .. ".bak") then
        return triggerClientEvent(p,"dyom:missionPackageError",resourceRoot,key,"Restore the mission folder before refreshing audio.")
    end
    local rows,issues
    if action == "refresh" then
        if not editablePackage(p,info) then
            return triggerClientEvent(p,"dyom:missionPackageError",resourceRoot,key,"Only the author or an admin can refresh the catalog.")
        end
        rows,issues = Packages.refresh(folder)
        if not rows then return triggerClientEvent(p,"dyom:missionPackageError",resourceRoot,key,issues) end
    else
        rows,issues = Packages.catalog(folder),{}
    end
    if action == "check" then
        local mission,reason = cleanMission(draft)
        if not mission then return triggerClientEvent(p,"dyom:missionPackageError",resourceRoot,key,reason) end
        issues = Packages.check(folder,mission,rows)
    end
    sendPackageCatalog(p,key,rows,issues,action)
end)

addEvent("dyom:missionPackageCover",true)
DyomGame.on("dyom:missionPackageCover",resourceRoot,function(key)
    local p = client
    if source ~= resourceRoot or not p or occupied(p) or not validLibraryKey(key) then return end
    local info = loadIndex()[key]
    local cover = DyomLibrary.visible(info,accountOf(p)) and validLibraryKey(info.folder) and Packages.cover(info.folder)
    coverKeys[p]=cover and key or nil
    Packages.grant(p,"cover",cover and {cover} or {})
    triggerClientEvent(p,"dyom:missionPackageCover",resourceRoot,key,cover and cover.token or false)
end)

local packageJobs = setmetatable({},{__mode="k"})
addEvent("dyom:exportMissionPackage",true)
DyomGame.on("dyom:exportMissionPackage",resourceRoot,function()
    local p = client
    if not packageRequest(p) or packageJobs[p] then return end
    local key = packageEditorKeys[p]
    local info = key and loadIndex()[key]
    if not editablePackage(p,info) or not validLibraryKey(info.folder) then
        return msg(p,"Save the mission before exporting. Only its author or an admin can export it.")
    end
    local mission,reason = loadMission(key,p)
    if not mission then return msg(p,reason or "Could not read mission.") end
    mission.packageFolder,mission.libraryKey = nil,nil
    mission.author,mission.formatVersion = info.author,1
    msg(p,("Exporting '%s' as ZIP..."):format(mission.name))
    local files,err = Packages.files(info.folder,toJSON(mission,false,"spaces"),mission)
    if not files then return msg(p,err) end
    local folder = info.folder
    local job = coroutine.create(function()
        local data = DyomMissionZip.build(folder,files,function() coroutine.yield() end)
        local path = "exports/" .. folder .. ".zip"
        if Packages.write(path,data) then
            if isElement(p) then msg(p,"Exported to " .. path .. " on the server.") end
        elseif isElement(p) then
            msg(p,"Could not write " .. path)
        end
    end)
    packageJobs[p] = job
    local function step()
        local ok,err = coroutine.resume(job)
        if not ok then
            outputServerLog("[DYOM] ZIP export failed: " .. tostring(err))
            if isElement(p) then msg(p,"ZIP export failed.") end
        end
        if ok and coroutine.status(job) ~= "dead" then setTimer(step,50,1)
        else packageJobs[p] = nil end
    end
    step()
end)

addEvent("dyom:copyMissionPackage",true)
DyomGame.on("dyom:copyMissionPackage",resourceRoot,function(draft,request)
    local p = client
    if not packageRequest(p) then return end
    if DyomDesign and DyomDesign.isGuest(p) then return msg(p,"The host saves a mission you design together.") end
    local author = accountOf(p)
    if not author then return msg(p,"Log in to copy missions.") end
    local mission,reason = cleanMission(draft)
    if not mission then return msg(p,reason) end
    local index,_,_,issue = refreshLibrary()
    if issue then return msg(p,issue) end
    local info = index[packageEditorKeys[p] or ""]
    if info and not canReadAssets(p,info) then return msg(p,"Mission package unavailable.") end
    local folder = accountMissionFolder(author,mission.name)
    if folderTaken(folder) or findLibraryKey(index,folder) then
        return msg(p,"Choose a different name for the copy.")
    end
    mission.author,mission.formatVersion = author,1
    local manifest,problem=encodeMission(mission)
    if not manifest then return msg(p,problem) end
    local files,err = {},nil
    if info and validLibraryKey(info.folder) then files,err = Packages.files(info.folder,manifest,mission) end
    if not files then return msg(p,err) end
    local dir = Packages.root(folder)
    local written = {}
    local function rollback()
        for _,path in ipairs(written) do fileDelete(path) end
    end
    for _,entry in ipairs(files) do
        if entry.name ~= "mission.json" then
            local path = dir .. entry.name
            if not Packages.write(path,entry.data) then rollback(); return msg(p,"Could not copy " .. entry.name) end
            written[#written+1] = path
        end
    end
    if #files == 0 then
        local rows,reason = Packages.refresh(folder)
        if not rows then return msg(p,reason) end
        written[#written+1] = dir .. "audio/audio.xml"
    end
    if not Packages.write(dir .. "mission.json",manifest) then rollback(); return msg(p,"Could not write the copy.") end
    written[#written+1] = dir .. "mission.json"
    index[folder] = DyomLibrary.saved(mission,folder)
    if not saveIndex(index) then rollback(); return msg(p,"Could not update the mission library.") end
    local guided,missing=Packages.ensureGuides(folder)
    if not guided then msg(p,"Could not create "..missing) end
    packageEditorKeys[p] = folder
    triggerClientEvent(p,"dyom:missionPackageSaved",resourceRoot,folder,folder,tonumber(request))
    sendPackageCatalog(p,folder,Packages.catalog(folder))
    if DyomDesign then DyomDesign.saved(p,folder,folder) end
    msg(p,"Saved a copy as " .. folder .. "/mission.json.")
end)

local function lobbyAvailable(p)
    return isElement(p) and getElementType(p) == "player" and DyomGame.authorized(p) and not occupied(p)
        and not isPedDead(p)
end

-- Joining a lobby does not move anyone. Require everyone on foot at launch.
local function available(p)
    return lobbyAvailable(p) and not isPedInVehicle(p)
end

-- The menu hides chat, so report failed lobby actions to its status line too.
local function coopError(host,code,text)
    triggerClientEvent(host,"dyom:coopError",resourceRoot,code)
    msg(host,text)
end

-- Lobby previews may read a published mission's actors only. Never change the
-- editor's catalogue, base models or access to other package files.
do
    local catalogs=LobbySkins.catalogs
    addEvent("dyom:scanLobbySkins",true)
    DyomGame.on("dyom:scanLobbySkins",resourceRoot,function(key)
        local p=client
        if not lobbyAvailable(p) or (key~="legacy:" and not validLibraryKey(key)) then return end
        local invite=invitations[p]
        local lobby=lobbies[p] or invite and invite.accepted and invite.lobby
        if lobby and LobbySkins.catalogKey(lobby.key)~=key then return end
        local previous=catalogs[p]
        local now=getTickCount()
        if previous and (now-previous.at)%4294967296<800 then
            return triggerClientEvent(p,"dyom:lobbyCatalog",resourceRoot,key,false,"Please refresh again in a moment.")
        end
        local catalog={at=now,key=key,models={}}
        catalogs[p]=catalog
        local rows,entries
        if key=="legacy:" then
            rows,entries=Packages.visuals(nil,false,nil,false,true)
        else
            local info=loadIndex()[key]
            if DyomLibrary.visible(info,accountOf(p)) and validLibraryKey(info.folder)
                and fileExists(libraryMissionPath(info,key)) then
                rows,entries=Packages.visuals(info.folder,false,nil,false,true)
            end
        end
        Packages.grant(p,"lobby",rows and entries or {})
        for _,row in ipairs(rows and rows.actors or {}) do
            if not row.error then catalog.models[row.id]=true end
        end
        triggerClientEvent(p,"dyom:lobbyCatalog",resourceRoot,key,rows and rows.actors or false,
            not rows and (entries or "No mission skins available.") or nil)
    end)

    function LobbySkins.validate(p,key,skin)
        if skin=="random" or skin==false then return skin end
        if type(skin)=="number" then
            for _,id in ipairs(getValidPedModels(false)) do if id==skin then return id end end
        elseif type(skin)=="table" then
            local catalog=catalogs[p]
            local id=D.assetName(skin.customModel)
            if catalog and catalog.key==LobbySkins.catalogKey(key) and catalog.models[id] then return {customModel=id} end
        end
    end
end

addEvent("dyom:invite",true)
DyomGame.on("dyom:invite",resourceRoot,function(key,guest,randomSkins,assignments)
    local host = client
    if source ~= resourceRoot or not host or host == guest then return end
    local live=key==DyomCore.LIVE_KEY and DyomDesign~=nil
    if not (lobbyAvailable(host) or live and busy(host)) or not lobbyAvailable(guest) then
        return coopError(host,"unavailable","Both players must be available.")
    end
    if live and (DyomDesign.session(host) or DyomDesign.session(guest) or not available(guest)
        or not busy(host) and not available(host)) then return coopError(host,"busy","Both designers must be free and on foot.") end
    if live and busy(host) and not DyomGame.inMenu(guest) then
        return coopError(host,"designmenu","While playing a mission, invite a designer who is in the menu.")
    end
    if invitations[host] or invitations[guest] or lobbies[guest] then
        return coopError(host,"taken","A player already belongs to a co-op lobby.")
    end
    local lobby = lobbies[host]
    if lobby and lobby.key ~= key then return coopError(host,"locked","Use /dyomdecline to cancel the current lobby first.") end
    local count = 0
    if lobby then for _ in pairs(lobby.members) do count = count+1 end end
    if live and count>0 then return coopError(host,"designtwo","Only two players can design together.") end
    if count >= MAX_GUESTS then return coopError(host,"full","The lobby has reached the four-player limit.") end
    -- RANDOM_KEY: a lobby for a random DYOM mission, picked when the host starts it
    local m,reason
    if key == DyomCore.RANDOM_KEY and DyomLegacy and DyomLegacy.playRandom then m = {name="a random DYOM mission"}
    elseif live then m={name=busy(host) and "Design together after the mission" or "Design together"}
    elseif key == DyomCore.DESIGN_KEY then m = {name="design a new mission"}
    else m,reason = loadMission(key,host,true) end
    if not m then return coopError(host,"missing",reason or "Mission not found.") end
    if not lobby then
        lobby={key=key,name=m.name,members={},randomSkins=randomSkins==true,assignments={}}
        if type(assignments)=="table" then
            for number=2,4 do
                lobby.assignments[number]=LobbySkins.validate(host,key,assignments[number]) or nil
            end
        end
    end
    lobbies[host] = lobby
    inviteId = inviteId + 1
    local invite = {id=inviteId,host=host,lobby=lobby}
    lobby.members[guest],invitations[guest] = invite,invite
    invite.timer = setTimer(function()
        if invitations[guest] ~= invite then return end
        removeInvite(guest)
        msg(host,"Invitation to " .. getPlayerName(guest) .. " expired.")
        msg(guest,"Co-op invitation expired.")
    end,INVITE_TIMEOUT_MS,1)
    triggerClientEvent(guest,"dyom:invitePrompt",resourceRoot,invite.id,getPlayerName(host),m.name,INVITE_TIMEOUT_MS,live)
    sendLobby(host)
    msg(host,"Invitation sent to " .. getPlayerName(guest) .. ".")
    msg(guest,("%s invited you to '%s'. Use /dyomjoin or /dyomdecline within %d seconds.")
        :format(getPlayerName(host),m.name,INVITE_TIMEOUT_MS/1000))
end)

local function declineCoop(p)
    local lobby = lobbies[p]
    if lobby then
        for member in pairs(lobby.members) do msg(member,"The host cancelled the co-op lobby.") end
        clearLobby(p)
        return msg(p,"Co-op lobby cancelled.")
    end
    local invite = removeInvite(p)
    if invite then
        msg(invite.host,getPlayerName(p) .. " left the co-op lobby.")
        msg(p,"Co-op invitation cancelled.")
    end
end
DyomGame.command("dyomdecline",declineCoop)
addEvent("dyom:leaveLobby",true)
DyomGame.on("dyom:leaveLobby",resourceRoot,function()
    if source==resourceRoot and client then declineCoop(client) end
end)

local function joinCoop(p,fromPrompt)
    local invite = invitations[p]
    if not invite then return msg(p,"No incoming co-op invitation.") end
    if invite.accepted then return msg(p,"Waiting for the host to start the mission.") end
    if not lobbyAvailable(p) then return msg(p,"You are unavailable to join.") end
    local live=invite.lobby.key==DyomCore.LIVE_KEY
    if live and DyomGame.editing(p) and fromPrompt~=true then return msg(p,"Use the invitation window to protect your current draft.") end
    if live and busy(invite.host) and not DyomGame.inMenu(p) then
        return msg(p,"Return to the menu before waiting for a designer in a mission.")
    end
    if invite.timer and isTimer(invite.timer) then killTimer(invite.timer) end
    invite.timer,invite.accepted = nil,true
    closeInvitePrompt(p,invite)
    sendLobby(invite.host)
    if live then return DyomDesign.continueInvite(invite.host) end
    msg(invite.host,getPlayerName(p) .. " joined. Use /dyomstart when ready.")
    msg(p,"You joined the lobby. Waiting for the host to start.")
end
DyomGame.command("dyomjoin",joinCoop)

addEvent("dyom:answerInvite",true)
DyomGame.on("dyom:answerInvite",resourceRoot,function(id,accept)
    if source ~= resourceRoot or not client or type(accept) ~= "boolean" then return end
    local invite = invitations[client]
    if not invite or invite.accepted or invite.id ~= id then return end
    if accept then joinCoop(client,true) else declineCoop(client) end
end)

local function startCoop(host)
    local lobby = lobbies[host]
    if not lobby then return coopError(host,"invite","Open Co-op and invite a partner first.") end
    if not available(host) then return coopError(host,"busy","You must be available and on foot.") end
    local members = {}
    for member,invite in pairs(lobby.members) do
        if invite.accepted then
            if not available(member) then return coopError(host,"busy",getPlayerName(member) .. " must be available and on foot.") end
            members[#members+1] = member
        end
    end
    if #members == 0 then return coopError(host,"wait","Wait for at least one player to accept.") end
    if lobby.key == DyomCore.DESIGN_KEY or lobby.key==DyomCore.LIVE_KEY then return coopError(host,"designonly","Choose Design together for a new mission.") end
    if lobby.key == DyomCore.RANDOM_KEY then
        -- the download picks the mission, then it starts for this lobby (DyomCore.startForLobby)
        for _,member in ipairs(members) do msg(member,"The host is looking for a random DYOM mission...") end
        return DyomLegacy.playRandom(host)
    end
    local m,reason,pays = loadMission(lobby.key,host,true)
    if not m then return coopError(host,"missing",reason or "Mission not found.") end
    for member,invite in pairs(lobby.members) do
        if not invite.accepted then msg(member,"The host already started the mission.") end
    end
    startMission(host,m,pays,members,lobby.randomSkins)
end
DyomGame.command("dyomstart",startCoop)

-- Starts a mission that was not picked from the lobby (legacy list, random DYOM mission) for the host
-- and everyone in their co-op lobby who accepted the invitation and is free.
DyomCore.RANDOM_KEY = "legacy-random:online"

-- for server_design.lua
DyomCore.lobbyError,DyomCore.playerFree,DyomCore.closeLobby = coopError,available,clearLobby
function DyomCore.lobby(host) return lobbies[host] end
function DyomCore.editorOpened(p) editorSessions[p] = true end
-- the guest sees the same mission folder in the editor (to look at; only the host may change it)
function DyomCore.shareEditing(host,guest)
    local key = packageEditorKeys[host]
    DyomCore.clearEditing(guest)
    local info = key and loadIndex()[key]
    if canReadAssets(host,info) and validLibraryKey(info.folder) then
        packageEditorKeys[guest]=key
        return key,info.folder
    end
end
function DyomCore.sendEditingCatalog(p)
    local key = packageEditorKeys[p]
    local info = key and loadIndex()[key]
    if canReadAssets(p,info) and validLibraryKey(info.folder) then sendPackageCatalog(p,key,Packages.catalog(info.folder)) end
end

-- before a random mission is looked for: players invited but not answered yet hold it back
function DyomCore.lobbyPending(host)
    local lobby = lobbies[host]
    local waiting = {}
    for member,invite in pairs(lobby and lobby.members or {}) do
        if not invite.accepted and isElement(member) then waiting[#waiting+1] = getPlayerName(member) end
    end
    return #waiting > 0 and table.concat(waiting,", ") or nil,lobby ~= nil
end

-- Menu chat is hidden. Only the host and guests who joined see download progress.
function DyomCore.randomStatus(host,code,attempt,total)
    if not isElement(host) then return end
    local recipients={host}
    local lobby=lobbies[host]
    if lobby then
        for member,invite in pairs(lobby.members) do
            if invite.accepted and isElement(member) then recipients[#recipients+1]=member end
        end
    end
    triggerClientEvent(recipients,"dyom:legacyRandomStatus",resourceRoot,host,code,attempt,total)
end

function DyomCore.startForLobby(host, m, pays)
    if not available(host) then return end
    local lobby = lobbies[host]
    local members = {}
    if lobby then
        for member,invite in pairs(lobby.members) do
            if invite.accepted and available(member) then members[#members+1] = member
            elseif invite.accepted then msg(member,"You were busy, so the host started the mission without you.")
            else msg(member,"The host already started the mission.") end
        end
    end
    if #members > 0 then
        msg(host,("Playing with %d co-op partner(s)."):format(#members))
        return startMission(host,m,pays,members,lobby.randomSkins)
    end
    return startMission(host,m,pays)
end
addEvent("dyom:startCoop",true)
DyomGame.on("dyom:startCoop",resourceRoot,function()
    if source == resourceRoot and client then startCoop(client) end
end)

addEvent("dyom:snowMode",true)
DyomGame.on("dyom:snowMode",resourceRoot,function(enabled)
    if source~=resourceRoot or not client or type(enabled)~="boolean" or occupied(client) then return end
    local invite=invitations[client]
    if invite and invite.accepted then return end
    if (legacySnow[client]==true)~=enabled then
        legacySnow[client]=enabled
        sendLobby(client)
    end
end)

-- Host settings follow mission player numbers. A guest's own choice follows
-- that player and is suspended while a host override is in effect.
addEvent("dyom:assignLobbySkin",true)
DyomGame.on("dyom:assignLobbySkin",resourceRoot,function(number,skin)
    local lobby=lobbies[client]
    if not lobby then return end
    if number=="reset" then
        lobby.randomSkins,lobby.assignments=false,{}
        for _,invite in pairs(lobby.members) do invite.skin=nil end
    else
        if lobby.randomSkins or (number~=2 and number~=3 and number~=4) then return end
        local pick=LobbySkins.validate(client,lobby.key,skin)
        if pick==nil then return sendLobby(client,client) end
        lobby.assignments[number]=pick or nil
    end
    sendLobby(client)
end)

addEvent("dyom:lobbySkin",true)
DyomGame.on("dyom:lobbySkin",resourceRoot,function(skin)
    local invite=invitations[client]
    if not invite or not invite.accepted then return end
    local lobby=invite.lobby
    if lobby.randomSkins or lobby.assignments[invite.number] then return end
    local pick=LobbySkins.validate(client,lobby.key,skin)
    if pick==nil then return sendLobby(invite.host,client) end
    if invite.skin==(pick or nil) then return end
    invite.skin=pick or nil
    sendLobby(invite.host)
end)

addEvent("dyom:randomGuestSkins",true)
DyomGame.on("dyom:randomGuestSkins",resourceRoot,function(enabled)
    if source ~= resourceRoot or not client or type(enabled) ~= "boolean" then return end
    local lobby = lobbies[client]
    if lobby and lobby.randomSkins~=enabled then
        lobby.randomSkins=enabled
        sendLobby(client)
    end
end)

DyomGame.on("dyom:playSaved", resourceRoot, function(key)
    if source ~= resourceRoot or not client or occupied(client) then return end
    if isPedInVehicle(client) then return msg(client,"Exit your vehicle before starting a mission.") end
    local m, reason, pays = loadMission(key,client)
    if not m then return msg(client,reason or "Mission not found.") end
    m.ownKey = key
    startMission(client,m,pays)
end)

function DyomCore.openMission(client,key,shared)
    local m, reason = loadMission(key,client,shared)
    if m then m.libraryKey=nil end
    if not m then return msg(client,reason or "Mission not found.") end
    if not isPedDead(client) then
        local start = m.start
        if isPedInVehicle(client) then removePedFromVehicle(client) end
        setElementInterior(client,start.int,start.x,start.y,start.z)
        setElementPosition(client,start.x,start.y,start.z)
        setElementRotation(client,0,0,start.rot)
        setElementVelocity(client,0,0,0)
    end
    packageEditorKeys[client] = validLibraryKey(key) and key or nil
    Packages.clear(client,"editor")
    triggerClientEvent(client, "dyom:missionData", resourceRoot, m,packageEditorKeys[client])
    if m.packageFolder then
        sendPackageCatalog(client,key,Packages.catalog(m.packageFolder))
    end
    return true
end
DyomGame.on("dyom:load", resourceRoot, function(key)
    if source ~= resourceRoot or not client or occupied(client) or DyomDesign and DyomDesign.session(client) then return end
    DyomCore.openMission(client,key)
end)

DyomGame.on("dyom:delete", resourceRoot, function(key,origin)
    local p = client
    if source ~= resourceRoot or not p or occupied(p) or not validLibraryKey(key) then return end
    local index = loadIndex()
    local info = index[key]
    if not DyomLibrary.visible(info,accountOf(p)) then return end
    if not editablePackage(p,info) then
        return msg(p, "You can only delete your own missions.")
    end
    local path = libraryMissionPath(info,key)
    local legacy = legacyMissionPath(key)
    local previous = readFile(path)
    if fileExists(path .. ".bak") and not fileDelete(path .. ".bak") or fileExists(path) and not fileDelete(path) then
        return msg(p,"Could not delete the mission file.")
    end
    index[key] = path ~= legacy and fileExists(legacy) and {hiddenLegacy=true} or nil
    if not saveIndex(index) then
        if previous then writeFile(path,previous) end
        return msg(p,"Could not update the mission library.")
    end
    DyomCore.withdrawMission(key,info)
    msg(p, "Deleted '" .. tostring(info.name) .. "'.")
    sendList(p,nil,origin=="home" and "dyom:homeList" or nil)
end)

-- Hooks for the stealth camera module (server_cameras.lua) and the legacy player (server_legacy.lua)
DyomCore = DyomCore or {}
-- Keep AI drivers and their vehicles on the same host. Never override a human driver.
setTimer(function()
    for _,s in pairs(running) do
        if s.members and #s.members > 0 and not s.failed and not s.done and s.vehicleRoutes then
            -- cars on a route, and cars whose driver follows / attacks the player (driver AI)
            local cars = {}
            for vehicle in pairs(s.vehicleRoutes) do cars[vehicle] = true end
            for _,ped in pairs(s.peds or {}) do
                local car = isElement(ped) and not isPedDead(ped) and getPedOccupiedVehicle(ped)
                local ai = car and getVehicleOccupant(car,0) == ped and getElementData(ped,"dyom:ai")
                if type(ai) == "table" and ai.driveMode and ai.driveMode ~= "off" then cars[car] = true end
            end
            for vehicle in pairs(cars) do
                if isElement(vehicle) and not isVehicleBlown(vehicle) then
                    local driver = getVehicleOccupant(vehicle,0)
                    if not driver or getElementType(driver) ~= "player" then
                        if getElementSyncer(vehicle) ~= s.player then DyomPedSync.initial(vehicle,s) end
                        if driver and getElementSyncer(driver) ~= s.player then DyomPedSync.initial(driver,s) end
                    end
                end
            end
        end
    end
end,1000,0)

DyomCore.nextDim = nextDim
DyomCore.releaseCutsceneMotion = releaseCutsceneMotion
DyomCore.returnHost = returnHost
DyomCore.canManageLibrary = canManageLibrary
function DyomCore.legacyLobbyOpen(key)
    for _,lobby in pairs(lobbies) do
        if lobby.key=="legacy:"..key then return true end
    end
    return false
end
DyomCore.occupied = occupied
DyomCore.fail = failMission
DyomCore.alert = alertActor
DyomCore.active = activeMember
DyomCore.reportInventory = reportInventory
DyomCore.start = startMission
DyomCore.advance = advance
DyomCore.running = running
DyomCore.after = after
DyomCore.setVehicleRoute = setVehicleRoute
DyomCore.stopVehicleRoute = stopVehicleRoute
DyomCore.publishVehicleSegment = publishVehicleSegment
DyomCore.audience = audience
DyomCore.attachRouteFollowers = attachRouteFollowers
DyomCore.randomPlayer = randomPlayer
DyomCore.nearestPlayer = nearestPlayer
DyomCore.activePlayers = activePlayers
DyomCore.isCurrent = isCurrent
DyomCore.monitor = monitor
-- a vehicle that lives until the current objective ends
function DyomCore.trackVehicle(s,vehicle,interior) return track(s,s.cur,vehicle,interior) end
DyomCore.eachParticipant = eachParticipant
