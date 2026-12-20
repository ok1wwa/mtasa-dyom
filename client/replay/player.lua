local R = DyomReplay
local function remove(p,id)
    local e = p.elements[id]
    if isElement(e) then destroyElement(e) end
    p.skins[id]=nil
    p.doors[id]=nil
    p.elements[id],p.last[id],p.poses[id] = nil,nil,nil
end

local modelDirs={vehicle="vehicles",player="actors",ped="actors",object="weapons",pickup="weapons"}
local function spawn(p,kind,f)
    local create = kind=="vehicle" and createVehicle or (kind=="object" or kind=="rocket" or kind=="pickup") and createObject or createPed
    local slot = f.variant and modelDirs[kind] and DyomMissionModels.replayModel(p,R.clip,modelDirs[kind],f.variant,f.model)
    local model = slot and not slot.rhino and slot.id or f.model
    local e = create(model,f.x,f.y,f.z)
    if not e and model~=f.model then e=create(f.model,f.x,f.y,f.z) end
    if not e then return end
    setElementDimension(e,getElementDimension(localPlayer))
    setElementCollisionsEnabled(e,false)
    setElementFrozen(e,true)
    if kind=="vehicle" then setVehicleDamageProof(e,true) end
    return e,slot
end

local function dress(e,look)
    if getPedStat(e,21)~=look.fat then setPedStat(e,21,look.fat) end
    if getPedStat(e,23)~=look.muscle then setPedStat(e,23,look.muscle) end
    for slot=0,17 do
        local item = look[slot]
        local texture,model = getPedClothes(e,slot)
        if item then
            if texture~=item[1] or model~=item[2] then addPedClothes(e,item[1],item[2],slot) end
        elseif texture then removePedClothes(e,slot) end
    end
end

local moves = {walk="WALK_player",jog="run_player",sprint="sprint_civi",run="run_player"}
-- Visual poses only. Never replay controls or damage on live mission elements.
local function animation(f)
    -- Avoid stacking a generic attack/hit clip on top of a complete recorded pose.
    if f.pose and f.offsets then return "ped",nil,false end
    if f.dead then return "ped","KO_shot_front",false end
    if f.action=="hit" then return "ped","HIT_front",false end
    if f.action=="strike" then return "ped","FightA_1",true end
    if f.action=="shot" then
        if f.item>=22 and f.item<=24 then return "COLT45","colt45_fire",true end
        return "RIFLE","RIFLE_fire",true
    end
    if f.anim then return f.block,f.anim,true end
    -- A second gait cycle can move the pelvis independently of the recorded legs.
    if f.pose and f.hipX then return "ped",nil,false end
    return "ped",moves[f.move],true
end

local lengths = {strike=450,shot=220,hit=300}
local function pose(e,f,old,p,b,k)
    if f.skill and (not old or old.item~=f.item or old.skill~=f.skill) then
        local stat=DyomOptions.dualStats[f.item]
        if stat then setPedStat(e,stat,f.skill) end
    end
    if not old or old.item~=f.item then
        if f.item>0 then givePedWeapon(e,f.item,1,true)
        elseif old then setPedWeaponSlot(e,0) end
    end
    if (f.weaponVariant or old and old.weaponVariant) and
        (not old or old.weaponVariant~=f.weaponVariant or old.item~=f.item) then
        local slot=f.weaponVariant and DyomMissionModels.replayModel(p,R.clip,"weapons",f.weaponVariant,DyomOptions.weaponModel(f.item))
        DyomWeaponVariants.bind(e,slot)
    end
    local car = p.elements[f.vehicle]
    local current = getPedOccupiedVehicle(e)
    if current and (current ~= car or getPedOccupiedVehicleSeat(e) ~= f.seat) then
        removePedFromVehicle(e)
        old = nil
    end
    if isElement(car) and f.seat then
        local entering = not getPedOccupiedVehicle(e)
        if entering then warpPedIntoVehicle(e,car,f.seat) end
        if getPedOccupiedVehicle(e) then
            if setPedDoingGangDriveby and (entering or not old or old.driveby~=f.driveby or old.vehicle~=f.vehicle or old.seat~=f.seat) then
                setPedDoingGangDriveby(e,f.driveby==true)
            end
            return true
        end
    end
    if old and old.driveby and setPedDoingGangDriveby then setPedDoingGangDriveby(e,false) end
    local speed = p.paused and 0 or p.rate
    local block,anim,loop = animation(f)
    local prevBlock,prevAnim
    if old then prevBlock,prevAnim = animation(old) end
    if not old or prevBlock~=block or prevAnim~=anim or old.vehicle~=f.vehicle then
        setPedAnimation(e)
        if anim and setPedAnimation(e,block,anim,-1,loop,false,false,true,0) then
            setPedAnimationSpeed(e,anim,speed)
        end
    elseif speed ~= p.speed then
        local _,anim = getPedAnimation(e)
        if anim then setPedAnimationSpeed(e,anim,speed) end
    end
    if anim and not f.dead and not f.action and f.anim and f.progress>=0 then
        local phase = f.progress
        if b.anim==f.anim and b.progress>=0 then
            phase = (phase+((b.progress-phase)%1)*k)%1
        end
        setPedAnimationProgress(e,anim,phase)
    elseif anim and not f.dead and not f.action and not f.anim and R.stride[f.move] then
        local distance = f.distance
        if b.move==f.move and b.distance>=distance then distance=distance+(b.distance-distance)*k end
        setPedAnimationProgress(e,anim,(distance/(2*R.stride[f.move]))%1)
    elseif anim and f.action and not f.dead then
        local phase = (p.time-f.actionStart)/lengths[f.action]
        setPedAnimationProgress(e,anim,loop and phase%1 or math.min(phase,1))
    end
end

local function update(p,id,track)
    local a,b,k = R.at(track,p.time)
    if not a then return remove(p,id) end
    local e,old = p.elements[id],p.last[id]
    local slot
    if not isElement(e) or old.model ~= a.model or old.variant ~= a.variant or (old.broken and not a.broken) then
        remove(p,id)
        e,slot = spawn(p,track.kind,a)
        old = nil
        if not e then return end
        p.elements[id] = e
        if slot and modelDirs[track.kind]=="actors" then p.skins[id]={model=slot.id} end
        if (track.kind=="player" or track.kind=="ped") and isElement(p.light) then
            engineApplyShaderToWorldTexture(p.light,"*",e)
            engineRemoveShaderFromWorldTexture(p.light,"*flash*",e)
            engineRemoveShaderFromWorldTexture(p.light,"*muzzle*",e)
        end
    end
    -- A successful spawn can still be the GTA fallback. Keep the requested
    -- skin across stream changes and repair the same ped, even while paused.
    local skin=p.skins[id]
    if skin and getElementModel(e)~=skin.model and (not skin.retry or (getTickCount()-skin.retry)%4294967296>=500) then
        setElementModel(e,skin.model)
        if getElementModel(e)==skin.model then
            skin.retry=nil
            -- Changing a skin can reset weapons, animation and seat state.
            old=nil
        else
            if not skin.retry and outputDebugString then
                outputDebugString("[DYOM Replay] Retrying skin "..a.variant,2)
            end
            skin.retry=getTickCount()
        end
    end
    if a.pose then
        local state=p.poses[id] or {}
        state.from,state.to,state.blend=a,b,k
        p.poses[id]=state
    else
        p.poses[id]=nil
    end
    if old and old.mount and not a.mount and isElementAttached(e) then detachElements(e) end
    if a.mount then
        local vehicle=p.elements[a.mount]
        if not isElement(vehicle) then return remove(p,id) end
        if getElementAttachedTo(e)~=vehicle
            and not attachElements(e,vehicle,a.ax,a.ay,a.az,a.arx,a.ary,a.arz) then
            return remove(p,id)
        end
    end
    if track.kind=="object" and old==a and #track==1 then return end
    if track.kind=="vehicle" and a[2] then
        local doors=p.doors[id] or {}
        local blend=k
        if a.hold and b~=a then
            blend=math.max(0,(p.time-a.hold)/(b.t-a.hold))
        end
        for door=1,5 do
            local ratio=a[door] or 0
            local nextRatio=b[door] or ratio
            local value=ratio+(nextRatio-ratio)*blend
            -- Send a final zero once when closing or seeking back to a closed door.
            if value>0 or doors[door] then doors[door]=value end
        end
        p.doors[id]=doors
    elseif a.broken then p.doors[id]=nil end
    if old ~= a then
        if a.look and (not old or old.look~=a.look) then dress(e,a.look) end
        setElementInterior(e,a.interior)
        if not old or old.alpha~=a.alpha then setElementAlpha(e,a.alpha) end
        if track.kind=="object" and a.sx then
            setObjectScale(e,a.sx,a.sy,a.sz)
        elseif track.kind=="vehicle" then
            if a.broken and not (old and old.broken) then
                setVehicleDamageProof(e,false)
                blowVehicle(e,false)
                setElementFrozen(e,true)
                setElementCollisionsEnabled(e,false)
            end
            setVehicleEngineState(e,a.engine and not a.broken)
            setVehicleOverrideLights(e,a.lights)
            if not a.broken then setVehicleColor(e,a.c1,a.c2,a.c3,a.c4) end
            if slot and slot.rhino and not a.broken then DyomMissionModels.replayTank(e,slot) end
            if a.model==432 and a.yaw and a.pitch then setVehicleTurretPosition(e,a.yaw,a.pitch) end
        end
        p.last[id] = a
    end
    if (track.kind=="ped" or track.kind=="player") and pose(e,a,old,p,b,k) then return end
    if a.mount then return end
    setElementPosition(e,a.x+(b.x-a.x)*k,a.y+(b.y-a.y)*k,a.z+(b.z-a.z)*k,false)
    if track.kind=="pickup" then
        -- GTA spins its pickup render matrix independently of the element.
        -- Use replay time so pause, rate changes and seeking preserve phase.
        local angle=(p.time%2048)*360/2048
        setElementRotation(e,0,0,angle,"default",true)
    else
        setElementRotation(e,R.angle(a.rx,b.rx,k),R.angle(a.ry,b.ry,k),R.angle(a.rz,b.rz,k),"default",true)
    end
end

function R.seek(t)
    local p = R.playing
    if not p then return end
    R.stopSounds(p)
    R.stopMissionAudio(p)
    R.clearEffects(p)
    p.snap = true
    p.time = math.min(R.clip.duration,math.max(0,t))
    if p.time == R.clip.duration then p.paused = true end
    -- Rebuild occupancy independently of the order seats were acquired.
    for _,e in pairs(p.elements) do
        if isElement(e) and getElementType(e)=="ped" and getPedOccupiedVehicle(e) then removePedFromVehicle(e) end
    end
end

local function applyEnvironment(p)
    local timeline=R.clip.environment
    if not timeline then return end
    local frame=timeline[R.index(timeline,p.time)]
    if not frame or frame==p.environment then return end
    if not p.savedEnvironment then
        local hour,minute=getTime()
        p.savedEnvironment={weather=getWeather(),hour=hour,minute=minute,duration=getMinuteDuration()}
        setMinuteDuration(1000000)
    end
    setWeather(frame.weather)
    setTime(frame.hour,frame.minute)
    p.environment=frame
end

local function render(ms)
    local p = R.playing
    local previous = p.time
    if not p.paused then
        p.time = math.min(R.clip.duration,p.time+ms*p.rate)
        if p.time == R.clip.duration then p.paused = true end
    end
    applyEnvironment(p)
    -- Release every changed seat before assigning any seat. Otherwise two
    -- passengers swapping places can both fail to enter on the same frame.
    for id,old in pairs(p.last) do
        if old.vehicle then
            local nextFrame=R.at(R.clip.tracks[id],p.time)
            if not nextFrame or old.vehicle~=nextFrame.vehicle or old.seat~=nextFrame.seat then
                local e=p.elements[id]
                if isElement(e) and getPedOccupiedVehicle(e) then removePedFromVehicle(e) end
            end
        end
    end
    for pass=1,2 do
        for id,track in ipairs(R.clip.tracks) do
            if (track.kind=="vehicle") == (pass==1) then update(p,id,track) end
        end
    end
    -- Warping an occupant can close a door. Restore the sampled ratios last.
    for id,doors in pairs(p.doors) do
        local car=p.elements[id]
        for door,ratio in pairs(doors) do
            setVehicleDoorOpenRatio(car,door,ratio,0)
            if ratio==0 then doors[door]=nil end
        end
    end
    R.audio(p,previous)
    R.camera(p,ms/1000)
    R.engineAudio(p)
    R.updateMissionAudio(p)
    R.effects(p,previous)
    p.speed = p.paused and 0 or p.rate
    p.snap = false
end

function R.stop(interrupted)
    local p = R.playing
    if not p then return end
    R.stopSounds(p)
    R.stopMissionAudio(p)
    R.clearEffects(p)
    R.restoreHud(p)
    local env=p.savedEnvironment
    if env then
        setWeather(env.weather)
        setTime(env.hour,env.minute)
        setMinuteDuration(env.duration)
    end
    R.playing = nil
    removeEventHandler("onClientPedsProcessed",root,R.applySkeleton)
    removeEventHandler("onClientRender",root,R.overlay)
    removeEventHandler("onClientPreRender",root,render)
    removeEventHandler("onClientKey",root,R.key)
    for id in pairs(p.elements) do remove(p,id) end
    if p.modelSlots then DyomMissionModels.releaseReplay(p) end
    setCameraInterior(p.interior)
    if isElement(p.subject) then setCameraTarget(p.subject) else setCameraMatrix(unpack(p.matrix)) end
    setElementAlpha(localPlayer,p.alpha)
    if isElement(p.light) then destroyElement(p.light) end
    setCursorAlpha(p.cursor)
    if p.mx then
        local w,h = guiGetScreenSize()
        setCursorPosition(math.floor(p.mx*w),math.floor(p.my*h))
    end
    if not interrupted then DyomObjectsEditor.refreshPreviews() end
end

function R.play()
    if R.playing or R.inMission or dyomCameraBusy() or not R.clip then return end
    local matrix = {getCameraMatrix()}
    R.playing = {skins={},doors={},poses={},effects={},sounds={},engines={},missionAudio={},elements={},last={},time=0,rate=1,target=1,alpha=getElementAlpha(localPlayer),
        cursor=getCursorAlpha(),matrix=matrix,subject=getCameraTarget(),interior=getCameraInterior(),
        x=matrix[1],y=matrix[2],z=matrix[3],yaw=0,pitch=0}
    local p = R.playing
    p.fov = matrix[8] or 70
    p.mx,p.my = getCursorPosition()
    p.light = dxCreateShader("client/ui/preview_skin.fx",0,0,false,"ped")
    applyEnvironment(p)
    DyomObjectsEditor.refreshPreviews()
    setElementAlpha(localPlayer,0)
    -- Keep the menu cursor's control lock while hiding the pointer.
    setCursorAlpha(0)
    -- Restore the hand bones before the weapon attachment handler runs.
    addEventHandler("onClientPedsProcessed",root,R.applySkeleton,true,"high")
    addEventHandler("onClientRender",root,R.overlay)
    addEventHandler("onClientPreRender",root,render)
    addEventHandler("onClientKey",root,R.key,true,"high+10")
    return true
end
addEventHandler("onClientResourceStop",resourceRoot,function() R.stop(true) end)
