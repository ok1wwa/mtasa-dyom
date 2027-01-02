-- Drive the actual menu callbacks, including focus, masked fields and camera cleanup.
local function exercise(width,height,lang)
    local screenScale=math.min(width/800,height/740,1.9)
    local menuScale=math.min(width/1090,height/820,2.8)   -- the modern look
    root,resourceRoot,localPlayer={},{},{}
    DyomHome=nil
    local text,edits,events,files,sent={},{},{},{},{}
    local now,weather,hour,minute,duration=0,3,14,25,1000
    local camera,chat,mode,cursor=nil,true,"no_binds_when_editing",false
    local function noop() end
    utf8={lower=string.lower,upper=string.upper,len=string.len,sub=string.sub}
    local mouseX,mouseY,search

    addCommandHandler,cancelEvent=noop,noop
    local function no() return false end
    local home,testing,returns,confirmed
    bindKey=noop
    guiGetInputEnabled=no
    addEvent,guiEditSetMaxLength,guiFocus,setPlayerHudComponentVisible=noop,noop,noop,noop
    isPlayerHudComponentVisible,isMTAWindowActive,getCursorPosition=no,no,no
    function getCursorPosition() return mouseX,mouseY end
    getKeyState=no
    function addEventHandler(name,el,fn)
        local e=el==root or el==resourceRoot or el==localPlayer
        if not e then
            local prev=el[name]
            el[name]=prev and function(...) prev(...); fn(...) end or fn
            return
        end
        events[name]=events[name] or {}
        table.insert(events[name],fn)
    end
    local function emit(event,...)
        for _,fn in ipairs(events[event]) do fn(...) end
    end
    function guiGetScreenSize() return width,height end
    function getLocalization() return {code=lang} end
    local onlineBox,memo
    guiEditSetCaretIndex=noop
    function guiSetPosition(e,x,y) e.x,e.y=x,y end
    function guiSetSize(e,w,h) e.w,e.h=w,h end
    isTimer,killTimer=no,noop
    function guiCreateEdit(x,y,w,h,t)
        assert(x>=0 and y>=0 and x+w<=width and y+h<=height)
        if w==10 and h==10 then
            -- the online browser's search box, placed by the panel when drawn
            onlineBox={text=t,visible=true}
            return onlineBox
        end
        if math.abs(w-436*menuScale)<0.01 then
            search={text=t,visible=true}
            return search
        end
        if w==20 and h==20 then
            -- the review text, placed by the page when it is in view
            memo={text=t,visible=false}
            return memo
        end
        local fieldWidth=(#edits%3==1 and 312 or 400)*menuScale
        assert(math.abs(w-fieldWidth)<0.01 and math.abs(h-38*menuScale)<0.01)
        local e={text=t}
        edits[#edits+1]=e
        return e
    end
    local focused
    function guiSetAlpha(e,a) e.alpha=a end
    function guiEditGetCaretIndex(e) return #e.text end
    function guiFocus(e) focused=e; if e.onClientGUIFocus then e.onClientGUIFocus() end end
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
    local initialClouds=lang=="en"
    local clouds,fog,clip=initialClouds
    function getCloudsEnabled() return clouds end
    function setCloudsEnabled(value) clouds=value end
    function setFogDistance(value) fog=value end
    function setFarClipDistance(value) clip=value end
    function resetFogDistance() fog=nil end
    function resetFarClipDistance() clip=nil end
    local function normalVisibility()
        assert(clouds==initialClouds and not fog and not clip)
    end
    function getMinuteDuration() return duration end
    function setMinuteDuration(v) duration=v end
    function getTickCount() return now end
    function setCameraMatrix(x,y,z,tx,ty,tz)
        assert(type(x)=="number" and type(y)=="number" and type(z)=="number")
        camera={x,y,z,tx,ty,tz}
    end
    function isCursorShowing() return cursor end
    local clicks,hovers=0,0
    function playSound(path)
        if path=="client/hover.mp3" then hovers=hovers+1; return {} end
        assert(path=="client/click.mp3")
        clicks=clicks+1
        return {}
    end
    function setSoundVolume(sound,volume) assert(volume>0 and volume<=1) end
    stopSound=noop
    local logo,shadowTop,panel,shapes,feed
    local first   -- a name can stand in the list and again over the details
    function svgCreate(w,h,xml)
        assert(xml:match("<svg") and w>0 and h>0)
        return {xml=xml}
    end
    function dxCreateTexture(path)
        assert(path:match("^client/ui/.*%.png$"))
        return {path=path}
    end
    function dxCreateFont(path,size)
        assert(path=="client/ui/dyom-bold.ttf" or path=="client/ui/dyom-regular.ttf")
        return {size=size}
    end
    function dxGetTextWidth(value,scale,font)
        return #value*scale*(type(font)=="table" and font.size*0.58 or 7)
    end
    dxDrawLine=noop
    function dxGetMaterialSize(mat)
        assert(not mat.destroyed)
        return 1536,1024
    end
    function dxDrawImage(x,y,w,h,mat,_,_,_,color)
        assert(not mat.destroyed and x>=0 and y>=0 and x+w<=width+1 and y+h<=height+1)
        if mat.xml then
            -- button signs are drawn as icons
            local sign=mat.xml:find("M9 5l7 7-7 7",1,true) and ">" or mat.xml:find("M15 5l-7 7 7 7",1,true) and "<"
                or mat.xml:find("M6 6l12 12M18 6L6 18",1,true) and "×"
            if sign then text[sign]={x=x+w/2,y=y+h/2,width=w,height=h} end
            if mat.xml:find("#10131d") and not panel then
                assert(math.abs(2*x+w-width)<2)
                panel={top=y,bottom=y+h,width=w}
            end
            shapes[#shapes+1]={x=x+w/2,top=y,bottom=y+h,xml=mat.xml}
            return
        end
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
    function dxDrawText(value,x,y,x2,y2,color,size,_)
        assert(x>=0 and x2<=width+1 and y>=0 and y2<=height+1,value)
        text[value]={x=(x+x2)/2,y=(y+y2)/2,width=x2-x,height=y2-y,size=size,font=size==1 and type(_)=="table" and _}
        first[value]=first[value] or text[value]
    end
    function dxGetFontHeight(size,font) return type(font)=="table" and math.floor(font.size*1.75) or 16*(size or 1) end
    function dxDrawImageSection(x,y,w,h,_,top,_,part,mat)
        if mat==feed then return end
        assert(mat.xml and h>0 and top>=0 and part>0 and y>=0 and y+h<=height)
    end
    function dxDrawRectangle(x,y,w,h,color)
        assert(x>=0 and x+w<=width+1 and y>=0 and y+h<=height+1)
        -- the bottom strip stays clear, apart from the style switch in the bottom left corner
        assert(not camera or y<height-54*screenScale-1 or x+w<=210*menuScale+1,"unexpected panorama footer")
        local classic=DyomEditorApi and DyomEditorApi.style and DyomEditorApi.style()=="classic"
    end
    local function draw()
        text,first,logo,shadowTop,panel,shapes={},{},nil,nil,nil,{}
        emit("onClientPreRender",16)
        emit("onClientRender")
        if DyomEditorApi and DyomEditorApi.style and DyomEditorApi.style()=="classic" then
            -- classic: the box at the left, no logo image (tests/classic_home.lua checks this look)
            assert(not logo and #shapes==0)
        elseif logo then
            assert(panel and math.abs(panel.top-logo.bottom-9*menuScale)<1)
            local corner={["Classic style"]=true,["Styl klasyczny"]=true,["Modern style"]=true,["Styl nowoczesny"]=true}
            for value,pos in pairs(text) do
                assert(corner[value] or pos.y>=panel.top and pos.y<=panel.bottom,value)
            end
            local switch=text[lang=="pl" and "Styl klasyczny" or "Classic style"]
            if switch then sawSwitch=true end
            assert(not switch or switch.x<width/4 and switch.y>height*0.85,"the style switch sits in the bottom left corner")
        end
    end
    local function click(en,pl)
        draw()
        local name=lang=="pl" and pl or en
        local pos=text[name] or text[name:upper()]
        -- the wide pages say where Back leads
        if not pos and en=="Back" then
            for value,at in pairs(text) do if value:match("^←") then pos=at end end
        end
        assert(pos,en)
        local before=clicks
        emit("onClientClick","left","down",pos.x,pos.y)
        assert(clicks==before+1,"expected one sound for "..en)
    end
    DyomEditorApi={promptOpen=no,listOpen=no,resetAccount=noop}
    dofile("client/view_settings.lua")
    local prefs={}
    function getCameraFieldOfView() return 70 end
    function setCameraFieldOfView() end
    DyomView.enableHud=function(v) return v end
    DyomView.start(function() end,function(k,v) prefs[k]=v; return true end,error)
    DyomEditorApi.view=DyomView
    local style,percent="modern",100
    function DyomEditorApi.style() return style end
    function DyomEditorApi.setStyle(v) style=v; return true,true end
    function DyomEditorApi.textScale(v) percent=v or percent; return percent,true end
    local shortcuts={menuKey="u",homeKey="f1",toolsKey="f2",testKey="f3",exitKey="f4",passKey="f6"}
    function DyomEditorApi.shortcut(id) return shortcuts[id] end
    function DyomEditorApi.setShortcut(id,v)
        for other,k in pairs(shortcuts) do if other~=id and k==v then return false end end
        shortcuts[id]=v
        return true,true
    end
    DyomEditorApi.testing=function() return testing end
    DyomEditorApi.returnHome=function(ok)
        returns,confirmed=(returns or 0)+1,ok
    end
    dofile("gamemode/config.lua")
    dofile("client/editor_audio.lua")
    DyomSounds.start(function(k) return prefs[k] end,function(k,v) prefs[k]=v; return true end)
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
    dofile("client/legacy_random.lua")
    local other={name="#ff0000Alice"}
    localPlayer.name="Karo"
    function getPlayerName(p) return p.name end
    function getElementsByType(t) assert(t=="player"); return {localPlayer,other} end
    dofile("modules/options.lua")
    dofile("gamemode/theme.lua")
    dofile("gamemode/coop.lua")
    dofile("modules/dyom_site.lua")
    dofile("gamemode/library.lua")
    local outfit,stage
    function getClothesByTypeIndex(slot,id) if id==0 then return "tee","tshirt" end end
    function getClothesTypeName(slot) return "Slot "..slot end
    function dxCreateScreenSource(w,h) assert(w<=1280); feed={}; return feed end
    function dxUpdateScreenSource() return true end
    isElementStreamedIn=function() return true end
    DyomAssetPreview={
        prepareStage=function(s,_,yaw) stage={yaw=yaw}; s.stage=stage end,
        model=function(s,kind,model) assert(kind=="ped" and model==0); s.element={} end,
        drawStage=noop,releaseStage=function() stage=nil end
    }
    DyomPlayerPreview={style=function(_,clothes) outfit=clothes end}
    dofile("gamemode/wardrobe.lua")
    dofile("gamemode/client.lua")
    home=DyomHome.returnToMenu
    emit("onClientResourceStart")
    assert(sent["dyom:ready"])
    emit("dyom:screen","login",nil,"Local",22003,nil,true)
    home()
    assert(not returns and not sent["dyom:stop"])
    assert(cursor and not chat and mode=="no_binds" and edits[2].masked and not edits[3].visible)
    -- Tab: after the key event MTA's GUI moves the focus too (CGUITabList::SelectNext), then comes the next frame
    local function tab(back)
        getKeyState=function(key) return back and key=="lshift" or false end
        emit("onClientKey","tab",true)
        for i=1,3 do
            if focused==edits[i] then
                local follower=edits[i%3+1]
                if follower.visible~=false then guiFocus(follower) end
                break
            end
        end
        draw()
        getKeyState=no
        for i=1,3 do if focused==edits[i] then return i end end
    end
    assert(tab()==2 and tab()==1 and tab()==2)
    local function distance(a,b)
        return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2)
    end
    local function tick(ms) now=now+ms; draw() end
    local function seekSkyline()
        for i=1,28 do -- may start partway through a rotation
            if fog then return end
            tick(DyomConfig.panoramaSeconds*1000)
        end
        assert(fog,"no skyline in rotation")
    end
    local seen={}
    for i=1,14 do
        draw()
        local location=table.concat(camera,",",4,6)
        assert(location~="-2680,1630,70","Gant Bridge should be excluded")
        if location=="-1960,570,80" or location=="-1780,880,87" or location=="1530,-1340,83" then
            assert(not clouds and fog and clip>fog and (weather==0 or weather==1))
            assert(fog>distance(camera,{camera[4],camera[5],camera[6]}))
        else
            normalVisibility()
        end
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
        assert(logo.bottom<text[first].y and text[last].y<panel.bottom)
        assert(math.abs(logo.height-130*menuScale)<0.01)
        local version=text[lang=="pl" and "Wersja 9.8.7.6" or "Version 9.8.7.6"]
        assert(version.y>text[last].y)
        assert(text[lang=="pl" and "Pomoc (F9)" or "Help (F9)"].x>width/2)
    end
    assert(math.abs(logo.height-130*menuScale)<0.01)
    assert(math.abs(logo.top+logo.bottom+(390+15)*menuScale-height)<0.01)
    assert(not text.Pause and not text.Pauza)
    emit("onClientClick","left","down",width-80*screenScale,height-24*screenScale)
    assert(clicks==0)
    click("Classic style","Styl klasyczny")
    draw()
    assert(text.Local,"the classic login still identifies the server")
    click("Modern style","Styl nowoczesny")
    click("Remember username","Zapamiętaj nazwę konta")
    click("Create an account","Utwórz konto na tym serwerze")
    assert(edits[3].visible and edits[3].masked)
    click("Back","Wróć")
    assert(not edits[3].visible)
    click("Create an account","Utwórz konto na tym serwerze")
    guiFocus(edits[1])
    assert(tab()==2 and tab()==3 and tab()==1,"each Tab goes one box further")
    assert(tab(true)==3 and tab(true)==2 and tab(true)==1)
    edits[1].text,edits[2].text="Karo","dummy-test"
    edits[2].onClientGUIAccepted()
    assert(not sent["dyom:account"])
    draw()
    assert(not text["dummy-test"] and text["**********"])
    edits[3].text="dummy-test"
    click("Register and enter","Utwórz konto i wejdź")
    assert(sent["dyom:account"][1]=="register" and edits[2].text=="" and edits[3].text=="")
    seekSkyline() -- before starting the rejoin countdown
    emit("dyom:screen","menu","Karo","Local",22003,{host="Host",remaining=600000})
    assert(edits[2].destroyed and not chat and blocked and cursor and mode=="no_binds_when_editing")
    centered(lang=="pl" and "Wróć · Host · 10:00" or "Rejoin · Host · 10:00",lang=="pl" and "Wyloguj się" or "Log out")
    do  -- the help window lies over the menu: nothing under it lights up until it is closed
        local item=assert(text[lang=="pl" and "Ustawienia" or "Settings"])
        local before=hovers
        mouseX,mouseY=item.x/width,item.y/height
        DyomHelp={isOpen=function() return true end}
        draw(); draw(); assert(hovers==before)
        DyomHelp=nil
        draw(); draw(); assert(hovers==before+1)
        mouseX,mouseY=nil,nil
    end
    click("Settings","Ustawienia")
    draw()
    assert(DyomHome.inMenu() and DyomHome.settingsOpen() and camera and cursor and not chat)
    local function entry(en,pl)
        local name=lang=="pl" and pl or en
        return assert(text[name] or text[name:upper()],en)
    end
    local function choose(name)
        draw()
        emit("onClientClick","left","down",first[name].x,first[name].y)
    end
    local size,styleRow,key=entry("Text size","Rozmiar tekstu"),entry("Menu style","Styl menu"),entry("Editor menu","Menu edytora")
    local lens=entry("Field of view (FOV)","Pole widzenia (FOV)")
    emit("onClientClick","left","down",width/2+152*menuScale,lens.y)
    draw()
    assert(text["95°"] and prefs.fov=="95")
    emit("onClientClick","left","down",width/2+152*menuScale,entry("Compact HUD","Kompaktowy HUD").y)
    draw()
    assert(prefs.compactHud=="true")
    emit("dyom:cj",{clothes="",fat=0,muscle=0})
    click("CJ appearance","Wygląd CJ-a")
    emit("onClientHUDRender")
    draw()
    assert(outfit=="" and DyomWardrobe.active())
    assert(DyomHome.offerCoop(4,"Alice","Night",60000))
    DyomHome.closeOffer(4)
    assert(DyomWardrobe.active())
    DyomWardrobe.choose("item+")
    DyomWardrobe.choose("fat+")
    DyomWardrobe.choose("rotate+")
    click("Apply","Zastosuj")
    assert(outfit=="0,tee,tshirt" and sent["dyom:cj"][1]==outfit and sent["dyom:cj"][2]==50 and stage.yaw==210)
    DyomWardrobe.choose("fat+")
    emit("dyom:cj",{clothes=outfit,fat=50,muscle=0},true)
    draw()
    assert(not text.Saved and not text.Zapisano,"late confirmation does not apply to a new outfit")
    click("Back","Wróć")
    assert(not DyomWardrobe.active() and feed.destroyed and not stage and DyomHome.settingsOpen())
    click("Sounds","Dźwięki")
    draw()
    assert(DyomHome.settingsOpen() and DyomHome.inMenu())
    local function toggleSound(en,pl,id,enabled)
        local before=clicks
        local x=width/2+198*menuScale
        emit("onClientClick","left","down",x,entry(en,pl).y)
        draw()
        assert(prefs["sound_"..id]==tostring(enabled) and DyomSounds.enabled(id)==enabled)
        assert(clicks==before+(DyomSounds.enabled("click") and 1 or 0))
    end
    local function slideSound(en,pl,id,value)
        local y=entry(en,pl).y
        local x=width/2-48*menuScale
        local function track(fraction) return x+136*menuScale*fraction end
        local enabled=DyomSounds.enabled(id)
        local before=prefs["volume_"..id]
        getKeyState=function(key) return key=="mouse1" end
        emit("onClientClick","left","down",track(0.5),y)
        mouseX,mouseY=track(0.25)/width,y/height
        draw()
        assert(text["25%"].y==y and prefs["volume_"..id]==before)
        emit("onClientClick","left","up",track(value/100),y)
        mouseX,mouseY,getKeyState=nil,nil,no
        draw()
        value=math.max(0,math.min(100,value))
        assert(text[value.."%"].y==y and prefs["volume_"..id]==tostring(value))
        assert(DyomSounds.enabled(id)==enabled and DyomSounds.volume(id)==value)
    end
    assert(text["50%"] and DyomSounds.volume("click")==50)
    slideSound("Hover","Najechanie kursorem","hover",12)
    slideSound("Checkpoint","Punkt wznowienia","checkpoint",110)
    slideSound("Open editor","Otwarcie edytora","openEditor",-10)
    slideSound("Mission saved","Zapis misji","missionSaved",37)
    slideSound("Mission passed","Ukończenie misji","missionPassed",80)
    toggleSound("Click","Kliknięcie","click",false)
    slideSound("Click","Kliknięcie","click",66)
    assert(entry("Off","Wył.").y==entry("Click","Kliknięcie").y)
    toggleSound("Hover","Najechanie kursorem","hover",false)
    toggleSound("Checkpoint","Punkt wznowienia","checkpoint",false)
    toggleSound("Open editor","Otwarcie edytora","openEditor",false)
    toggleSound("Mission saved","Zapis misji","missionSaved",false)
    toggleSound("Mission passed","Ukończenie misji","missionPassed",false)
    toggleSound("Click","Kliknięcie","click",true)
    assert(entry("On","Wł.").y==entry("Click","Kliknięcie").y)
    emit("onClientKey","escape",true)
    click("Sounds","Dźwięki")
    draw()
    assert(entry("On","Wł.").y==entry("Click","Kliknięcie").y)
    assert(text["66%"] and text["12%"] and text["100%"] and text["0%"] and text["37%"] and text["80%"])
    toggleSound("Hover","Najechanie kursorem","hover",true)
    click("Back","Wróć")
    assert(DyomHome.settingsOpen())
    assert(size.x==styleRow.x and key.x==size.x and math.abs(key.y-2*styleRow.y+size.y)<0.01)
    click("+","+")
    draw()
    assert(percent==105 and text["105%"] and entry("Reach the checkpoint.","Dotrzyj do punktu.").font.size==math.max(9,math.floor(1.05*1.5*12.3*menuScale+0.5)))
    click("-","-")
    click("Modern","Nowoczesny")
    assert(style=="classic" and percent==100)
    click("Classic","Klasyczny")
    assert(style=="modern")
    -- the corner button switches the same setting, both ways
    click("Classic style","Styl klasyczny")
    assert(style=="classic")
    click("Modern style","Styl nowoczesny")
    assert(style=="modern")
    click("F2","F2")
    emit("onClientKey","F5",true)
    assert(shortcuts.toolsKey=="f5" and shortcuts.menuKey=="u")
    click("U","U")
    emit("onClientKey","F1",true)
    home()
    assert(shortcuts.menuKey=="u" and DyomHome.settingsOpen())
    emit("onClientKey","k",true)
    assert(shortcuts.menuKey=="k")
    click("F1","F1")
    emit("onClientKey","F2",true)
    home()
    assert(DyomHome.settingsOpen() and shortcuts.homeKey=="f2")
    emit("onClientKey","F2",false)
    click("F3","F3")
    emit("onClientKey","F1",true)
    click("F4","F4")
    emit("onClientKey","F3",true)
    assert(shortcuts.testKey=="f1" and shortcuts.exitKey=="f3")
    click("K","K")
    emit("onClientKey","escape",true)
    assert(DyomHome.settingsOpen() and shortcuts.menuKey=="k")
    click("Back","Wróć")
    assert(not DyomHome.settingsOpen() and not sent["dyom:editor"])
    click("Settings","Ustawienia")
    home()
    assert(not DyomHome.settingsOpen() and not returns)
    click("Play missions","Graj w misje")
    click("Co-op lobby","Lobby kooperacji")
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
    click("Configure","Ustawienia")
    click("Mission default","Domyślny z misji")
    click("Random skin","Losowy skin")
    draw()
    entry("Random skin","Losowy skin")
    click("Random skins for guests","Losowe skiny dla gości")
    draw()
    local disabled=entry("Random skin","Losowy skin")
    emit("onClientClick","left","down",disabled.x,disabled.y)
    draw()
    entry("Restore defaults","Przywróć domyślne")
    click("Random skins for guests","Losowe skiny dla gości")
    click("Random skin","Losowy skin")
    emit("onClientKey","escape",true)
    assert(DyomCoop.skinsOpen())
    emit("onClientKey","escape",true)
    assert(not DyomCoop.skinsOpen() and DyomHome.coopOpen())
    click("Configure","Ustawienia")
    click("Random skins for guests","Losowe skiny dla gości")
    click("Back","Wróć")
    click("Invite","Zaproś")
    local args=sent["dyom:invite"]
    assert(args[1]=="m7" and args[2]==other and args[3] and args[4][4]=="random")
    emit("dyom:coopError","busy")
    draw()
    entry("Players must be available and on foot.","Gracze muszą być dostępni i poza pojazdem.")
    local info={host=localPlayer,key="m7",name="Mission 7",randomSkins=true}
    emit("dyom:lobby",{{player=other,joined=false}},info)
    click("Start co-op","Rozpocznij")
    assert(not sent["dyom:startCoop"])
    click("Configure","Ustawienia")
    click("Random skins for guests","Losowe skiny dla gości")
    click("Back","Wróć")
    assert(sent["dyom:randomGuestSkins"][1]==false)
    info.randomSkins=false
    emit("dyom:lobby",{{player=other,joined=true,number=2}},info)
    draw()
    assert(text["2 / 4"])
    click("Start co-op","Rozpocznij")
    assert(sent["dyom:startCoop"] and not sent["dyom:editor"])
    click("Back","Wróć")
    assert(not DyomHome.coopOpen() and not sent["dyom:leaveLobby"])
    click("Play missions","Graj w misje")
    click("Co-op lobby","Lobby kooperacji")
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
    info.host,info.key,info.snowMode=other,"legacy-random:online",true
    emit("dyom:lobby",{{player=localPlayer,joined=true,number=2}},info)
    draw()
    assert(DyomHome.coopOpen() and not text.Invite and not text["Zaproś"])
    entry("Waiting for the host","Oczekiwanie na gospodarza")
    click("Configure","Ustawienia")
    draw()
    local mine=entry("Player 2 · Karo","Gracz 2 · Karo")
    emit("onClientClick","left","down",mine.x+220*menuScale,mine.y)
    click("Random skin","Losowy skin")
    assert(sent["dyom:lobbySkin"][1]=="random")
    info.assignments={[2]=105}
    emit("dyom:lobby",{{player=localPlayer,joined=true,number=2,skin="random"}},info)
    draw()
    entry("Assigned by host","Przypisano przez gospodarza")
    click("Back","Wróć")
    draw()
    entry("Assigned by host","Przypisano przez gospodarza")
    info.assignments=nil
    local snow=entry("Snow Mode","Tryb śniegu")
    emit("onClientClick","left","down",snow.x,snow.y)
    assert(not sent["dyom:snowMode"] and DyomCoop.snowMode())
    emit("dyom:legacyRandomStatus",other,"loading")
    draw()
    entry("Loading random mission...","Ładowanie losowej misji...")
    assert(not DyomRandom.loading)
    click("Leave lobby","Opuść lobby")
    click("Confirm","Potwierdź")
    emit("dyom:lobby",{},false)
    click("Back","Wróć")
    assert(not sent["dyom:editor"] and not chat and cursor)
    click("Replays","Powtórki")
    draw()
    assert(DyomHome.submenuOpen() and R.browser and not sent["dyom:editor"])
    entry("No replays yet","Brak powtórek")
    assert(not R.enabled)
    click("Off","Wył.")
    assert(R.enabled)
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
    normalVisibility()
    assert(alpha==0 and R.playing and R.clip.slot==5 and not logo and not panel and camera==savedCamera)
    emit("onClientKey","backspace",true)
    draw()
    assert(fog and clip and not clouds)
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
    normalVisibility()
    assert(not cursor and chat and not blocked and not camera and weather==3 and hour==14 and minute==25 and duration==1000)
    emit("dyom:screen","menu","Karo","Local",22003)
    centered(lang=="pl" and "Graj w misje" or "Play missions",lang=="pl" and "Wyloguj się" or "Log out")
    assert(not chat and blocked)
    assert(not text["My missions"] and not text["Moje misje"])
    local initial=camera
    assert(math.abs(panel.width-472*menuScale)<1)
    click("Classic style","Styl klasyczny")
    draw()
    entry("Mission editor","Edytor misji")
    entry("Play missions","Graj w misje")
    entry("DYOM Legacy","DYOM Legacy")
    entry("Replays","Powtórki")
    entry("Settings","Ustawienia")
    entry("Log out","Wyloguj się")
    click("Co-op","Kooperacja")
    assert(DyomHome.coopOpen())
    click("Back","Wróć")
    click("Modern style","Styl nowoczesny")
    draw()
    assert(entry("Mission editor","Edytor misji").y<entry("Play missions","Graj w misje").y)
    assert(not text["Co-op"] and not text["Kooperacja"])
    for _,pair in ipairs({{"Play missions","Graj w misje"},{"Mission editor","Edytor misji"},
        {"DYOM Legacy","DYOM Legacy"},{"Replays","Powtórki"},{"Settings","Ustawienia"},{"Log out","Wyloguj się"}}) do
        local pos=entry(unpack(pair))
        local before=hovers
        mouseX,mouseY=pos.x/width,pos.y/height
        draw(); draw(); draw()
        assert(hovers==before+1)
        local found=false
        for _,shape in ipairs(shapes) do
            if shape.top<=pos.y and pos.y<=shape.bottom and (shape.xml:find("#2a334a") or shape.xml:find("#5a82ff") or shape.xml:find("#6b2638")) then found=true end
        end
        assert(found,pair[1])
    end
    mouseX,mouseY=nil,nil
    local opened
    function DyomEditorApi.openPage(id) opened=id end
    click("Mission editor","Edytor misji")
    assert(opened=="mission")
    click("Play missions","Graj w misje")
    assert(search and sent["dyom:requestList"][1]=="home")
    missions[2].author="Karo"
    missions[2].canDelete=true
    missions[3].name=string.rep("Long mission name",6)
    emit("dyom:homeList",missions)
    draw()
    local shortened=false
    for name in pairs(text) do
        if name:match("^Long mission.*%.%.%.$") then shortened=true end
    end
    assert(shortened)
    local function checkLibraryActions(selected)
        local new,refresh=entry("New","Nowa"),entry("Refresh","Odśwież")
        assert(new.x<refresh.x and new.y==refresh.y)
        local edit=text[lang=="pl" and "Edytuj" or "Edit"]
        assert((edit~=nil)==(selected==true),"Edit belongs to a chosen mission")
        assert(not edit or edit.x<new.x and edit.y==new.y)
        entry("Co-op lobby","Lobby kooperacji")
        assert(not text.Delete and not text["Usuń"])
    end
    checkLibraryActions()
    local locked=text["Mission 1"]
    emit("onClientClick","right","down",locked.x,locked.y)
    draw()
    checkLibraryActions()
    do  -- nine missions on a page; the number of a mission does not depend on the sorting
        local many={}
        for i=1,12 do many[i]={name="Row "..i,key=("k%02d"):format(i),author="Author",count=4,created=i} end
        emit("dyom:homeList",many)
        draw()
        assert(text["Row 12"] and text["Row 4"] and not text["Row 3"] and text["#12"].y==text["Row 12"].y)
        click(">",">")
        draw()
        assert(text["Row 3"] and not text["Row 12"] and text["#3"])
        mouseX,mouseY=0.3,0.5
        draw()
        emit("onClientKey","mouse_wheel_up",true)
        mouseX,mouseY=nil,nil
        draw()
        assert(text["Row 12"],"the wheel turns the pages of the table")
        emit("dyom:homeList",missions)
    end
    click("Mission 7","Mission 7")
    draw()
    checkLibraryActions(true)
    click("Play solo","Graj solo")
    assert(sent["dyom:playSaved"][1]=="m7")
    search.text="mission 2"
    search.onClientGUIChanged()
    draw()
    assert(text["Mission 2"] and not text["Mission 7"])
    local filtered=text["Mission 2"]
    emit("onClientClick","right","down",filtered.x,filtered.y)
    assert(not sent["dyom:delete"])
    click("Delete","Usuń")
    draw()
    assert(not text.Confirm and not text["Potwierdź"] and not text.Delete and not text["Usuń"])
    assert(sent["dyom:delete"][1]=="m2" and sent["dyom:delete"][2]=="home")
    sent["dyom:delete"]=nil
    assert(DyomHome.offerCoop(17,"Alice","Mission 7",60000) and not search.visible)
    DyomHome.closeOffer(17)
    assert(search.visible)
    click("Back","Wróć")
    assert(search.destroyed)
    click("Play missions","Graj w misje")
    click("My missions","Moje misje")
    draw()
    assert(text["Mission 2"] and not text["Mission 1"])
    click("My missions","Moje misje")
    draw()
    assert(text["Mission 2"] and text["Mission 1"])
    click("My missions","Moje misje")
    draw()
    assert(text["Mission 2"] and not text["Mission 1"])
    checkLibraryActions()
    local own=text["Mission 2"]
    click("Mission 2","Mission 2")
    local edited
    function DyomEditorApi.loadMission(key) edited=key; return true end
    click("Edit","Edytuj")
    assert(edited=="m2")
    draw()
    assert(not text.Delete and not text["Usuń"])
    emit("onClientClick","right","down",own.x,own.y)
    draw()
    entry("Delete","Usuń")
    emit("dyom:homeList",missions)
    draw()
    assert(not text.Delete and not text["Usuń"] and not sent["dyom:delete"])
    emit("onClientClick","right","down",own.x,own.y)
    assert(not sent["dyom:delete"])
    click("Delete","Usuń")
    draw()
    assert(not text.Confirm and not text["Potwierdź"] and not text.Delete and not text["Usuń"])
    assert(sent["dyom:delete"][1]=="m2" and sent["dyom:delete"][2]=="home")
    home()
    emit("dyom:homeList",{})
    assert(not DyomHome.submenuOpen() and search.destroyed)
    do
        click("Play missions","Graj w misje")
        local rows={{key="d",author="Karo",name="Draft",created=4,published=false},
            {key="r",author="Ada",name="Rain",created=2,rating=4,votes=2,published=true,tags={"horror"}}}
        click("Tag: All","Tag: Wszystkie")
        emit("dyom:homeList",rows)
        draw()
        assert(text.Horror and text.Apocalyptic and text.Draft,"the list of genres opens over the page")
        click("Horror","Horror")
        draw()
        assert(text["Tag: Horror"] and text.Rain and not text.Draft)
        click("Tag: Horror","Tag: Horror")
        click("All","Wszystkie")
        click("Tag: All","Tag: Wszystkie")
        draw()
        emit("onClientClick","left","down",3,3)
        draw()
        assert(not text.Apocalyptic and text.Draft and not sent["dyom:publish"],"a click elsewhere only closes the list")
        assert(DyomHome.offerCoop(18,"Alice","Night",60000))
        emit("dyom:homeList",rows)
        assert(not search.visible,"loading the list must not reveal the search field behind an invite")
        DyomHome.closeOffer(18)
        draw()
        assert(text.Draft.y<text.Rain.y)
        click("Sort: Newest","Kolejność: Najnowsze")
        click("Highest rated","Najlepsze")
        draw()
        assert(text.Rain.y<text.Draft.y)
        click("Draft","Draft")
        click("Publish","Opublikuj")
        draw()
        entry("Completed once by the author","Ukończona raz przez autora"); entry("Choose at least one","Wybierz co najmniej jeden")
        for _,name in ipairs({"Action","Drama","Horror","Stealth"}) do click(name,name) end
        click("Publish","Opublikuj")
        draw()
        assert(not sent["dyom:publish"]); entry("Complete the checklist first.","Najpierw spełnij wszystkie warunki.")
        emit("dyom:missionDetails","d",{description="Docks",reviews={},page=1,pages=1})
        for _,row in ipairs(rows) do if row.key=="d" then row.completed=true end end
        click("Publish","Opublikuj")
        local publish=sent["dyom:publish"]
        assert(publish[1]=="d" and publish[2] and #publish[3]==3 and publish[3][3]=="horror")
        emit("dyom:libraryResult","d","published")
        search.text="HORROR"
        search.onClientGUIChanged()
        draw()
        assert(text.Rain and not text.Draft)
        local rain=text.Rain
        click("Rain","Rain")
        assert(sent["dyom:missionDetails"][1]=="r")
        draw()
        emit("onClientClick","left","down",rain.x,rain.y)
        draw()
        entry("Select a mission","Wybierz misję")
        click("Rain","Rain")
        draw()
        assert(not text["Post review"] and not text["Dodaj recenzję"],"no form before the details are here")
        emit("dyom:libraryResult","r","unavailable")
        draw()
        entry("Mission unavailable.","Misja niedostępna.")
        emit("dyom:homeList",rows)
        emit("dyom:missionDetails","r",{description="At night",reviews={{author="Bob",rating=5,text="Great"}},page=1,pages=1})
        draw()
        assert(text["At night"])
        local previous=search
        click("Play co-op","Graj w kooperacji")
        assert(previous.destroyed and DyomHome.coopOpen())
        emit("dyom:coopList",rows)
        draw()
        assert(text.Rain)
        click("Browse missions","Lista misji")
        draw()
        assert(search.text=="HORROR" and not text.Draft and text.Rain)
        entry("Sort: Highest rated","Kolejność: Najlepsze")
        emit("dyom:missionDetails","r",{description="At night",reviews={{author="Bob",rating=5,text="Great"}},page=1,pages=1})
        draw()
        assert(not text.Bob,"reviews start below the fold")
        mouseX,mouseY=0.7,0.6
        draw()
        for i=1,30 do emit("onClientKey","mouse_wheel_down",true); draw() end
        assert(text.Great and text.Bob,"the wheel scrolls the sheet")
        for i=1,30 do
            if memo.visible then break end
            emit("onClientKey","mouse_wheel_up",true); draw()
        end
        assert(memo.visible,"the review field follows the page")
        mouseX,mouseY=nil,nil
        memo.text="A review being written"
        emit("dyom:homeList",rows)
        draw()
        assert(memo.text=="A review being written","refreshing the list keeps a review being written")
        emit("dyom:missionDetails","r",{description="At night",reviews={{author="Bob",rating=5,text="Great"}},page=1,pages=1})
        assert(DyomHome.offerCoop(19,"Alice","Night",60000))
        assert(not memo.visible)
        DyomHome.closeOffer(19)
        draw()
        assert(memo.visible and search.visible)
        click("Post review","Dodaj recenzję")
        assert(not sent["dyom:review"])
        DyomMenuLibrary.choose("rate4")
        click("Post review","Dodaj recenzję")
        assert(sent["dyom:review"][2]==4 and sent["dyom:review"][3]=="A review being written")
        sent["dyom:review"]=nil
        emit("dyom:libraryResult","r","reviewed")
        emit("dyom:missionHidden","r")
        draw()
        assert(not memo.visible and search.visible and not text.Rain)
        home()
        assert(memo.destroyed)
        DyomDesign={active=function() return true end}
        emit("dyom:reviewPrompt","r","Rain")
        assert(memo.destroyed,"a shared editor should not be obscured by a review")
        DyomDesign=nil
        emit("dyom:screen","menu","Karo","Local",22003)
        assert(not memo.destroyed,"deferred review should open on returning to the menu")
        draw()
        assert(not text["Post review"] and not text["Dodaj recenzję"])
        DyomMenuLibrary.choose("rate2")
        emit("dyom:missionDetails","r",{mine={rating=3,text="Existing"}})
        assert(memo.text=="Existing","keep the previous review when updating a score")
        draw()
        local stars={}
        for _,shape in ipairs(shapes) do if shape.xml:find('fill="#fff"',1,true) then stars[#stars+1]=shape end end
        assert(#stars==5)
        emit("onClientClick","left","down",stars[5].x,stars[5].top+2)
        memo.text="Good"
        click("Update review","Zmień recenzję")
        local sentReview=sent["dyom:review"]
        assert(sentReview[1]=="r" and sentReview[2]==5 and sentReview[3]=="Good")
        DyomMenuLibrary.choose("post")
        assert(sent["dyom:review"]==sentReview,"wait for the server before resubmitting")
        emit("dyom:libraryResult","r","reviewed")
        assert(memo.destroyed and not DyomHome.submenuOpen())
    end
    click("DYOM Legacy","DYOM Legacy")
    assert(sent["dyom:legacyRequest"])
    draw()
    do
        local play,refresh=entry("Play","Graj"),entry("Refresh","Odśwież")
        local invite,skins=entry("Invite","Zaproś"),entry("Player skins","Skiny graczy")
        local browse,random=entry("Browse online","Przeglądaj online"),entry("Random online","Losuj online")
        assert(play.y==refresh.y and invite.y==skins.y and browse.y==random.y)
        assert(play.y<invite.y and invite.y<browse.y and play.x<refresh.x)
        assert(play.x==invite.x and invite.x==browse.x and refresh.x==skins.x and skins.x==random.x)
    end
    click("Player skins","Skiny graczy")
    click("Mission default","Domyślny z misji")
    click("Random skin","Losowy skin")
    click("Restore defaults","Przywróć domyślne")
    draw()
    assert(not text["Random skin"] and not text["Losowy skin"])
    click("Back","Wróć")
    draw()
    entry("DYOM Legacy","DYOM Legacy")
    assert(not DyomCoop.snowMode())
    click("Snow Mode","Tryb śniegu")
    assert(sent["dyom:snowMode"][1]==true)
    emit("dyom:lobby",{},false,true)
    assert(DyomCoop.snowMode())
    emit("dyom:legacyList",{{key="legacy:1",name="Legacy 1",author="Bob",count=2}})
    click("Random online","Losuj online")
    assert(sent["dyom:legacyRandom"])
    sent["dyom:legacyRandom"]=nil
    draw()
    entry("Loading random mission...","Ładowanie losowej misji...")
    local loading=entry("Loading...","Ładowanie...")
    emit("onClientClick","left","down",loading.x,loading.y)
    assert(not sent["dyom:legacyRandom"])
    emit("dyom:legacyRandomStatus",localPlayer,"download",2,10)
    tick(500)
    entry("Downloading mission  ·  Attempt 2/10","Pobieranie misji  ·  Próba 2/10")
    click("Back","Wróć")
    click("DYOM Legacy","DYOM Legacy")
    emit("dyom:legacyList",{{key="legacy:1",name="Legacy 1",author="Bob",count=2}})
    draw()
    entry("Loading...","Ładowanie...")
    emit("dyom:legacyRandomStatus",localPlayer,"timeout")
    draw()
    entry("Download timed out. Try again.","Upłynął czas pobierania. Spróbuj ponownie.")
    click("Random online","Losuj online")
    assert(sent["dyom:legacyRandom"])
    emit("dyom:legacyRandomStatus",localPlayer,"failed")
    draw()
    entry("No playable mission found. Try again.","Nie znaleziono misji. Spróbuj ponownie.")
    click("Co-op partner: none","Partner do gry: brak")
    click("Alice","Alice")
    click("Invite","Zaproś")
    assert(sent["dyom:invite"][1]=="legacy-random:online" and sent["dyom:invite"][2]==other)
    emit("dyom:coopError","busy")
    draw()
    entry("Players must be available and on foot.","Gracze muszą być dostępni i poza pojazdem.")
    click("Legacy 1","Legacy 1")
    click("Invite","Zaproś")
    assert(sent["dyom:invite"][1]=="legacy:1")
    local legacyInfo={host=localPlayer,key="legacy:1",name="Legacy 1"}
    emit("dyom:lobby",{{player=other,joined=false}},legacyInfo)
    draw()
    assert(text["1 / 4"] and text.Alice)
    entry("Invited","Zaproszono")
    emit("dyom:lobby",{{player=other,joined=true,number=2}},legacyInfo)
    draw()
    assert(text["2 / 4"] and text.Alice and text.Karo)
    entry("Joined  ·  2","Dołączył  ·  2")
    local third={name="Nick"}
    assert(DyomCoop.inviteLegacy(nil,third)=="sent")
    assert(sent["dyom:invite"][1]=="legacy:1" and sent["dyom:invite"][2]==third)
    emit("dyom:lobby",{},false)
    draw()
    assert(not text.Alice and text["1 / 4"])
    click("Play","Graj")
    assert(sent["dyom:legacyPlay"][1]=="legacy:1")
    do  -- the AI tester reads and presses the same page
        function getResourceName(r) return r end
        function triggerEvent(name,_,...) emit(name,...) end
        dofile("client/tester_menu.lua")
        assert(not dyomTesterMenu("read"),"for the test resource only")
        sourceResource="dyom_tester"
        local value,reason=dyomTesterMenu("read")
        assert(not value and reason=="waiting")
        draw(); draw()
        local seen=dyomTesterMenu("read")
        local found
        for _,item in ipairs(seen.items) do if item.id=="random" then found=item end end
        assert(seen.page=="legacy" and found and found.text:lower()==(lang=="pl" and "losuj online" or "random online"))
        sent["dyom:legacyRandom"]=nil
        assert(dyomTesterMenu("click",lang=="pl" and "Losuj online" or "Random online") and sent["dyom:legacyRandom"])
        emit("dyom:legacyRandomStatus",localPlayer,"failed")
        draw(); draw()
        assert(dyomTesterMenu("click","Legacy 1").clicked:find("Legacy 1",1,true))
        assert(dyomTesterMenu("open","menu") and DyomHome.screen()=="menu")
        draw(); draw()
        local _,why=dyomTesterMenu("click","logout")
        assert(why:find("may not",1,true) and not sent["dyom:account"] or sent["dyom:account"][1]~="logout")
        assert(not dyomTesterMenu("open","editor") and not dyomTesterMenu("click","Nothing here"))
        assert(dyomTesterMenu("open","missions"))
        draw(); draw()
        assert(dyomTesterMenu("type",1,"rain").text=="rain" and search.text=="rain")
        assert(dyomTesterMenu("open","legacy") and DyomHome.screen()=="legacy")
        emit("dyom:legacyList",{{key="legacy:1",name="Legacy 1",author="Bob",count=2}})
        dyomTesterMenu("off")
        sourceResource=nil
    end
    -- the DYOM website browser: names only; choosing a name (again) downloads and plays it
    click("Browse online","Przeglądaj online")
    assert(sent["dyom:legacyOnlineList"][1]==1)
    draw()
    entry("Reading the DYOM website...","Wczytywanie strony DYOM...")
    emit("dyom:legacyOnlineRows",1,{{id=5,name="Web One"},{id=6,name="Web Two"}},40)
    draw()
    assert(text["Web One"] and text["Web Two"] and not text["Legacy 1"])
    entry("Page 1 / 40","Strona 1 / 40")
    click(">",">")
    assert(sent["dyom:legacyOnlineList"][1]==2,"past the last names: the next website page")
    emit("dyom:legacyOnlineRows",2,{{id=3,name="Web Three"}},40)
    draw()
    assert(text["Web Three"])
    click("<","<")
    assert(sent["dyom:legacyOnlineList"][1]==1)
    emit("dyom:legacyOnlineRows",1,{{id=5,name="Web One"},{id=6,name="Web Two"}},40)
    click("Web One","Web One")
    assert(not sent["dyom:legacyOnlinePlay"])
    click("Web One","Web One")
    assert(sent["dyom:legacyOnlinePlay"][1]==5,"chosen again: downloaded")
    sent["dyom:legacyOnlinePlay"]=nil
    click("Web Two","Web Two")
    click("Download & play","Pobierz i graj")
    assert(sent["dyom:legacyOnlinePlay"][1]==6)
    -- search by name: the box sits in the panel; Enter asks the server; results replace the page; empty: the page again
    draw()
    assert(onlineBox and onlineBox.x and onlineBox.x>0 and onlineBox.w>0,"the search box is placed in the panel")
    onlineBox.text="  grove "
    onlineBox.onClientGUIAccepted()
    assert(sent["dyom:legacyOnlineSearch"][1]=="grove")
    draw()
    entry("Searching...","Szukanie...")
    emit("dyom:legacyOnlineRows","s:grove",{{id=9,name="Grove Street"}})
    draw()
    assert(text["Grove Street"] and not text["Web One"])
    entry("Results  1","Wyniki  1")
    click("Grove Street","Grove Street")
    click("Grove Street","Grove Street")
    assert(sent["dyom:legacyOnlinePlay"][1]==9)
    onlineBox.text="zzz"
    onlineBox.onClientGUIAccepted()
    emit("dyom:legacyOnlineRows","s:zzz",{},nil,"local")
    draw()
    entry("No match in the pages read so far.","Brak wyników na wczytanych stronach.")
    onlineBox.text=""
    onlineBox.onClientGUIAccepted()
    draw()
    assert(text["Web One"] or text["Web Two"],"an empty box: the website page again")
    click("Back","Wróć")
    draw()
    assert(onlineBox.destroyed,"the box goes with the browser")
    assert(text["Legacy 1"] and not text["Web One"],"Back: the local missions again")
    draw()
    assert(not text.Delete and not text["Usuń"])
    emit("onClientClick","right","down",text["Legacy 1"].x,text["Legacy 1"].y)
    draw()
    entry("Admin access required.","Wymagane uprawnienia administratora.")
    assert(not text.Delete and not text["Usuń"])
    emit("dyom:legacyList",{{key="legacy:1",name="Legacy 1",filename="One.dat",digest="v1"}},true)
    draw()
    assert(not text.Delete and not text["Usuń"])
    local missionPos=text["Legacy 1"]
    local function context()
        draw()
        emit("onClientClick","right","down",missionPos.x,missionPos.y)
    end
    context()
    draw()
    entry("Delete","Usuń")
    emit("onClientClick","left","down",1,1)
    draw()
    assert(not text.Delete and not text["Usuń"] and not sent["dyom:legacyDelete"])
    context()
    emit("onClientKey","escape",true)
    assert(DyomHome.submenuOpen())
    context()
    assert(not sent["dyom:legacyDelete"])
    click("Delete","Usuń")
    draw()
    assert(not text.Confirm and not text["Potwierdź"] and not text.Delete and not text["Usuń"])
    assert(sent["dyom:legacyDelete"][1]=="One.dat" and sent["dyom:legacyDelete"][2]=="v1")
    emit("dyom:legacyList",{},true)
    emit("dyom:legacyDeleteResult","deleted")
    draw()
    entry("Mission removed from Legacy.","Usunięto misję z Legacy.")
    emit("onClientKey","escape",true)
    assert(not DyomHome.submenuOpen())

    tick(5000)
    assert(distance(initial,camera)>1)
    click("Log out","Wyloguj się")
    assert(sent["dyom:account"][1]=="logout")
    emit("dyom:screen","login",nil,"Local",22003,nil,false)
    draw()
    assert(not text["Create an account"] and not text["Utwórz konto na tym serwerze"])
    assert(text[lang=="pl" and "Rejestracja przez konsolę F8: register" or "Register via the F8 console: register"])
    assert(not chat and blocked)
    assert(edits[4].text=="Karo" and edits[5].text=="")
    seekSkyline()
    emit("onClientResourceStop")
    normalVisibility()
    assert(not cursor and chat and not blocked and mode=="no_binds_when_editing")
    -- An already logged-in player with chat hidden but input enabled.
    chat=false
    DyomEditorApi.refreshDimension=noop
    emit("dyom:screen","menu","Karo","Local",22003)
    assert(not chat and blocked)
    emit("dyom:screen","editor")
    assert(not chat and not blocked)
    local overlay
    function DyomEditorApi.reviewOverlay(open) overlay=open; if not open then showCursor(true) end end
    emit("dyom:reviewPrompt","r","Rain")
    assert(overlay and cursor and DyomHome.reviewing())
    DyomHome.showLibrary("missions")
    assert(DyomHome.reviewing())
    click("Skip","Pomiń")
    assert(not overlay and cursor and memo.destroyed and not DyomHome.inMenu())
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
    assert(text[lang=="pl" and "Naciśnij ponownie F2, aby wrócić do menu" or "Press F2 again to return to the menu"])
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
exercise(1934,813,"en")
exercise(1920,1080,"en")
exercise(2048,864,"en")
exercise(2560,1080,"en")
exercise(3840,2160,"pl")
assert(sawSwitch,"the style switch is drawn")
print("Menu layout, six menu buttons, login, cameras, libraries, settings, co-op, replays, F1 and logout passed.")
