-- Drive the actual menu callbacks, including focus, masked fields and camera cleanup.
local function exercise(width,height,lang)
    local screenScale=math.min(width/800,height/740,1.9)
    local menuScale=screenScale*0.70
    root,resourceRoot,localPlayer={},{},{}
    DyomHome=nil
    local text,edits,events,files,sent={},{},{},{},{}
    local now,weather,hour,minute,duration=0,3,14,25,1000
    local camera,chat,mode,cursor=nil,true,"no_binds_when_editing",false
    local function noop() end
    addCommandHandler,cancelEvent=noop,noop
    local function no() return false end
    local home,testing,returns,confirmed
    function bindKey(key,state,handler)
        if key=="f1" and state=="down" then home=handler end
    end
    guiGetInputEnabled=no
    addEvent,guiEditSetMaxLength,guiFocus,setPlayerHudComponentVisible=noop,noop,noop,noop
    isPlayerHudComponentVisible,isMTAWindowActive,getCursorPosition=no,no,no
    getKeyState=no
    function addEventHandler(name,el,fn)
        local e=el==root or el==resourceRoot or el==localPlayer
        if not e then el[name]=fn; return end
        events[name]=events[name] or {}
        table.insert(events[name],fn)
    end
    local function emit(event,...)
        for _,fn in ipairs(events[event]) do fn(...) end
    end
    function guiGetScreenSize() return width,height end
    function getLocalization() return {code=lang} end
    function guiCreateEdit(x,y,w,h,t)
        assert(x>=0 and y>=0 and x+w<=width and y+h<=height)
        local fieldWidth=(#edits%3==1 and 254 or 330)*menuScale
        assert(math.abs(w-fieldWidth)<0.01 and math.abs(h-35*menuScale)<0.01)
        local e={text=t}
        edits[#edits+1]=e
        return e
    end
    local focused
    function guiFocus(e) focused=e; e.onClientGUIFocus() end
    function guiGetText(e) return e.text end
    function guiSetText(e,s) e.text=s end
    function guiSetVisible(e,b) e.visible=b end
    function guiEditSetMasked(e,b) e.masked=b end
    function destroyElement(e) e.destroyed=true end
    function guiGetInputMode() return mode end
    function guiSetInputMode(m) mode=m end
    local blocked=false
    function showChat(v,b) chat,blocked=v,b end
    function isChatInputBlocked() return blocked end
    function showCursor(v) cursor=v end
    function isChatVisible() return chat end
    function hash(_,key) return key end
    function fileExists(file) return files[file]~=nil end
    function fileDelete(file) files[file]=nil end
    function xmlCreateFile(path) files[path]={}; return files[path] end
    function xmlLoadFile(path) return files[path] end
    function xmlNodeSetAttribute(f,k,v) assert(k=="username" and v=="Karo"); f[k]=v end
    function xmlNodeGetAttribute(f,k) return f[k] end
    xmlSaveFile,xmlUnloadFile=noop,noop
    function triggerServerEvent(event,_,...) sent[event]={...}; return true end
    function getTime() return hour,minute end
    function setTime(h,m) hour,minute=h,m end
    function getWeather() return weather end
    function setWeather(v) weather=v end
    function getMinuteDuration() return duration end
    function setMinuteDuration(v) duration=v end
    function getTickCount() return now end
    function setCameraMatrix(x,y,z,tx,ty,tz)
        assert(type(x)=="number" and type(y)=="number" and type(z)=="number")
        camera={x,y,z,tx,ty,tz}
    end
    local clicks=0
    function playSound(path)
        assert(path=="client/click.mp3")
        clicks=clicks+1
        return {}
    end
    function setSoundVolume(sound,volume) assert(volume>0 and volume<=1) end
    stopSound=noop
    local logo,shadowTop,panel
    function dxCreateTexture(path)
        assert(path=="client/ui/dyom-logo.png","unexpected menu texture")
        return {path=path}
    end
    function dxGetMaterialSize(mat)
        assert(not mat.destroyed)
        return 1536,1024
    end
    function dxDrawImage(x,y,w,h,mat,_,_,_,color)
        assert(mat.path=="client/ui/dyom-logo.png" and math.abs(w/h-1.5)<0.001)
        assert(y>0 and math.abs(2*x+w-width)<0.01)
        if color==0 then shadowTop=shadowTop or y; return end
        assert(shadowTop and shadowTop>y and shadowTop-y<=3*menuScale+0.01)
        logo={top=y,bottom=y+h,height=h}
    end
    function setCameraTarget(target) assert(target==localPlayer); camera=nil end
    function isElement(e) return type(e)=="table" end
    function getElementData(el,key)
        assert(el==resourceRoot and key=="dyom:version")
        return "9.8.7.6"
    end
    function tocolor(r,g,b,a) return r==0 and 0 or a or 255 end
    function dxDrawText(value,x,y,x2,y2,_,size)
        assert(x>=0 and x2<=width+1 and y>=0 and y2<=height+1,value)
        text[value]={x=(x+x2)/2,y=(y+y2)/2,width=x2-x,height=y2-y,size=size}
    end
    function dxDrawRectangle(x,y,w,h,color)
        assert(x>=0 and x+w<=width+1 and y>=0 and y+h<=height+1)
        assert(not camera or y<height-54*screenScale-1,"unexpected panorama footer")
        if camera and w<width-1 and h>80*menuScale then
            assert(not panel and color>100 and color<220)
            assert(math.abs(2*x+w-width)<0.01)
            panel={top=y,bottom=y+h}
        end
    end
    local function draw()
        text,logo,shadowTop,panel={},nil,nil,nil
        emit("onClientPreRender",16)
        emit("onClientRender")
        if logo then
            assert(panel and math.abs(panel.top-logo.bottom-26*menuScale)<0.01)
            local back=text[lang=="pl" and "Wróć" or "Back"]
            if back then
                assert(math.abs(back.x-width/2)<0.01)
                assert(math.abs(back.width-136*menuScale)<0.01 and math.abs(back.height-32*menuScale)<0.01)
                assert(panel.bottom-back.y-back.height/2>10*menuScale)
            end
            for value,pos in pairs(text) do
                assert(pos.y>=panel.top and pos.y<=panel.bottom,value)
            end
        end
    end
    local function click(en,pl)
        draw()
        local pos=assert(text[lang=="pl" and pl or en],en)
        local before=clicks
        emit("onClientClick","left","down",pos.x,pos.y)
        assert(clicks==before+1,"expected one sound for "..en)
    end
    DyomEditorApi={promptOpen=no,listOpen=no,resetAccount=noop}
    local style,percent,menuKey="modern",100,"u"
    function DyomEditorApi.style() return style end
    function DyomEditorApi.setStyle(v) style=v; return true,true end
    function DyomEditorApi.textScale(v) percent=v or percent; return percent,true end
    function DyomEditorApi.menuKey() return menuKey end
    function DyomEditorApi.setMenuKey(v)
        if v=="f1" then return false end
        menuKey=v
        return true,true
    end
    DyomEditorApi.testing=function() return testing end
    DyomEditorApi.returnHome=function(ok)
        returns,confirmed=(returns or 0)+1,ok
    end
    dofile("gamemode/config.lua")
    dofile("client/editor_audio.lua")
    dofile("client/replay/data.lua")
    dofile("client/replay/player.lua")
    dofile("client/replay/gui.lua")
    local R=DyomReplay
    local library={}
    function R.savedClips() return {unpack(library)} end
    function R.loadClip(slot)
        if slot==3 then return end
        local clip=R.newClip()
        clip.slot,clip.duration=slot,65000
        return clip
    end
    function R.deleteClip(slot)
        for i,v in ipairs(library) do
            if v.slot==slot then table.remove(library,i); return true end
        end
    end
    function getRealTime() return {year=126,month=0,monthday=2,hour=15,minute=30} end
    local alpha=255
    function getCursorAlpha() return alpha end
    function setCursorAlpha(v) alpha=v end
    function getCameraMatrix() return unpack(camera) end
    function getCameraInterior() return 0 end
    function getElementAlpha() return 0 end
    function removeEventHandler(name,el,fn)
        for i,v in ipairs(events[name]) do
            if v==fn then table.remove(events[name],i); return end
        end
        error(name)
    end
    getCameraTarget,dyomCameraBusy,dxCreateShader=no,no,no
    setCameraInterior,setElementAlpha=noop,noop
    DyomObjectsEditor={refreshPreviews=noop}
    R.applySkeleton,R.overlay,R.stopSounds,R.stopMissionAudio,R.clearEffects=noop,noop,noop,noop,noop
    R.audio,R.camera,R.engineAudio,R.updateMissionAudio,R.effects=noop,noop,noop,noop,noop
    isChatBoxInputActive=no
    dofile("gamemode/panoramas.lua")
    dofile("client/legacy_ui.lua")
    local other={name="#ff0000Alice"}
    localPlayer.name="Karo"
    function getPlayerName(p) return p.name end
    function getElementsByType(t) assert(t=="player"); return {localPlayer,other} end
    dofile("gamemode/coop.lua")
    dofile("gamemode/client.lua")
    emit("onClientResourceStart")
    assert(sent["dyom:ready"])
    emit("dyom:screen","login",nil,"Local",22003)
    home()
    assert(not returns and not sent["dyom:stop"])
    assert(cursor and not chat and mode=="no_binds" and edits[2].masked and not edits[3].visible)
    emit("onClientKey","tab",true)
    assert(focused==edits[2])
    local function distance(a,b)
        return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2)
    end
    local function tick(ms) now=now+ms; draw() end
    local seen={}
    for i=1,14 do
        draw()
        local location=table.concat(camera,",",4,6)
        assert(location~="-2680,1630,70","Gant Bridge should be excluded")
        assert(not seen[location])
        seen[location]=true
        local first=camera
        tick(4500)
        assert(distance(first,camera)>1,"stationary shot: "..location)
        assert(camera[4]==first[4] and camera[5]==first[5] and camera[6]==first[6])
        local quarter=camera
        tick(4500)
        assert(distance(first,camera)>distance(first,quarter))
        assert(location==table.concat(camera,",",4,6))
        tick(9000)
    end
    for _,target in ipairs({"2492,-1669,16","1481,-1772,26","-1780,880,87","2215,1677,25","219,1917,20"}) do
        assert(seen[target],"missing panorama target "..target)
    end
    local function centered(first,last)
        draw()
        assert(math.abs(text[first].x-width/2)<0.01 and math.abs(text[last].x-width/2)<0.01)
        assert(logo.bottom<text[first].y and text[last].y<height-54*screenScale)
        assert(math.abs(logo.height-162*menuScale)<0.01)
        assert(math.abs(text[last].width-332*menuScale)<0.01)
        assert(math.abs(logo.top+text[last].y+54.5*menuScale-height)<0.01)
        local version=text[lang=="pl" and "Wersja 9.8.7.6" or "Version 9.8.7.6"]
        assert(version.y>text[last].y and math.abs(version.x-width/2)<0.01)
    end
    assert(math.abs(logo.height-150*menuScale)<0.01)
    assert(math.abs(logo.top+logo.bottom+(448+32)*menuScale-height)<0.01)
    assert(not text.Pause and not text.Pauza)
    emit("onClientClick","left","down",width-80*screenScale,height-24*screenScale)
    assert(clicks==0)
    click("[  ]  Remember username","[  ]  Zapamiętaj nazwę konta")
    click("Create an account","Utwórz konto na tym serwerze")
    assert(edits[3].visible and edits[3].masked)
    click("Back","Wróć")
    assert(not edits[3].visible)
    click("Create an account","Utwórz konto na tym serwerze")
    edits[1].text,edits[2].text="Karo","dummy-test"
    edits[2].onClientGUIAccepted()
    assert(not sent["dyom:account"])
    edits[3].text="dummy-test"
    click("Register and enter","Utwórz konto i wejdź")
    assert(sent["dyom:account"][1]=="register" and edits[2].text=="" and edits[3].text=="")
    emit("dyom:screen","menu","Karo","Local",22003,{host="Host",remaining=600000})
    assert(edits[2].destroyed and not chat and blocked and cursor and mode=="no_binds_when_editing")
    centered(lang=="pl" and "Wróć · Host · 10:00" or "Rejoin · Host · 10:00",lang=="pl" and "Wyloguj się" or "Log out")
    click("Settings","Ustawienia")
    draw()
    assert(DyomHome.inMenu() and DyomHome.settingsOpen() and camera and cursor and not chat)
    local function entry(en,pl) return assert(text[lang=="pl" and pl or en],en) end
    local size,styleRow,key=entry("Text size","Rozmiar tekstu"),entry("Menu style","Styl menu"),entry("Menu key","Klawisz menu")
    assert(size.x==styleRow.x and key.x==size.x and math.abs(key.y-2*styleRow.y+size.y)<0.01)
    click("+","+")
    draw()
    assert(percent==105 and text["105%"] and math.abs(entry("Reach the checkpoint.","Dotrzyj do punktu.").size-1.05*menuScale)<0.001)
    click("-","-")
    click("Modern","Nowoczesny")
    assert(style=="classic" and percent==100)
    click("Classic","Klasyczny")
    click("U","U")
    emit("onClientKey","f1",true)
    home()
    assert(menuKey=="u" and DyomHome.settingsOpen())
    emit("onClientKey","k",true)
    assert(menuKey=="k")
    click("K","K")
    emit("onClientKey","escape",true)
    assert(DyomHome.settingsOpen() and menuKey=="k")
    click("Back","Wróć")
    assert(not DyomHome.settingsOpen() and not sent["dyom:editor"])
    click("Settings","Ustawienia")
    home()
    assert(not DyomHome.settingsOpen() and not returns)
    click("Co-op","Kooperacja")
    assert(DyomHome.coopOpen() and sent["dyom:requestList"][1]=="coop" and not sent["dyom:editor"])
    local missions={}
    for i=1,7 do missions[i]={name="Mission "..i,key="m"..i,author="Author",count=4} end
    emit("dyom:coopList",missions)
    click("Invite","Zaproś")
    assert(not sent["dyom:invite"])
    click("Select mission","Wybierz misję")
    click(">",">")
    click("Mission 7","Mission 7")
    click("Select player","Wybierz gracza")
    click("Back","Wróć")
    assert(DyomHome.coopOpen())
    click("Select player","Wybierz gracza")
    draw()
    assert(not text.Karo)
    click("Alice","Alice")
    click("Off","Wył.")
    click("Invite","Zaproś")
    local args=sent["dyom:invite"]
    assert(args[1]=="m7" and args[2]==other and args[3])
    emit("dyom:coopError","busy")
    draw()
    entry("Players must be available and on foot.","Gracze muszą być dostępni i poza pojazdem.")
    local info={host=localPlayer,key="m7",name="Mission 7",randomSkins=true}
    emit("dyom:lobby",{{player=other,joined=false}},info)
    click("Start co-op","Rozpocznij")
    assert(not sent["dyom:startCoop"])
    click("On","Wł.")
    assert(sent["dyom:randomGuestSkins"][1]==false)
    info.randomSkins=false
    emit("dyom:lobby",{{player=other,joined=true,number=2}},info)
    draw()
    assert(text["Lobby   2 / 4"])
    click("Start co-op","Rozpocznij")
    assert(sent["dyom:startCoop"] and not sent["dyom:editor"])
    click("Back","Wróć")
    assert(not DyomHome.coopOpen() and not sent["dyom:leaveLobby"])
    click("Co-op","Kooperacja")
    click("Cancel lobby","Anuluj lobby")
    assert(not sent["dyom:leaveLobby"])
    click("Confirm","Potwierdź")
    assert(sent["dyom:leaveLobby"])
    emit("dyom:lobby",{},false)
    home()
    assert(DyomHome.offerCoop(11,"Alice","Mission 7",60000))
    click("Decline","Odrzuć")
    assert(sent["dyom:answerInvite"][1]==11 and not sent["dyom:answerInvite"][2])
    DyomHome.closeOffer(11)
    assert(DyomHome.offerCoop(12,"#FF0000Alice","Mission 7",60000))
    click("Accept","Przyjmij")
    assert(sent["dyom:answerInvite"][1]==12 and sent["dyom:answerInvite"][2])
    DyomHome.closeOffer(12)
    info.host=other
    emit("dyom:lobby",{{player=localPlayer,joined=true,number=2}},info)
    draw()
    assert(DyomHome.coopOpen() and not text.Invite and not text["Zaproś"])
    entry("Waiting for the host","Oczekiwanie na gospodarza")
    click("Leave lobby","Opuść lobby")
    click("Confirm","Potwierdź")
    emit("dyom:lobby",{},false)
    click("Back","Wróć")
    assert(not sent["dyom:editor"] and not chat and cursor)
    click("Replays","Powtórki")
    draw()
    assert(DyomHome.submenuOpen() and R.browser and not sent["dyom:editor"])
    entry("No replays yet","Brak powtórek")
    click("On","Wł.")
    assert(R.missionAudioMuted)
    click("On","Wł.")
    assert(not R.enabled)
    click("Playback controls","Sterowanie")
    draw()
    assert(text.Backspace and R.browser.help)
    click("Back","Wróć")
    click("Back","Wróć")
    for i=1,6 do library[i]={slot=i,missionName="Test "..i,duration=65000,stamp=0} end
    click("Replays","Powtórki")
    click("Test 3","Test 3")
    click("Play","Odtwórz")
    draw()
    assert(not R.playing and R.browser.message)
    click(">",">")
    click("Test 6","Test 6")
    click("Delete","Usuń")
    assert(#library==6)
    click("Test 5","Test 5")
    assert(not R.browser.confirm)
    click("Play","Odtwórz")
    local savedCamera=camera
    tick(5000)
    assert(alpha==0 and R.playing and R.clip.slot==5 and not logo and not panel and camera==savedCamera)
    emit("onClientKey","backspace",true)
    draw()
    assert(alpha==255 and not R.playing and R.browser.index==5 and text["Test 5"] and camera and not chat)
    click("Delete","Usuń")
    click("Confirm delete","Potwierdź usunięcie")
    assert(#library==5 and library[5].slot==6)
    click("Back","Wróć")
    R.selectedSlot,R.unsavedClip,R.saveError=nil,{missionName="Draft",duration=100},"Save failed"
    click("Replays","Powtórki")
    click("Play","Odtwórz")
    assert(R.playing and R.clip==R.unsavedClip)
    home()
    assert(not R.playing and not R.browser and not sent["dyom:editor"])
    R.unsavedClip,R.saveError=nil,nil
    click("Rejoin · Host · 09:55","Wróć · Host · 09:55")
    assert(sent["dyom:resume"])
    emit("dyom:started")
    assert(not cursor and chat and not blocked and not camera and weather==3 and hour==14 and minute==25 and duration==1000)
    emit("dyom:screen","menu","Karo","Local",22003)
    centered(lang=="pl" and "Graj w misje" or "Play missions",lang=="pl" and "Wyloguj się" or "Log out")
    assert(not chat and blocked)
    local initial=camera
    tick(5000)
    assert(distance(initial,camera)>1)
    click("Log out","Wyloguj się")
    assert(sent["dyom:account"][1]=="logout")
    emit("dyom:screen","login",nil,"Local",22003)
    assert(not chat and blocked)
    assert(edits[4].text=="Karo" and edits[5].text=="")
    emit("onClientResourceStop")
    assert(not cursor and chat and not blocked and mode=="no_binds_when_editing")
    -- An already logged-in player with chat hidden but input enabled.
    chat=false
    DyomEditorApi.refreshDimension=noop
    emit("dyom:screen","menu","Karo","Local",22003)
    assert(not chat and blocked)
    emit("dyom:screen","editor")
    assert(not chat and not blocked)
    guiGetInputEnabled=function() return true end
    home()
    assert(not returns)
    guiGetInputEnabled=no
    home()
    assert(returns==1 and not confirmed)

    testing=true
    emit("dyom:started",localPlayer,{{}})
    home()
    draw()
    local warning=lang=="pl" and "Zakończyć misję dla wszystkich?" or "End the mission for everyone?"
    assert(text[warning] and not sent["dyom:stop"])
    tick(8000)
    assert(not text[warning])
    home()
    assert(not sent["dyom:stop"])
    home()
    assert(sent["dyom:stop"] and returns==1)
    sent["dyom:stop"]=nil
    home()
    home()
    assert(not sent["dyom:stop"])
    testing=false
    emit("dyom:ended")
    assert(returns==2 and confirmed)

    testing=true
    emit("dyom:started",{}, {})
    home()
    draw()
    assert(text[lang=="pl" and "Opuścić misję?" or "Leave the mission?"])
    testing=false
    emit("dyom:ended")
    assert(returns==2 and not sent["dyom:stop"])
end
exercise(800,600,"pl")
exercise(1920,1080,"en")
exercise(2048,864,"en")
exercise(2560,1080,"en")
exercise(3840,2160,"pl")
print("Login, 14 camera paths, settings, logo, panels, compact Back, version, co-op lobby, replay browser, playback, F1 and logout passed.")
