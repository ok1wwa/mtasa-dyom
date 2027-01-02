-- DX menu and native edit boxes (masked input, keyboard navigation, clipboard).
DyomHome = DyomHome or {}
local H,P,R,cfg = DyomHome,DyomPanorama,DyomReplay,DyomConfig
local sw,sh = guiGetScreenSize()
local screenScale = math.min(sw/800,sh/740,1.9)
local ui,L=DyomMenuUI,DyomMenuLibrary
local w,h = sw/screenScale,sh/screenScale
local loginHeight=390
local x,y,placed   -- the login box, and the style and place its fields were put at
local selected=1
local page,server,sessionName,slot,pendingReview
local choosingKey,settingsMessage,invitation,capturedHome
local fields,buttons,focus = {},{},1
local tabTo   -- the login box Tab goes to on the next frame
local canRegister,registering,remember,reveal,busy,notice,preferences,input
local lang = cfg.language=="auto" and getLocalization().code:sub(1,2):lower() or cfg.language
local function tr(en,pl) return lang=="pl" and pl or en end
ui.tr=tr
local errors = {
    spawn=tr("Spawn failed. Reconnect.","Błąd spawnu. Połącz się ponownie."),
    logoutFailed=tr("Could not log out.","Nie udało się wylogować."),
    limit=tr("Too many attempts. Try later.","Za dużo prób. Spróbuj później."),
    invalid=tr("Check your account name and password.","Sprawdź nazwę konta i hasło."),
    aclLogin=tr("Resource lacks ACL: function.logIn","Brak ACL zasobu: function.logIn"),
    aclLogout=tr("Resource lacks ACL: function.logOut","Brak ACL zasobu: function.logOut"),
    aclRegister=tr("Register via the F8 console: register","Rejestracja przez konsolę F8: register"),
    closed=tr("Registration is disabled.","Rejestracja jest wyłączona."),
    format=tr("Name: 3–32 (A–Z, 0–9, _.-). Password: 8+.",
        "Nazwa 3–32 (A–Z, 0–9, _.-). Hasło min. 8."),
    createFailed=tr("Account unavailable or name taken.","Konto niedostępne lub nazwa zajęta."),
    created=tr("Account created. Sign in.","Konto utworzone. Zaloguj się."),
    mismatch=tr("Passwords do not match.","Hasła się różnią.")
}

local function readName()
    if not fileExists(preferences) then return "" end
    local f=xmlLoadFile(preferences,true)
    if not f then return "" end
    local name=xmlNodeGetAttribute(f,"username")
    xmlUnloadFile(f)
    return name or ""
end

local function saveName(name)
    if not remember then
        if fileExists(preferences) then fileDelete(preferences) end
        return
    end
    local f=xmlCreateFile(preferences,"login")
    if f then
        xmlNodeSetAttribute(f,"username",name)
        xmlSaveFile(f)
        xmlUnloadFile(f)
    end
end

local function submit()
    if busy or page~="login" then return end
    local name,pass=guiGetText(fields[1]),guiGetText(fields[2])
    if name=="" or pass=="" then notice=errors.invalid; return end
    if registering and pass~=guiGetText(fields[3]) then notice=errors.mismatch; return end
    notice=nil
    busy=triggerServerEvent("dyom:account",resourceRoot,registering and "register" or "login",name,pass)
    guiSetText(fields[2],"")
    guiSetText(fields[3],"")
    reveal=false
    guiEditSetMasked(fields[2],true)
end

local function login()
    ui.fit()
    x,y=ui.panelLeft(408)-16,ui.top(loginHeight,130)   -- placeLogin follows a later switch of style
    placed=nil
    local name=readName()
    remember,registering,reveal=name~="",false,false
    input=guiGetInputMode()
    guiSetInputMode("no_binds")
    for i=1,3 do
        local e=guiCreateEdit((x+20)*ui.scale,(y+84+(i-1)*72)*ui.scale,(i==2 and 312 or 400)*ui.scale,
            38*ui.scale,i==1 and name or "",false)
        fields[i]=e
        ui.styleEdit(e)
        guiEditSetMaxLength(e,i==1 and 64 or 128)
        guiEditSetMasked(e,i~=1)
        guiSetVisible(e,i~=3)
        addEventHandler("onClientGUIFocus",e,function() focus=i end,false)
        addEventHandler("onClientGUIAccepted",e,submit,false)
    end
    focus=remember and 2 or 1
    guiFocus(fields[focus])
end

addEventHandler("onClientKey",root,function(key,down)
    if not down or page~="login" or isMTAWindowActive() then return end
    if key=="F9" or key=="f9" then
        cancelEvent()
        if DyomHelp then DyomHelp.toggle() end
        return
    end
    if key~="tab" or DyomHelp and DyomHelp.isOpen() then return end
    cancelEvent()
    local step=(getKeyState("lshift") or getKeyState("rshift")) and -1 or 1
    tabTo=((tabTo or focus)-1+step)%(registering and 3 or 2)+1
end)
-- MTA's own Tab moves on from the focused box right after the key event, cancelled or not. Focusing at once made
-- every press skip a box, so the choice is made on the next frame.
addEventHandler("onClientRender",root,function()
    if not tabTo then return end
    local target=tabTo
    tabTo=nil
    if page~="login" or not isElement(fields[target]) then return end
    focus=target
    guiFocus(fields[target])
end)

local function clearFields()
    if not fields[1] then return end
    for _,field in ipairs(fields) do destroyElement(field) end
    fields={}
    guiSetInputMode(input)
end

local function closeBrowser()
    if R.playing then R.stop(true) end
    R.browser=nil
end

function H.leave()
    if page=="cj" then DyomWardrobe.close() end
    DyomCoop.closeSkins()
    if not page then return end
    closeBrowser()
    page,buttons,slot=nil,{},nil
    choosingKey,settingsMessage,invitation=false,nil,nil
    clearFields()
    L.close()
    ui.close()
    P.close()
    showCursor(false)
end

function H.loggedIn() return sessionName~=nil end
function H.coopOpen() return page=="coop" end
function H.submenuOpen() return invitation~=nil or L.isOpen() or H.settingsOpen() or page=="replay" or H.coopOpen() end
function H.inMenu() return page=="menu" or H.submenuOpen() end
function H.settingsOpen() return page=="settings" or page=="sounds" or page=="cj" end
function H.reviewing() return page=="review" end
function H.screen() return page end

local function showPage(id)
    if page=="cj" then DyomWardrobe.close() end
    DyomCoop.closeSkins()
    if page=="replay" then closeBrowser() end
    L.close(false,id)
    page=id
    buttons,choosingKey,settingsMessage,capturedHome={},false,nil,nil
    if id=="missions" or id=="legacy" then L.open(id,sessionName)
    elseif id=="cj" then DyomWardrobe.open()
    elseif id=="replay" then R.openBrowser()
    elseif id=="coop" then DyomCoop.open() end
end

function H.showLibrary(id)
    if H.inMenu() and not invitation and not R.playing and not L.writing() then showPage(id) end
end

function H.joinedCoop()
    if H.inMenu() and not L.writing() and not H.coopOpen() and not H.legacyOpen() and not DyomEditorApi.listOpen() then showPage("coop") end
end

function H.closeReview()
    if page=="review" then
        H.leave()
        DyomEditorApi.reviewOverlay(false)
    else showPage("menu") end
end

addEvent("dyom:reviewPrompt",true)
addEventHandler("dyom:reviewPrompt",resourceRoot,function(key,name)
    if not H.loggedIn() or R.playing then return end
    -- A live design invitation can transition straight from a completed
    -- mission to a shared editor. Keep the form for the next menu visit.
    if DyomDesign and DyomDesign.active() then
        pendingReview={account=sessionName,key=key,name=name}
        return
    end
    if not page then
        -- A saved mission can also be started in the editor's file list.
        -- Its native controls otherwise cover the review form after dyom:ended.
        page="review"
        DyomEditorApi.reviewOverlay(true)
        ui.open()
        showCursor(true)
    end
    buttons={}
    L.reviewPrompt(key,name,sessionName)
end)

local function back()
    if page=="review" then return H.closeReview() end
    if L.back() or H.coopOpen() and DyomCoop.back() then
        buttons={}
    elseif page=="sounds" or page=="cj" then
        showPage("settings")
    elseif page=="replay" and R.browser.help then
        R.choose("back",tr)
        buttons={}
    else
        showPage("menu")
    end
end

addEvent("dyom:screen",true)
addEventHandler("dyom:screen",resourceRoot,function(state,name,host,port,rejoin,registrationAllowed)
    DyomCoop.closeSkins()
    if state=="editor" then
        H.leave()
        DyomEditorApi.refreshDimension()
        return
    end
    if page=="cj" then DyomWardrobe.close() end
    closeBrowser()
    if fields[1] and name then saveName(name) end
    clearFields()
    local changed=name~=sessionName
    local first=name and not sessionName
    page,server,sessionName,slot=state,host,name or nil,rejoin
    busy,notice,buttons=false,nil,{}
    choosingKey,settingsMessage,invitation=false,nil,nil
    P.open()
    ui.open()
    selected=1
    L.close(page=="login" or changed)
    if page=="login" or changed then DyomCoop.reset() end
    if page=="login" then
        canRegister=registrationAllowed
        DyomEditorApi.resetAccount()
        H.closeLegacy()
        preferences="@dyom-login-"..hash("sha256",host..":"..port)..".xml"
        login()
    elseif first then
        triggerServerEvent("dyom:clockAsk",resourceRoot)
        triggerServerEvent("dyom:garagesReady",resourceRoot)
    end
    showCursor(true)
    -- the F9 help opens on the first menu after signing in, unless switched off (client/help_menu.lua)
    if first and page~="login" and DyomHelp then DyomHelp.entered() end
    if slot then slot.at=getTickCount() end
    if pendingReview and page=="menu" and sessionName==pendingReview.account then
        L.reviewPrompt(pendingReview.key,pendingReview.name,sessionName)
    end
    pendingReview=nil
end)

addEvent("dyom:accountResult",true)
addEventHandler("dyom:accountResult",resourceRoot,function(key)
    busy=false
    if key=="aclRegister" and page=="login" then
        canRegister,registering=false,false
        guiSetVisible(fields[3],false)
        return
    end
    notice=errors[key] or errors.invalid
    if not page then outputChatBox(notice,255,140,110) end
end)
addEventHandler("onClientResourceStart",resourceRoot,function()
    triggerServerEvent("dyom:ready",resourceRoot)
end)
local confirmAt,returning,hosting
addEventHandler("dyom:started",resourceRoot,function(host,guests)
    confirmAt,returning=nil,false
    hosting=host==localPlayer and guests and #guests>0
    H.closeLegacy()
    H.leave()
end,true,"high+20")
addEventHandler("dyom:ended",resourceRoot,function()
    -- Let the editor and mission scripts finish cleanup before closing a test.
    local requested=returning
    confirmAt,returning=nil,false
    if requested then DyomEditorApi.returnHome(true) end
end,true,"low-100")

local function confirming()
    return confirmAt and (getTickCount()-confirmAt)%4294967296<8000
end

function H.returnToMenu()
    if not H.loggedIn() or returning or isMTAWindowActive() or guiGetInputEnabled()
        or DyomEditorApi.promptOpen() or getKeyState("lctrl") or getKeyState("rctrl")
        or getKeyState("lalt") or getKeyState("ralt") then return end
    if invitation then return end
    if R.playing then R.stop(); showPage("menu"); return end
    if page=="review" then return H.closeReview() end
    if H.submenuOpen() then
        if not choosingKey and not capturedHome then showPage("menu") end
        return
    end
    if not DyomEditorApi.testing() then return DyomEditorApi.returnHome() end
    if not confirming() then
        confirmAt=getTickCount()
        return
    end
    confirmAt=nil
    returning=triggerServerEvent("dyom:stop",resourceRoot)
end
addEventHandler("onClientResourceStop",resourceRoot,H.leave,true,"high+20")
addEventHandler("onClientPlayerDamage",localPlayer,function() if page then cancelEvent() end end)

local white,gold,soft=ui.white,ui.gold,ui.soft
local label,button,drawPanel,backButton=ui.label,ui.button,ui.panel,ui.back

function H.identity() return sessionName and sessionName.."  /  "..server or server end

-- The login box follows the menu style (classic: at the left of the screen); its edit boxes move with it.
local function placeLogin()
    x,y=ui.panelLeft(408)-16,ui.top(loginHeight,130)
    local at=x..":"..y..":"..ui.scale
    if at==placed then return end
    placed=at
    for i,field in ipairs(fields) do
        if isElement(field) then
            guiSetPosition(field,(x+20)*ui.scale,(y+84+(i-1)*72)*ui.scale,false)
            guiSetSize(field,(i==2 and 312 or 400)*ui.scale,38*ui.scale,false)
        end
    end
end

local function drawLogin()
    placeLogin()
    local left=drawPanel(408,loginHeight,130)
    local title=registering and tr("Create account","Utwórz konto") or tr("Sign in","Zaloguj się")
    ui.title(title,left,y,408,102,server)
    if ui.classic() then label(server,x+20,y+35,400,20,soft,0.93,"center","default") end
    button("help",tr("Help (F9)","Pomoc (F9)"),x+326,y+3,98,28,ui.classic() and "link" or "row")
    local names={tr("Account name","Nazwa konta"),tr("Password","Hasło"),tr("Repeat password","Powtórz hasło")}
    for i=1,registering and 3 or 2 do
        local top=y+84+(i-1)*72
        label(names[i],x+20,top-28,390,25,soft,1,"left","default")
        ui.edit(fields[i],x+20,top,i==2 and 312 or 400,38,i==1 and tr("Enter account name...","Wpisz nazwę konta...") or "",
            i==3 or i==2 and not reveal)
    end
    button("reveal",reveal and tr("Hide","Ukryj") or tr("Show","Pokaż"),x+340,y+156,80,38,"row")
    if not registering then
        ui.checkbox("remember",tr("Remember username","Zapamiętaj nazwę konta"),x+15,y+203,300,34,remember,true)
    end
    label(notice or (registering and errors.format or ""),x+20,y+(registering and 269 or 240),400,24,notice and ui.danger or soft,0.96,"center","default")
    button("submit",busy and "..." or registering and tr("Register and enter","Utwórz konto i wejdź")
        or tr("Sign in","Zaloguj się"),x+20,y+(registering and 298 or 268),400,44,"main")
    if registering then
        button("register",tr("Back","Wróć"),x+20,y+(registering and 350 or 320),400,38,"row")
    elseif cfg.registration and not canRegister then
        label(errors.aclRegister,x+20,y+320,400,38,soft,0.96,"center","default")
    elseif cfg.registration then
        button("register",tr("Create an account","Utwórz konto na tym serwerze"),x+20,y+(registering and 350 or 320),400,38,"row")
    end
end

local classicEntries={
    {"missions",tr("Play missions","Graj w misje")},
    {"coop",tr("Co-op","Kooperacja")},
    {"mission",tr("Mission editor","Edytor misji")},
    {"legacy","DYOM Legacy"},
    {"replay",tr("Replays","Powtórki")},
    {"settings",tr("Settings","Ustawienia")},
    {"logout",tr("Log out","Wyloguj się")}
}

local function blocked()
    return DyomEditorApi.listOpen() or DyomEditorApi.promptOpen() or H.legacyOpen()
end

function H.offerCoop(id,host,mission,timeout,design)
    if not H.inMenu() or blocked() or page=="review" then return false end
    DyomCoop.closeSkins()
    buttons,choosingKey={},false
    L.visible(false)
    invitation={id=id,host=host:gsub("#%x%x%x%x%x%x",""),mission=mission,timeout=timeout,at=getTickCount(),design=design}
    return true
end

function H.closeOffer(id)
    if invitation and invitation.id==id then invitation,buttons=nil,{}; L.visible(true) end
end

local function drawOffer()
    local left,top=drawPanel(410,219,162)
    local seconds=math.max(0,math.ceil((invitation.timeout-(getTickCount()-invitation.at)%4294967296)/1000))
    ui.title(invitation.design and tr("Design together","Wspólna edycja")
        or tr("Co-op invitation","Zaproszenie do kooperacji"),left,top,410)
    label(invitation.host,left,top+52,410,28,gold,1.1,"center")
    label(invitation.mission,left,top+82,410,32,white,1.2,"center")
    label(tr("Time left","Pozostało").."  "..seconds.." s",left,top+120,410,26,soft,1,"center","default")
    button("accept",tr("Accept","Przyjmij"),left,top+169,200,39,"main")
    button("decline",tr("Decline","Odrzuć"),left+210,top+169,200,39,"row")
end

local function preferenceResult(ok,saved)
    settingsMessage=nil
    if not ok then
        settingsMessage=tr("Choose a different key","Wybierz inny klawisz")
    elseif not saved then
        settingsMessage=tr("Could not save this setting","Nie udało się zapisać ustawienia")
    end
end

addEventHandler("onClientKey",root,function(key,down)
    if DyomHelp and DyomHelp.isOpen() then return end   -- the help window has the keyboard
    if not down and key==capturedHome then capturedHome=nil end
    if DyomCoop.skinsOpen() then
        if key=="escape" and down and not DyomCoop.previewing() and not isMTAWindowActive() then
            cancelEvent()
            DyomCoop.chooseSkin("back")
            buttons={}
        end
        return
    end
    if invitation or not down or not H.submenuOpen() or R.playing or blocked() or isMTAWindowActive() or key:match("^mouse") then return end
    if key=="escape" then
        cancelEvent()
        if choosingKey then choosingKey,settingsMessage=false,nil else back() end
    elseif choosingKey then
        cancelEvent()
        local ok,saved=DyomEditorApi.setShortcut(choosingKey,key:lower())
        if ok then
            -- Do not leave Settings on the same keystroke that assigned Return.
            if choosingKey=="homeKey" then capturedHome=key end
            choosingKey=false
        end
        preferenceResult(ok,saved)
    end
end,true,"high+1")

local shortcutRows={
    {"menuKey",tr("Editor menu","Menu edytora")},
    {"homeKey",tr("Return to menu","Powrót do menu")},
    {"toolsKey",tr("Developer tools","Narzędzia twórcy")},
    {"testKey",tr("Test mission","Testuj misję")},
    {"exitKey",tr("Exit mission","Opuść misję")},
    {"passKey",tr("Pass stuck objective (hold)","Zalicz zablokowany cel (przytrzymaj)")}
}
local soundRows={
    {"hover",tr("Hover","Najechanie kursorem")},
    {"click",tr("Click","Kliknięcie")},
    {"checkpoint",tr("Checkpoint","Punkt wznowienia")},
    {"openEditor",tr("Open editor","Otwarcie edytora")},
    {"missionSaved",tr("Mission saved","Zapis misji")},
    {"missionPassed",tr("Mission passed","Ukończenie misji")}
}
local function onOff(enabled)
    return enabled and tr("On","Wł.") or tr("Off","Wył.")
end

local sliderDrag
local function moveSlider(cx)
    local fraction=(cx-sliderDrag.x)/sliderDrag.w
    if sliderDrag.id=="fov" then
        DyomEditorApi.view.slide(fraction)
    else
        sliderDrag.value=math.floor(math.max(0,math.min(1,fraction))*100+0.5)
    end
end

local function finishSlider()
    local id=sliderDrag.id
    if id=="fov" then
        DyomEditorApi.view.commit()
    elseif sliderDrag.value~=DyomSounds.volume(id) then
        preferenceResult(true,DyomSounds.setVolume(id,sliderDrag.value))
    end
    sliderDrag=nil
end

local function drawSounds()
    local width,height=480,122+#soundRows*44
    local left,top=ui.subpanel(tr("Sounds","Dźwięki"),width,height)
    for i,entry in ipairs(soundRows) do
        local y=top+54+(i-1)*44
        local id=entry[1]
        local enabled=DyomSounds.enabled(id)
        local volume=sliderDrag and sliderDrag.id==id and sliderDrag.value or DyomSounds.volume(id)
        label(entry[2],left,y,184,37,white,1,"left","default")
        ui.slider(id,left+192,y,136,volume/100,volume.."%",enabled)
        button(id,onOff(enabled),left+width-84,y,84,37,"row")
    end
    if settingsMessage then
        label(settingsMessage,left,top+height-74,width,26,ui.danger,1,"center")
    end
    backButton(top+height)
end

local function drawSettings()
    -- text size, menu style, the shortcuts, field of view, compact HUD, objective counter and sounds
    local step,rowHeight=40,34
    local width,height=ui.classic() and ui.width or 528,190+(#shortcutRows+7)*step
    local left,top=ui.subpanel(tr("Settings","Ustawienia"),width,height)
    local size=DyomEditorApi.textScale()
    local style=DyomEditorApi.style()=="classic" and tr("Classic","Klasyczny") or tr("Modern","Nowoczesny")
    local prompt=tr("Press a key","Naciśnij klawisz")
    local right=left+width-168
    local function row(title,i)
        local y=top+54+(i-1)*step
        label(title,left,y,width-178,rowHeight,white,1,"left","default")
        return y
    end
    local y=row(tr("Text size","Rozmiar tekstu"),1)
    button("smaller","-",right,y,40,rowHeight,"row")
    label(size.."%",right+40,y,88,rowHeight,white,1,"center")
    button("larger","+",right+128,y,40,rowHeight,"row")
    button("style",style,right,row(tr("Menu style","Styl menu"),2),168,rowHeight,"row")
    for i,entry in ipairs(shortcutRows) do
        local id=entry[1]
        local key=DyomEditorApi.shortcut(id)
        button(id,choosingKey==id and prompt or key:upper(),right,row(entry[2],i+2),168,rowHeight,"row")
    end
    local view=DyomEditorApi.view
    y=row(ui.fovLabel(),#shortcutRows+3)
    ui.slider("fov",right,y-1,112,view.fraction(),view.fov().."°",true)
    button("compact",onOff(view.compactHud()),right,
        row(tr("Compact HUD","Kompaktowy HUD"),#shortcutRows+4),168,rowHeight,"row")
    button("counter",onOff(view.objectiveCounter()),right,
        row(tr("Objective counter","Licznik celów"),#shortcutRows+5),168,rowHeight,"row")
    button("sounds",tr("Sounds","Dźwięki"),left,top+54+(#shortcutRows+5)*step,width,rowHeight,"row")
    button("cj",tr("CJ appearance","Wygląd CJ-a"),left,top+54+(#shortcutRows+6)*step,width,rowHeight,"row")
    label(settingsMessage or (choosingKey and tr("Esc to cancel","Esc anuluje wybór") or tr("Text preview","Podgląd tekstu")),
        left,top+height-130,width,26,settingsMessage and ui.danger or soft,1,"center","default")
    label(tr("Reach the checkpoint.","Dotrzyj do punktu."),left,top+height-104,width,41,white,size/100*1.5,"center")
    backButton(top+height)
end

local function chooseSetting(id)
    settingsMessage=nil
    if DyomEditorApi.shortcut(id) then choosingKey=choosingKey~=id and id; return end
    choosingKey=false
    if id=="cj" then showPage("cj")
    elseif id=="sounds" then showPage("sounds")
    elseif id=="style" then
        local style=DyomEditorApi.style()=="classic" and "modern" or "classic"
        preferenceResult(DyomEditorApi.setStyle(style))
    elseif id=="compact" then
        local view=DyomEditorApi.view
        view.compactHud(not view.compactHud())
    elseif id=="counter" then
        local view=DyomEditorApi.view
        view.objectiveCounter(not view.objectiveCounter())
    elseif id=="smaller" or id=="larger" then
        local size=DyomEditorApi.textScale()+(id=="larger" and 5 or -5)
        preferenceResult(DyomEditorApi.textScale(size))
    end
end

local function drawHome(secs)
    local width,height=440,438+(slot and 50 or 0)
    local left,top=drawPanel(width,height,130)
    ui.title(tr("Main menu","Menu główne"),left,top,width,102,H.identity())
    button("help",tr("Help (F9)","Pomoc (F9)"),left+width-98,top+3,98,28,"row")
    local y=top+56
    if slot then
        local remaining=("%02d:%02d"):format(math.floor(secs/60),secs%60)
        button("resume",tr("Rejoin","Wróć").." · "..slot.host.." · "..remaining,left,y,width,42,"selected")
        y=y+50
    end
    local function entry(id,title,subtitle,tint)
        local h=subtitle and 58 or 44
        local primary=id=="mission"
        button(id,"",left,y,width,h,primary and "main" or "row")
        ui.icon(id,left+17,y+h/2-11,22,tint or soft)
        label(title,left+54,y+(subtitle and 7 or 0),width-100,subtitle and 24 or h,id=="logout" and ui.danger or ui.ink,1.05)
        if subtitle then label(subtitle,left+54,y+29,width-100,22,primary and white or soft,0.94,"left","default") end
        if id~="logout" then ui.icon("chevron",left+width-30,y+h/2-7,14,primary and white or soft) end
        y=y+h+8
    end
    entry("mission",tr("Mission editor","Edytor misji"),tr("Create and edit your missions","Twórz i edytuj własne misje"),ui.ink)
    entry("missions",tr("Play missions","Graj w misje"),tr("Solo or co-op, with ratings and reviews","Solo lub w kooperacji, z ocenami i recenzjami"),gold)
    entry("legacy","DYOM Legacy",tr("Classic missions from San Andreas","Klasyczne misje z San Andreas"),ui.star)
    entry("replay",tr("Replays","Powtórki"))
    entry("settings",tr("Settings","Ustawienia"))
    entry("logout",tr("Log out","Wyloguj się"),nil,ui.danger)
    local version=getElementData(resourceRoot,"dyom:version")
    label(notice or (version and tr("Version ","Wersja ")..version or ""),left,y-2,width,26,notice and ui.danger or soft,0.9,"center","default")
end

local function drawMenu()
    if blocked() then return end
    if invitation then return drawOffer() end
    if L.isOpen() then return L.draw() end
    if page=="cj" then return DyomWardrobe.draw() end
    if page=="sounds" then return drawSounds() end
    if page=="settings" then return drawSettings() end
    if H.coopOpen() then
        if not ui.classic() and not DyomCoop.picking() then return DyomCoop.drawLobby(ui) end
        local left,top=drawPanel(ui.width,DyomCoop.height(),162)
        return DyomCoop.draw(ui,left,top)
    end
    if page=="replay" then
        local width=ui.classic() and ui.width or 508
        local title=R.browser.help and tr("Playback controls","Sterowanie") or tr("Replays","Powtórki")
        local left,top=ui.subpanel(title,width,R.browserHeight())
        return R.drawBrowser(ui,left,top,width)
    end
    local secs=slot and math.ceil((slot.remaining-(getTickCount()-slot.at)%4294967296)/1000)
    if secs and secs<=0 then slot=nil; selected=math.max(1,selected) end
    if not ui.classic() then return drawHome(secs) end
    local entries=classicEntries
    local width,row,step=320,36,40
    local height=108+#entries*step+(slot and step or 0)
    local left,top=drawPanel(332,height)
    left=left+6
    local version=getElementData(resourceRoot,"dyom:version")
    if version then label(tr("Version ","Wersja ")..version,left,top+height-23,width,20,soft,1,"center","default") end
    label(notice or sessionName.."  /  "..server,left,top+6,width,30,notice and tocolor(255,185,158) or white,1.05,"center")
    ui.rule(left+8,top+48,width-16)
    top=top+66
    if slot then top=top+step end
    local divider=#entries-2
    ui.rule(left+8,top+divider*step+6,width-16)
    local function rowTop(i) return top+(i-1)*step+(i>divider and 16 or 0) end
    for i=slot and 0 or 1,#entries do
        if ui.over(left,rowTop(i),width,row) then selected=i end
    end
    if slot then
        local remaining=("%02d:%02d"):format(math.floor(secs/60),secs%60)
        button("resume",tr("Rejoin","Wróć").." · "..slot.host.." · "..remaining,
            left,rowTop(0),width,row,selected==0 and "selectedNav" or "nav")
    end
    for i,entry in ipairs(entries) do
        button(entry[1],entry[2],left,rowTop(i),width,row,selected==i and "selectedNav" or "nav")
    end
end

addEventHandler("onClientRender",root,function()
    if confirming() then
        local title=hosting and tr("End the mission for everyone?", "Zakończyć misję dla wszystkich?")
            or tr("Leave the mission?", "Opuścić misję?")
        dxDrawRectangle((w/2-195)*screenScale,(h-104)*screenScale,390*screenScale,72*screenScale,tocolor(10,10,10,238))
        local function caption(text,y,color,size)
            dxDrawText(text,(w/2-190)*screenScale,y*screenScale,(w/2+190)*screenScale,(y+28)*screenScale,
                color,size*screenScale,"default-bold","center","center",true)
        end
        caption(title,h-98,white,1.15)
        local key=DyomEditorApi.shortcut("homeKey"):upper()
        caption(tr("Press %s again to return to the menu","Naciśnij ponownie %s, aby wrócić do menu"):format(key),h-68,gold,1)
    end
    if sliderDrag then
        local mx=getCursorPosition()
        if mx and page==sliderDrag.page and not invitation and getKeyState("mouse1") then
            moveSlider(mx*sw)
        else
            finishSlider()
        end
    end
    if DyomCoop.skinsOpen() then
        buttons={}
        if not DyomCoop.previewing() then
            ui.begin(buttons)
            dxDrawRectangle(0,0,sw,sh,tocolor(7,11,24,103+math.floor(152*(P.opacity or 0))))
            DyomCoop.drawSkins(ui)
        end
        return
    end
    if not page or R.playing then return end
    buttons={}
    ui.begin(buttons)
    dxDrawRectangle(0,0,sw,sh,tocolor(7,11,24,page=="cj" and 255 or 103+math.floor(152*(P.opacity or 1))))
    if page=="login" then drawLogin() else drawMenu() end
    -- bottom left: switch between the modern and the classic DYOM look (the same setting as Settings > Menu style)
    if not invitation and not blocked() and not L.writing() then
        local classic=ui.classic()
        button("styleSwitch",classic and tr("Modern style","Styl nowoczesny") or tr("Classic style","Styl klasyczny"),
            14,ui.screenHeight-50,190,36,"row")
        if classic then
            ui.classicHelp({tr("Use the mouse to select.","Wybieraj myszą."),
                page=="login" and tr("TAB Next field   ENTER Sign in","TAB Następne pole   ENTER Zaloguj")
                    or page=="menu" and tr("Pick an option to continue.","Wybierz opcję.")
                    or tr("ESC Back","ESC Wróć")})
        end
    end
end)

local function choose(id)
    if id=="styleSwitch" then
        dyomInterfaceClick()
        DyomEditorApi.setStyle(DyomEditorApi.style()=="classic" and "modern" or "classic")
        return
    end
    if id=="help" and page~="replay" then return DyomHelp.open() end
    if busy then return end
    -- Apply the click preference before playing feedback for its own button.
    if page=="sounds" and not invitation and id~="back" then
        preferenceResult(true,DyomSounds.toggle(id))
        dyomInterfaceClick()
        return
    end
    dyomInterfaceClick()
    if invitation then
        triggerServerEvent("dyom:answerInvite",resourceRoot,invitation.id,id=="accept")
        return
    end
    if page=="login" then
        if id=="submit" then submit()
        elseif id=="remember" then remember=not remember
        elseif id=="reveal" then reveal=not reveal; guiEditSetMasked(fields[2],not reveal)
        elseif id=="register" and canRegister then
            registering,notice=not registering,nil
            guiSetText(fields[3],"")
            guiSetVisible(fields[3],registering)
        end
    elseif id=="back" then back()
    elseif L.isOpen() then L.choose(id); buttons={}
    elseif page=="cj" then DyomWardrobe.choose(id)
    elseif H.settingsOpen() then chooseSetting(id)
    elseif H.coopOpen() then
        if id=="browse" then return showPage("missions") end
        DyomCoop.choose(id)
        buttons={}
    elseif page=="replay" then
        R.choose(id,tr)
        buttons={}
    elseif id=="settings" or id=="replay" or id=="coop" then showPage(id)
    elseif id=="logout" then
        busy=triggerServerEvent("dyom:account",resourceRoot,"logout")
    elseif id=="resume" then triggerServerEvent("dyom:resume",resourceRoot)
    elseif id=="missions" or id=="legacy" then showPage(id)
    else DyomEditorApi.openPage(id) end
end

addEventHandler("onClientClick",root,function(buttonName,state,cx,cy)
    if buttonName~="left" and buttonName~="right" then return end
    if DyomHelp and DyomHelp.isOpen() then return end   -- clicks on the help window are not menu clicks
    if buttonName=="left" and state=="up" and sliderDrag then
        if page==sliderDrag.page and not invitation then moveSlider(cx) end
        return finishSlider()
    end
    if state~="down" or R.playing or isMTAWindowActive() then return end
    local skins=DyomCoop.skinsOpen()
    if skins then
        if buttonName~="left" or DyomCoop.previewing() then return end
    elseif not page or blocked() then return end
    local right=buttonName=="right"
    if right and (invitation or busy or not L.isOpen()) then return end
    if not skins and not right and not invitation and L.popupClick(cx,cy) then buttons={}; return end
    for _,b in ipairs(buttons) do
        if cx>=b[2] and cx<b[2]+b[4] and cy>=b[3] and cy<b[3]+b[5] then
            if skins then
                buttons={}
                dyomInterfaceClick()
                return DyomCoop.chooseSkin(b[1])
            end
            if right then
                if L.context(b[1],cx,cy) then dyomInterfaceClick() end
                return
            end
            if b.slider then
                choosingKey,settingsMessage=false,nil
                sliderDrag={id=b[1],page=page,x=b[2]+5*ui.scale,w=b[4]-10*ui.scale}
                moveSlider(cx)
                return dyomInterfaceClick()
            end
            return choose(b[1])
        end
    end
    if right then L.context(nil) end
end)
