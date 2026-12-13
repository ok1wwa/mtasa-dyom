local R = DyomReplay
local session
local function elapsed()
    return (getTickCount()-session.start)%4294967296
end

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
            f.broken = isVehicleBlown(e)
            f.c1,f.c2,f.c3,f.c4 = getVehicleColor(e)
        elseif kind ~= "object" then
            local car = getPedOccupiedVehicle(e)
            f.vehicle,f.seat = s.ids[car] or false,getPedOccupiedVehicleSeat(e) or false
            local block,anim = getPedAnimation(e)
            f.block,f.anim = block or false,anim or false
            f.move,f.dead = getPedMoveState(e) or false,isPedDead(e)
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
            if not isElement(e) then s.ids[e] = nil end
        end
    end
end

local function finish()
    if not session then return end
    if isTimer(session.timer) then killTimer(session.timer) end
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

addEventHandler("dyom:started",resourceRoot,function(host,guests)
    R.stop(true)
    finish()
    R.inMission = true
    if not R.enabled then return end
    session = {clip=R.newClip(),start=getTickCount(),ids={[localPlayer]=1},live={},members={}}
    if host then session.members[host] = true end
    for _,guest in ipairs(guests or {}) do session.members[guest] = true end
    session.clip.tracks[1] = {kind="player"}
    session.timer = setTimer(record,100,0)
    record()
end,false,"low")

addEventHandler("dyom:ended",resourceRoot,function()
    R.inMission = false
    finish()
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    if session and isTimer(session.timer) then killTimer(session.timer) end
    session = nil
end)

local function event(label)
    if not session then return end
    local events = session.clip.events
    if #events < 4096 then events[#events+1] = {t=elapsed(),label=label} end
end
addEventHandler("dyom:objective",resourceRoot,function(_,_,index)
    event("Objective "..tostring(index or ""))
end)
addEventHandler("dyom:banner",resourceRoot,function(title) event(tostring(title)) end)
addEventHandler("onClientPlayerWasted",localPlayer,function() event("Player wasted") end)
