-- Mission audio (client): background music with an optional mute window, one sound per objective, and the editor preview.
-- Links can be mp3 / ogg (also Drive / Dropbox share links) or YouTube; see client/audio.lua.
-- /dyommusic mutes or unmutes all mission audio.
DyomMusic = {}
local M = DyomMusic
local A = DyomAudio

local music,previewHandle,objectiveSound
local musicUrl
local gated = false     -- the mission mutes the music for some objectives

addEvent("dyom:music",true)
addEvent("dyom:musicGate",true)
addEvent("dyom:objectiveSound",true)
addEvent("dyom:objective",true)

local function report(label)
    return function(reason)
        outputChatBox(("[Audio] %s could not be played (%s). Check the mission audio file or the link."):format(label,reason),255,170,90)
    end
end

local function stopPreview()
    A.stop(previewHandle)
    previewHandle = nil
end

local function stopMission()
    A.stop(music)
    A.stop(objectiveSound)
    music,objectiveSound,musicUrl = nil,nil,nil
end

function M.stop()
    stopPreview()
    stopMission()
end

function M.isPreviewing()
    return previewHandle ~= nil and previewHandle.stopped ~= true
end

-- editor: toggle a preview of a link; returns true when it started
function M.preview(url,volume)
    if M.isPreviewing() then stopPreview(); return false end
    if (url or "") == "" then outputChatBox("[Audio] Choose a file or enter a link first.",255,190,110); return false end
    local handle,reason = A.open({url = url,volume = volume or 60,loop = false,preview = true,onFail = function(why)
        previewHandle = nil
        report("The preview")(why)
    end})
    if not handle then outputChatBox("[Audio] "..tostring(reason),255,170,90); return false end
    previewHandle = handle
    outputChatBox("[Audio] Preview started. Press the button again to stop.",120,220,255)
    return true
end

addEventHandler("dyom:music",resourceRoot,function(url,volume)
    if type(url) ~= "string" or url == "" then return end
    if music and not music.stopped and musicUrl == url then return A.setVolume(music,tonumber(volume) or 60) end
    A.stop(music)
    musicUrl = url
    music = A.open({url = url,volume = tonumber(volume) or 60,loop = true,muted = gated,onFail = report("The mission music")})
    if music and A.globalMuted then outputChatBox("[Audio] Mission audio is muted. /dyommusic turns it on.",120,220,255) end
end)

addEventHandler("dyom:musicGate",resourceRoot,function(muted)
    gated = muted == true
    A.setMuted(music,gated)
end)

-- the sound of an objective ends with the objective: the next objective (or the end of the mission) stops it
addEventHandler("dyom:objective",resourceRoot,function()
    A.stop(objectiveSound)
    objectiveSound = nil
end)

addEventHandler("dyom:objectiveSound",resourceRoot,function(url,volume,loop)
    A.stop(objectiveSound)
    objectiveSound = nil
    if type(url) == "string" and url ~= "" then
        objectiveSound = A.open({url = url,volume = tonumber(volume) or 80,loop = loop == true,onFail = report("The objective sound")})
    end
end)

addEvent("dyom:started",true)
addEventHandler("dyom:started",resourceRoot,function()
    stopPreview()
    stopMission()
    gated = false
end)

for _,name in ipairs({"dyom:ended","dyom:banner"}) do
    addEvent(name,true)
    addEventHandler(name,resourceRoot,function()
        stopMission()
        gated = false
    end)
end

local function toggleMute()
    A.globalMuted = not A.globalMuted
    A.refreshAll()
    outputChatBox(A.globalMuted and "[Audio] Mission audio muted." or "[Audio] Mission audio on.",120,220,255)
end
addCommandHandler("dyommusic",toggleMute)
addCommandHandler("dyomaudio",toggleMute)

addEventHandler("onClientResourceStop",resourceRoot,M.stop)
