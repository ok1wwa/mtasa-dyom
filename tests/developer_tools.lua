-- Real panel, camera hand-off and mode transitions with simulated MTA controls.
local function exercise(w,h,pl)
    root,resourceRoot,localPlayer={},{},{}
    local function noop() end
    local function no() return false end
    local function yes() return true end
    local events,buttons,files,keys={},{},{},{}
    local sent,edit,testing,visible,cursor,now=nil,nil,false,true,true,0
    local x,y,z,collisions=20,30,40,true
    local weather,clouds,clip,fog=4,true,nil,nil
    local function emit(name,...)
        for _,fn in ipairs(events[name] or {}) do fn(...) end
    end
    function addEventHandler(name,target,fn)
        if target~=root and target~=resourceRoot and target~=localPlayer then target[name]=fn; return end
        events[name]=events[name] or {}
        table.insert(events[name],fn)
    end
    function triggerServerEvent(event,_,dim,...)
        assert(event=="dyom:tool" and dim==101)
        sent={...}
    end
    function guiGetScreenSize() return w,h end
    function getElementDimension() return 101 end
    function getElementPosition() return x,y,z end
    function setElementPosition(_,a,b,c) x,y,z=a,b,c end
    local heading,block,anim
    function getElementRotation() return 0,0,heading or 45 end
    function setElementRotation(_,_,_,angle,_,fix) assert(fix); heading=angle end
    function getPedAnimation() return block,anim end
    function setPedAnimation(_,b,a) block,anim=b,a; return true end
    function getElementHealth() return 100 end
    function getElementModel() return 7 end
    function getElementInterior() return 0 end
    getCameraInterior=getElementInterior
    function getElementCollisionsEnabled() return collisions end
    function setElementCollisionsEnabled(_,b) collisions=b end
    function getWeather() return weather end
    function setWeather(v) weather=v end
    function getTime() return 10,20 end
    function getMinuteDuration() return 1000 end
    function getCloudsEnabled() return clouds end
    function setCloudsEnabled(b) clouds=b end
    function setFarClipDistance(v) clip=v end
    function getFarClipDistance() return clip or 700 end
    function setFogDistance(v) fog=v end
    function resetFogDistance() fog=nil end
    function resetFarClipDistance() clip=nil end
    function guiCreateEdit(l,t,_,_,text) edit={text=text,x=l,y=t}; return edit end
    function guiSetPosition(el,l,t) el.x,el.y=l,t end
    local cancelled,grounded,wet=false,true,false
    function cancelEvent() cancelled=true end
    function isPedOnGround() return grounded end
    function isElementInWater() return wet end
    local function protected(cause)
        cancelled=false
        emit("onClientPlayerDamage",nil,cause,3,200)
        return cancelled
    end
    function guiGetText(box) return box.text end
    function guiGetVisible() return visible end
    function isCursorShowing() return cursor end
    function showCursor(v) cursor=v end
    function getTickCount() return now end
    function getKeyState(k) return keys[k] end
    local lookX,lookY,lookZ=0,1,0
    local vx,vy,vz
    function getCameraMatrix() return 10,20,30,10+lookX,20+lookY,30+lookZ end
    function getPlayerMapBoundingBox() return 0,0,w,h end
    local floorZ,edgeX=80
    function processLineOfSight(px,py,fromZ,_,_,toZ)
        if floorZ and fromZ>=floorZ and toZ<=floorZ and (not edgeX or px>=edgeX) then
            return true,px,py,floorZ
        end
        return false
    end
    function getElementVelocity() return vx,vy,vz end
    function hash(_,key) return key end
    function fileExists(file) return files[file]~=nil end
    function xmlLoadFile(file) return files[file] end
    function xmlCreateFile(file) files[file]={}; return files[file] end
    function xmlNodeSetAttribute(f,k,v) f[k]=v; return true end
    function xmlNodeGetAttribute(f,k) return f[k] end
    function toJSON(v) return v end
    fromJSON=toJSON
    xmlSaveFile,xmlUnloadFile=yes,noop
    addEvent,guiFocus,guiEditSetMaxLength,destroyElement,toggleControl,dyomInterfaceClick=noop,noop,noop,noop,noop,noop
    isControlEnabled,isChatVisible,isPlayerHudComponentVisible=yes,yes,yes
    showChat,setPlayerHudComponentVisible,setTime,setMinuteDuration=noop,noop,noop,noop
    function setElementVelocity(_,a,b,c) vx,vy,vz=a,b,c end
    isPedDead,isPedInVehicle,isPedWearingJetpack,isMTAWindowActive,isChatBoxInputActive=no,no,no,no,no
    guiGetInputEnabled,dyomObjectEditorBusy,dyomCarrecBusy,isElementFrozen=no,no,no,no
    dxDrawRectangle,dyomHover,setCameraTarget,setCameraMatrix,setCameraInterior=noop,noop,noop,noop,noop
    local mapVisible=false
    function forcePlayerMap(show) mapVisible=show end
    function isPlayerMapVisible() return mapVisible end
    dxCreateFont,dxCreateTexture,isElement,getCursorPosition=no,no,no,no
    function tocolor(r) return r end
    function dxGetTextWidth(text,scale) return #text*7*scale end
    function dxDrawText(label,l,t,r,b)
        assert(l>=0 and t>=0 and r<=w+1 and b<=h+1,label)
        buttons[label]={(l+r)/2,(t+b)/2}
    end
    utf8={upper=string.upper,len=string.len,sub=string.sub}
    DyomHome={loggedIn=yes,inMenu=no}
    DyomReplay={}
    DyomLayout={blocked=no,setVisible=function(v) visible=v end}
    local m={peds={},objectives={{type="checkpoint",x=5,y=6,z=7,size=3}}}
    local done
    local freeFov,prefs,writes=nil,{},0
    function dyomStartFreeCam(_,_,cb,fov) done,freeFov=cb,fov; return true end
    dofile("client/view_settings.lua")
    function getCameraFieldOfView() return 70 end
    setCameraFieldOfView=noop
    DyomView.start(no,function(k,v) prefs[k]=v; writes=writes+1; return true end,error)
    function dyomFreeCamFinish(ok) local cb=done; done=nil; cb(ok and {1,2,3,4,5,6,fov=75}) end
    function dyomCameraBusy() return done~=nil end
    DyomEditorApi={view=DyomView,active=yes,testing=function() return testing end,placing=no,guides=yes,say=noop,
        mission=function() return m end}
    dofile("gamemode/theme.lua")
    DyomMenuUI.tr=function(en,polish) return pl and polish or en end
    dofile("gamemode/tools.lua")
    dofile("gamemode/tools_panel.lua")
    local T=DyomTools
    local function draw() buttons={}; emit("onClientRender") end
    local function click(en,polish)
        draw()
        local key=pl and polish or en
        local pos=assert(buttons[key] or buttons[key:upper()],key)
        emit("onClientClick","left","down",unpack(pos))
    end
    local function submit(s) edit.text=s; edit.onClientGUIAccepted() end
    T.toggle()
    assert(not T.isOpen())
    emit("dyom:screen","menu","Test","Home",22003)
    emit("dyom:screen","editor")
    emit("onClientKey","F11",true)
    assert(mapVisible and cursor and not visible)
    emit("onClientKey","escape",true)
    assert(not mapVisible and visible and cursor)
    T.toggle()
    assert(not visible and cursor)
    emit("onClientKey","F11",true)
    assert(mapVisible and cursor)
    emit("onClientKey","F11",true)
    assert(not mapVisible and visible and cursor)
    T.toggle()
    local invitee,invited={},nil
    DyomDesign={active=no,invite=function(p) invited=p end}
    DyomPicker={open=function(opts) opts.onPick(opts.items[1].value) end}
    function getElementsByType() return {localPlayer,invitee} end
    function getPlayerName() return "#112233Ala" end
    click("Design together","Wspólna edycja")
    assert(invited==invitee and not T.isOpen())
    DyomDesign=nil
    T.toggle()
    -- The title follows the cursor, stays on screen and does not activate a row.
    local function drag(from,toX,toY,cancel)
        keys.mouse1=true
        emit("onClientClick","left","down",unpack(from))
        emit("onClientCursorMove",toX/w,toY/h,toX,toY)
        draw()
        if cancel then emit("onClientKey","escape",true) end
        keys.mouse1=nil
        emit("onClientClick","left","up",toX,toY)
        draw()
    end
    draw()
    local flyLabel=pl and "Latanie [2]" or "Fly mode [2]"
    assert(buttons[flyLabel])
    local title="Developer Tools"
    local initial=assert(buttons[title])
    local scale=DyomMenuUI.scale
    assert(math.abs(initial[1]-229*scale)<0.01)
    drag(initial,w,h,true)
    assert(not T.positions.panel and buttons[title][1]==initial[1])
    drag(initial,w,h)
    assert(math.abs(buttons[title][1]-(w-167*scale))<0.01 and T.positions.panel)
    click("Mission debug","Diagnostyka misji")
    click("Debug HUD","Panel diagnostyczny")
    draw()
    local hud=T.debugBox()
    assert(hud.x==16 and T.state.info)
    drag({hud.x+50,hud.y+20},w,0)
    hud=T.debugBox()
    assert(hud.x+hud.w==w and hud.y==0 and T.positions.hud)
    local coords=assert(buttons["XYZ   20.00   30.00   40.00    /    45.0°    /    INT 0"])
    assert(math.abs(coords[1]-(w-hud.w/2))<0.01 and math.abs(coords[2]-16.5)<0.01)
    T.toggle()
    drag({hud.x+50,20},40,40)
    assert(T.debugBox().x==hud.x)
    T.toggle()
    draw()
    assert(math.abs(buttons[title][1]-(w-167*scale))<0.01)
    click("World","Świat")
    click("Weather","Pogoda")
    draw()
    T.toggleFly()
    assert(not T.state.fly and T.isOpen())
    draw()
    local apply=pl and "Zastosuj" or "Apply"
    local formTitle=assert(buttons[pl and "Pogoda 0–19" or "Weather 0–19"])
    local from=assert(buttons[apply])
    drag(formTitle,w/2,h/2)
    assert(math.abs(buttons[apply][1]-from[1]-(w/2-formTitle[1]))<0.01 and math.abs(buttons[apply][2]-from[2]-(h/2-formTitle[2]))<0.01,
        "the whole form follows its title")
    submit("20"); assert(weather==4)
    submit("1"); assert(weather==1)
    click("Clouds","Chmury")
    click("Clear fog","Bez mgły")
    click("Back","Wróć")
    click("God mode","Nieśmiertelność")
    click("Movement","Poruszanie")
    click("Saved locations","Zapisane miejsca")
    click("Save location","Zapisz miejsce")
    submit("Roof")
    click("Roof")
    assert(sent[1]=="teleport" and sent[2]==20 and sent[5]==0)
    T.toggle()
    click("Movement","Poruszanie")
    click("Map teleport","Teleport z mapy")
    emit("onClientClick","left","down",w*0.75,h*0.25)
    now=350; draw()
    assert(sent[1]=="teleport" and sent[2]==1500 and sent[3]==1500 and sent[4]==81.2)
    -- F11 must open a clickable map without first opening F2.
    assert(not visible and not cursor and not T.isOpen())
    isChatBoxInputActive=yes
    cancelled=false
    emit("onClientKey","F11",true)
    assert(not cancelled and not mapVisible and not cursor)
    isChatBoxInputActive=no
    for _,key in ipairs({"F11","f11","escape"}) do
        cancelled=false
        emit("onClientKey","F11",true)
        emit("onClientKey","F11",false)
        assert(cancelled and mapVisible and cursor and T.isOpen())
        emit("onClientKey",key,true)
        assert(not mapVisible and not cursor and not T.isOpen())
    end
    emit("onClientKey","F11",true)
    emit("onClientClick","left","down",w*0.25,h*0.75)
    now=now+350; draw()
    assert(sent[1]=="teleport" and sent[2]==-1500 and sent[3]==-1500 and sent[4]==81.2)
    assert(not mapVisible and not cursor and not T.isOpen())
    T.toggle()
    click("Movement","Poruszanie")
    draw()
    assert(buttons[flyLabel] and buttons["18 m/s"])
    local function adjacent(a,b)
        assert(math.abs(buttons[b][2]-buttons[a][2]-41*scale)<0.01,a.." / "..b)
    end
    adjacent(flyLabel,"No clip")
    assert(not buttons["Face flight direction"] and not buttons["Obrót w kierunku lotu"])
    assert(not buttons["Skydive animation"] and not buttons["Animacja lotu"])
    local center=buttons[pl and "Poruszanie" or "Movement"][1]-17*scale
    local trackY=buttons["18 m/s"][2]+27.5*scale
    local start={center,trackY}
    drag(start,w,trackY)
    assert(T.speed==100 and buttons["100 m/s"])
    drag(start,0,trackY,true)
    assert(T.speed==100 and buttons["100 m/s"])
    drag(start,0,trackY)
    assert(T.speed==1 and buttons["1 m/s"])
    drag(start,center+(31/(T.maxSpeed-1)-0.5)*308*scale,trackY)
    assert(T.speed==32 and buttons["32 m/s"] and not T.positions.speed)
    T.toggleFly()
    assert(T.state.fly=="fly" and not cursor and not T.isOpen())
    T.toggleFly()
    assert(not T.state.fly and T.state.god and protected(51))
    isChatBoxInputActive=yes
    T.toggleFly()
    isChatBoxInputActive=no
    assert(not T.state.fly)
    dyomCarrecBusy=yes
    T.toggleFly()
    dyomCarrecBusy=no
    assert(not T.state.fly)
    T.toggle()
    click("Fly mode [2]","Latanie [2]")
    assert(T.state.fly=="fly" and not cursor)
    T.toggleFly()
    T.toggle()
    click("Movement","Poruszanie")
    click("Fly mode [2]","Latanie [2]")
    keys.d=true
    emit("onClientPreRender",50)
    keys.d=nil
    assert(heading and block=="PARACHUTE" and anim=="FALL_SkyDive_Accel")
    T.toggleFly()
    assert(not anim)
    T.toggle()
    click("Movement","Poruszanie")
    click("No clip")
    assert(not cursor and not collisions and T.state.god and not clouds and fog)
    -- Same turn after 80 ms at different frame rates, including the
    -- zero-speed midpoint where the flight animation must stay active.
    for _,ms in ipairs({10,20,40}) do
        T.fly("fly")
        heading=355
        lookX,lookY,lookZ=0,1,0
        keys.w=true
        emit("onClientPreRender",ms)
        assert(heading==0 and vy>0,"turn across north by the short arc")
        keys.w,keys.s=nil,true
        for i=1,80/ms do emit("onClientPreRender",ms) end
        assert(math.abs(vy)<1e-6 and anim and heading==288)
        for i=1,120/ms do emit("onClientPreRender",ms) end
        assert(heading==180 and math.abs(vy*50+T.speed)<1e-6)
        keys.s=nil
        emit("onClientPreRender",ms)
        assert(vx==0 and vy==0 and vz==0 and not anim)
    end
    -- Compare both movement paths in units of the configured flight speed.
    for _,mode in ipairs({"fly","noclip"}) do
        T.fly(mode)
        heading=nil
        local function step(key,ax,ay,az,ex,ey,ez)
            local ox,oy,oz=x,y,z
            lookX,lookY,lookZ=ax,ay,az
            keys[key]=true
            for i=1,mode=="fly" and 4 or 1 do emit("onClientPreRender",50) end
            keys[key]=nil
            local a,b,c,k=vx,vy,vz,T.speed/50
            if mode=="noclip" then a,b,c,k=x-ox,y-oy,z-oz,T.speed*0.05 end
            assert(math.abs(a/k-ex)<1e-6 and math.abs(b/k-ey)<1e-6 and math.abs(c/k-ez)<1e-6,mode.." / "..key)
        end
        step("w",0,1,0,0,1,0)
        step("w",0,3,4,0,0.6,0.8)
        step("w",3,0,-4,0.6,0,-0.8)
        if mode=="fly" then
            assert(heading==270 and block=="PARACHUTE" and anim=="FALL_SkyDive_Accel")
        else assert(not heading and not anim) end
        step("s",3,0,-4,-0.6,0,0.8)
        step("w",0,0,1,0,0,1)
        step("w",0,0,-1,0,0,-1)
        if mode=="fly" then assert(heading==90) end
        step("d",0,0,-1,0,-1,0)
        if mode=="fly" then assert(heading==180) end
        step("space",0,3,-4,0,0,1)
        step("lctrl",0,3,4,0,0,-1)
        step("w",0,0,0,0,0,0)
        assert(not anim)
    end
    emit("dyom:started")
    testing=true
    assert(collisions and not T.state.god and weather==4 and clouds and not fog)
    emit("dyom:playStarted",localPlayer,{},"Test",true)
    assert(not protected(54) and not protected(51))
    emit("dyom:objective","Check",0,1)
    dyomInputUses=function(k) return k=="2" end
    T.toggleFly()
    assert(not T.state.fly)
    dyomInputUses=no
    -- Fast flight brakes over a roof without cutting horizontal speed.
    local previousZ=z
    floorZ,grounded=z-1.2,false
    T.toggleFly()
    lookX,lookY,lookZ=3,0,-4
    keys.w,keys.lshift=true,true
    emit("onClientPreRender",40)
    assert(math.abs(vx*50-100*0.6)<1e-6 and vz<0 and vz*50>=-2.1)
    edgeX=x+0.5
    emit("onClientPreRender",40)
    assert(vz*50>=-2.1,"brake before crossing a roof edge")
    edgeX,floorZ=nil,nil
    emit("onClientPreRender",40)
    assert(math.abs(vz*50+100*0.8)<1e-6,"no braking in open air")
    keys.w,keys.lshift=nil,nil
    T.fly("noclip")
    floorZ=z-1.2
    keys.lctrl=true
    emit("onClientPreRender",100)
    assert(z<floorZ,"active No clip can still pass through the floor")
    keys.lctrl=nil
    T.fly(nil)
    -- Approximate gravity at several frame rates after switching flight off.
    for _,ms in ipairs({10,40,100}) do
        floorZ,z=20,101
        vx,vy,vz=0.1,-0.05,-1
        local frames=0
        while z>floorZ+1 and frames<500 do
            emit("onClientPreRender",ms)
            assert(vx==0.1 and vy==-0.05 and vz<0)
            z=z+vz*50*ms/1000
            vz=vz-20*ms/50000
            frames=frames+1
        end
        assert(frames<500 and vz*50>=-4.1,"touch down slowly without hovering")
    end
    floorZ,z=nil,previousZ
    -- Protection stays independent of the manual toggle. A long fall must
    -- remain safe even if contact is reported before the damage event.
    for _,mode in ipairs({"fly","noclip"}) do
        if mode=="fly" then T.toggleFly() else T.fly(mode) end
        grounded=false
        assert(T.state.fly==mode and not T.state.god and protected(51) and protected(54))
        if mode=="fly" then T.toggleFly() else T.fly(nil) end
        assert(not T.state.god and not protected(51))
        now=now+12000
        emit("onClientPreRender",16)
        assert(protected(54))
        grounded=true
        emit("onClientPreRender",16)
        assert(protected(54) and not protected(51))
        now=now+500
        emit("onClientPreRender",16)
        assert(not protected(54))
    end
    grounded=false
    T.toggleFly()
    T.toggleFly()
    wet=true
    emit("onClientPreRender",16)
    wet,grounded=false,true
    assert(not protected(54))
    T.toggleFly()
    T.toggleFly()
    assert(protected(54))
    emit("onClientPlayerSpawn")
    assert(not protected(54))
    T.toggle()
    click("Mission debug","Diagnostyka misji")
    click("Skip objective","Pomiń cel")
    assert(sent[1]=="skip" and sent[2]==1)
    T.toggle()
    click("God mode","Nieśmiertelność")
    testing=false
    emit("dyom:ended")
    assert(not T.isOpen() and not collisions and T.state.god and weather==1 and not clouds and fog)
    T.toggle()
    click("Freecam")
    assert(done and not cursor)
    emit("onClientKey","h",true)
    emit("onClientKey","h",false)
    assert(T.cleanView())
    emit("onClientKey","h",true)
    assert(not T.cleanView())
    emit("onClientKey","h",true)
    now=now+550
    assert(T.cameraTeleport({x=11,y=12,z=13}) and sent[2]==11)
    T.toggle()
    assert(not T.cleanView())
    click("Camera tools","Kamera")
    draw()
    local lens=assert(buttons[pl and "Pole widzenia (FOV)" or "Field of view (FOV)"])
    local track={buttons["70°"][1]-86*scale,lens[2]}
    drag(track,w,0,true)
    assert(writes==0 and DyomView.fov()==70)
    drag(track,track[1],0)
    assert(prefs.fov=="95" and writes==1 and buttons["95°"])
    click("Save frame","Zapisz kadr")
    submit("View")
    draw()
    assert(not buttons["Cinematic camera"] and not buttons["Kamera filmowa"])
    assert(not buttons["Add cutscene"] and not buttons["Dodaj przerywnik"])
    adjacent("Freecam",pl and "Ukryj HUD" or "Hide HUD")
    adjacent(pl and "Zapisz kadr" or "Save frame","View")
    assert(T.cameras[1].fov==75 and T.cameras[1].values[6]==6 and #m.objectives==1)
    click("Back","Wróć")
    click("Player & vehicles","Gracz i pojazdy")
    click("Jetpack")
    assert(sent[1]=="jetpack")
    T.toggle()
    click("Freecam")
    assert(freeFov==95)
    T.beforeTest()
    assert(not done)
    emit("dyom:started")
    testing=true
    emit("dyom:playStarted",localPlayer,{},"Test",true)
    testing=false
    emit("dyom:ended")
    assert(done and not cursor)
    dyomFreeCamFinish(false)
    emit("dyom:started")
    testing=true
    emit("dyom:playStarted",localPlayer,{},"Saved",false)
    T.toggle()
    T.toggleFly()
    assert(not T.state.fly and not T.isOpen() and not T.available() and not protected(54))
    testing=false
    emit("dyom:ended")
    emit("dyom:screen","menu","Guest","Home",22003)
    assert(#T.places==0 and #T.cameras==0 and not next(T.positions) and T.speed==18)
    emit("dyom:screen","menu","Test","Home",22003)
    assert(T.places[1].name=="Roof" and T.cameras[1].fov==75 and T.speed==32)
    assert(T.positions.panel and T.debugBox().x==hud.x and T.debugBox().y==0)
    emit("dyom:screen","editor")
    T.toggle()
    click("Mission debug","Diagnostyka misji")
    click("Reset panel positions","Resetuj położenie paneli")
    click("Back","Wróć")
    draw()
    assert(buttons[title][1]==initial[1] and T.debugBox().x==16)
    emit("dyom:screen","menu","Test","Home",22003)
    assert(not next(T.positions) and #T.places==1 and #T.cameras==1 and T.speed==32)
end
exercise(800,600,true)
exercise(2048,864,false)
exercise(3840,2160,true)
print("Developer Tools layout, movement, camera, account isolation and editor/test handoff passed.")
