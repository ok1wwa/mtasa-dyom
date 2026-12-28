local files,events,sent = {},{},{}
resourceRoot = {}
local player = {}
local function unescape(value)
    return (value:gsub("&quot;",'"'):gsub("&apos;","'"):gsub("&lt;","<"):gsub("&gt;",">"):gsub("&amp;","&"))
end
function fileExists(path) return files[path] ~= nil end
function fileOpen(path) return files[path] and {path=path} end
function fileGetSize(file) return #files[file.path] end
function fileRead(file,size) return files[file.path]:sub(1,size) end
function fileClose() end
function fileCreate(path) files[path] = ""; return {path=path} end
function fileWrite(file,data) files[file.path] = data; return #data end
function fileDelete(path) files[path] = nil; return true end
function fileRename(path,target)
    if not files[path] or files[target] then return false end
    files[target],files[path] = files[path],nil
    return true
end
function pathIsFile(path) return fileExists(path) end
local unreadableDirectory
function pathIsDirectory(path)
    assert(path:sub(-1) ~= "/", "MTA rejects directory paths with a trailing slash")
    local prefix = path .. "/"
    for file in pairs(files) do if file:sub(1,#prefix) == prefix then return true end end
    return false
end
function pathListDir(path)
    assert(path:sub(-1) ~= "/", "MTA rejects directory paths with a trailing slash")
    if path == unreadableDirectory then return false end
    local prefix,rows = path .. "/",{}
    for file in pairs(files) do
        if file:sub(1,#prefix) == prefix then
            local name = file:sub(#prefix+1)
            if not name:find("/",1,true) then rows[#rows+1] = name end
        end
    end
    return rows
end
function xmlLoadFile(path)
    local nodes = {}
    for track in files[path]:gmatch("<track (.-) />") do
        local node = {}
        for attribute,value in track:gmatch('(%a+)="([^"]*)"') do node[attribute] = unescape(value) end
        nodes[#nodes+1] = node
    end
    return {nodes=nodes}
end
function xmlNodeGetName() return "audio" end
function xmlNodeGetChildren(xml) return xml.nodes end
function xmlNodeGetAttribute(node,attribute) return node[attribute] end
function xmlUnloadFile() end
function fromJSON(data)
    if data == '{"intro":"Czesc"}' then return {intro="Czesc"} end
end
function hash(_,data)
    local value = 0
    for i=1,#data do value = (value*31+data:byte(i))%2147483647 end
    return ("%064x"):format(value)
end
function addEvent() end
function addEventHandler(name,_,handler) events[name] = handler end
function triggerEvent(name,element,...)
    if events[name] then events[name](...) end
end
function encodeString(_,data) return data end
function triggerClientEvent(_,event,_,token) sent[#sent+1] = {event,token} end
function triggerLatentClientEvent(_,event,_,_,_,token,offset,total,data)
    sent[#sent+1] = {event,token,data,offset,total}
    return true
end
function getLatentEventHandles() return {1} end
function getLatentEventStatus() return false end

dofile("modules/options.lua")
dofile("tests/support/session.lua")
dofile("client/editor_skin_names.lua")
function getValidPedModels() return {312,0,1} end
function getVehicleNameFromModel(id) return id==411 and "Infernus" or nil end
function getWeaponNameFromID(id) return "Item "..id end
dofile("server/server_data.lua")
dofile("server/server_mission_packages.lua")
DyomObjects = {decode=function() return {{sound={url="audio:generator.wav"}}} end}
local P = DyomPackages
local folder = "Kowalski_Nocna_zmiana"
local dir = P.root(folder)
files[dir .. "audio/Intro & Main.OGG"] = "OggS-original"
files[dir .. "audio/Poscig.mp3"] = "ID3-track"
files[dir .. "audio/generator.wav"] = "RIFF0000WAVE-track"
files[dir .. "audio/broken.wav"] = "not audio"
files[dir .. "audio/empty.mp3"] = ""
files[dir .. "audio/oversize.mp3"] = string.rep("x",DyomOptions.audioLimits.fileBytes+1)
files[dir .. "text/pl.json"] = '{"intro":"Czesc"}'
files[dir .. "cover.jpg"] = "\255\216-picture"

assert(DyomOptions.musicUrl("audio:Intro & Main.OGG") == "audio:intro & main.ogg")
assert(not DyomOptions.musicUrl("audio:../secret.wav"))
assert(not DyomOptions.musicUrl("audio:..\\secret.wav"))
assert(not DyomOptions.pictureUrl("audio:Intro & Main.OGG"))
assert(DyomOptions.musicUrl("https://example.com/song.ogg") == "https://example.com/song.ogg")
assert(DyomOptions.names.retryPoint == "Set respawn")

local rows,issues = assert(P.refresh(folder))
assert(#rows == 3 and #issues == 3)
assert(issues[1]:find("file header does not match .wav",1,true))
assert(issues[2]:find("file is empty",1,true))
assert(issues[3]:find("limit: 12 MiB",1,true))
assert(files[dir .. "audio/audio.xml"]:find("Intro &amp; Main.OGG",1,true))
assert(#P.catalog(folder) == 3)

local catalog = files[dir .. "audio/audio.xml"]
unreadableDirectory = dir .. "audio"
local failed,reason = P.refresh(folder)
assert(not failed and reason:find(unreadableDirectory,1,true))
assert(files[dir .. "audio/audio.xml"] == catalog)
local cannotExport,exportReason = P.files(folder,'{"name":"Nocna zmiana"}')
assert(not cannotExport and exportReason == reason)
unreadableDirectory = nil

local emptyFolder = "Autor_Nowa_misja"
assert(#assert(P.refresh(emptyFolder)) == 0)
assert(fileExists(P.root(emptyFolder) .. "audio/audio.xml"))
local m = {packageFolder=folder,music="audio:poscig.mp3",player={},objectives={
    {sound="audio:intro & main.ogg",subtitleKey="intro"},{sound="audio:missing.ogg"},
}}
local before = P.prepare(m)
assert(#before.used == 3)
local token = P.source(before,m.objectives[1].sound)
assert(token:match("^asset:ogg:"))
assert(P.subtitle(before,"intro").pl == "Czesc")
assert(P.source(before,m.objectives[2].sound) == "")
assert(P.check(folder,m,rows)[1] == "Objective 2: missing missing.ogg")

local event = events["dyom:requestMissionAsset"]
source,client = resourceRoot,player
event(token,0)
assert(sent[#sent][1] == "dyom:missionAssetFailed")
P.grant(player,"run",before.used)
files[dir .. "audio/Intro & Main.OGG"] = "OggS-replacement"
event(token,0)
assert(sent[#sent][1] == "dyom:missionAsset" and sent[#sent][3] == "OggS-original")
assert(P.refresh(folder))
local after = P.prepare(m)
assert(P.source(after,m.objectives[1].sound) ~= token)
P.clear(player,"run")
event(token,0)
assert(sent[#sent][1] == "dyom:missionAssetFailed")

assert(not P.files(folder,'{"name":"Nocna zmiana"}'))
files[dir .. "audio/broken.wav"] = nil
files[dir .. "audio/empty.mp3"] = nil
files[dir .. "audio/oversize.mp3"] = nil
local package = assert(P.files(folder,'{"name":"Nocna zmiana"}'))
assert(#package == 14 and package[1].name == "mission.json") -- includes seven portable guides
assert(P.cover(folder).ext == "jpg")
print("Mission catalog, references, translations, export inputs and transfer permissions passed.")

local requests = {}
function addCommandHandler() end
function isTimer() return false end
function setTimer() end
function triggerServerEvent(_,_,token,offset) requests[#requests+1] = {token,offset} end
function decodeString(_,data) return data end
dofile("client/mission_assets.lua")
local chunkSize = DyomOptions.assetChunkBytes
local audio = "ID3" .. string.rep("a",chunkSize)
local digest = hash("sha256",audio)
local mp3 = "asset:mp3:" .. digest
local downloaded
DyomMissionAssets.fetch(mp3,function(path) downloaded = path end)
assert(requests[1][1] == mp3 and requests[1][2] == 0)
events["dyom:missionAsset"](mp3,0,#audio,audio:sub(1,chunkSize))
assert(not downloaded and requests[2][2] == chunkSize)
events["dyom:missionAsset"](mp3,chunkSize,#audio,audio:sub(chunkSize+1))
assert(files[downloaded] == audio)
DyomMissionAssets.fetch(mp3,function(path) assert(path == downloaded) end)
assert(#requests == 2)

function guiGetScreenSize() return 2048,864 end
dofile("client/editor_asset_preview.lua")
local side,size = DyomAssetPreview.besidePanel(1218,1998)
assert(side < 0 and size > 0)
side,size = DyomAssetPreview.besidePanel(50,830)
assert(side > 0 and size > 0)
assert(not DyomAssetPreview.besidePanel(15,2035))
print("Client audio chunks, cache reuse, and preview placement passed.")

local now,sounds,messages = 0,{},{}
function getTickCount() return now end
function isElement(element) return type(element) == "table" and not element.destroyed end
function destroyElement(element) element.destroyed = true end
function playSound(path,loop)
    assert(fileExists(path))
    local sound = {path=path,loop=loop}
    sounds[#sounds+1] = sound
    return sound
end
function setSoundVolume(sound,volume) sound.volume = volume end
function outputChatBox(text) messages[#messages+1] = text end
function isPlayerHudComponentVisible() return true end
function setPlayerHudComponentVisible() end
function toggleAllControls() end
function setCameraTarget() end
function setCameraMatrix() end
function bindKey() end

dofile("client/mission_package_editor.lua")
dofile("client/audio.lua")
dofile("client/music.lua")
dofile("client/cutscene.lua")
DyomMissionPackageEditor.setMission(folder,folder)
local clip = "OggS-preview"
local clipToken = "asset:ogg:" .. hash("sha256",clip)
local statsUpdates = 0
events["dyom:missionAudioStatsChanged"] = function() statsUpdates = statsUpdates+1 end
events["dyom:missionPackageCatalog"](folder,{{id="intro.ogg",token=clipToken,size=#clip}},{})
local tracks,bytes = DyomMissionPackageEditor.audioUsage()
assert(statsUpdates == 1 and tracks == 1 and bytes == #clip)
DyomMissionPackageEditor.setMission(folder,folder)
assert(statsUpdates == 2 and DyomMissionPackageEditor.audioUsage() == 0)
events["dyom:missionPackageCatalog"](folder,{{id="intro.ogg",token=clipToken,size=#clip}},{})
local shot = {mode="static",seconds=1,cx=0,cy=0,cz=0,lx=1,ly=0,lz=0,
    sound="audio:intro.ogg",soundVolume=43,soundLoop=true}
assert(dyomStartCutscene(shot,nil,{preview=true}))
assert(requests[#requests][1] == clipToken)
now = 2000
events.onClientPreRender(16)
assert(dyomCutsceneActive and #sounds == 0)
events["dyom:missionAsset"](clipToken,0,#clip,clip)
assert(#sounds == 1 and sounds[1].loop and sounds[1].volume == 0.43)
now = 2500
events.onClientPreRender(16)
assert(dyomCutsceneActive)
now = 3500
events.onClientPreRender(16)
assert(not dyomCutsceneActive and sounds[1].destroyed)

local status,loading,received = nil,false,{}
local other = "OggS-preview-standalone" .. string.rep("a",chunkSize)
local otherToken = "asset:ogg:" .. hash("sha256",other)
local function previewStatus(text,active)
    status,loading = text,active
end
assert(DyomMusic.preview(otherToken,70,previewStatus,function(bytes,total)
    assert(total == #other)
    received[#received+1] = bytes
end))
assert(status:match("^Downloading") and loading and #sounds == 1)
events["dyom:missionAsset"](otherToken,0,#other,other:sub(1,chunkSize))
assert(loading and received[1] == chunkSize and #sounds == 1)
events["dyom:missionAsset"](otherToken,chunkSize,#other,other:sub(chunkSize+1))
assert(status:match("^Preview started") and not loading and #sounds == 2 and not sounds[2].loop)
assert(received[2] == #other)
assert(not DyomMusic.preview(otherToken,70,previewStatus))
assert(status == "Preview stopped." and not loading and sounds[2].destroyed)

local stoppedClip = "OggS-stopped-standalone"
local stoppedToken = "asset:ogg:" .. hash("sha256",stoppedClip)
assert(DyomMusic.preview(stoppedToken,70,previewStatus,function() error("Received progress after stopping") end))
assert(loading)
assert(not DyomMusic.preview(nil,nil,previewStatus))
events["dyom:missionAsset"](stoppedToken,0,#stoppedClip,stoppedClip)
assert(status == "Preview stopped." and not loading and #sounds == 2)

local cancelClip = "OggS-cancelled"
local cancelToken = "asset:ogg:" .. hash("sha256",cancelClip)
events["dyom:missionPackageCatalog"](folder,{{id="intro.ogg",token=cancelToken,size=#cancelClip}},{})
assert(dyomStartCutscene(shot,nil,{preview=true}))
dyomStopCutscene()
events["dyom:missionAsset"](cancelToken,0,#cancelClip,cancelClip)
assert(not dyomCutsceneActive and #sounds == 2)
print("Cutscene audio loading, timing, cancellation, and standalone preview status passed.")

local delayed="OggS-timeout"
local delayedToken="asset:ogg:"..hash("sha256",delayed)
events["dyom:missionPackageCatalog"](folder,{{id="intro.ogg",token=delayedToken,size=#delayed}},{})
assert(dyomStartCutscene(shot,nil,{preview=true}))
now=now+25001
events.onClientPreRender(16)
assert(dyomCutsceneActive)
events["dyom:missionAsset"](delayedToken,0,#delayed,delayed)
assert(#sounds==2,"late audio after timeout")
now=now+1500
events.onClientPreRender(16)
assert(not dyomCutsceneActive)
assert(dyomStartCutscene(shot,nil,{preview=true,onFinish=function() error("stale preview callback") end}))
assert(dyomStartCutscene(shot,nil,{lead=localPlayer}))
assert(sounds[#sounds].destroyed)
dyomStopCutscene()

-- Portable folders, shared naming, references and editor/run download scopes.
local visual="Visuals"
local base=P.root(visual)
local function put(path,data) files[base..path]=data end
function fromJSON(raw)
    if raw=="old" then return {a="old",b="legacy"} end
    if raw=="new" then return {a="new"} end
end
put("text/pl.json","old")
put("subtitles/pl.json","new")
assert(P.texts(visual).pl.a=="new" and P.texts(visual).pl.b=="legacy")
assert(P.ensureGuides(visual))
for _,folder in ipairs({"actors","vehicles","weapons","audio","images","subtitles"}) do
    assert(files[base..folder.."/README.txt"]:find("in this folder",1,true))
end
assert(files[base.."actors/README.txt"]:find("312  psycho",1,true))
local oldGuide=files[base.."vehicles/README.txt"]:match("^(.-)\nBase ID")
put("vehicles/README.txt",assert(oldGuide))
put("actors/README.txt","Keep me")
assert(P.ensureGuides(visual) and files[base.."actors/README.txt"]=="Keep me")
assert(#P.refresh(visual)==0)
assert(not DyomOptions.assetName("../actor"))
assert(not DyomOptions.imageId("image:..\\secret.jpg"))
assert(DyomOptions.pictureUrl("image:Photo.JPG")=="image:photo.jpg")
assert(not DyomOptions.pictureUrl("image:test.lua"))
local function pair(name,id)
    local header="\0\0\0\1\0\0\0\0\0\0\0"..id
    put(name..".DFF","\16"..header)
    put(name..".txd","\22"..header)
end
pair("actors/Guard","a")
pair("vehicles/411_A","b")
pair("vehicles/411_B","c")
pair("vehicles/Custom","d")
put("images/Photo.JPG","\255\216\255jpeg")
put("images/card.png","\137PNG\r\n\26\n\0\0\0\13IHDR...")
put("actors/Bad.dff","broken")
put("vehicles/Bad.txd","\22\0\0\0\1\0\0\0\0\0\0\0x")
put("images/bad.jpg","not a picture")
local cat,assets,errors=P.visuals(visual,true)
assert(#errors==3 and #cat.actors==2 and #cat.vehicles==4 and #cat.images==3)
assert(cat.actors[1].error and cat.actors[2].id=="guard")
assert(cat.vehicles[1].model==411 and cat.vehicles[2].model==411)
assert(cat.vehicles[3].error=="Missing DFF file." and not cat.vehicles[4].model)
assert(files[base.."actors/actors.xml"]:find('id="guard"',1,true))
assert(not P.files(visual,"{}"))
put("actors/Bad.dff",nil)
put("vehicles/Bad.txd",nil)
put("images/bad.jpg",nil)
local gif="GIF89a\1\0\1\0\128\0\0\0\0\0\255\255\255,\0\0\0\0\1\0\1\0\0\2\2D\1\0;"
put("images/Intro.GIF",gif)
assert(DyomOptions.pictureUrl("image:Intro.GIF")=="image:intro.gif")
local mission={packageFolder=visual,player={customModel="guard"},peds={{customModel="guard"}},
    vehicles={{customModel="411_a",model=411},{customModel="411_b",model=411}},
    objectives={{type="picture",image="image:photo.jpg"},{type="picture",image="image:intro.gif"}}}
local result=P.prepare(mission)
assert(result.visuals.images["intro.gif"].token:match("^asset:gif:"))
local teleportOnly={packageFolder=visual,player={},objectives={{type="teleport",skin=7,customModel="guard"}}}
local teleportAssets=P.prepare(teleportOnly)
assert(teleportAssets.visuals.actors.guard and #teleportAssets.used==2 and #teleportAssets.issues==0)
assert(#result.used==8 and #result.issues==0)
assert(result.visuals.vehicles["411_a"].bases["411"] and not result.visuals.vehicles.custom)
assert(result.visuals.images["photo.jpg"].token:match("^asset:jpg:"))
for _,file in ipairs(result.used) do assert(not file.name:find("README")) end
local exported={}
for _,file in ipairs(assert(P.files(visual,"{}"))) do exported[file.name]=file.data end
assert(exported["images/Intro.GIF"]==gif)
assert(exported["actors/README.txt"]=="Keep me" and exported["README.txt"])
assert(exported["vehicles/Custom.DFF"] and exported["vehicles/vehicles.xml"] and exported["images/card.png"])
assert(exported["subtitles/pl.json"]=="new" and exported["text/pl.json"]=="old")
put("actors/Guard.txd",nil)
assert(#P.prepare(teleportOnly).issues==1)
assert(#P.prepare(mission).issues==1)
local check=table.concat(P.check(visual,mission,{})," ")
assert(check:find("actors/guard",1,true))
print("0.9.4 package guides, model pairs, images, legacy subtitles, checks and export passed.")

pair("actors/Guard","a")
local original=files[base.."vehicles/411_A.DFF"]
put("vehicles/411_A.DFF","\43\0\0\0\4\0\0\0\0\0\0\0abcd"..original)
assert(#P.prepare(mission).issues==0)
put("vehicles/411_A.DFF","\43\0\0\0\255\255\255\255\0\0\0\0abcd"..original)
assert(#P.prepare(mission).issues==1)
put("vehicles/411_A.DFF",original)
put("images/README.txt","")
local output=assert(P.files(visual,"{}",mission))
for _,file in ipairs(output) do
    if file.name=="images/README.txt" then assert(file.data:find("in this folder")) end
end
put("vehicles/411_A.DFF",nil)
put("vehicles/411_A.txd",nil)
local missing,errorText=P.files(visual,"{}",mission)
assert(not missing and errorText:find("vehicles/411_a",1,true))
pair("vehicles/411_A","b")
local reads={}
local originalRead=fileRead
function fileRead(file,size)
    reads[file.path]=(reads[file.path] or 0)+1
    return originalRead(file,size)
end
local package=P.prepare(mission)
assert(reads[base.."vehicles/411_A.DFF"]==1 and not reads[base.."vehicles/Custom.DFF"])
local wait={last=0}
P.sendRunAssets({dim=100,assetRun=77,package=package},player,wait)
source,client=resourceRoot,player
now=100
event(package.used[1].token,0)
assert(wait.last==100)
now=200
event(package.used[1].token,0)
assert(wait.last==100)
event(package.used[2].token,0)
assert(wait.last==200)
P.clear(player,"run")
print("UV dictionaries, guide fallback, missing pairs, selective reads and real download progress passed.")

-- A package with no actor, vehicle or image references can still override weapons.
assert(files[base.."actors/README.txt"]=="Keep me")
assert(files[base.."vehicles/README.txt"]:find("411  Infernus"))
assert(files[base.."weapons/README.txt"]:find("24  348  Item 24"))
local weaponsOnly={packageFolder=visual,player={weapon=24,customWeapon="24"},objectives={},
    peds={{weapon=24,customWeapon="24_red"}}}
pair("weapons/24_Red","r")
pair("weapons/24_Unused","u")
pair("weapons/24","w")
dofile("vehicles/vehicle_trunk.lua")
local trunkRun=P.prepare({packageFolder=visual,player={},objectives={},vehicles={
    {trunkEnabled=true,trunkItem6="24_red",trunkItem1=24},{trunkEnabled=false,trunkItem1="24_unused"}}})
assert(#trunkRun.used==2 and trunkRun.visuals.weapons["24_red"] and not trunkRun.visuals.weapons["24_unused"])
local extraRun=P.prepare({packageFolder=visual,player={equipmentVariants={["24"]="24_red"}},
    pickups={{kind="weapon",weapon=24,customWeapon="24"}},objectives={}})
assert(#extraRun.used==4 and extraRun.visuals.weapons["24_red"] and extraRun.visuals.weapons["24"])
local weaponRun=P.prepare(weaponsOnly)
assert(#weaponRun.used==4 and weaponRun.visuals.weapons["24"].model==348)
assert(weaponRun.visuals.weapons["24_red"] and not weaponRun.visuals.weapons["24_unused"])
local contents={}
for _,file in ipairs(assert(P.files(visual,"{}"))) do contents[file.name]=file.data end
assert(contents["weapons/24.DFF"] and contents["weapons/24.txd"] and contents["weapons/weapons.xml"])
pair("weapons/024","x")
pair("weapons/19","y")
put("weapons/25.txd",contents["weapons/24.txd"])
local invalid=P.prepare(weaponsOnly)
assert(#select(3,P.visuals(visual,false))==3 and #invalid.used==4)
assert(not P.files(visual,"{}"))
print("Weapon-only packages, invalid IDs, incomplete pairs and export passed.")
