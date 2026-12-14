local R = DyomReplay
local status,summary,play,clear,missionAudio
local function clock(ms)
    return ("%02d:%02d.%d"):format(math.floor(ms/60000),math.floor(ms/1000)%60,math.floor(ms/100)%10)
end

local list
local function refreshButtons()
    local row=guiGridListGetSelectedItem(list)
    guiSetEnabled(play,row>=0)
    guiSetEnabled(clear,row>=0)
    if isElement(summary) then
        local title=row>=0 and guiGridListGetItemText(list,row,2)
        guiSetText(summary,R.saveError or (title and "Mission: "..title or ""))
    end
end

function R.refresh()
    if not isElement(status) then return end
    guiSetText(status,R.enabled and "Mission recording: Enabled" or "Mission recording: Disabled")
    guiSetText(summary,R.saveError or "")
    guiSetText(missionAudio,R.missionAudioMuted and "Mission audio: Off" or "Mission audio: On")
    guiGridListClear(list)
    local selected
    if R.saveError and R.unsavedClip then
        local row=guiGridListAddRow(list)
        guiGridListSetItemText(list,row,1,"Unsaved replay",false,false)
        guiGridListSetItemText(list,row,2,R.unsavedClip.missionName or "Unknown",false,false)
        guiGridListSetItemText(list,row,3,clock(R.unsavedClip.duration),false,false)
        guiGridListSetItemData(list,row,1,0)
        selected=row
    end
    for _,entry in ipairs(R.savedClips()) do
        local row=guiGridListAddRow(list)
        local name=("Unreadable replay #%02d"):format(entry.slot)
        if not entry.damaged and entry.duration then
            local date=getRealTime(entry.stamp)
            name=("%02d-%02d-%02d %02d:%02d  #%02d"):format(
                (date.year+1900)%100,date.month+1,date.monthday,date.hour,date.minute,entry.slot)
        end
        guiGridListSetItemText(list,row,1,name,false,false)
        guiGridListSetItemText(list,row,2,entry.missionName or "Unknown",false,false)
        guiGridListSetItemText(list,row,3,entry.duration and clock(entry.duration) or "-",false,false)
        guiGridListSetItemData(list,row,1,entry.slot)
        if entry.slot==R.selectedSlot then selected=row end
    end
    if selected or guiGridListGetRowCount(list)>0 then guiGridListSetSelectedItem(list,selected or 0,1) end
    refreshButtons()
end

function R.build(page,label,button,hide,restore,grid)
    R.clearPreview,R.restorePreview = hide,restore
    status = label(page,"",12,48,360)
    guiSetFont(status,"default-normal")
    button(page,"Toggle recording",12,76,176,function()
        R.enabled = not R.enabled
        R.refresh()
    end)
    missionAudio=button(page,"Mission audio: On",198,76,176,function()
        R.missionAudioMuted=not R.missionAudioMuted
        R.refresh()
    end)
    local note=label(page,"Missions are recorded automatically when enabled.",12,116,365)
    guiSetFont(note,"default-normal")
    list=grid(12,145,362,202,false,page)
    guiGridListAddColumn(list,"Saved replay",0.42)
    guiGridListAddColumn(list,"Mission",0.33)
    guiGridListAddColumn(list,"Length",0.18)
    guiGridListSetSortingEnabled(list,false)
    addEventHandler("onClientGUIClick",list,refreshButtons,false)
    summary=label(page,"",12,354,365)
    guiSetFont(summary,"default-normal")
    local function selectedSlot()
        local row=guiGridListGetSelectedItem(list)
        if row>=0 then return guiGridListGetItemData(list,row,1) end
    end
    play=button(page,"Play replay",12,383,176,function()
        local slot=selectedSlot()
        if not slot then return end
        if slot~=0 then
            local clip=R.loadClip(slot)
            if not clip then guiSetText(summary,"Could not read the selected replay."); return end
            R.clip=clip
        elseif R.unsavedClip then R.clip=R.unsavedClip end
        R.selectedSlot=slot
        R.play()
    end)
    clear=button(page,"Delete replay",198,383,176,function()
        local slot=selectedSlot()
        if not slot then return end
        if slot==0 then R.saveError,R.unsavedClip=nil,nil
        elseif not R.deleteClip(slot) then guiSetText(summary,"Could not delete the selected replay."); return end
        R.selectedSlot=nil
        R.refresh()
    end)
    for i,row in ipairs({
        {"Space","Play / pause"},{"PgDn / PgUp","Back 5 s / Forward 5 s"},{"Home","Restart"},
        {"- / =","Speed  0.25x to 4x"},{"Tab","Follow next element"},{"C","Free camera / follow"},
        {"W A S D","Move camera"},{"Q / E","Lower / raise camera"},{"Mouse / Arrows","Look around in free camera"},
        {"B / M","Slow camera / Smooth camera"},{"Wheel","Adjust field of view"},
        {"Shift / Alt","Faster / slower"},{"H","Hide / show HUD and chat"},{"Backspace","Return to editor"},{"N","Toggle mission audio"}
    }) do
        label(page,row[1],410,12+i*28,114)
        label(page,row[2],530,12+i*28,248)
    end
    R.refresh()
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
        R.refresh()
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
