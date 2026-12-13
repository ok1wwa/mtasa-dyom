local R = DyomReplay
local volume = {step=0.24,impact=0.45,shot=0.8,wreck=1,engine_start=0.55,reload=0.52}

-- MTA indexes banks within each SFX archive. Let clients use their installed
-- San Andreas samples, with the bundled cues for missing/disabled archives.
local shots = {[22]=0,[23]=24,[24]=6,[25]=21,[26]=21,[27]=21,[28]=17,[29]=17,
    [30]=3,[31]=3,[32]=17,[33]=26,[34]=26,[35]=68,[36]=68,[38]=11}
local samples = {step={"feet",0,0},impact={"genrl",136,36},wreck={"genrl",45,3},
    engine_start={"genrl",131,37},reload={"genrl",136,55},shot={"genrl",136,0}}

local function nativeCue(cue)
    local sample=samples[cue.name]
    if not sample or not playSFX3D then return end
    local index=sample[3]
    if cue.name=="shot" then index=shots[cue.item] or index
    elseif cue.name=="step" then index=math.floor(cue.t/100)%2
    elseif cue.name=="reload" and (cue.item==30 or cue.item==31) then index=31 end
    return playSFX3D(sample[1],sample[2],index,cue.x,cue.y,cue.z,false)
end

function R.stopSounds(p)
    for sound in pairs(p.sounds) do
        if isElement(sound) then stopSound(sound) end
    end
    p.sounds={}
    for _,sound in pairs(p.engines) do
        if isElement(sound) then stopSound(sound) end
    end
    p.engines={}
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
        local sound=nativeCue(cue) or playSound3D("client/replay/"..cue.name..".wav",cue.x,cue.y,cue.z)
        if sound then
            setElementDimension(sound,getElementDimension(localPlayer))
            setElementInterior(sound,cue.interior)
            setSoundVolume(sound,volume[cue.name])
            setSoundSpeed(sound,p.rate)
            setSoundMaxDistance(sound,(cue.name=="step" or cue.name=="reload") and 18 or 100)
            p.sounds[sound]=true
            active=active+1
        end
    end
end

function R.engineAudio(p)
    local interior=getCameraInterior()
    local audible={}
    local count=0
    for id,frame in pairs(p.last) do
        if count>=12 then break end
        local car=p.elements[id]
        if frame.engine and not frame.broken and frame.driveSpeed and frame.interior==interior and isElement(car) then
            local x,y,z=getElementPosition(car)
            if (x-p.x)^2+(y-p.y)^2+(z-p.z)^2<55^2 then
                local sound=p.engines[id]
                if not isElement(sound) and not p.paused then
                    sound=playSFX3D and playSFX3D("genrl",1,0,x,y,z,true)
                        or playSound3D("client/replay/engine_loop.wav",x,y,z,true)
                    if isElement(sound) then
                        setElementDimension(sound,getElementDimension(localPlayer))
                        setElementInterior(sound,interior)
                        setSoundMaxDistance(sound,55)
                        p.engines[id]=sound
                    end
                end
                if isElement(sound) then
                    local speed=math.min(1,frame.driveSpeed/0.85)
                    setElementPosition(sound,x,y,z)
                    setSoundPaused(sound,p.paused)
                    setSoundSpeed(sound,math.max(0.1,(0.75+0.7*speed)*p.rate))
                    setSoundVolume(sound,0.12+0.22*speed)
                    audible[id]=true
                    count=count+1
                end
            end
        end
    end
    for id,sound in pairs(p.engines) do
        if not audible[id] then
            if isElement(sound) then stopSound(sound) end
            p.engines[id]=nil
        end
    end
end

function R.missionSoundSource(url)
    return type(url)=="string" and (url:match("^https?://[^%s]+$") or
        url:match("^mission_asset_cache/%x+%.%w+$")) and not DyomAudio.isYoutube(url)
end

function R.stopMissionAudio(p)
    for _,state in pairs(p.missionAudio) do
        if isElement(state.sound) then stopSound(state.sound) end
    end
    p.missionAudio={}
end

function R.updateMissionAudio(p)
    local cues=R.clip.missionAudio
    if not cues or R.missionAudioMuted then return end
    for i,cue in ipairs(cues) do
        if p.time<cue.t then break end
        local state=p.missionAudio[i]
        if p.time>=(cue.untilTime or R.clip.duration) then
            if state and isElement(state.sound) then stopSound(state.sound); state.sound=nil end
        elseif not state and not p.paused and R.missionSoundSource(cue.url) then
            local sound
            if cue.x then sound=playSound3D(cue.url,cue.x,cue.y,cue.z,cue.loop)
            else sound=playSound(cue.url,cue.loop) end
            state={sound=sound,seek=true}
            p.missionAudio[i]=state
            if isElement(sound) and cue.x then
                setElementDimension(sound,getElementDimension(localPlayer))
                setElementInterior(sound,cue.interior)
                setSoundMaxDistance(sound,cue.radius)
            end
        end
        if state and isElement(state.sound) then
            local sound=state.sound
            if state.seek then
                local length=getSoundLength(sound)
                if length and length>0 then
                    local offset=cue.offset+(p.time-cue.t)/1000
                    if not cue.loop and offset>=length then
                        stopSound(sound)
                        state.sound=nil
                    else
                        setSoundPosition(sound,cue.loop and offset%length or offset)
                        state.seek=false
                    end
                end
            end
            if isElement(state.sound) then
                setSoundVolume(sound,state.seek and 0 or cue.volume)
                setSoundPaused(sound,p.paused)
                setSoundSpeed(sound,p.rate)
            end
        end
    end
end
