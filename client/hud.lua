-- Mission HUD (client): objective text, timer, subtitles, pass/fail banners, weather/time

local sw, sh = guiGetScreenSize()
dyomHudProviders = dyomHudProviders or {}   -- other files add functions returning {{text=,color=,scale=,bar={0..1,r,g,b}},...}
local hud = { objective = nil, idx = 0, total = 0, limit = 0, t0 = 0, banner = nil, sub = nil }
local savedEnv
local endingTextures = {}
local function endingTexture(passed)
    local path = passed and "client/ui/mission-passed.png" or "client/ui/mission-failed.png"
    endingTextures[path] = endingTextures[path] or dxCreateTexture(path, "argb", true, "clamp")
    return endingTextures[path]
end

for _, e in ipairs({ "dyom:objective", "dyom:banner", "dyom:subtitle", "dyom:env", "dyom:parallelStatus", "dyom:inventory", "dyom:rescueState", "dyom:missionClock", "dyom:objectiveCounter" }) do
    addEvent(e, true)
end

addEventHandler("dyom:objective", resourceRoot, function(text, limit, idx, total)
    hud.objective, hud.limit, hud.idx, hud.total = DyomText.clean(text), limit or 0, idx, total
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

local function clearMissionHud()
    hud.objectiveLayout, hud.zone, hud.zoneCheck = nil, nil, nil
    hud.objective, hud.banner, hud.sub, hud.counter = nil,nil,nil,nil
    hud.total, hud.limit = 0,0
    hud.waiting, hud.parallel, hud.inventory, hud.rescues = nil,nil,nil,nil
    hud.mclock, hud.title, hud.checkpoint = nil, nil, nil
end

addEventHandler("dyom:started",resourceRoot,clearMissionHud)

local function newTitle(text)
    local width = dxGetTextWidth(text, 1, "pricedown")
    return width > 0 and {text = text, t0 = getTickCount(), width = width} or nil
end

local function introText(value)
    return DyomText.strip(value):gsub("#%x%x%x%x%x%x", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
end

local function titleScale()
    return sh * 0.065 * 1.5 * 0.85 / dxGetFontHeight(1, "pricedown")
end

local function creditScale(scale, width)
    return math.min(scale * 0.60, sw * 0.77 * 0.85 / width)
end

-- Wait for the mission assets and the player's spawn before starting the intro.
addEvent("dyom:playStarted", true)
addEventHandler("dyom:playStarted", resourceRoot, function(_, _, name, _, author)
    local title = newTitle(introText(name))
    hud.title = title
    if not title then return end
    -- Fit both lines once, independent of caption preferences.
    title.scale = math.min(titleScale(), sw * 0.77 * 0.85 / title.width)
    title.lineWidth = title.width * title.scale
    title.height = dxGetFontHeight(title.scale, "pricedown")
    local credit = introText(author)
    if credit ~= "" then
        local width = dxGetTextWidth(credit, 1, "pricedown")
        if width > 0 then
            title.author = credit
            title.authorScale = creditScale(title.scale, width)
            -- Pricedown includes generous vertical padding in its line height.
            -- Leave room for descending letters like M and y without moving the title.
            title.authorDrop = title.height * 0.08
            title.authorOffset = dxGetFontHeight(title.authorScale, "pricedown") * 0.73 + title.authorDrop
            title.lineWidth = math.max(title.lineWidth, width * title.authorScale)
            title.height = title.height + title.authorOffset
        end
    end
end)

addEvent("dyom:checkpointSet", true)
addEventHandler("dyom:checkpointSet", resourceRoot, function()
    hud.checkpoint = newTitle("Checkpoint set!")
end)

local function clockText(seconds)
    return ("%d:%02d"):format(math.floor(seconds/60),seconds%60)
end

local function setMissionResult(banner, result)
    local details = {result.reward}
    if result.elapsed then
        local seconds = result.elapsed
        banner.time = seconds >= 3600 and ("%d:%02d:%02d"):format(math.floor(seconds/3600),
            math.floor(seconds/60)%60,seconds%60) or clockText(seconds)
        local width = dxGetTextWidth(banner.time, 1, "pricedown")
        banner.timeScale = creditScale(titleScale(), width)
    end
    -- Keep a separate stopwatch if the author started it partway through the mission.
    if result.countdown then
        details[#details+1] = "Time left: "..clockText(result.countdown)
    elseif result.stopwatch and (not banner.time or result.stopwatch ~= result.elapsed) then
        details[#details+1] = "Time: "..clockText(result.stopwatch)
    end
    banner.sub = table.concat(details, "   |   ")
end

addEventHandler("dyom:banner", resourceRoot, function(title, subtitle, duration, host, ticket, retryName, custom)
    clearMissionHud()
    hud.banner = {custom=custom,title=title,sub=subtitle,t0=getTickCount(),dur=duration or 4000,host=host,ticket=ticket,retryName=retryName}
    hud.banner.passed = title:find("PASSED") ~= nil
    if hud.banner.passed then
        if type(subtitle) == "table" then setMissionResult(hud.banner, subtitle) end
        dyomPlayEffect("missionPassed")
    end
    hud.banner.texture = endingTexture(hud.banner.passed)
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

-- Cancelling native damage does not stop other handlers from setting HP.
-- Share the same protection with the manual damage and combat handlers.
function dyomMissionDamageBlocked()
    return (hud.banner and hud.banner.ticket) or getElementData(localPlayer,"dyom:incapacitated")
        or dyomCutsceneActive or (dyomFreeCamActive and dyomFreeCamActive())
end

addEventHandler("onClientPlayerDamage",localPlayer,function()
    if dyomMissionDamageBlocked() then cancelEvent() end
end)

addEventHandler("dyom:subtitle", resourceRoot, function(text, ms, translations, prefix)
    local shown = DyomText.clean(DyomMissionAssets.translate(text,translations,prefix))
    hud.sub = shown ~= "" and { text = shown, t0 = getTickCount(), dur = ms or 3000 } or nil
end)

-- The editor preview holds the chosen hour still; a running mission starts at that hour and lets the clock run.
local function applyEnv(weather, hour, minute, running)
    if not savedEnv then
        local h, m = getTime()
        savedEnv = { weather = getWeather(), h = h, m = m, md = getMinuteDuration() }
    end
    weather, hour = tonumber(weather) or -1, tonumber(hour) or -1
    if weather >= 0 then setWeather(weather) end
    if hour >= 0 then setTime(hour, tonumber(minute) or 0) end
    setMinuteDuration(running and 1000 or 1000000)   -- 1000 ms per game minute is the normal GTA clock
end
addEventHandler("dyom:env", resourceRoot, function(weather, hour, minute)
    applyEnv(weather, hour, minute, true)
end)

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

local function drawLabel(text,right,bottom,scale,font,color,alpha,ax,ay)
    local stroke=math.max(1,math.floor(dxGetFontHeight(scale,font)/24+0.5))
    local black=tocolor(0,0,0,alpha)
    DyomText.shadow(text,0,0,right,bottom,alpha,scale,font,ax,ay,stroke)
    for x=-stroke,stroke,stroke do
        for y=-stroke,stroke,stroke do
            if x~=0 or y~=0 then
                dxDrawText(text,x,y,right+x,bottom+y,black,scale,font,ax,ay)
            end
        end
    end
    dxDrawText(text,0,0,right,bottom,color,scale,font,ax,ay)
end

local function drawGoldTitle(title, alpha, scale, right, bottom, ax, ay)
    drawLabel(title.text,right,bottom,scale,"pricedown",tocolor(190,135,47,alpha),alpha,ax,ay)
end

local function drawCredit(text, right, bottom, scale, alpha, align)
    drawLabel(text,right,bottom,scale,"pricedown",tocolor(210,210,210,alpha),alpha,align,"bottom")
end

local function drawMissionTitle(now, captionTop)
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
    local bottom = sh - inset - math.min(sh * 0.035, 20) + math.min(title.authorDrop or 0, 12)
    -- Move above the caption stack only when the two regions intersect.
    if captionTop < sh - 60 and right - title.lineWidth < sw * 0.85
        and bottom - title.height < sh - 60 then
        bottom = math.min(bottom, captionTop)
    end
    bottom = bottom - title.height * 0.15
    drawGoldTitle(title, alpha, title.scale, right, bottom - (title.authorOffset or 0), "right", "bottom")
    if title.author then
        drawCredit(title.author,right,bottom,title.authorScale,alpha,"right")
    end
end

local unit = math.min(sw/720,sh/405)

local function captionLayout(text, box)
    return DyomText.captionLayout(text, box, sw*0.6, sh*0.42, 1.3*1.5)
end

local function drawCaption(box, bottom)
    outlined(box.body, sw*0.2, bottom-box.h, sw*0.8, bottom, tocolor(255,255,255,255),
        box.scale, box.font, "center", "bottom")
    return bottom-box.h-6
end

-- Long native zone names extend into the objective text on wide screens.
-- Hide only during GTA's HUD pass and use the same fitted label as servers
-- with native zone names disabled. Leave the editor and other modes alone.
local hiddenArea
local function restoreArea()
    if not hiddenArea then return false end
    hiddenArea=nil
    setPlayerHudComponentVisible("area_name",true)
    return true
end
addEventHandler("onClientResourceStop",resourceRoot,restoreArea)
addEventHandler("onClientHUDRender",root,function()
    restoreArea()
    if (hud.total>0 or hud.title) and DyomView.compact and not DyomView.doorFading
        and not isPlayerMapVisible() and isPlayerHudComponentVisible("area_name") then
        hiddenArea=setPlayerHudComponentVisible("area_name",false)
    end
end)

local function drawArea(now,replaced)
    if hud.title or hud.sub or getElementInterior(localPlayer)~=0
        or (not replaced and isPlayerHudComponentVisible("area_name"))
        or not isPlayerHudComponentVisible("radar") then return end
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
    if hud.objective and hud.objective ~= "" then
        y = math.max(y,sh-18)
        scale = math.min(scale,38/dxGetFontHeight(1,"diploma"))
    end
    drawLabel(hud.zone,x,y,scale,"diploma",tocolor(158,190,218,alpha),alpha,"right","bottom")
end

local preview
function dyomPreviewEnding(passed,text,visible)
    preview = {passed=passed,title=passed and "MISSION PASSED!" or "MISSION FAILED",
        custom=text,visible=visible,expires=getTickCount()+3000}
    preview.texture = endingTexture(passed)
end

local function drawEnding(banner,a,postGUI)
    if banner.texture then
        -- Keep the title above the reward and time, even at maximum text scale.
        local width = math.min(sh * 0.8 * (DyomTextScale or 1), sw * 0.9, sh * 0.96)
        local height = width * 220 / 1600
        dxDrawImage((sw - width) / 2, sh * 0.36 - height / 2, width, height,
            banner.texture, 0, 0, 0, tocolor(255, 255, 255, a),postGUI)
    else
        local color = banner.passed and tocolor(255, 173, 20, a) or tocolor(255, 70, 70, a)
        DyomText.draw(banner.title, 0, sh * 0.30, sw, sh * 0.42, color, 4, "bankgothic", "center", "center",postGUI)
    end
    local top = sh*0.43
    local text = banner.custom
    if not text or text == "" then return top end
    local zoom = DyomTextScale or 1
    if banner.zoom ~= zoom then
        local plain = DyomText.strip(text):gsub("#%x%x%x%x%x%x","")
        local count,width = 0,1
        for line in (plain.."\n"):gmatch("(.-)\n") do
            count = count+1
            width = math.max(width,dxGetTextWidth(line,1,"default-bold"))
        end
        local height = count*dxGetFontHeight(1,"default-bold")
        local scale = math.min(1.6*zoom,sw*0.92/width,sh*0.17/height)
        banner.zoom,banner.scale,banner.height = zoom,scale/zoom,height*scale
    end
    DyomText.draw(text,0,top,sw,top+banner.height,tocolor(255,255,255,a),
        banner.scale,"default-bold","center","top",postGUI,true)
    return top+banner.height+sh*0.01
end

addEventHandler("onClientRender", root, function()
    local replacedArea=restoreArea()
    if DyomTools and DyomTools.cleanView() then return end
    local now = getTickCount()
    local white = tocolor(255, 255, 255, 255)

    local trunkActive = dyomTrunkCapturesInteract and dyomTrunkCapturesInteract()
    local playing = not trunkActive and not dyomCutsceneActive and not dyomGunnerActive and hud.total>0
    if hud.sub and now - hud.sub.t0 > hud.sub.dur then hud.sub = nil end
    local bottom = sh - 60
    if hud.sub then
        hud.sub.layout = captionLayout(hud.sub.text, hud.sub.layout)
        bottom = drawCaption(hud.sub.layout, bottom)
    end
    if playing then
        drawArea(now,replacedArea)
        if hud.waiting and hud.waiting ~= "" then
            local wait=DyomText.captionLayout(hud.waiting,hud.waitLayout,sw*0.7,sh*0.18,1.15*1.5)
            hud.waitLayout=wait
            outlined(wait.body,sw*0.15,bottom-wait.h,sw*0.85,bottom,white,wait.scale,wait.font,"center","bottom")
            bottom = bottom - wait.h - 6
        end
        if hud.objective and hud.objective ~= "" then
            hud.objectiveLayout = captionLayout(hud.objective, hud.objectiveLayout)
            bottom = drawCaption(hud.objectiveLayout, bottom)
        end
    end

    -- Info stack: everything that is not the objective text is listed under the regular GTA HUD (clock, money,
    -- health, wanted stars), right aligned, one below the other. Other files add lines with dyomHudProviders.
    if not dyomCutsceneActive and not dyomGunnerActive and hud.total > 0 then
        local y = sh * 0.26              -- below the GTA HUD (clock, money, health, wanted stars)
        local rx = sw - 23*unit        -- right edge of the GTA HUD
        local scaleFont = math.max(1,DyomTextScale or 1)
        local function line(text,color,scale,bar)
            scale = (scale or 1)*1.5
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
        if hud.total>1 and DyomView and DyomView.counter then line(("Objective %d/%d"):format(hud.idx,hud.total),white,0.9) end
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
            line(clockText(total),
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

    if hud.title then drawMissionTitle(now, bottom) end
    if hud.checkpoint then
        local age = now - hud.checkpoint.t0
        if age >= 2000 then
            hud.checkpoint = nil
        else
            local alpha = 255 * math.min(1, age / 100, (2000 - age) / 100)
            local height = sh * 0.065 * 1.5 * (DyomTextScale or 1)
            local scale = math.min(height / dxGetFontHeight(1, "pricedown"), sw * 0.77 / hud.checkpoint.width)
            drawGoldTitle(hud.checkpoint, alpha, scale, sw, sh, "center", "center")
        end
    end
    if preview then
        if hud.banner or now >= preview.expires or not preview.visible() then
            preview = nil
        else
            dxDrawRectangle(0,0,sw,sh,tocolor(0,0,0,185),true)
            drawEnding(preview,255,true)
        end
    end
    if hud.banner then
        local age = now - hud.banner.t0
        if not hud.banner.ticket and age > hud.banner.dur then
            hud.banner = nil
        else
            local a = 255
            if age < 300 then a = 255 * age / 300
            elseif not hud.banner.ticket and age > hud.banner.dur - 500 then a = 255 * (hud.banner.dur - age) / 500 end
            local top = drawEnding(hud.banner,a,false)
            if hud.banner.time then
                drawCredit(hud.banner.time, sw, top + sh * 0.05, hud.banner.timeScale, a, "center")
                top = top + sh * 0.06
            end
            if hud.banner.sub and hud.banner.sub ~= "" then
                outlined(hud.banner.sub, 0, top, sw, top+sh*0.07, tocolor(255, 255, 255, a), 1.6,
                    "default-bold", "center", "top")
            end
            if hud.banner.ticket then
                local prompt = "Waiting for the host to decide..."
                if hud.banner.host == localPlayer then
                    prompt = hud.banner.sent and "Applying your choice..."
                        or (hud.banner.retryName and ("[R] Resume at "..hud.banner.retryName.."   [T] Restart   [N] End")
                            or "Retry mission?   [R] Retry   [N] End mission")
                end
                outlined(prompt,0,top+sh*0.09,sw,top+sh*0.16,white,1.3,"default-bold","center","center")
            end
        end
    end
end)
