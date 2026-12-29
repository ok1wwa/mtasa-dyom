-- Lua 5.1: mission audio. A sound that plays once is not cut off when its objective ends (it plays to its end, as
-- sound objects do); a looping sound ends with its objective; the music and preview volumes apply.
root,resourceRoot,localPlayer = {},{},{}
local events,soundEvents = {},{}
function addEvent() end
function addEventHandler(name,element,fn)
    if element ~= resourceRoot and element ~= root then
        soundEvents[element] = soundEvents[element] or {}
        soundEvents[element][name] = fn
        return
    end
    events[name] = events[name] or {}
    table.insert(events[name],fn)
end
local function fire(name,...)
    for _,fn in ipairs(events[name] or {}) do fn(...) end
end
function addCommandHandler() end
function setTimer() end
function outputChatBox() end
local sounds = {}
function playSound(url,loop) local s = {url=url,loop=loop}; sounds[#sounds+1] = s; return s end
function isElement(e) return type(e) == "table" and not e.gone end
function destroyElement(e) e.gone = true end
function setSoundVolume(s,v) s.volume = v end
function getElementDimension() return 1 end
DyomOptions = {audioFileId=function() end,youtubeId=function() end}
dofile("client/audio.lua")
dofile("client/music.lua")
local A,M = DyomAudio,DyomMusic

-- background music at the mission's volume
fire("dyom:music","music.ogg",35)
assert(sounds[1].url == "music.ogg" and sounds[1].loop and math.abs(sounds[1].volume-0.35) < 1e-9,"music at 35 %")
fire("dyom:music","music.ogg",80)
assert(#sounds == 1 and math.abs(sounds[1].volume-0.8) < 1e-9,"the same music only changes its volume")
fire("dyom:music","music.ogg",0)
assert(sounds[1].volume == 0,"0 % is silent")
fire("dyom:musicGate",true)
fire("dyom:music","music.ogg",50)
assert(sounds[1].volume == 0,"muted for these objectives")
fire("dyom:musicGate",false)
assert(sounds[1].volume == 0.5,"the volume comes back")

-- a line of dialogue: the objective is over before the audio, which still plays to its end
fire("dyom:objectiveSound","line1.ogg",70,false)
local line1 = sounds[#sounds]
assert(line1.volume == 0.7)
fire("dyom:objective")
assert(not line1.gone,"a sound that plays once is not cut off by the next objective")
fire("dyom:objectiveSound","line2.ogg",70,false)
assert(not line1.gone and M.playingSounds() == 2,"the next line does not cut it either")
soundEvents[line1].onClientSoundStopped("finished")
assert(line1.gone and M.playingSounds() == 1,"a sound that played to its end is let go")

-- a looping sound ends with its objective
fire("dyom:objectiveSound","alarm.ogg",40,true)
local alarm = sounds[#sounds]
fire("dyom:objective")
assert(alarm.gone,"a looping sound stops with its objective")

-- at most three one-shot sounds at once: the oldest makes room
for i = 1,3 do fire("dyom:objectiveSound","fx"..i..".ogg",50,false) end
local count = M.playingSounds()
assert(count == 3,"three at most, got "..count)

-- the end of the mission stops everything
fire("dyom:ended")
for _,s in ipairs(sounds) do assert(s.gone,s.url.." stops with the mission") end
print("Objective sounds play to their end; loops end with their objective; music volume applies.")

-- the editor preview: pressing it again with another volume changes the volume, with the same one stops it
local said
M.preview("song.ogg",60,function(text) said = text end)
local song = sounds[#sounds]
assert(song.volume == 0.6)
assert(M.preview("song.ogg",25,function(text) said = text end) == true and song.volume == 0.25 and not song.gone,
    "the playing preview takes the new volume")
assert(M.preview("song.ogg",25,function(text) said = text end) == false and song.gone,"the same volume stops it")
print("The music preview follows the volume field.")
