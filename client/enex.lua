-- Resolve the floor only after the doorway has streamed in. The map contains
-- both floor and player-origin Z values. Keep the server's warp coordinates.
local sw, sh = guiGetScreenSize()
local current, label, alpha, lastTick, retryAt = nil, nil, 0, 0, 0
local arrows = {}
local function resetArrow(m,base)
    if isElement(m) then setElementPosition(m,base.x,base.y,base.z) end
    arrows[m]=nil
end

-- Both HUDs share the same camera and spatial audio fade. Keep the HUD
-- selected at departure until the server confirms or cancels the warp.
local transition
addEvent("dyom:doorFade",true)
addEventHandler("dyom:doorFade",resourceRoot,function(visible,ms)
    if visible and not transition then return end -- mission already ended
    if not transition then
        DyomView.compactDoorFade=DyomView.compact
        DyomView.doorFading=not DyomView.compact
    end
    transition={elapsed=0,duration=math.max(ms,1),revealing=visible,holdFrame=visible,gain=visible and 0 or 1}
    DyomAudio.setDoorGain(transition.gain)
    fadeCamera(visible,ms/1000)
end,false)

local function finishFade()
    transition=nil
    DyomView.compactDoorFade,DyomView.doorFading=false,false
    DyomAudio.setDoorGain(1)
end

local function clearFade()
    if not transition then return end
    finishFade()
    fadeCamera(true,0)
end
addEventHandler("onClientResourceStop",resourceRoot,clearFade)

-- Some doorways store the floor Z, others the player origin. Wait for the
-- destination collision and lift only a player still sunk at the landing.
local landing
-- Until that collision is there, a movement key held through the doorway walks the player out of the room or
-- down through its floor. Keep them on the landing spot; the position is held instead of freezing the player,
-- so a cutscene or the server can freeze and release them meanwhile.
local hold
local HOLD_LIMIT,HOLD_SETTLED=2500,200   -- ms: at most / once the floor is there
function dyomDoorHold() return hold~=nil end
addEvent("dyom:doorLanding",true)
addEventHandler("dyom:doorLanding",resourceRoot,function(x,y,z,int,dim)
    landing={x=x,y=y,z=z,int=int,dim=dim,tick=getTickCount()}
    hold={x=x,y=y,z=z,int=int,dim=dim,tick=landing.tick}
end)
local function keepAtDoor()
    local now=getTickCount()
    if (now-hold.tick)%4294967296>HOLD_LIMIT or isPedDead(localPlayer) or isPedInVehicle(localPlayer) then
        hold=nil
        return
    end
    local px,py,pz=getElementPosition(localPlayer)
    if getElementDimension(localPlayer)~=hold.dim or getElementInterior(localPlayer)~=hold.int
        or (px-hold.x)^2+(py-hold.y)^2>9 or math.abs(pz-hold.z)>4 then
        -- not there yet, or something else has moved the player since
        if hold.arrived then hold=nil end
        return
    end
    hold.arrived=true
    local floor=processLineOfSight(hold.x,hold.y,hold.z+1.25,hold.x,hold.y,hold.z-4,true,false,false,true,false)
    hold.since=floor and (hold.since or now) or nil
    if hold.since and (now-hold.since)%4294967296>=HOLD_SETTLED then
        hold=nil
        return
    end
    local sinking=not floor and pz<hold.z-0.02
    if sinking or (px-hold.x)^2+(py-hold.y)^2>0.0004 then
        setElementPosition(localPlayer,hold.x,hold.y,sinking and hold.z or pz,false)
        setElementVelocity(localPlayer,0,0,0)
    end
end
-- Animate every streamed doorway from its resting height. Only ground
-- alignment and interaction need the player to be nearby.
addEventHandler("onClientPreRender",root,function(dt)
    if transition then
        -- Ignore the first frame's streaming delay at the destination.
        local t=transition
        if t.holdFrame then
            t.holdFrame=false
        else
            local step=t.revealing and math.min(dt*getGameSpeed(),60) or dt
            t.elapsed=math.min(t.duration,t.elapsed+step)
            local progress=t.elapsed/t.duration
            t.gain=t.revealing and progress or 1-progress
            if t.revealing and t.elapsed>=t.duration then
                finishFade()
            else
                DyomAudio.setDoorGain(t.gain)
            end
        end
    end
    if hold then keepAtDoor() end
    if not next(arrows) then return end
    local offset=0.08*math.sin(getTickCount()*2*math.pi/2400)
    for m,base in pairs(arrows) do
        if isElement(m) then setElementPosition(m,base.x,base.y,base.z+offset)
        else arrows[m]=nil end
    end
end)

addEventHandler("dyom:ended",resourceRoot,function()
    clearFade()
    landing,hold,current=nil,nil,nil
    for m,base in pairs(arrows) do resetArrow(m,base) end
end)

local function settle(px,py,pz,dim,int)
    local target=landing
    if not target then return end
    if (getTickCount()-target.tick)%4294967296>2500 or isPedDead(localPlayer) or isPedInVehicle(localPlayer) then
        landing=nil
        return
    end
    -- The event may arrive before the position update. Never pull a player back.
    if dim~=target.dim or int~=target.int or (px-target.x)^2+(py-target.y)^2>1 or math.abs(pz-target.z)>4 then return end
    local hit,_,_,floor=processLineOfSight(px,py,target.z+1.25,px,py,target.z-1.6,true,false,false,true,false)
    if not hit then return end
    if pz<floor+0.8 then
        setElementPosition(localPlayer,px,py,floor+1,true)
        setElementVelocity(localPlayer,0,0,0)
    end
    landing=nil
end

local function inside(marker)
    if not isElement(marker) or getElementDimension(marker)~=getElementDimension(localPlayer)
        or getElementInterior(marker)~=getElementInterior(localPlayer) then return false end
    -- Keep interaction at foot level independently of the visible arrow.
    local base=arrows[marker]
    if not base then return false end
    local px,py,pz=getElementPosition(localPlayer)
    return (px-base.x)^2+(py-base.y)^2<=1.4^2 and math.abs(pz-base.entryZ)<=1.5
end

-- MarkerHit can be missed when the dimension/interior changes around the player.
setTimer(function()
    local px,py,pz = getElementPosition(localPlayer)
    settle(px,py,pz,getElementDimension(localPlayer),getElementInterior(localPlayer))
    local best, range = nil, math.huge
    for _,base in pairs(arrows) do base.streamed=false end
    for _,m in ipairs(getElementsByType("marker",resourceRoot,true)) do
        if getElementDimension(m)==getElementDimension(localPlayer) and getElementInterior(m)==getElementInterior(localPlayer)
            and getElementData(m,"dyom:enex") then
            local base=arrows[m]
            if not base then
                local x,y,z=getElementPosition(m)
                base={x=x,y=y,z=z,entryZ=z-1.25}
                arrows[m]=base
            end
            base.streamed=true
            local x,y,z=base.x,base.y,base.z
            local d=(x-px)^2+(y-py)^2
            if d<30^2 and math.abs(pz-z)<5 then
                if not base.aligned then
                    local hit,_,_,floor = processLineOfSight(x,y,z+0.1,x,y,z-3,true,false,false,true,false)
                    if hit and setElementPosition(m,x,y,floor+2.1) then
                        base.z,base.entryZ,base.aligned=floor+2.1,floor+1,true
                    end
                end
                if d<range and inside(m) then best,range=m,d end
            end
        end
    end
    for m,base in pairs(arrows) do if not base.streamed then resetArrow(m,base) end end
    current=best
end,200,0)

function dyomAtDoorway() return current~=nil and inside(current) end

local function usable()
    return current and not (dyomInputUses and dyomInputUses("e")) and inside(current) and not isPedInVehicle(localPlayer) and not isPedDead(localPlayer)
        and not dyomCutsceneActive and not isCursorShowing() and not isMTAWindowActive() and not guiGetInputEnabled()
        and getTickCount()>=retryAt
end

addEventHandler("onClientKey", root, function(key, down)
    if key ~= "e" or not down or not usable() then return end
    cancelEvent()
    retryAt = getTickCount()+900
    triggerServerEvent("dyom:enexUse", resourceRoot, current)
end, true, "high+2")

addEventHandler("onClientRender", root, function()
    local now = getTickCount()
    local dt = math.min(60,now-lastTick)
    lastTick = now
    if usable() then
        label = getElementData(current,"dyom:enex")=="exit" and "Press E to Leave" or "Press E to Enter"
        alpha = math.min(1,alpha+dt/180)
    else
        alpha = math.max(0,alpha-dt/140)
    end
    if alpha<=0 or not label then return end
    local scale = math.max(1,math.min(1.6,sh/800))
    local w,h = 170*scale,36*scale
    local x,y = (sw-w)/2,sh*0.72+6*(1-alpha)
    dxDrawRectangle(x,y,w,h,tocolor(13,19,29,210*alpha))
    dxDrawRectangle(x,y,3*scale,h,tocolor(255,215,65,255*alpha))
    dxDrawText(label,x,y,x+w,y+h,tocolor(255,236,163,255*alpha),scale,"default-bold","center","center")
end)

-- Composite after the scaled radar, status panel and doorway prompt.
addEventHandler("onClientRender",root,function()
    if not DyomView.compactDoorFade then return end
    local opacity=1-transition.gain
    dxDrawRectangle(0,0,sw,sh,tocolor(0,0,0,math.floor(255*opacity+0.5)))
end,true,"low-100")
