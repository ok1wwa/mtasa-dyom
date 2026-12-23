-- Optional host overlay. No per-frame sorting and no extra network messages.
local C = DyomCombat
local host
local function roster(player)
    host = player == localPlayer
    if not host then C.metrics = nil end
end
addEventHandler("dyom:started",resourceRoot,roster)
addEventHandler("dyom:playStarted",resourceRoot,roster)
addEventHandler("dyom:ended",resourceRoot,function() roster(nil) end)

addCommandHandler("dyomcombatdebug",function()
    if not host then return outputChatBox("Combat diagnostics require a mission hosted by you.") end
    if C.metrics then C.metrics=nil; return end
    C.metrics={frames={},loops={},rays=0,actors={},contacts=0,accepted=0,hits=0,blocked=0,at=getTickCount(),net=getNetworkStats()}
end)

local function percentile(a)
    table.sort(a)
    return a[math.ceil(#a*0.95)] or 0
end

addEventHandler("onClientPreRender",root,function(ms)
    local m=C.metrics
    if not m then return end
    m.frames[#m.frames+1]=ms
    local now=getTickCount()
    local dt=now-m.at
    if dt<2000 then return end
    local net=getNetworkStats()
    local traffic="unavailable"
    if net and m.net then
        traffic=("%.1f/%.1f KiB/s"):format((net.bytesReceived-m.net.bytesReceived)*1000/dt/1024,
            (net.bytesSent-m.net.bytesSent)*1000/dt/1024)
    end
    m.summary=("NPC %d    p95 frame %.1f ms    AI %.1f ms    LOS/tick %.0f    RX/TX %s"):format(
        #m.actors,percentile(m.frames),percentile(m.loops),m.rays/math.max(1,#m.loops),traffic)
    m.frames,m.loops,m.rays,m.at,m.net={},{},0,now,net
end)

local function name(e,ids)
    if not isElement(e) then return "-" end
    if getElementType(e)=="player" then return getPlayerName(e) end
    local ai=getElementData(e,"dyom:ai")
    local id=(type(ai)=="table" and ai.actorId) or (ids and ids[e])
    return (getElementData(e,"dyom:group") or "NPC").." #"..(id or "?")
end

-- Raw damage events are not HP deltas. Keep the last death separate so
-- the next hit does not hide who killed a mission actor.
function C.recordDamage(attacker,victim,weapon,loss,blocked)
    local m=C.metrics
    if not m then return end
    if blocked then m.blocked=m.blocked+1 else m.hits=m.hits+1 end
    m.lastHit=("%s > %s  w%s  raw %.1f  %s"):format(name(attacker,m.ids),name(victim,m.ids),
        tostring(weapon),loss,blocked or "")
end

function C.recordScaled(attacker,weapon,loss,scale,absorbed,hpLoss,lethal)
    local m=C.metrics
    if not m then return end
    m.playerHit=("%s > host  w%s  %.1f x %.2f  armour %.1f  HP %.1f"):format(
        name(attacker,m.ids),tostring(weapon),loss,scale,absorbed,hpLoss)
    if lethal then m.playerHit=m.playerHit.." (native finish)" end
    outputDebugString(("[DYOM combat %d] %s"):format(getTickCount(),m.playerHit))
end

addEventHandler("onClientPedWasted",resourceRoot,function(killer,weapon)
    local m=C.metrics
    if not m or not getElementData(source,"dyom:group") then return end
    m.death=("Death  %s > %s  w%s"):format(name(killer,m.ids),name(source,m.ids),tostring(weapon))
    outputDebugString(("[DYOM combat %d] %s"):format(getTickCount(),m.death))
end)

addEventHandler("onClientRender",root,function()
    local m=C.metrics
    if not m then return end
    local now=getTickCount()
    local header=("%s    Saw %d/%d"):format(m.summary or "Sampling...",m.accepted,m.contacts)
    local y=8
    local function line(t)
        if not t then return end
        dxDrawRectangle(8,y,dxGetTextWidth(t,1,"default-bold")+16,22,tocolor(0,0,0,190))
        dxDrawText(t,16,y+3,0,0,tocolor(255,255,255),1,"default-bold")
        y=y+22
    end
    line(header..("    Hits %d    Friendly blocked %d"):format(m.hits,m.blocked))
    line(m.lastHit)
    line(m.playerHit)
    line(m.death)
    for id,a in ipairs(m.actors) do
        if isElement(a.ped) and not isPedDead(a.ped) then
            local x,y,z=getElementPosition(a.ped)
            local sx,sy=getScreenFromWorldPosition(x,y,z+1.25)
            if sx then
                local st=a.state
                local f=st.fire
                local slots=C.slots[st.target]
                local at=st.nextSwing or (f and f.mode=="pause" and f.untilT) or st.readyAt or now
                local status=st.action or st.saw or (f and f.mode) or "idle"
                local text=("#%d %s  %s > %s\n%d ms   slots %d/%d"):format(a.ai.actorId or id,a.role,status,name(st.target,m.ids),
                    math.max(0,at-now),slots and #slots or 0,slots and slots.limit or 0)
                if st.weapon==9 and st.contacts then
                    text=text..("   saw %d/%d"):format(st.accepted,st.contacts)
                end
                dxDrawText(text,sx+1,sy+1,sx+1,sy+1,tocolor(0,0,0),1,"default-bold","center","bottom")
                dxDrawText(text,sx,sy,sx,sy,tocolor(255,228,120),1,"default-bold","center","bottom")
            end
        end
    end
end)
