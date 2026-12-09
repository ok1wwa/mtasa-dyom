-- Mission background music: a web link (mp3 / ogg) that loops while the mission runs.
-- Players can mute it with /dyommusic. The editor can preview a link with DyomMusic.preview().
DyomMusic = {}
local M = DyomMusic

local sound
local volume = 0.6
local muted = false
local previewing = false
local current

addEvent("dyom:music",true)

local function applyVolume()
    if isElement(sound) then setSoundVolume(sound,muted and 0 or volume) end
end

function M.stop()
    if isElement(sound) then destroyElement(sound) end
    sound,current,previewing = nil,nil,false
end

local function play(url,vol,preview)
    if current == url and isElement(sound) and previewing == preview then
        volume = math.max(0,math.min(1,vol/100))
        return applyVolume()
    end
    M.stop()
    volume = math.max(0,math.min(1,vol/100))
    sound = playSound(url,not preview)
    if not isElement(sound) then
        outputChatBox("[Music] The music link could not be opened.",255,170,90)
        return
    end
    current,previewing = url,preview
    applyVolume()
    local thisSound = sound
    addEventHandler("onClientSoundStream",thisSound,function(success,length,streamName,reason)
        if success then return end
        outputChatBox("[Music] The music could not be loaded ("..tostring(reason or "no reason given").."). Use a direct mp3 / ogg link.",255,170,90)
        if sound == thisSound then M.stop() end
    end)
    if preview then
        outputChatBox("[Music] Preview started. Press the button again to stop.",120,220,255)
    elseif muted then
        outputChatBox("[Music] Mission music is muted. /dyommusic turns it on.",120,220,255)
    end
end

-- editor: toggle a preview of a link; returns true when it started
function M.preview(url,vol)
    if previewing then M.stop(); return false end
    if (url or "") == "" then outputChatBox("[Music] Enter a music link first.",255,190,110); return false end
    play(url,vol or 60,true)
    return isElement(sound)
end

addEventHandler("dyom:music",resourceRoot,function(url,vol)
    if type(url) == "string" and url ~= "" then play(url,tonumber(vol) or 60,false) end
end)

addEvent("dyom:started",true)
addEventHandler("dyom:started",resourceRoot,function() if previewing then M.stop() end end)

for _,name in ipairs({"dyom:ended","dyom:banner"}) do
    addEvent(name,true)
    addEventHandler(name,resourceRoot,function()
        if not previewing then M.stop() end
    end)
end

addCommandHandler("dyommusic",function()
    muted = not muted
    applyVolume()
    outputChatBox(muted and "[Music] Mission music muted." or "[Music] Mission music on.",120,220,255)
end)

addEventHandler("onClientResourceStop",resourceRoot,M.stop)
