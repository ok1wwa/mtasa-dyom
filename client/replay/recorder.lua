local R = DyomReplay
local session
local function elapsed()
    return (getTickCount()-session.start)%4294967296
end

-- Share immutable outfits across position samples, including changes while stationary.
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
local function noteAction(e,action,duration)
    if not session or not session.ids[e] then return end
    session.actions[e] = {name=action,untilTime=elapsed()+duration}
end

local function sound(e,name)
    if not session or not session.ids[e] then return end
    local sounds = session.clip.sounds
    if #sounds>=8192 then return end
    local x,y,z = getElementPosition(e)
    sounds[#sounds+1]={t=elapsed(),name=name,x=x,y=y,z=z,interior=getElementInterior(e)}
end

local function damage(attacker,weapon)
    if not session then return end
    sound(source,"impact")
    noteAction(source,"hit",260)
    if attacker and weapon and weapon<=15 then noteAction(attacker,"strike",350) end
end
local function shot(weapon,_,_,hx,hy,hz)
    R.shotFX(session,source,weapon,hx,hy,hz)
    sound(source,"shot")
    noteAction(source,"shot",140)
end
addEventHandler("onClientPlayerDamage",root,damage)
addEventHandler("onClientPedDamage",root,damage)
addEventHandler("onClientPlayerWeaponFire",root,shot)
addEventHandler("onClientPedWeaponFire",root,shot)

local function sample()
    local s = session
    local clip,t = s.clip,elapsed()
    clip.duration = t
    local dim = getElementDimension(localPlayer)
    local function capture(e,kind)
        if getElementDimension(e) ~= dim then return end
        local id = s.ids[e]
        if not id then
            id = #clip.tracks+1
            s.ids[e] = id
            clip.tracks[id] = {kind=kind}
        end
        s.live[e] = t
        local x,y,z = getElementPosition(e)
        local rx,ry,rz = getElementRotation(e)
        local f = {t=t,x=x,y=y,z=z,rx=rx,ry=ry,rz=rz,model=getElementModel(e),
            interior=getElementInterior(e),alpha=getElementAlpha(e)}
        if kind == "vehicle" then
            f.engine,f.lights = getVehicleEngineState(e),getVehicleOverrideLights(e)
            f.broken = s.wrecks[e] or isVehicleBlown(e) or false
            R.wheelFX(s,e,f)
            f.c1,f.c2,f.c3,f.c4 = getVehicleColor(e)
        elseif kind ~= "object" then
            if kind=="player" then f.shot=s.shot or false end
            if f.model==0 then f.look=appearance(e,clip.tracks[id]) end
            f.item = getPedWeapon(e) or 0
            local action = s.actions[e]
            f.action = action and action.untilTime>=t and action.name or false
            if not f.action and getPedControlState(e,"fire") then
                if f.item<=15 then f.action="strike"
                end
            end
            local track = clip.tracks[id]
            local last = track[#track]
            f.actionStart = f.action and (last and last.action==f.action and last.actionStart or t) or false
            local car = getPedOccupiedVehicle(e)
            f.vehicle,f.seat = s.ids[car] or false,getPedOccupiedVehicleSeat(e) or false
            if e==localPlayer then
                f.hipX,f.hipY,f.hipZ=false,false,false
                f.pose=not car and R.skeleton(e,f) or false
            end
            local block,anim = getPedAnimation(e)
            f.block,f.anim = block or false,anim or false
            f.move,f.dead = getPedMoveState(e) or false,isPedDead(e)
            f.progress = anim and getPedAnimationProgress and getPedAnimationProgress(e) or -1
            f.distance = 0
            if last and not last.removed and not f.vehicle and not f.dead and last.move==f.move
                and last.shot==f.shot and last.interior==f.interior and not last.vehicle then
                local delta = math.sqrt((x-last.x)^2+(y-last.y)^2)
                if delta<3 then
                    f.distance = last.distance+delta
                    local step = R.stride[f.move]
                    if step and math.floor(f.distance/step)>math.floor(last.distance/step) then sound(e,"step") end
                end
            end
        end
        R.append(clip,clip.tracks[id],f)
    end
    -- Reserve track 1 for the camera's initial subject. Resolve cars before seats.
    for _,kind in ipairs({"vehicle","ped","object","player"}) do
        for _,e in ipairs(getElementsByType(kind,kind=="player" and root or resourceRoot,true)) do
            if e ~= localPlayer and (kind ~= "player" or s.members[e]) then capture(e,kind) end
        end
    end
    capture(localPlayer,"player")
    for e,seen in pairs(s.live) do
        if seen ~= t then
            R.append(clip,clip.tracks[s.ids[e]],{t=t,removed=true})
            s.live[e] = nil
            if not isElement(e) then s.ids[e],s.actions[e] = nil,nil end
        end
    end
end

local sampleFrame
local function finish()
    if not session then return end
    removeEventHandler("onClientPedsProcessed",root,sampleFrame)
    local clip = session.clip
    clip.duration = elapsed()
    session = nil
    R.clip = clip
    R.refresh()
end

local function record()
    sample()
    local clip = session.clip
    if clip.count >= 60000 or clip.duration >= 900000 or #clip.tracks >= 1000 then
        clip.limited = true
        finish()
    end
end

-- Read position and bone matrices after GTA has evaluated the same frame.
sampleFrame = function()
    local t=elapsed()
    if t<session.nextSample then return end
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
    R.blastFX(session,x,y,z,true)
    sound(source,"wreck")
    record()
end)
addEventHandler("onClientVehicleRespawn",resourceRoot,function()
    if session then session.wrecks[source]=nil end
end)

addEventHandler("dyom:started",resourceRoot,function(host,guests)
    R.stop(true)
    finish()
    R.inMission = true
    if not R.enabled then return end
    session = {clip=R.newClip(),start=getTickCount(),ids={[localPlayer]=1},live={},members={},actions={},wrecks={},wheels={}}
    if host then session.members[host] = true end
    for _,guest in ipairs(guests or {}) do session.members[guest] = true end
    session.clip.tracks[1] = {kind="player",localPlayer=true}
    session.nextSample = 50
    addEventHandler("onClientPedsProcessed",root,sampleFrame)
    record()
end,false,"low")

addEventHandler("dyom:ended",resourceRoot,function()
    R.inMission = false
    finish()
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    if session then removeEventHandler("onClientPedsProcessed",root,sampleFrame) end
    session = nil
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
