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
function encodeString(_,data) return data end
function triggerClientEvent(_,event,_,token) sent[#sent+1] = {event,token} end
function triggerLatentClientEvent(_,event,_,_,_,token,offset,total,data)
    sent[#sent+1] = {event,token,data,offset,total}
    return true
end
function getLatentEventHandles() return {1} end
function getLatentEventStatus() return false end

dofile("options.lua")
dofile("server_mission_packages.lua")
DyomObjects = {decode=function() return {{sound={url="audio:generator.wav"}}} end}
local P = DyomPackages
local folder = "Kowalski_Nocna_zmiana"
local dir = P.root(folder)
files[dir .. "audio/Intro & Main.OGG"] = "OggS-original"
files[dir .. "audio/Poscig.mp3"] = "ID3-track"
files[dir .. "audio/generator.wav"] = "RIFF0000WAVE-track"
files[dir .. "audio/broken.wav"] = "not audio"
files[dir .. "text/pl.json"] = '{"intro":"Czesc"}'
files[dir .. "cover.jpg"] = "\255\216-picture"

assert(DyomOptions.musicUrl("audio:Intro & Main.OGG") == "audio:intro & main.ogg")
assert(not DyomOptions.musicUrl("audio:../secret.wav"))
assert(not DyomOptions.musicUrl("audio:..\\secret.wav"))
assert(not DyomOptions.pictureUrl("audio:Intro & Main.OGG"))
assert(DyomOptions.musicUrl("https://example.com/song.ogg") == "https://example.com/song.ogg")
assert(DyomOptions.names.retryPoint == "Set respawn")

local rows,issues = assert(P.refresh(folder))
assert(#rows == 3 and #issues == 1)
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
local package = assert(P.files(folder,'{"name":"Nocna zmiana"}'))
assert(#package == 7 and package[1].name == "mission.json")
assert(P.cover(folder).ext == "jpg")
print("Mission catalog, references, translations, export inputs and transfer permissions passed.")

local requests = {}
function addCommandHandler() end
function isTimer() return false end
function setTimer() end
function triggerServerEvent(_,_,token,offset) requests[#requests+1] = {token,offset} end
function decodeString(_,data) return data end
dofile("client/mission_assets.lua")
local chunkSize = 512*1024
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
