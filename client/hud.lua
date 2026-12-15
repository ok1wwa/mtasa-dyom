-- Mission HUD (client): objective text, timer, subtitles, pass/fail banners, weather/time

local sw, sh = guiGetScreenSize()
dyomHudProviders = dyomHudProviders or {}   -- other files add functions returning {{text=,color=,scale=,bar={0..1,r,g,b}},...}
local hud = { objective = nil, idx = 0, total = 0, limit = 0, t0 = 0, banner = nil, sub = nil }
local savedEnv
local passedTexture

for _, e in ipairs({ "dyom:objective", "dyom:banner", "dyom:subtitle", "dyom:env", "dyom:parallelStatus", "dyom:inventory", "dyom:rescueState", "dyom:missionClock", "dyom:objectiveCounter" }) do
    addEvent(e, true)
end

addEventHandler("dyom:objective", resourceRoot, function(text, limit, idx, total)
    hud.objective, hud.limit, hud.idx, hud.total = text, limit or 0, idx, total
    hud.t0 = getTickCount()
    hud.waiting, hud.parallel, hud.counter = nil,nil,nil
end)
addEventHandler("dyom:objectiveCounter",resourceRoot,function(text) hud.counter = text end)

addEventHandler("dyom:missionClock",resourceRoot,function(mode,ms,off)
    hud.mclock = not off and {mode=mode,ms=ms,t0=getTickCount()} or nil
end)
addEventHandler("dyom:parallelStatus",resourceRoot,function(rows) hud.parallel = rows end)
addEventHandler("dyom:inventory",resourceRoot,function(rows) hud.inventory = rows end)
addEventHandler("dyom:rescueState",resourceRoot,function(rows)
    local now = getTickCount()
    for _,row in ipairs(rows) do row.deadline = now + row.remaining end
    hud.rescues = rows
end)

addEvent("dyom:teamWaiting",true)
addEventHandler("dyom:teamWaiting",resourceRoot,function(text) hud.waiting = text end)

local function restoreChat()
    if hud.hiddenChat then
        showChat(true,hud.chatBlocked)
        hud.hiddenChat=nil
    end
end
addEventHandler("onClientResourceStop",resourceRoot,restoreChat)

local function clearMissionHud()
    restoreChat()
    hud.solo,hud.help,hud.zone,hud.zoneCheck=nil,nil,nil,nil
    hud.objective, hud.banner, hud.sub, hud.counter = nil,nil,nil,nil
    hud.total, hud.limit = 0,0
    hud.waiting, hud.parallel, hud.inventory, hud.rescues = nil,nil,nil,nil
    hud.mclock, hud.title = nil, nil
end

addEventHandler("dyom:started",resourceRoot,clearMissionHud)

-- Wait for the mission assets and the player's spawn before starting the intro.
addEvent("dyom:playStarted", true)
addEventHandler("dyom:playStarted", resourceRoot, function(host, members, name)
    hud.solo = host==localPlayer and #members==0
    local text = DyomText.strip(name):gsub("#%x%x%x%x%x%x", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
    local width = dxGetTextWidth(text, 1, "pricedown")
    hud.title = width > 0 and {text = text, t0 = getTickCount(), width = width} or nil
end)

addEventHandler("dyom:banner", resourceRoot, function(title, subtitle, duration, host, ticket, retryName)
    clearMissionHud()
    hud.banner = {title=title,sub=subtitle,t0=getTickCount(),dur=duration or 4000,host=host,ticket=ticket,retryName=retryName}
    hud.banner.passed = title:find("PASSED") ~= nil
    if hud.banner.passed then
        dyomPlayEffect("client/missionpassed.mp3")
        passedTexture = passedTexture or dxCreateTexture("client/ui/mission-passed.png", "argb", true, "clamp")
    end
end)

addEventHandler("onClientKey",root,function(key,down)
    if down and dyomInputUses and dyomInputUses(key) then return end
    local banner = hud.banner
    if not down or isMTAWindowActive() or guiGetInputEnabled() then return end
    if key == "e" and hud.total > 0 and not dyomCutsceneActive and not isPedDead(localPlayer)
        and not isCursorShowing()
        and not (dyomTrunkCapturesInteract and dyomTrunkCapturesInteract())
        and not getElementData(localPlayer,"dyom:incapacitated")
        and (hud.parallel or (hud.rescues and #hud.rescues > 0) or (hud.inventory and #hud.inventory > 0)) then
        triggerServerEvent("dyom:interactMission",resourceRoot)
        return
    end
    if not banner or not banner.ticket or banner.host ~= localPlayer then return end
    if key ~= "r" and key ~= "n" and (key ~= "t" or not banner.retryName) then return end
    cancelEvent()
    if banner.sent then return end
    banner.sent = true
    triggerServerEvent("dyom:retryDecision",resourceRoot,banner.ticket,key ~= "n",key == "t")
end)

addEventHandler("onClientPlayerDamage",localPlayer,function()
    if (hud.banner and hud.banner.ticket) or getElementData(localPlayer,"dyom:incapacitated") then cancelEvent() end
end)

addEventHandler("dyom:subtitle", resourceRoot, function(text, ms, translations, prefix)
    hud.sub = { text = DyomMissionAssets.translate(text,translations,prefix), t0 = getTickCount(), dur = ms or 3000 }
end)

local function applyEnv(weather, hour, minute)
    if not savedEnv then
        local h, m = getTime()
        savedEnv = { weather = getWeather(), h = h, m = m, md = getMinuteDuration() }
    end
    if weather >= 0 then setWeather(weather) end
    if hour >= 0 then setTime(hour, minute or 0) end
    setMinuteDuration(1000000)   -- effectively freezes the clock
end
addEventHandler("dyom:env", resourceRoot, applyEnv)

local function restoreEnv()
    if not savedEnv then return end
    setWeather(savedEnv.weather)
    setTime(savedEnv.h, savedEnv.m)
    setMinuteDuration(savedEnv.md)
    savedEnv = nil
end

-- Keep one snapshot of the original world across editor previews and mission tests.
DyomEnvironment = {apply = applyEnv, restore = restoreEnv}

addEvent("dyom:ended", true)
addEventHandler("dyom:ended", resourceRoot, function()
    clearMissionHud()
    restoreEnv()
end)

addEventHandler("onClientResourceStop", resourceRoot, restoreEnv)

local function outlined(text, x1, y1, x2, y2, color, scale, font, ax, ay)
    DyomText.draw(text, x1, y1, x2, y2, color, scale, font, ax, ay)
end

local function cornerLabel(text,right,bottom,scale,font,color,alpha)
    local stroke=math.max(1,math.floor(dxGetFontHeight(scale,font)/24+0.5))
    local black=tocolor(0,0,0,alpha)
    for x=-stroke,stroke,stroke do
        for y=-stroke,stroke,stroke do
            if x~=0 or y~=0 then
                dxDrawText(text,0,0,right+x,bottom+y,black,scale,font,"right","bottom")
            end
        end
    end
    dxDrawText(text,0,0,right,bottom,color,scale,font,"right","bottom")
end

local function drawMissionTitle(now)
    local title = hud.title
    local inset = dyomCutsceneTitleInset()
    if not inset then
        title.paused = title.paused or now
        return
    end
    if title.paused then
        title.t0 = title.t0 + now - title.paused
        title.paused = nil
    end
    local age = now - title.t0
    if age >= 6000 then
        hud.title = nil
        return
    end
    local alpha = 255 * math.min(1, age / 400, (6000 - age) / 800)
    local right = sw * 0.97
    local bottom = sh - inset - math.min(sh * 0.035, 20)
    -- Fit below any subtitles during gameplay.
    local height = sh * 0.065 * (DyomTextScale or 1)
    if hud.sub or hud.waiting then height = math.min(height, 34) end
    local scale = math.min(height * 1.5 / dxGetFontHeight(1, "pricedown"), sw * 0.77 / title.width)
    cornerLabel(title.text,right,bottom,scale,"pricedown",tocolor(190,135,47,alpha),alpha)
end

-- Reference layout at 720x405. Wrap explicitly because MTA disables word
-- wrapping for colour-coded text. Cache font measurements between frames.
local unit = math.min(sw/720,sh/405)
local function helpBox(text)
    local zoom = DyomTextScale or 1
    local box = hud.help
    if box and box.text==text and box.zoom==zoom then return box end
    local font = "default-bold"
    local pad = 5*unit
    local scale = 14*unit*zoom/dxGetFontHeight(1,font)
    local function layout(width)
        local lines,line = {},""
        local function fits(value)
            return dxGetTextWidth(DyomText.strip(value),scale,font)<=width-2*pad
        end
        local function flush()
            lines[#lines+1],line = line,""
        end
        for paragraph in (text:gsub("~n~","\n").."\n"):gmatch("(.-)\n") do
            for word in paragraph:gmatch("%S+") do
                if line~="" and not fits(line.." "..word) then flush() end
                if line~="" then line=line.." " end
                if fits(word) then line=line..word
                else
                    local i=1
                    while i<=#word do
                        local token=word:match("^~%a~",i) or word:match("^.[\128-\191]*",i)
                        if not fits(line..token) then flush() end
                        line=line..token
                        i=i+#token
                    end
                end
            end
            flush()
        end
        return {text=text,zoom=zoom,body=table.concat(lines,"\n"),w=width,
            h=2*pad+#lines*dxGetFontHeight(scale,font),pad=pad,scale=scale/zoom,font=font}
    end
    box=layout(151*unit)
    if box.h>sh*0.25 then box=layout(sw*0.42) end
    while box.h>sh*0.42 and scale>0.5 do
        scale=scale*0.9
        box=layout(sw*0.42)
    end
    hud.help=box
    return box
end

local function drawHelp(text)
    local box=helpBox(text)
    local x,y=20*unit,16*unit
    if isChatVisible() then y=math.min(sh*0.32,sh*0.73-box.h) end
    dxDrawRectangle(x,y,box.w,box.h,tocolor(0,0,0,185))
    outlined(box.body,x+box.pad,y+box.pad,x+box.w-box.pad,y+box.h-box.pad,
        tocolor(238,236,226,255),box.scale,box.font,"left","top")
end

-- Leave native area labels alone when the server already enables them.
local function drawArea(now)
    if hud.title or hud.sub or getElementInterior(localPlayer)~=0
        or isPlayerHudComponentVisible("area_name") or not isPlayerHudComponentVisible("radar") then return end
    if not hud.zoneCheck or now>=hud.zoneCheck then
        hud.zoneCheck=now+400
        local name=getZoneName(getElementPosition(localPlayer))
        if name~=hud.zone then hud.zone,hud.zoneStart=name,now end
    end
    if not hud.zone then return end
    local age=now-hud.zoneStart
    if age>=4500 then return end
    local alpha=255*math.min(1,age/250,(4500-age)/750)
    local scale=math.min(26*unit*(DyomTextScale or 1)/dxGetFontHeight(1,"diploma"),
        sw*0.4/math.max(1,dxGetTextWidth(hud.zone,1,"diploma")))
    local x,y=sw-22*unit,sh-16*unit
    cornerLabel(hud.zone,x,y,scale,"diploma",tocolor(158,190,218,alpha),alpha)
end

addEventHandler("onClientRender", root, function()
    if DyomTools and DyomTools.cleanView() then return end
    local now = getTickCount()
    local white = tocolor(255, 255, 255, 255)

    local trunkActive = dyomTrunkCapturesInteract and dyomTrunkCapturesInteract()
    local playing = not trunkActive and not dyomCutsceneActive and not dyomGunnerActive and hud.total>0
    local help = playing and hud.objective and hud.objective~=""
    if help and hud.solo and not isChatBoxInputActive() then
        if not hud.hiddenChat and isChatVisible() then
            hud.chatBlocked=isChatInputBlocked and isChatInputBlocked() or false
            showChat(false,hud.chatBlocked)
            hud.hiddenChat=true
        end
    else
        restoreChat()
    end
    if help then drawHelp(hud.objective) end
    if playing then drawArea(now) end
    if not trunkActive and not dyomCutsceneActive and not dyomGunnerActive and hud.waiting and hud.waiting ~= "" then
        outlined(hud.waiting,sw*0.15,sh-108,sw*0.85,sh-79,white,1.15,"default-bold","center","top")
    end

    -- Info stack: everything that is not the objective text is listed under the regular GTA HUD (clock, money,
    -- health, wanted stars), right aligned, one below the other. Other files add lines with dyomHudProviders.
    if not dyomCutsceneActive and not dyomGunnerActive and hud.total > 0 then
        local y = sh * 0.26              -- below the GTA HUD (clock, money, health, wanted stars)
        local rx = sw - 23*unit        -- right edge of the GTA HUD
        local scaleFont = math.max(1,DyomTextScale or 1)
        local function line(text,color,scale,bar)
            scale = scale or 1
            local h = 19*scale*scaleFont
            if text ~= "" then
                outlined(text,sw*0.5,y,rx,y+h,color or white,scale,"default-bold","right","top")
                y = y+h
            end
            if bar then
                dxDrawRectangle(rx-141,y,142,8,tocolor(8,10,14,210))
                dxDrawRectangle(rx-140,y+1,140*math.max(0,math.min(1,bar[1])),6,tocolor(bar[2],bar[3],bar[4],240))
                y = y+11
            end
        end
        local gold = tocolor(255,215,80,255)
        if hud.total>1 then line(("Objective %d/%d"):format(hud.idx,hud.total),white,0.9) end
        if hud.limit > 0 then
            local left = math.max(0,hud.limit-(now-hud.t0)/1000)
            line("OBJECTIVE TIME",gold,0.8)
            line(("%d:%02d"):format(math.floor(left/60),math.floor(left%60)),left < 10 and tocolor(255,60,60,255) or white,1.6)
        end
        if hud.mclock then
            local clock = hud.mclock
            local elapsed = now-clock.t0
            local ms = clock.mode == "countdown" and math.max(0,clock.ms-elapsed) or clock.ms+elapsed
            local total = math.floor(ms/1000)
            line(clock.mode == "countdown" and "TIME LEFT" or "TIME",gold,0.8)
            line(("%d:%02d"):format(math.floor(total/60),total%60),
                (clock.mode == "countdown" and total < 30) and tocolor(255,60,60,255) or white,1.6)
        end
        if hud.counter then
            line("PICK-UPS",gold,0.8)
            line(hud.counter,white,1.6)
        end
        for _,text in ipairs(hud.parallel or {}) do line(text) end
        if hud.inventory and #hud.inventory > 0 then
            line("Mission items",tocolor(140,224,255))
            for i=1,math.min(4,#hud.inventory) do
                local row = hud.inventory[i]
                local carrier = row.carrier == false and "Dropped (E to recover)" or row.carrier
                line(row.name .. "  |  " .. carrier)
            end
            if #hud.inventory > 4 then line(("+%d more"):format(#hud.inventory-4)) end
        end
        for _,row in ipairs(hud.rescues or {}) do
            local seconds = math.max(0,math.ceil((row.deadline-now)/1000))
            if seconds > 0 then
                local label = row.player == localPlayer and "Waiting for a teammate" or row.name.." is down  (E nearby)"
                line(("%s  [%ds]"):format(label,seconds),tocolor(255,135,125))
            end
        end
        for _,provider in ipairs(dyomHudProviders) do
            local rows = provider()
            for _,row in ipairs(rows or {}) do line(row.text or "",row.color,row.scale,row.bar) end
        end
    end
    if hud.sub then
        if now - hud.sub.t0 > hud.sub.dur then
            hud.sub = nil
        else
            outlined(hud.sub.text, sw * 0.2, sh - 105, sw * 0.8, sh - 60, tocolor(255, 240, 150, 255),
                1.3, "default-bold", "center", "bottom")
        end
    end

    if hud.title then drawMissionTitle(now) end
    if hud.banner then
        local age = now - hud.banner.t0
        if not hud.banner.ticket and age > hud.banner.dur then
            hud.banner = nil
        else
            local a = 255
            if age < 300 then a = 255 * age / 300
            elseif not hud.banner.ticket and age > hud.banner.dur - 500 then a = 255 * (hud.banner.dur - age) / 500 end
            if hud.banner.passed and passedTexture then
                -- Keep the title above the reward and time, even at maximum text scale.
                local width = math.min(sh * 0.8 * (DyomTextScale or 1), sw * 0.9, sh * 0.96)
                local height = width * 220 / 1600
                dxDrawImage((sw - width) / 2, sh * 0.36 - height / 2, width, height,
                    passedTexture, 0, 0, 0, tocolor(255, 255, 255, a))
            else
                local color = hud.banner.passed and tocolor(255, 173, 20, a) or tocolor(255, 70, 70, a)
                outlined(hud.banner.title, 0, sh * 0.30, sw, sh * 0.42, color, 4, "bankgothic", "center", "center")
            end
            if hud.banner.sub and hud.banner.sub ~= "" then
                outlined(hud.banner.sub, 0, sh * 0.43, sw, sh * 0.50, tocolor(255, 255, 255, a), 1.6,
                    "default-bold", "center", "top")
            end
            if hud.banner.ticket then
                local prompt = "Waiting for the host to decide..."
                if hud.banner.host == localPlayer then
                    prompt = hud.banner.sent and "Applying your choice..."
                        or (hud.banner.retryName and ("[R] Resume at "..hud.banner.retryName.."   [T] Restart   [N] End")
                            or "Retry mission?   [R] Retry   [N] End mission")
                end
                outlined(prompt,0,sh*0.52,sw,sh*0.59,white,1.3,"default-bold","center","center")
            end
        end
    end
end)
