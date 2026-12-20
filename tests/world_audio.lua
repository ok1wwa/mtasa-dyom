-- Lua 5.1. Test the GTA audio probe separately from streamed mission sounds.
root,resourceRoot = {},{}
local commands,events,messages = {},{},{}
local finish,resets = nil,0
function addCommandHandler(name,fn) commands[name]=fn end
function addEventHandler(name,_,fn) events[name]=fn end
function removeEventHandler(name,_,fn) assert(events[name]==fn); events[name]=nil end
function setTimer(fn,ms,count) if ms==5000 then assert(count==1); finish=fn end end
function outputChatBox(text) messages[#messages+1]=text end
function resetWorldSounds() resets=resets+1; return true end
function resetAmbientSounds() resets=resets+1; return true end
function getSFXStatus(name) return name=="genrl" end
dofile("client/audio.lua")
DyomAudio.globalMuted=true
commands.dyomsfx()
assert(messages[1]:find("GENRL=true, FEET=false") and resets==0)
events.onClientWorldSound()
commands.dyomsfx(nil,"reset")
events.onClientWorldSound()
finish()
assert(messages[#messages]:find("5 s: 2") and not events.onClientWorldSound and resets==0)
commands.dyomsfx(nil,"reset")
finish()
assert(messages[#messages]:find("5 s: 0") and resets==2 and DyomAudio.globalMuted)
print("GTA sound diagnostics, cleanup and explicit reset passed.")

-- A door fade affects current and newly opened mission sounds, without
-- changing the stored mix, previews, replay volume or independent mutes.
DyomAudio.globalMuted=false
DyomOptions={audioFileId=function() end,youtubeId=function() end}
function playSound() return {} end
function isElement(e) return type(e)=="table" end
function setSoundVolume(sound,value) sound.volume=value end
DyomReplay={missionSoundChanged=function(h,v) h.replayVolume=v end}
local a=DyomAudio
local music=a.open{url="music.ogg",volume=80}
local preview=a.open{url="preview.ogg",volume=50,preview=true}
a.setDoorGain(0.5)
assert(music.sound.volume==0.4 and music.replayVolume==0.8 and preview.sound.volume==0.5)
a.setDoorGain(0)
local effect=a.open{url="effect.ogg",volume=60}
assert(effect.sound.volume==0 and music.sound.volume==0)
a.setSilenced(effect,true)
a.setVolume(music,30)
a.setDoorGain(1)
assert(music.sound.volume==0.3 and effect.sound.volume==0)
a.globalMuted=true
a.setDoorGain(0)
a.setDoorGain(1)
assert(music.sound.volume==0 and preview.sound.volume==0.5)
