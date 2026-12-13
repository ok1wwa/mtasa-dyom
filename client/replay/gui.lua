local R = DyomReplay
local status,summary,play,clear
local function clock(ms)
    return ("%02d:%02d.%d"):format(math.floor(ms/60000),math.floor(ms/1000)%60,math.floor(ms/100)%10)
end

function R.refresh()
    if not isElement(status) then return end
    local clip = R.clip
    guiSetText(status,R.enabled and "Mission recording is on" or "Mission recording is off")
    guiSetText(summary,clip and ("%s   /   %d tracks   /   %d events%s"):format(clock(clip.duration),
        #clip.tracks,#clip.events,clip.limited and "   (limit)" or "") or "No recording yet")
    guiSetEnabled(play,clip ~= nil)
    guiSetEnabled(clear,clip ~= nil)
end

function R.build(page,label,button,hide,restore)
    R.clearPreview,R.restorePreview = hide,restore
    status = label(page,"",12,48,360)
    button(page,"Toggle recording",12,76,176,function()
        R.enabled = not R.enabled
        R.refresh()
    end)
    label(page,"Play a mission to record it automatically.",12,120,360)
    label(page,"Each recording replaces the previous one.",12,143,360)
    label(page,"Latest recording  /  session only",12,202,360)
    summary = label(page,"",12,230,366)
    play = button(page,"Play replay",12,262,176,R.play)
    clear = button(page,"Delete replay",198,262,176,function()
        R.clip = nil
        R.refresh()
    end)
    for i,row in ipairs({
        {"Space","Play / pause"},{"PgDn / PgUp","Back 5 s / Forward 5 s"},{"Home","Restart"},
        {"- / =","Speed  0.25x to 4x"},{"Tab","Follow next element"},{"C","Free camera / follow"},
        {"W A S D","Move camera"},{"Q / E","Lower / raise camera"},{"Mouse / Arrows","Look around in free camera"},
        {"B / M","Slow camera / Smooth camera"},{"Wheel","Adjust field of view"},
        {"Shift / Alt","Faster / slower"},{"H","Hide / show HUD and chat"},{"Backspace","Return to editor"}
    }) do
        label(page,row[1],410,12+i*30,114)
        label(page,row[2],530,12+i*30,248)
    end
    R.refresh()
end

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
