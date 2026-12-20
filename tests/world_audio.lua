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

-- Door fades follow spatial sound objects, including new ones at black.
DyomAudio.globalMuted=false
DyomOptions={audioFileId=function() end,youtubeId=function() end}
function playSound() return {} end
local sounds={}
function playSound3D(url) sounds[url]={}; return sounds[url] end
function getElementDimension() return 1 end
function getElementInterior() return 0 end
function addEvent() end
function noop() end
setElementDimension,setElementInterior,setSoundMaxDistance,setSoundMinDistance=noop,noop,noop,noop
function isElement(e) return type(e)=="table" end
function setSoundVolume(sound,value) sound.volume=value end
DyomReplay={missionSoundChanged=function(h,v) h.replayVolume=v end}
local a=DyomAudio
dofile("client/object_sound.lua")
local music=a.open{url="music.ogg",volume=80,loop=true}
local preview=a.open{url="preview.ogg",volume=50,preview=true}
events["dyom:soundSet"](1,"street",60,0,0,0,30,true,0)
a.setDoorGain(0.5)
assert(sounds.street.volume==0.3 and music.sound.volume==0.8 and preview.sound.volume==0.5)
a.setDoorGain(0)
local voice=a.open{url="dialogue.ogg",volume=70}
events["dyom:soundSet"](2,"shop",40,0,0,0,30,true,1)
events["dyom:doorLanding"](0,0,0,1)
assert(sounds.street.volume==0 and sounds.shop.volume==0)
assert(voice.sound.volume==0.7 and music.sound.volume==0.8)
a.setDoorGain(0.5)
assert(sounds.street.volume==0 and sounds.shop.volume==0.2)
a.setDoorGain(1)
assert(sounds.shop.volume==0.4 and music.sound.volume==0.8 and voice.sound.volume==0.7)
a.globalMuted=true
a.refreshAll()
a.setDoorGain(0)
a.setDoorGain(1)
assert(music.sound.volume==0 and sounds.shop.volume==0 and preview.sound.volume==0.5)
