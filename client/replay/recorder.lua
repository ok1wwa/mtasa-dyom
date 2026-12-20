local R = DyomReplay
local session
local function elapsed()
    return (getTickCount()-session.start)%4294967296
end

-- Share immutable outfits across position samples, including changes while stationary.
-- Record source references and audible intervals, not a copy of the media.
function R.missionSoundChanged(handle, volume)
    if not session or handle.preview then return end
    local url=handle.url
    if not R.missionSoundSource(url) then return end
    local current=session.missionSounds[handle]
    if current and current.volume==volume then return end
    local time=elapsed()
    if current then
        current.untilTime=time
        session.missionSounds[handle]=nil
    end
    if volume<=0 or not isElement(handle.sound) then return end
    local list=session.clip.missionAudio or {}
    session.clip.missionAudio=list
    if #list>=512 then return end
    current={t=time,url=url,volume=volume,loop=handle.loop,offset=getSoundPosition(handle.sound) or 0}
    if handle.pos then
        current.x,current.y,current.z=unpack(handle.pos)
        current.radius=handle.radius
        current.interior=handle.interior or getElementInterior(localPlayer)
    end
    list[#list+1]=current
    session.missionSounds[handle]=current
end

local function appearance(e,track)
    local previous = track[#track]
    local last = previous and previous.look
    local fat,muscle = getPedStat(e,21),getPedStat(e,23)
    local changed = not last or last.fat~=fat or last.muscle~=muscle
    local look = {fat=fat,muscle=muscle}
    for slot=0,17 do
        local texture,model = getPedClothes(e,slot)
        local old = last and last[slot]
        if texture then
            if old and old[1]==texture and old[2]==model then look[slot]=old
            else look[slot]={texture,model}; changed=true end
        elseif old then changed=true end
    end
    return changed and look or last
end

-- Short actions can start and finish between two position samples.
local function noteAction(e,action,duration,t)
    if not session or not session.ids[e] then return end
    t=t or elapsed()
    session.actions[e] = {name=action,start=t,untilTime=t+duration}
end

local function sound(e,name,t,item)
    if not session or not session.ids[e] then return end
    local sounds = session.clip.sounds
    if #sounds>=8192 then return end
    local x,y,z = getElementPosition(e)
    sounds[#sounds+1]={t=t or elapsed(),name=name,item=item,x=x,y=y,z=z,interior=getElementInterior(e)}
end

local function damage(attacker,weapon)
    if not session then return end
    sound(source,"impact")
    noteAction(source,"hit",260)
    if attacker and weapon and weapon<=15 then noteAction(attacker,"strike",350) end
end
addEventHandler("onClientPlayerDamage",root,damage)
addEventHandler("onClientPedDamage",root,damage)
local function sample(only,t)
    local s = session
    local clip = s.clip
    t=t or elapsed()
    clip.duration = t
    local dim = getElementDimension(localPlayer)
    local function capture(e,kind, options)
        if kind=="object" and DyomWeaponVariants and DyomWeaponVariants.isHandProp(e) then return end
        if kind=="vehicle" and DyomRhino and DyomRhino.isVisual(e) then return end
        if kind~="rocket" and getElementDimension(e) ~= dim then return end
        local x,y,z = getElementPosition(e)
        if not x then return end
        local id = s.ids[e]
        if not id then
            id = #clip.tracks+1
            s.ids[e] = id
            clip.tracks[id] = {kind=kind}
        end
        s.live[e] = t
        local rx,ry,rz = getElementRotation(e)
        local model=kind=="rocket" and 345 or DyomMissionModels and DyomMissionModels.base(e) or getElementModel(e)
        local f = {t=t,x=x,y=y,z=z,rx=rx or 0,ry=ry or 0,rz=rz or 0,model=model,
            interior=kind=="rocket" and s.rockets[e] or getElementInterior(e),
            alpha=kind=="rocket" and 255 or DyomRhino and DyomRhino.originalAlpha(e) or getElementAlpha(e),shot=s.shot or false}
        if kind~="rocket" and DyomMissionModels then
            local variant,base=DyomMissionModels.captureModel(clip,e,nil,kind)
            f.variant,f.model=variant,base or model
        end
        if kind == "rocket" then
            -- Object 345 follows the sampled tangent, even before GTA updates projectile rotation.
            local track=clip.tracks[id]
            local prev=track[#track]
            local dx,dy,dz=getElementVelocity(e)
            if prev then dx,dy,dz=x-prev.x,y-prev.y,z-prev.z end
            if dx and dx*dx+dy*dy+dz*dz>0.000001 then
                f.rx=math.deg(math.atan2(dz,math.sqrt(dx*dx+dy*dy)))
                f.ry,f.rz=0,-math.deg(math.atan2(dx,dy))
                if prev and #track==1 then prev.rx,prev.ry,prev.rz=f.rx,f.ry,f.rz end
            elseif prev then f.rx,f.ry,f.rz=prev.rx,prev.ry,prev.rz end
        elseif kind == "vehicle" then
            if model==432 then f.yaw,f.pitch=getVehicleTurretPosition(e) end
            f.engine,f.lights = getVehicleEngineState(e),getVehicleOverrideLights(e)
            f.broken = s.wrecks[e] or isVehicleBlown(e) or false
            local track=clip.tracks[id]
            local prior=track[#track]
            local vehicleType=getVehicleType(e)
            if vehicleType~="Helicopter" and prior and not prior.removed and not prior.engine and f.engine and not f.broken then
                sound(e,"engine_start",t)
            end
            local vx,vy=getElementVelocity(e)
            if vx then f.driveSpeed=math.floor(math.sqrt(vx*vx+vy*vy)*100+0.5)/100 end
            f.localCar = e==getPedOccupiedVehicle(localPlayer)
            if not f.broken and vehicleType=="Automobile" then
                -- MTA door indices 2..5 are the four passenger compartment doors.
                for door=1,5 do f[door]=getVehicleDoorOpenRatio(e,door) or 0 end
            end
            R.wheelFX(s,e,f)
            f.c1,f.c2,f.c3,f.c4 = getVehicleColor(e)
        elseif kind=="object" then
            f.sx,f.sy,f.sz=getObjectScale(e)
            if options and options.vehicle then
                f.mount=s.ids[options.vehicle]
                f.ax,f.ay,f.az,f.arx,f.ary,f.arz=unpack(options.offsets)
            end
        elseif kind~="rocket" and kind~="pickup" then
            if f.model==0 then f.look=appearance(e,clip.tracks[id]) end
            f.item = getPedWeapon(e) or 0
            if f.item>0 and DyomMissionModels then
                f.weaponVariant=DyomMissionModels.captureModel(clip,e,f.item)
                local stat=DyomOptions.dualStats[f.item]
                if stat then f.skill=getPedStat(e,stat) end
            end
            local action = s.actions[e]
            f.action = action and action.untilTime>=t and action.name or false
            if not f.action and getPedControlState(e,"fire") then
                if f.item<=15 then f.action="strike" end
            end
            local track = clip.tracks[id]
            local last = track[#track]
            f.actionStart = f.action and (action and action.untilTime>=t and action.start
                or last and last.action==f.action and last.actionStart or t) or false
            local car = getPedOccupiedVehicle(e)
            f.vehicle,f.seat = s.ids[car] or false,getPedOccupiedVehicleSeat(e) or false
            f.driveby = car and isPedDoingGangDriveby and isPedDoingGangDriveby(e) or false
            local block,anim = getPedAnimation(e)
            f.block,f.anim = block or false,anim or false
            f.move,f.dead = getPedMoveState(e) or false,isPedDead(e)
            local nativeReload = isPedReloadingWeapon and isPedReloadingWeapon(e)
            local reloadAnimation = type(anim)=="string" and anim:lower():find("reload",1,true)
            f.reloading = not f.dead and f.item>0 and (nativeReload or reloadAnimation) and true or false
            if f.reloading and not (last and not last.removed and last.reloading and last.item==f.item) then
                sound(e,"reload",t,f.item)
            end
            f.progress = anim and getPedAnimationProgress and getPedAnimationProgress(e) or -1
            -- GTA still reports the occupied seat for much of the exit task.
            -- Capture those matrices, including the lean outside the vehicle.
            local active = kind=="player" or f.action or f.item>0 or anim or R.stride[f.move]
                or f.driveby or (getElementData and getElementData(e,"dyom:group"))
            f.hipX,f.hipY,f.hipZ,f.offsets=false,false,false,false
            f.pose=active and R.skeleton(e,f) or false
            f.distance = 0
            if last and not last.removed and not f.vehicle and not f.dead and last.move==f.move
                and last.shot==f.shot and last.interior==f.interior and not last.vehicle then
                local delta = math.sqrt((x-last.x)^2+(y-last.y)^2)
                if delta<3 then
                    f.distance = last.distance+delta
                    local step = R.stride[f.move]
                    if step and math.floor(f.distance/step)>math.floor(last.distance/step) then sound(e,"step",t) end
                end
            end
        end
        R.append(clip,clip.tracks[id],f)
    end
    if only then
        capture(only,s.rockets[only] and "rocket" or clip.tracks[s.ids[only]].kind)
        return
    end
    -- Reserve track 1 for the camera's initial subject. Resolve cars before seats.
    local trunkProps={}
    for _,kind in ipairs({"vehicle","ped","object","player"}) do
        if kind=="object" and DyomTrunk and DyomTrunk.visitVisibleProps then
            DyomTrunk.visitVisibleProps(function(prop,vehicle,x,y,z,rx,ry,rz)
                trunkProps[prop]=true
                if s.live[vehicle]==t then capture(prop,"object",{vehicle=vehicle,offsets={x,y,z,rx,ry,rz}}) end
            end)
        end
        for _,e in ipairs(getElementsByType(kind,kind=="player" and root or resourceRoot,true)) do
            if not trunkProps[e] and e ~= localPlayer and (kind ~= "player" or s.members[e]) then capture(e,kind) end
        end
    end
    for _,pickup in ipairs(getElementsByType("pickup",resourceRoot,true) or {}) do
        capture(pickup,"pickup")
    end
    if dyomVisitPersonalPickups then
        dyomVisitPersonalPickups(function(pickup) capture(pickup,"pickup") end)
    end
    capture(localPlayer,"player")
    for rocket in pairs(s.rockets) do
        if isElement(rocket) then capture(rocket,"rocket")
        else s.rockets[rocket]=nil end
    end
    for e,seen in pairs(s.live) do
        if seen ~= t then
            R.append(clip,clip.tracks[s.ids[e]],{t=t,removed=true})
            s.live[e] = nil
            if not isElement(e) then s.ids[e],s.actions[e] = nil,nil end
        end
    end
end

local sampleFrame
local function finish(stopping)
    if not session then return end
    removeEventHandler("onClientPedsProcessed",root,sampleFrame)
    local clip = session.clip
    clip.duration = elapsed()
    session = nil
    if clip.count==0 then return end
    R.clip = clip
    R.selectedSlot,R.saveError = R.saveClip(clip)
    R.unsavedClip = R.saveError and clip or nil
    if not stopping then R.refresh() end
end

local function record(only,t)
    sample(only,t)
    local clip = session.clip
    if clip.count >= 60000 or clip.duration >= 900000 or #clip.tracks >= 1000 then
        clip.limited = true
        finish()
    end
end

local function shot(weapon,_,_,hx,hy,hz)
    if not session or not session.live[source] then return end
    local t=elapsed()
    noteAction(source,"shot",140,t)
    R.shotFX(session,source,weapon,hx,hy,hz,t)
    sound(source,"shot",t,weapon or getPedWeapon(source))
    -- Insert only the actor's keyframe. Other tracks keep their own sample interval.
    record(source,t)
end
addEventHandler("onClientPlayerWeaponFire",root,shot)
addEventHandler("onClientPedWeaponFire",root,shot)

-- Record native rockets as visual tracks. The replay never creates a live projectile.
addEventHandler("onClientProjectileCreation",root,function(creator)
    if not session or not session.live[creator] then return end
    local weapon=getProjectileType(source)
    if weapon~=19 and weapon~=20 then return end
    if getElementDimension(creator)~=getElementDimension(localPlayer) then return end
    session.rockets[source]=getElementInterior(creator)
    record(source,elapsed())
end)

-- Read position and bone matrices after GTA has evaluated the same frame.
sampleFrame = function()
    local t=elapsed()
    if t<session.nextSample then
        local current=session
        for rocket in pairs(current.rockets) do
            if isElement(rocket) then
                record(rocket,t)
                if session~=current then return end
            else
                local track=current.clip.tracks[current.ids[rocket]]
                if track then R.append(current.clip,track,{t=t,removed=true}) end
                current.rockets[rocket],current.ids[rocket],current.live[rocket]=nil,nil,nil
            end
        end
        -- Preserve bends between world samples without sampling the whole scene.
        local e=getPedOccupiedVehicle(localPlayer) or localPlayer
        local track=session.clip.tracks[session.ids[e]]
        local last=track and track[#track]
        if last and not last.removed and t-last.t>=15 then
            local x,y,z=getElementPosition(e)
            if (x-last.x)^2+(y-last.y)^2+(z-last.z)^2>0.0001 then record(e,t) end
        end
        return
    end
    session.nextSample=(math.floor(t/50)+1)*50
    record()
end

-- Capture destruction even if the vehicle despawns before the next frame.
addEventHandler("onClientExplosion",root,function(x,y,z)
    if not session then return end
    local px,py,pz=getElementPosition(localPlayer)
    if (px-x)^2+(py-y)^2+(pz-z)^2<=200^2 then R.blastFX(session,x,y,z,false) end
end)
addEventHandler("onClientVehicleExplode",resourceRoot,function()
    if not session or not session.ids[source] then return end
    session.wrecks[source]=true
    local x,y,z=getElementPosition(source)
    local t=elapsed()
    R.blastFX(session,x,y,z,true,t)
    sound(source,"wreck",t)
    record(source,t)
end)
addEventHandler("onClientVehicleRespawn",resourceRoot,function()
    if session then session.wrecks[source]=nil end
end)

addEventHandler("dyom:started",resourceRoot,function()
    R.stop(true)
    finish()
    R.inMission = true
end,false,"low")

-- Downloads and other players' loading time must not consume the clip budget.
addEventHandler("dyom:playStarted",resourceRoot,function(host,guests,missionName)
    if not R.inMission or not R.enabled or session then return end
    session = {clip=R.newClip(),start=getTickCount(),ids={[localPlayer]=1},live={},members={},actions={},wrecks={},wheels={},rockets={},missionSounds={}}
    session.clip.missionName=missionName
    if host then session.members[host] = true end
    for _,guest in ipairs(guests or {}) do session.members[guest] = true end
    session.clip.tracks[1] = {kind="player",localPlayer=true}
    session.nextSample = 50
    addEventHandler("onClientPedsProcessed",root,sampleFrame)
    record()
end,false,"low")

addEventHandler("dyom:partnerJoined",resourceRoot,function(player)
    if session then session.members[player]=true end
end)
addEventHandler("dyom:partnerLeft",resourceRoot,function(player)
    if session then session.members[player]=nil end
end)

addEventHandler("dyom:ended",resourceRoot,function()
    R.inMission = false
    finish()
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    finish(true)
end)

local function event(label)
    if not session then return end
    local events = session.clip.events
    if #events < 4096 then events[#events+1] = {t=elapsed(),label=label} end
end
addEventHandler("dyom:objective",resourceRoot,function(_,_,index)
    if session then session.shot=nil end
    event("Objective "..tostring(index or ""))
end)
addEventHandler("dyom:cutscene",resourceRoot,function(o)
    if not session then return end
    session.shot = o.objective
    event("Cutscene "..tostring(o.objective))
    record()
end)
addEventHandler("dyom:banner",resourceRoot,function(title) event(tostring(title)) end)
addEventHandler("onClientPlayerWasted",localPlayer,function() event("Player wasted") end)

-- The mission sends its initial environment after dyom:started. Treat that
-- first message as the clip baseline, even if spawning took a few frames.
addEventHandler("dyom:env",resourceRoot,function(weather,hour,minute)
    if not session then return end
    local timeline=session.clip.environment or {}
    session.clip.environment=timeline
    local previous=timeline[#timeline]
    local h,m=getTime()
    timeline[#timeline+1]={
        t=previous and elapsed() or 0,
        weather=weather>=0 and weather or (previous and previous.weather or getWeather()),
        hour=hour>=0 and hour or (previous and previous.hour or h),
        minute=hour>=0 and (minute or 0) or (previous and previous.minute or m),
    }
end,false,"low")
