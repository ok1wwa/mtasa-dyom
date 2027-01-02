-- Same textures, type and hit boxes as the main menu.
local T,A,L,ui=DyomTools,DyomEditorApi,DyomLayout,DyomMenuUI
local tr,request=ui.tr,T.request
local page,buttons,previous,form,map,landing,picking
local sw,sh=guiGetScreenSize()
local width=336
local panel,drag

-- Drag in pixels, store screen fractions. Keep the whole panel (including
-- the texture border) visible when a taller page opens or resolution changes.
local function box(id,x,y,w,h)
    local pos=T.positions[id]
    if pos then x,y=pos.x*sw,pos.y*sh end
    if drag and drag.id==id then x,y=drag.x,drag.y end
    return {id=id,x=math.max(0,math.min(sw-w,x)),y=math.max(0,math.min(sh-h,y)),w=w,h=h}
end
function T.debugBox()
    return box("hud",16,sh-85,math.min(450,sw-32),66)
end
local function panelOrigin(height)
    panel=box("panel",28*ui.scale,(sh-(height+12)*ui.scale)/2,(width+32)*ui.scale,(height+12)*ui.scale)
    return panel.x/ui.scale+16,panel.y/ui.scale+6
end
local function inside(rect,x,y)
    return rect and x>=rect.x and x<rect.x+rect.w and y>=rect.y and y<rect.y+rect.h
end
local function beginDrag(rect,x,y)
    drag={origin=rect,id=rect.id,x=rect.x,y=rect.y,w=rect.w,h=rect.h,dx=x-rect.x,dy=y-rect.y}
end
local trackInset=14
local function finishDrag(cancel)
    if drag and drag.id=="fov" then
        if cancel then A.view.fov(drag.initial,true) else A.view.commit() end
    end
    drag=nil
end
local function moveDrag(x,y)
    if drag.id=="fov" then return A.view.slide((x-drag.x)/drag.w) end
    if drag.id=="speed" then
        local ratio=math.max(0,math.min(1,(x-drag.x)/drag.w))
        drag.value=1+math.floor(ratio*(T.maxSpeed-1)+0.5)
        return
    end
    drag.x=math.max(0,math.min(sw-drag.w,x-drag.dx))
    drag.y=math.max(0,math.min(sh-drag.h,y-drag.dy))
end
addEventHandler("onClientCursorMove",root,function(_,_,x,y)
    if not drag then return end
    moveDrag(x,y)
end)
local function value(on) return on and tr("On","Wł.") or tr("Off","Wył.") end
local function change(id)
    finishDrag(true)
    page,buttons,panel=id,{},nil
end
local function cancelForm()
    if not form then return end
    destroyElement(form.edit)
    form=nil
end
function T.isOpen() return page~=nil or map or landing~=nil end
function T.close(restore)
    if not T.isOpen() then return end
    if picking then DyomPicker.close(); picking=nil end
    if map then forcePlayerMap(false); map=nil end
    if landing then
        setCameraTarget(localPlayer)
        setCameraInterior(getElementInterior(localPlayer))
        landing=nil
    end
    cancelForm()
    change(nil)
    ui.close()
    if restore and previous and not A.testing() and A.active() then
        L.setVisible(true)
        showCursor(not L.classic or DyomClassicMenu.wantsCursor())
    else showCursor(false) end
    previous=nil
end
local function toolsBlocked()
    return not T.available() or isMTAWindowActive() or isChatBoxInputActive() or guiGetInputEnabled()
        or (dyomTrunkCapturesInteract and dyomTrunkCapturesInteract()) or A.placing() or L.blocked()
        or dyomObjectEditorBusy() or dyomCarrecBusy()
end
function T.toggle()
    if T.isOpen() then return T.close(true) end
    if toolsBlocked() then return end
    if T.inCamera() then dyomFreeCamFinish(true) end
    if dyomCameraBusy() then return end
    previous=not A.testing() and guiGetVisible(L.window)
    if previous then L.setVisible(false) end
    ui.open()
    change("main")
    showCursor(true)
end
local function back()
    if form then cancelForm()
    elseif page=="places" then change("movement")
    elseif not page or page=="main" then T.close(true)
    else change("main") end
end

local function ask(title,default,accept)
    local left,y=panelOrigin(180)
    local edit=guiCreateEdit(left*ui.scale,(y+57)*ui.scale,width*ui.scale,38*ui.scale,default,false)
    guiEditSetMaxLength(edit,64)
    ui.styleEdit(edit)
    form={edit=edit,title=title,x=left,y=y}
    function form.submit()
        local text=guiGetText(edit):match("^%s*(.-)%s*$")
        if text=="" or not accept(text) then
            form.error=tr("Check the value and try again","Sprawdź wartość i spróbuj ponownie")
            return
        end
        cancelForm()
        buttons={}
    end
    addEventHandler("onClientGUIAccepted",edit,form.submit,false)
    guiFocus(edit)
end
local function number(title,default,min,max,apply)
    ask(title,tostring(default),function(text)
        local n=tonumber(text)
        if not n or n%1~=0 or n<min or n>max then return false end
        return apply(n)~=false
    end)
end
local function onFoot()
    if not isPedInVehicle(localPlayer) then return true end
    A.say(tr("Exit the vehicle first.","Najpierw wysiądź z pojazdu."))
end
local function teleport(x,y,z,int)
    if not onFoot() then return T.close(true) end
    T.close(false)
    request("teleport",x,y,z,int)
end
local function position()
    local x,y,z=getElementPosition(localPlayer)
    return ("%.3f, %.3f, %.3f"):format(x,y,z)
end

-- Load the target sector before checking ground. Never drop the player over an
-- unstreamed location. Esc, a mission event or closing the panel cancels this.
local function selectMap(x,y)
    local l,t,r,b=getPlayerMapBoundingBox()
    if not l or x<l or x>r or y<t or y>b or r<=l or b<=t then return end
    local wx,wy=(x-l)*6000/(r-l)-3000,3000-(y-t)*6000/(b-t)
    forcePlayerMap(false)
    map=nil
    landing={x=wx,y=wy,start=getTickCount()}
    setCameraInterior(0)
    setCameraMatrix(wx,wy-5,650,wx,wy,0)
end
local function checkGround()
    local x,y=landing.x,landing.y
    local elapsed=(getTickCount()-landing.start)%4294967296
    if elapsed<250 then return end
    local hit,_,_,z=processLineOfSight(x,y,900,x,y,-100,true,false,false,true,true)
    if hit then teleport(x,y,z+1.2,0)
    elseif elapsed>4500 then
        T.close(true)
        A.say(tr("No ground found. Position unchanged.","Nie znaleziono podłoża. Pozycja bez zmian."))
    end
end
local function openMap()
    if not onFoot() then return end
    change(nil)
    map=true
    showCursor(true)
    forcePlayerMap(true)
end
local function coordinates()
    ask("X, Y, Z",position(),function(text)
        local x,y,z=text:match("^([%d%.%-]+)[,%s]+([%d%.%-]+)[,%s]+([%d%.%-]+)$")
        x,y,z=tonumber(x),tonumber(y),tonumber(z)
        if not x or not y or not z or math.abs(x)>8000 or math.abs(y)>8000 or z< -1000 or z>8000 then return false end
        teleport(x,y,z,getElementInterior(localPlayer))
        return true
    end)
end

local pages={}
local rows
local function row(label,fn,detail,icon)
    rows[#rows+1]={label,fn,detail,icon=icon}
end
local function switch(label,key,default,apply)
    local s=T.state
    local current=s[key]
    if current==nil then current=default end
    row(label,function()
        s[key]=not current
        if apply then apply(s[key]) end
    end,value(current))
end
local names={
    main="Developer Tools",movement=tr("Movement","Poruszanie"),places=tr("Saved locations","Zapisane miejsca"),
    world=tr("World","Świat"),player=tr("Player & vehicles","Gracz i pojazdy"),
    debug=tr("Mission debug","Diagnostyka misji"),camera=tr("Camera tools","Kamera")
}
local icons={movement="movement",world="world",player="player",debug="debug",camera="replay",places="world"}
local function link(id) row(names[id],function() change(id) end,">",icons[id]) end
local function toggleFlight(mode)
    T.fly(T.state.fly~=mode and mode or nil)
    if T.state.fly then T.close(false) end
end
function T.toggleFly()
    if form or drag or picking or map or landing or toolsBlocked() or dyomCameraBusy() or isPlayerMapVisible()
        or isPedInVehicle(localPlayer) or isPedWearingJetpack(localPlayer)
        or (dyomInputUses and dyomInputUses("2")) then return end
    if page then
        if page~="main" and page~="movement" then return end
    elseif isCursorShowing() or guiGetVisible(L.window) then return end
    toggleFlight("fly")
end
local function fly(mode,title)
    if mode=="fly" then title=title.." [2]" end
    row(title,function() toggleFlight(mode) end,value(T.state.fly==mode))
end
local function freecam() if onFoot() then T.freecam() end end
local function jetpack()
    if not onFoot() then return end
    T.fly(nil)
    request("jetpack")
    T.close(false)
end
function pages.main()
    link("movement"); link("world"); link("player"); link("debug"); link("camera")
    if DyomDesign and not DyomDesign.active() then
        row(tr("Design together","Wspólna edycja"),function()
            local items={}
            for _,p in ipairs(getElementsByType("player")) do
                if p~=localPlayer then items[#items+1]={label=getPlayerName(p):gsub("#%x%x%x%x%x%x",""),value=p} end
            end
            picking=true
            DyomPicker.open{title=tr("Invite a designer","Zaproś do wspólnej edycji"),items=items,onPick=function(player)
                picking=nil
                T.close(true)
                DyomDesign.invite(player)
            end}
        end,">","design")
    end
    fly("fly",tr("Fly mode","Latanie"))
    row("Freecam",freecam)
    row("Jetpack",jetpack,value(isPedWearingJetpack(localPlayer)))
    switch(tr("God mode","Nieśmiertelność"),"god")
end
function pages.movement()
    fly("fly",tr("Fly mode","Latanie"))
    fly("noclip","No clip")
    row(tr("Flight speed","Prędkość lotu"),"speed")
    row("Freecam",freecam)
    row("Jetpack",jetpack,value(isPedWearingJetpack(localPlayer)))
    row(tr("Map teleport","Teleport z mapy"),openMap,"F11")
    row("Teleport XYZ",coordinates)
    row(tr("Go back","Poprzednia pozycja"),function()
        if onFoot() then request("back"); T.close(false) end
    end)
    link("places")
end
local function saveSlot(kind)
    if #T[kind]>=8 then return end
    row(kind=="places" and tr("Save location","Zapisz miejsce") or tr("Save frame","Zapisz kadr"),function()
        ask(tr("Name","Nazwa"),"",function(name) return T.save(kind,#T[kind]+1,name) end)
    end,#T[kind].."/8")
end
local function slots(kind)
    for i,entry in ipairs(T[kind]) do
        row(entry.name,function()
            local v=entry.values
            if kind=="places" then return teleport(v[1],v[2],v[3],entry.interior) end
            if entry.interior~=getElementInterior(localPlayer) then
                return A.say(tr("Switch interior first. Required ID ","Zmień najpierw interior na ID ")..entry.interior)
            end
            local frame={unpack(v)}
            frame.fov=entry.fov
            T.freecam(frame)
        end,"×")
        rows[#rows].remove=function()
            if not T.save(kind,i) then A.say(tr("Could not save.","Nie udało się zapisać.")) end
        end
    end
end
function pages.places() saveSlot("places"); slots("places") end
function pages.world()
    local s=T.state
    local h,m=getTime()
    row(tr("Time","Godzina"),function()
        ask("HH MM",("%02d %02d"):format(h,m),function(text)
            local a,b=text:match("^(%d%d?)[: ](%d%d?)$")
            if not a or tonumber(a)>23 or tonumber(b)>59 then return false end
            s.hour,s.minute=tonumber(a),tonumber(b)
            T.applyWorld()
            return true
        end)
    end,("%02d:%02d"):format(h,m))
    row(tr("Weather","Pogoda"),function()
        number(tr("Weather 0–19","Pogoda 0–19"),getWeather(),0,19,function(id) s.weather=id; T.applyWorld() end)
    end,getWeather())
    switch(tr("Freeze time","Zatrzymaj czas"),"freeze",getMinuteDuration()>=1000000,T.applyWorld)
    switch(tr("Clouds","Chmury"),"clouds",getCloudsEnabled(),T.applyWorld)
    switch(tr("Clear fog","Bez mgły"),"noFog",false,T.applyWorld)
    row(tr("Draw distance","Zasięg widzenia"),function()
        number(tr("Distance 300–2000","Zasięg 300–2000"),math.floor(getFarClipDistance()),300,2000,
            function(id) s.clip=id; T.applyWorld() end)
    end,math.floor(getFarClipDistance()))
    row("Interior",function()
        if not onFoot() then return end
        picking=true
        DyomPicker.open{title=tr("Interior","Wnętrze"),groups=dyomInteriorGroups(),onPick=function(id)
            picking=nil
            if id==0 then
                local pos=DyomConfig.editorSpawn
                teleport(pos[1],pos[2],pos[3],0)
            else teleport(dyomInteriorPosition(id)) end
        end}
    end,getElementInterior(localPlayer))
    switch(tr("Traffic","Ruch uliczny"),"traffic",false,T.traffic)
    row(tr("Reset preview","Resetuj podgląd"),T.resetWorld)
end
function pages.player()
    switch(tr("God mode","Nieśmiertelność"),"god")
    row(tr("Restore health","Uzupełnij zdrowie"),function() request("heal") end,math.floor(getElementHealth(localPlayer)))
    row(tr("Change skin","Zmień skin"),function()
        number("Skin ID",getElementModel(localPlayer),0,311,function(id)
            for _,valid in ipairs(getValidPedModels()) do if valid==id then request("skin",id); return true end end
            return false
        end)
    end,getElementModel(localPlayer))
    row("Jetpack",jetpack,value(isPedWearingJetpack(localPlayer)))
    row(tr("Spawn test vehicle","Stwórz pojazd testowy"),function()
        if onFoot() then number(tr("Vehicle ID 400–611","ID pojazdu 400–611"),411,400,611,function(id)
            if not getVehicleNameFromModel(id) then return false end
            request("vehicle",id)
        end) end
    end)
    row(tr("Repair vehicle","Napraw pojazd"),function() request("repair") end)
    row(tr("Flip vehicle","Postaw na kołach"),function() request("flip") end)
    row(tr("Remove test vehicle","Usuń pojazd testowy"),function() request("remove") end)
end
local function inspect(on) if T.testing() and on then request("elements") end end
function pages.debug()
    switch(tr("Entity IDs","Identyfikatory"),"labels",not T.testing(),inspect)
    if T.testing() then switch(tr("NPC routes","Trasy NPC"),"routes")
    else row(tr("Waypoint guides","Trasy NPC"),function() A.guides(not A.guides()) end,value(A.guides())) end
    switch(tr("Trigger zones","Strefy celów"),"zones",false,inspect)
    switch(tr("Debug HUD","Panel diagnostyczny"),"info",false,inspect)
    row(tr("Copy XYZ","Kopiuj XYZ"),function() setClipboard(position()) end)
    row(tr("Reset panel positions","Resetuj położenie paneli"),function()
        T.positions={}
        T.savePreferences()
    end)
    local index=T.objective
    if T.testing() and index then
        row(tr("Restart objective","Powtórz cel"),function() request("restart",index); T.close(false) end,"#"..index)
        row(tr("Skip objective","Pomiń cel"),function() request("skip",index); T.close(false) end,"#"..index)
    end
end
function pages.camera()
    row("Freecam",freecam)
    switch(tr("Hide HUD","Ukryj HUD"),"hidden",false,T.hideHUD)
    row(ui.fovLabel(),"fov")
    if T.frame then saveSlot("cameras") end
    slots("cameras")
end
local sliderExtra=24
local function drawSpeed(label,left,y)
    local sliding=drag and drag.id=="speed"
    local speed=sliding and drag.value or T.speed
    local active=ui.button("speed","",left,y,width,37+sliderExtra,"row")
    local ink=ui.color(active and ui.ink or ui.gold)
    ui.label(label,left+11,y,width-110,33,active and ui.ink or ui.itemColor(),ui.classic() and 1.25 or 1)
    ui.label(speed.." m/s",left+width-94,y,82,33,ink,1,"right")
    local x,t=(left+trackInset)*ui.scale,(y+44)*ui.scale
    local length=(width-2*trackInset)*ui.scale
    local fill=length*(speed-1)/(T.maxSpeed-1)
    dxDrawRectangle(x,t-2*ui.scale,length,4*ui.scale,ui.border)
    if fill>0 then dxDrawRectangle(x,t-2*ui.scale,fill,4*ui.scale,ink) end
    dxDrawRectangle(x+fill-5*ui.scale,t-8*ui.scale,10*ui.scale,16*ui.scale,ink)
end
local function renderPanel()
    buttons={}
    ui.begin(buttons)
    if form then
        local left,y=panelOrigin(180)
        if form.x~=left or form.y~=y then
            guiSetPosition(form.edit,left*ui.scale,(y+57)*ui.scale,false)
            form.x,form.y=left,y
        end
        ui.background(left,y,width,180)
        ui.title(form.title,left,y,width)
        ui.edit(form.edit,left,y+57,width,38,form.title)
        if form.error then ui.label(form.error,left,y+96,width,32,ui.gold,1.1,"center") end
        ui.button(form.submit,tr("Apply","Zastosuj"),left,y+133,162,36,"main")
        ui.button(back,tr("Cancel","Anuluj"),left+174,y+133,162,36)
        return
    end
    rows={}
    pages[page]()
    local height=150+#rows*41+(page=="movement" and sliderExtra or 0)
    local left,top=panelOrigin(height)
    ui.background(left,top,width,height)
    ui.title(names[page],left,top,width)
    local hint=tr("Editor preview","Podgląd edytora")
    if T.testing() then hint=tr("Draft test","Test misji") end
    if page=="movement" then hint="WASD  /  Space + Ctrl  /  Shift + Alt"
    elseif page=="camera" then hint=tr("Freecam · Enter saves a frame","Freecam · Enter zapisuje kadr")
    elseif page=="debug" then hint=position()
    elseif page=="places" then hint=tr("Private · Click a name to teleport","Prywatne · Kliknij nazwę, aby się przenieść") end
    if drag and drag.id=="speed" then
        hint="1–"..T.maxSpeed.." m/s   /   "..tr("Esc to cancel","Esc anuluje")
    elseif drag and drag.id=="fov" then
        hint=A.view.min.."°–"..A.view.max.."°   /   "..tr("Esc to cancel","Esc anuluje")
    elseif drag or ui.over(left,top,width,40) or page=="debug" and T.state.info then
        hint=tr("Drag the title or Debug HUD","Przeciągnij tytuł lub panel HUD")
    end
    ui.label(hint,left,top+44,width,30,ui.soft,0.96,"center","default")
    local y=top+77
    for _,item in ipairs(rows) do
        if item[2]=="speed" then
            drawSpeed(item[1],left,y)
            y=y+sliderExtra
        elseif item[2]=="fov" then
            ui.label(item[1],left+11,y,width-189,37,ui.itemColor(),ui.classic() and 1.14 or 1)
            ui.slider("fov",left+width-168,y,112,A.view.fraction(),A.view.fov().."°",true)
        else
            local w=item.remove and width-45 or width
            local active=ui.button(item[2],"",left,y,w,37,"row")
            local right=item[3] and not item.remove
            local color=active and ui.ink or ui.gold
            local icon=item.icon and ui.icon(item.icon,left+11,y+9,19,color)
            local arrow=item[3]==">" and ui.icon("chevron",left+w-29,y+11,15,ui.soft)
            local padding=icon and 40 or 11
            ui.label(item[1],left+padding,y,w-padding-(arrow and 35 or right and 92 or 11),37,
                active and ui.ink or ui.itemColor(),ui.classic() and 1.25 or 1)
            if right and not arrow then ui.label(tostring(item[3]),left+w-94,y,82,37,color,1,"right") end
            if item.remove then ui.button(item.remove,"×",left+width-39,y,39,37,"danger") end
        end
        y=y+41
    end
    ui.rule(left+8,top+height-60,width-16)
    ui.button(back,page=="main" and tr("Close","Zamknij") or tr("Back","Wróć"),left+100,top+height-51,136,36,"main")
end

addEventHandler("onClientRender",root,function()
    if not T.isOpen() then return end
    if not T.available() then return T.close(false) end
    if drag and (isMTAWindowActive() or not isCursorShowing() or not getKeyState("mouse1")) then finishDrag(true) end
    if picking then
        if DyomPicker.isOpen() then return end
        picking=nil
    end
    if landing then checkGround()
    elseif page then renderPanel() end
end)
addEventHandler("onClientClick",root,function(button,state,x,y)
    if drag and button=="left" and state=="up" then
        if not isMTAWindowActive() and isCursorShowing() then
            moveDrag(x,y)
            if drag.id=="fov" then return finishDrag(false) end
            if drag.id=="speed" then
                if drag.value~=T.speed then
                    T.speed=drag.value
                    T.savePreferences()
                end
            elseif drag.x~=drag.origin.x or drag.y~=drag.origin.y then
                T.positions[drag.id]={x=drag.x/sw,y=drag.y/sh}
                T.savePreferences()
            end
        end
        finishDrag(true)
        return
    end
    if state~="down" or drag or not T.isOpen() or picking or (not map and isMTAWindowActive()) then return end
    if button=="right" then return back() end
    if button~="left" then return end
    if map then return selectMap(x,y) end
    if not page or not panel then return end
    if inside(panel,x,y) then
        if y<panel.y+46*ui.scale then return beginDrag(panel,x,y) end
    elseif T.state.info and not T.cleanView() and not dyomCameraBusy() then
        local hud=T.debugBox()
        if inside(hud,x,y) then return beginDrag(hud,x,y) end
    end
    for _,hit in ipairs(buttons) do
        if x>=hit[2] and x<hit[2]+hit[4] and y>=hit[3] and y<hit[3]+hit[5] then
            dyomInterfaceClick()
            buttons={}
            if hit[1]=="fov" then
                drag={id="fov",x=hit[2]+5*ui.scale,w=hit[4]-10*ui.scale,initial=A.view.fov()}
                return moveDrag(x,y)
            end
            if hit[1]=="speed" then
                drag={id="speed",x=hit[2]+trackInset*ui.scale,w=hit[4]-2*trackInset*ui.scale}
                return moveDrag(x,y)
            end
            return hit[1]()
        end
    end
end)
addEventHandler("onClientKey",root,function(key,down)
    if not down then return end
    -- MTA reports function keys as "F11" in onClientKey.
    if key=="F11" then key="f11" end
    if not T.isOpen() then
        if key~="f11" or toolsBlocked() or dyomCameraBusy() or isPlayerMapVisible()
            or isPedInVehicle(localPlayer)
            or (dyomInputUses and dyomInputUses(key)) then return end
        local editorVisible=not A.testing() and guiGetVisible(L.window)
        if isCursorShowing() and not editorVisible then return end
        cancelEvent()
        previous=editorVisible
        if previous then L.setVisible(false) end
        return openMap()
    end
    if not map and isMTAWindowActive() then return end
    if drag then
        if key=="escape" then cancelEvent(); finishDrag(true) end
        return
    end
    if picking then
        if key=="escape" then cancelEvent(); DyomPicker.close(); picking=nil end
        return
    end
    if key=="f11" and not form and page then cancelEvent(); return openMap() end
    if key=="escape" or (not form and key=="backspace") or (map and key=="f11") then
        cancelEvent()
        back()
    end
end,true,"high")
