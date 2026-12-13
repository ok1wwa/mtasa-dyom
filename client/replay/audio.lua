local R = DyomReplay
local volume = {step=0.24,impact=0.45,shot=0.8,wreck=1,engine_start=0.55}

function R.stopSounds(p)
    for sound in pairs(p.sounds) do
        if isElement(sound) then stopSound(sound) end
    end
    p.sounds={}
end

function R.audio(p,previous)
    local active=0
    for sound in pairs(p.sounds) do
        if not isElement(sound) then p.sounds[sound]=nil
        else
            active=active+1
            if p.speed~=p.rate or p.paused then
                setSoundPaused(sound,p.paused)
                setSoundSpeed(sound,p.rate)
            end
        end
    end
    if p.time<=previous or p.paused then return end
    local list=R.clip.sounds
    for i=R.index(list,previous==0 and -1 or previous)+1,R.index(list,p.time) do
        if active>=24 then break end
        local cue=list[i]
        local sound=playSound3D("client/replay/"..cue.name..".wav",cue.x,cue.y,cue.z)
        if sound then
            setElementDimension(sound,getElementDimension(localPlayer))
            setElementInterior(sound,cue.interior)
            setSoundVolume(sound,volume[cue.name])
            setSoundSpeed(sound,p.rate)
            setSoundMaxDistance(sound,cue.name=="step" and 18 or 100)
            p.sounds[sound]=true
            active=active+1
        end
    end
end
