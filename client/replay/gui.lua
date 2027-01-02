local R = DyomReplay
local function clock(ms)
    return ("%02d:%02d.%d"):format(math.floor(ms/60000),math.floor(ms/1000)%60,math.floor(ms/100)%10)
end

-- Only read file headers when opening or refreshing the library.
local perPage=4
function R.refresh()
    local b=R.browser
    if not b then return end
    b.rows=R.savedClips()
    if R.unsavedClip then
        table.insert(b.rows,1,{slot=0,missionName=R.unsavedClip.missionName,duration=R.unsavedClip.duration})
    end
    b.confirm,b.message=nil,nil
    b.index=math.min(b.index or 1,#b.rows)
    if b.index==0 then b.index=1 end
    for i,entry in ipairs(b.rows) do
        if entry.slot==R.selectedSlot then b.index=i end
        if entry.stamp and not entry.damaged then
            local date=getRealTime(entry.stamp)
            entry.date=("%02d.%02d.%04d   %02d:%02d"):format(date.monthday,date.month+1,date.year+1900,date.hour,date.minute)
        end
    end
end

function R.openBrowser()
    R.browser={}
    R.refresh()
end

local shortcuts={
    {"Space","Play / pause","Odtwórz / pauza"},
    {"PgDn / PgUp","Back / forward 5 s","Wstecz / dalej o 5 s"},
    {"Home","Restart","Od początku"},
    {"- / =","Speed 0.25x to 4x","Tempo od 0,25x do 4x"},
    {"Tab","Next target","Następny cel"},
    {"C","Free camera / follow","Kamera swobodna / śledzenie"},
    {"W A S D","Move camera","Ruch kamery"},
    {"Q / E","Lower / raise camera","Kamera w dół / w górę"},
    {"Mouse / Arrows","Look around","Rozglądanie"},
    {"B / M","Slow / smooth camera","Wolna / płynna kamera"},
    {"Wheel","Field of view","Pole widzenia"},
    {"Shift / Alt","Faster / slower","Szybciej / wolniej"},
    {"H","Show / hide HUD","Pokaż / ukryj HUD"},
    {"N","Mission audio","Dźwięk misji"},
    {"Backspace","Back to replays","Wróć do powtórek"}
}

function R.browserHeight()
    if R.browser.help then return 491 end
    local count=math.min(perPage,#R.browser.rows)
    return count==0 and 340 or 345+37*count
end

function R.drawBrowser(ui,left,top,width)
    local tr,label,button=ui.tr,ui.label,ui.button
    local b=R.browser
    width=width or ui.width
    local bottom=top+R.browserHeight()
    top=top+10
    if b.help then
        for i,row in ipairs(shortcuts) do
            local y=top+44+(i-1)*25
            label(row[1],left,y,160,25,ui.gold,1)
            label(tr(row[2],row[3]),left+170,y,width-170,25,ui.white,1,"left","default")
        end
    else
        local function toggle(id,name,on,y)
            label(name,left,y,width-160,37,ui.white,1,"left","default")
            button(id,on and tr("On","Wł.") or tr("Off","Wył."),left+width-148,y,148,37,"row")
        end
        toggle("record",tr("Auto-record","Nagrywaj misje"),R.enabled,top+44)
        toggle("audio",tr("Mission audio","Dźwięk misji"),not R.missionAudioMuted,top+86)
        local page=math.ceil(b.index/perPage)
        local pages=math.max(1,math.ceil(#b.rows/perPage))
        if pages>1 then
            button("prev","<",left,top+134,40,30,"row")
            button("next",">",left+width-40,top+134,40,30,"row")
        end
        local heading=tr("Saved replays","Zapisane nagrania")
        if pages>1 then heading=heading.."   "..page.." / "..pages end
        label(heading,left+42,top+134,width-84,30,ui.soft,1,"center")
        local entry=b.rows[b.index]
        if entry then
            for i=1,perPage do
                local index=(page-1)*perPage+i
                local row=b.rows[index]
                if not row then break end
                local name=row.missionName or tr("Unknown mission","Nieznana misja")
                if row.damaged then name=tr("Unreadable","Uszkodzona").." #"..row.slot
                elseif row.slot==0 then name=tr("Unsaved","Niezapisana").." · "..name end
                local y=top+170+(i-1)*37
                local selected=index==b.index
                local active=button(index,"",left,y,width,33,selected and "pick" or "row")
                label(name,left+12,y,width-106,33,active and ui.ink or ui.white,1)
                label(row.duration and clock(row.duration) or "-",left+width-90,y,80,33,ui.soft,1,"right","default")
            end
            local info=b.message or (entry.slot==0 and R.saveError) or entry.date or ""
            label(info,left,bottom-163,width,28,ui.soft,1,"center")
            local half=(width-8)/2
            button("play",tr("Play","Odtwórz"),left,bottom-131,half,37,"main")
            button("delete",b.confirm and tr("Confirm delete","Potwierdź usunięcie") or tr("Delete","Usuń"),
                left+half+8,bottom-131,half,37,"row")
        else
            label(tr("No replays yet","Brak powtórek"),left,top+168,width,34,ui.white,1.15,"center")
            local hint=R.enabled and tr("Play a mission to record it.","Zagraj w misję, aby ją nagrać.")
                or tr("Enable recording before starting a mission.","Włącz nagrywanie przed rozpoczęciem misji.")
            label(hint,left,top+199,width,34,ui.soft,1,"center","default")
        end
        button("help",tr("Playback controls","Sterowanie"),left,bottom-89,width,30,"link")
    end
    ui.back(bottom)
end

function R.choose(id,tr)
    local b=R.browser
    local entry=b.rows[b.index]
    local confirm=b.confirm
    b.confirm,b.message=nil,nil
    if id=="help" then b.help=true
    elseif id=="back" then b.help=false
    elseif id=="record" then R.enabled=not R.enabled
    elseif id=="audio" then R.missionAudioMuted=not R.missionAudioMuted
    elseif type(id)=="number" and b.rows[id] then b.index=id
    elseif id=="prev" or id=="next" then
        local pages=math.max(1,math.ceil(#b.rows/perPage))
        local page=(math.floor((b.index-1)/perPage)+(id=="next" and 1 or -1))%pages
        b.index=page*perPage+1
    elseif id=="play" and entry then
        local clip
        if entry.slot==0 then clip=R.unsavedClip else clip=R.loadClip(entry.slot) end
        if not clip then
            entry.damaged=true
            b.message=tr("Could not read this replay.","Nie można odczytać powtórki.")
            return
        end
        R.clip=clip
        if not R.play() then b.message=tr("Camera is busy.","Kamera jest zajęta.") end
    elseif id=="delete" and entry then
        if confirm~=entry.slot then b.confirm=entry.slot; return end
        if entry.slot==0 then R.saveError,R.unsavedClip=nil,nil
        elseif not R.deleteClip(entry.slot) then
            b.message=tr("Could not delete this replay.","Nie można usunąć powtórki.")
            return
        end
        R.selectedSlot,R.clip=nil,nil
        R.refresh()
    end
    local selected=b.rows[b.index]
    R.selectedSlot=selected and selected.slot
end

local checkedAt
addCommandHandler("dyomreplays",function(_,arg)
    local function say(text) outputChatBox("[Replay] "..text,120,220,255) end
    if R.scanning then return say("Check in progress.") end
    local remove=arg=="clean"
    if remove and (not checkedAt or (getTickCount()-checkedAt)%4294967296>60000) then
        return say("Run /dyomreplays first to identify damaged recordings.")
    end
    checkedAt=nil
    say(remove and "Rechecking damaged recordings..." or "Checking saved recordings...")
    R.scanClips(remove,function(count)
        R.refresh()
        if remove then say("Removed damaged recordings: "..count)
        elseif count>0 then
            checkedAt=getTickCount()
            say("Damaged recordings: "..count..". Use /dyomreplays clean within 60 seconds to delete them.")
        else say("No checksum failures or incomplete writes detected.") end
    end)
end)

local components={"ammo","armour","breath","clock","health","money","weapon","wanted",
    "vehicle_name","area_name","radar","radio","crosshair","help_text","vital_stats"}

function R.restoreHud(p)
    if not p.hidden then return end
    for name,visible in pairs(p.hud) do setPlayerHudComponentVisible(name,visible) end
    if p.chat then showChat(true) end
    p.hidden,p.hud=false,nil
end

local function toggleHud(p)
    if p.hidden then return R.restoreHud(p) end
    if DyomView and DyomView.beforeHudSnapshot then DyomView.beforeHudSnapshot() end
    p.hidden,p.hud,p.chat=true,{},isChatVisible()
    if p.chat then showChat(false,false) end
    for _,name in ipairs(components) do
        p.hud[name]=isPlayerHudComponentVisible(name)
        setPlayerHudComponentVisible(name,false)
    end
end

function R.key(key,down)
    local p = R.playing
    if not down or not p or isChatBoxInputActive() or isMTAWindowActive() then return end
    if key=="backspace" then R.stop()
    elseif key=="space" then
        if p.time>=R.clip.duration then R.seek(0); p.paused=false else p.paused=not p.paused end
    elseif key=="home" then R.seek(0); p.paused=false
    elseif key=="tab" then R.nextTarget(p)
    elseif key=="c" then
        p.free=not p.free
        p.centerMouse=true
        p.velocity={}
    elseif key=="b" and p.free then p.slow=not p.slow
    elseif key=="m" and p.free then
        p.smooth=not p.smooth
        p.velocity={}
    elseif key=="h" then toggleHud(p)
    elseif key=="n" then
        R.missionAudioMuted=not R.missionAudioMuted
        R.stopMissionAudio(p)
    elseif key=="mouse_wheel_up" then p.fov=math.max(15,p.fov-3)
    elseif key=="mouse_wheel_down" then p.fov=math.min(100,p.fov+3)
    elseif key=="-" then p.rate=math.max(0.25,p.rate/2)
    elseif key=="=" then p.rate=math.min(4,p.rate*2)
    elseif key=="arrow_l" and not p.free then R.seek(p.time-5000)
    elseif key=="arrow_r" and not p.free then R.seek(p.time+5000)
    elseif key=="pgup" then R.seek(p.time+5000)
    elseif key=="pgdn" then R.seek(p.time-5000)
    elseif not p.free or not (key:find("^arrow_") or key:match("^[wasdeq]$")) then return end
    cancelEvent()
end

function R.overlay()
    local p = R.playing
    if p.hidden then return end
    local sw,sh = guiGetScreenSize()
    local s = math.min(1.2,sw/800,sh/500)
    local x,y,w = (sw-740*s)/2,sh-100*s,740*s
    local clip = R.clip
    local event = clip.events[R.index(clip.events,p.time)]
    local camera = p.free and "Free" or ("Follow #"..p.target)
    if p.free then
        camera=camera..(p.slow and "  B Slow ON" or "  B Slow OFF")
            ..(p.smooth and "  M Smooth ON" or "  M Smooth OFF")
    end
    camera = camera..("   FOV %.0f"):format(p.fov)
    local line = ("%s   %s / %s    %gx    %s    %s"):format(p.paused and "Paused" or "Play",
        clock(p.time),clock(clip.duration),p.rate,camera,event and event.label or "")
    dxDrawRectangle(x,y,w,82*s,tocolor(19,24,36,235))
    dxDrawRectangle(x+12*s,y+38*s,w-24*s,4*s,tocolor(70,80,98))
    dxDrawRectangle(x+12*s,y+38*s,(w-24*s)*p.time/math.max(1,clip.duration),4*s,tocolor(90,205,166))
    dxDrawText(line,x+12*s,y,x+w-12*s,y+36*s,tocolor(240,245,255),s,"default-bold","left","center",true)
    dxDrawText("Space  Play / pause    PgDn  Back 5 s    PgUp  Forward 5 s    C  Camera    H  Hide HUD    Backspace  Exit",
        x,y+44*s,x+w,y+80*s,tocolor(218,226,245),s,"default","center","center")
end
