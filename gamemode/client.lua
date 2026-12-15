-- DX menu and native edit boxes (masked input, keyboard navigation, clipboard).
DyomHome = DyomHome or {}
local H,P,R,cfg = DyomHome,DyomPanorama,DyomReplay,DyomConfig
local sw,sh = guiGetScreenSize()
local screenScale = math.min(sw/800,sh/740,1.9)
local scale = screenScale*0.70
local w,h = sw/screenScale,sh/screenScale
local menuWidth,menuHeight = sw/scale,sh/scale
local logo
local logoGap,loginHeight=32,448
local function controlsTop(height,logoHeight)
    return (menuHeight-height+logoHeight+logoGap)/2
end
local x,y = (menuWidth-386)/2,controlsTop(loginHeight,150)
local page,server,sessionName,slot
local choosingKey,settingsMessage,invitation
local fields,buttons,focus = {},{},1
local registering,remember,reveal,busy,notice,preferences,input
local lang = cfg.language=="auto" and getLocalization().code:sub(1,2):lower() or cfg.language
local function tr(en,pl) return lang=="pl" and pl or en end
local errors = {
    spawn=tr("Spawn failed. Reconnect.","Błąd spawnu. Połącz się ponownie."),
    logoutFailed=tr("Could not log out.","Nie udało się wylogować."),
    limit=tr("Too many attempts. Try later.","Za dużo prób. Spróbuj później."),
    invalid=tr("Check your account name and password.","Sprawdź nazwę konta i hasło."),
    aclLogin=tr("Resource lacks ACL: function.logIn","Brak ACL zasobu: function.logIn"),
    aclLogout=tr("Resource lacks ACL: function.logOut","Brak ACL zasobu: function.logOut"),
    aclRegister=tr("Registration requires ACL: function.addAccount","Rejestracja wymaga ACL: function.addAccount"),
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
    local name=readName()
    remember,registering,reveal=name~="",false,false
    input=guiGetInputMode()
    guiSetInputMode("no_binds")
    for i=1,3 do
        local e=guiCreateEdit((x+28)*scale,(y+109+(i-1)*67)*scale,(i==2 and 254 or 330)*scale,
            35*scale,i==1 and name or "",false)
        fields[i]=e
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
    if not down or page~="login" or key~="tab" or isMTAWindowActive() then return end
    cancelEvent()
    local step=(getKeyState("lshift") or getKeyState("rshift")) and -1 or 1
    focus=(focus-1+step)%(registering and 3 or 2)+1
    guiFocus(fields[focus])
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
    if not page then return end
    closeBrowser()
    page,buttons,slot,H.mine=nil,{},nil,nil
    choosingKey,settingsMessage,invitation=false,nil,nil
    clearFields()
    if isElement(logo) then destroyElement(logo) end
    logo=nil
    P.close()
    showCursor(false)
end

function H.loggedIn() return sessionName~=nil end
function H.coopOpen() return page=="coop" end
function H.submenuOpen() return invitation~=nil or page=="settings" or page=="replay" or H.coopOpen() end
function H.inMenu() return page=="menu" or H.submenuOpen() end
function H.settingsOpen() return page=="settings" end

local function showPage(id)
    if page=="replay" then closeBrowser() end
    page=id
    buttons,choosingKey,settingsMessage={},false,nil
    if id=="replay" then R.openBrowser()
    elseif id=="coop" then DyomCoop.open() end
end

function H.joinedCoop()
    if H.inMenu() and not H.coopOpen() and not H.legacyOpen() and not DyomEditorApi.listOpen() then showPage("coop") end
end

local function back()
    if H.coopOpen() and DyomCoop.back() then
        buttons={}
    elseif page=="replay" and R.browser.help then
        R.choose("back",tr)
        buttons={}
    else
        showPage("menu")
    end
end

addEvent("dyom:screen",true)
addEventHandler("dyom:screen",resourceRoot,function(state,name,host,port,rejoin)
    if state=="editor" then
        H.leave()
        DyomEditorApi.refreshDimension()
        return
    end
    closeBrowser()
    if fields[1] and name then saveName(name) end
    clearFields()
    local first=name and not sessionName
    page,server,sessionName,slot=state,host,name or nil,rejoin
    busy,notice,buttons=false,nil,{}
    choosingKey,settingsMessage,invitation=false,nil,nil
    P.open()
    if not logo then logo=dxCreateTexture("client/ui/dyom-logo.png","argb",true,"clamp") end
    if page=="login" then
        H.mine=nil
        DyomCoop.reset()
        DyomEditorApi.resetAccount()
        H.closeLegacy()
        preferences="@dyom-login-"..hash("sha256",host..":"..port)..".xml"
        login()
    elseif first then
        triggerServerEvent("dyom:clockAsk",resourceRoot)
        triggerServerEvent("dyom:garagesReady",resourceRoot)
    end
    showCursor(true)
    if slot then slot.at=getTickCount() end
end)

addEvent("dyom:accountResult",true)
addEventHandler("dyom:accountResult",resourceRoot,function(key)
    busy=false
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

bindKey("f1","down",function()
    if not H.loggedIn() or returning or isMTAWindowActive() or guiGetInputEnabled()
        or DyomEditorApi.promptOpen() or getKeyState("lctrl") or getKeyState("rctrl")
        or getKeyState("lalt") or getKeyState("ralt") then return end
    if invitation then return end
    if R.playing then R.stop(); showPage("menu"); return end
    if H.submenuOpen() then
        if not choosingKey then showPage("menu") end
        return
    end
    if not DyomEditorApi.testing() then return DyomEditorApi.returnHome() end
    if not confirming() then
        confirmAt=getTickCount()
        return
    end
    confirmAt=nil
    returning=triggerServerEvent("dyom:stop",resourceRoot)
end)
addEventHandler("onClientResourceStop",resourceRoot,H.leave,true,"high+20")
addEventHandler("onClientPlayerDamage",localPlayer,function() if page then cancelEvent() end end)

local white,mint,soft,dark=tocolor(246,249,255),tocolor(124,239,210),tocolor(192,207,222),tocolor(9,20,32)
local function inside(a,b,c,d,mx,my)
    return mx and mx>=a and mx<a+c and my>=b and my<b+d
end

-- Keep the F1 prompt at screen scale. Hit boxes use screen pixels.
local function drawing(unit,shadow)
    local function rect(a,b,c,d,col)
        dxDrawRectangle(a*unit,b*unit,c*unit,d*unit,col)
    end
    local function label(text,a,b,c,d,col,size,align,font)
        local left,top,right,bottom=a*unit,b*unit,(a+c)*unit,(b+d)*unit
        font,align=font or "default-bold",align or "left"
        if shadow and col~=dark then
            dxDrawText(text,left+1,top+1,right+1,bottom+1,shadow,size*unit,font,align,"center",true)
        end
        dxDrawText(text,left,top,right,bottom,col,size*unit,font,align,"center",true)
    end
    local function button(id,text,a,b,c,d,style)
        local mx,my=getCursorPosition()
        local over=mx and inside(a,b,c,d,mx*sw/unit,my*sh/unit)
        local primary=style=="main"
        if primary then rect(a,b,c,d,over and white or mint)
        elseif style=="selected" then rect(a,b,c,d,tocolor(22,99,94,224)); rect(a,b,4,d,mint)
        elseif style=="row" then
            rect(a,b,c,d,over and tocolor(17,65,66,211) or tocolor(5,12,22,114))
            if over then rect(a,b,4,d,mint) end
        elseif over then rect(a,b,c,d,tocolor(98,226,205,32)) end
        label(text,a,b,c,d,primary and dark or (over or style=="link") and mint or white,
            style=="row" and 1.22 or 1.04,"center")
        buttons[#buttons+1]={id,a*unit,b*unit,c*unit,d*unit}
    end
    return rect,label,button
end
local rect,caption=drawing(screenScale)
local menuRect,label,button=drawing(scale,tocolor(0,0,0,220))
local function backButton(bottom,id)
    button(id or "back",tr("Back","Wróć"),(menuWidth-136)/2,bottom-43,136,32,"main")
end
local menuUI={tr=tr,label=label,button=button,back=backButton,white=white,mint=mint,soft=soft,width=410}

local function drawLogo(top,logoHeight)
    local logoTop=top-logoGap-logoHeight
    if logo then
        local iw,ih=dxGetMaterialSize(logo)
        local lw=logoHeight*iw/ih
        local left,top=(menuWidth-lw)*0.5*scale,logoTop*scale
        -- Tint the transparent silhouette, keeping the shadow close to the artwork.
        for offset=3,1,-1 do
            dxDrawImage(left,top+offset*scale,lw*scale,logoHeight*scale,logo,0,0,0,tocolor(0,0,0,100-20*offset))
        end
        dxDrawImage(left,top,lw*scale,logoHeight*scale,logo)
    else
        label("MTA DYOM",0,logoTop,menuWidth,logoHeight,white,2,"center")
    end
end

local function drawPanel(width,height,logoHeight)
    local left,top=(menuWidth-width)/2,controlsTop(height,logoHeight)
    menuRect(left-16,top-6,width+32,height+12,tocolor(5,12,22,166))
    drawLogo(top,logoHeight)
    return left,top
end

local function drawLogin()
    drawPanel(354,loginHeight,150)
    label(registering and tr("Create account","Utwórz konto") or tr("Sign in","Zaloguj się"),
        x+24,y+17,338,36,white,1.75,"center")
    label(server,x+25,y+53,336,22,soft,1,"center","default")
    label(tr("Account name","Nazwa konta"),x+28,y+84,330,24,soft,1)
    label(tr("Password","Hasło"),x+28,y+151,330,24,soft,1)
    button("reveal",reveal and tr("Hide","Ukryj") or tr("Show","Pokaż"),x+286,y+176,72,35,"link")
    if registering then
        label(tr("Repeat password","Powtórz hasło"),x+28,y+218,330,24,soft,1)
    else
        button("remember",(remember and "[x]  " or "[  ]  ")..tr("Remember username","Zapamiętaj nazwę konta"),x+28,y+230,330,40)
    end
    local hint=registering and errors.format or tr("Local account on this server","Konto lokalne na tym serwerze")
    label(notice or hint,x+8,y+289,370,36,notice and tocolor(255,168,146) or soft,1,"center","default")
    button("submit",busy and "..." or registering and tr("Register and enter","Utwórz konto i wejdź")
        or tr("Sign in","Zaloguj się"),x+28,y+334,330,47,"main")
    if registering then
        backButton(y+loginHeight,"register")
    elseif cfg.registration then
        button("register",tr("Create an account","Utwórz konto na tym serwerze"),x+20,y+390,346,45,"link")
    end
end

local entries={
    {"missions",tr("Play missions","Graj w misje")},
    {"coop",tr("Co-op","Kooperacja")},
    {"mission",tr("Mission editor","Edytor misji")},
    {"mine",tr("My missions","Moje misje")},
    {"legacy","DYOM Legacy"},
    {"replay",tr("Replays","Powtórki")},
    {"settings",tr("Settings","Ustawienia")},
    {"logout",tr("Log out","Wyloguj się")}
}

local function blocked()
    return DyomEditorApi.listOpen() or DyomEditorApi.promptOpen() or H.legacyOpen()
end

function H.offerCoop(id,host,mission,timeout)
    if not H.inMenu() or blocked() then return false end
    buttons,choosingKey={},false
    invitation={id=id,host=host:gsub("#%x%x%x%x%x%x",""),mission=mission,timeout=timeout,at=getTickCount()}
    return true
end

function H.closeOffer(id)
    if invitation and invitation.id==id then invitation,buttons=nil,{} end
end

local function drawOffer()
    local left,top=drawPanel(410,219,162)
    local seconds=math.max(0,math.ceil((invitation.timeout-(getTickCount()-invitation.at)%4294967296)/1000))
    label(tr("Co-op invitation","Zaproszenie do kooperacji"),left,top,410,38,white,1.4,"center")
    label(invitation.host,left,top+46,410,28,mint,1.16,"center")
    label(invitation.mission,left,top+78,410,32,white,1.16,"center")
    label(tr("Time left","Pozostało").."  "..seconds.." s",left,top+120,410,26,soft,1,"center")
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
    if invitation or not down or not H.submenuOpen() or R.playing or blocked() or isMTAWindowActive() or key:match("^mouse") then return end
    if key=="escape" then
        cancelEvent()
        if choosingKey then choosingKey,settingsMessage=false,nil else back() end
    elseif choosingKey then
        cancelEvent()
        local ok,saved=DyomEditorApi.setMenuKey(key:lower())
        choosingKey=not ok
        preferenceResult(ok,saved)
    end
end,true,"high")

local function drawSettings()
    local left,top=drawPanel(332,316,162)
    label(tr("Settings","Ustawienia"),left,top,332,38,white,1.55,"center")
    local size=DyomEditorApi.textScale()
    local style=DyomEditorApi.style()=="classic" and tr("Classic","Klasyczny") or tr("Modern","Nowoczesny")
    local key=choosingKey and tr("Press a key","Naciśnij klawisz") or DyomEditorApi.menuKey():upper()
    local right=left+164
    for i,title in ipairs({tr("Text size","Rozmiar tekstu"),tr("Menu style","Styl menu"),tr("Menu key","Klawisz menu")}) do
        local y=top+50+(i-1)*44
        label(title,left,y,160,37,white,1.14)
        if i==1 then
            button("smaller","-",right,y,40,37,"row")
            label(size.."%",right+40,y,88,37,white,1.14,"center")
            button("larger","+",right+128,y,40,37,"row")
        elseif i==2 then
            button("style",style,right,y,168,37,"row")
        else
            button("key",key,right,y,168,37,"row")
        end
    end
    label(settingsMessage or (choosingKey and tr("Esc to cancel","Esc anuluje wybór") or tr("Text preview","Podgląd tekstu")),
        left,top+186,332,26,settingsMessage and tocolor(255,168,146) or mint,1,"center")
    label(tr("Reach the checkpoint.","Dotrzyj do punktu."),left,top+212,332,41,white,size/100,"center")
    backButton(top+316)
end

local function chooseSetting(id)
    settingsMessage=nil
    if id=="key" then choosingKey=not choosingKey; return end
    choosingKey=false
    if id=="style" then
        local style=DyomEditorApi.style()=="classic" and "modern" or "classic"
        preferenceResult(DyomEditorApi.setStyle(style))
    elseif id=="smaller" or id=="larger" then
        local size=DyomEditorApi.textScale()+(id=="larger" and 5 or -5)
        preferenceResult(DyomEditorApi.textScale(size))
    end
end

local function drawMenu()
    if blocked() then return end
    if invitation then return drawOffer() end
    if H.settingsOpen() then return drawSettings() end
    if H.coopOpen() then
        local left,top=drawPanel(menuUI.width,DyomCoop.height(),162)
        return DyomCoop.draw(menuUI,left,top)
    end
    if page=="replay" then
        local left,top=drawPanel(menuUI.width,R.browserHeight(),162)
        label(R.browser.help and tr("Playback controls","Sterowanie") or tr("Replays","Powtórki"),
            left,top,menuUI.width,38,white,1.55,"center")
        return R.drawBrowser(menuUI,left,top)
    end
    local secs=slot and math.ceil((slot.remaining-(getTickCount()-slot.at)%4294967296)/1000)
    if secs and secs<=0 then slot=nil end
    local count=#entries+(slot and 1 or 0)
    local width,row,gap=332,37,5
    local height=count*row+(count-1)*gap+80
    local left,top=drawPanel(width,height,162)
    local version=getElementData(resourceRoot,"dyom:version")
    if version then label(tr("Version ","Wersja ")..version,left,top+height-32,width,28,soft,1,"center") end
    label(notice or sessionName.."   /   "..server,left,top+7,width,30,notice and tocolor(255,185,158) or white,1,"center")
    top=top+44
    if slot then
        button("resume",tr("Rejoin","Wróć").." · "..slot.host.." · "..("%02d:%02d"):format(math.floor(secs/60),secs%60),
            left,top,width,row,"main")
        top=top+row+gap
    end
    for i,entry in ipairs(entries) do
        button(entry[1],entry[2],left,top+(i-1)*(row+gap),width,row,"row")
    end
end

addEventHandler("onClientRender",root,function()
    if confirming() then
        local title=hosting and tr("End the mission for everyone?", "Zakończyć misję dla wszystkich?")
            or tr("Leave the mission?", "Opuścić misję?")
        rect(w/2-195,h-104,390,72,dark)
        caption(title,w/2-190,h-98,380,28,white,1.15,"center")
        caption(tr("Press F1 again to return to the menu","Naciśnij ponownie F1, aby wrócić do menu"),
            w/2-190,h-68,380,26,mint,1,"center")
    end
    if not page or R.playing then return end
    buttons={}
    rect(0,0,w,h,tocolor(5,12,24,75+math.floor(180*(P.opacity or 1))))
    if page=="login" then drawLogin() else drawMenu() end
end)

local function choose(id)
    if busy then return end
    dyomInterfaceClick()
    if invitation then
        triggerServerEvent("dyom:answerInvite",resourceRoot,invitation.id,id=="accept")
        return
    end
    if page=="login" then
        if id=="submit" then submit()
        elseif id=="remember" then remember=not remember
        elseif id=="reveal" then reveal=not reveal; guiEditSetMasked(fields[2],not reveal)
        elseif id=="register" then
            registering,notice=not registering,nil
            guiSetText(fields[3],"")
            guiSetVisible(fields[3],registering)
        end
    elseif id=="back" then back()
    elseif H.settingsOpen() then chooseSetting(id)
    elseif H.coopOpen() then
        DyomCoop.choose(id)
        buttons={}
    elseif page=="replay" then
        R.choose(id,tr)
        buttons={}
    elseif id=="settings" or id=="replay" or id=="coop" then showPage(id)
    elseif id=="logout" then
        busy=triggerServerEvent("dyom:account",resourceRoot,"logout")
    elseif id=="resume" then triggerServerEvent("dyom:resume",resourceRoot)
    elseif id=="missions" or id=="mine" then
        H.mine=id=="mine" and sessionName or nil
        executeCommandHandler("missions")
    elseif id=="legacy" then executeCommandHandler("dyomlegacy")
    else DyomEditorApi.openPage(id) end
end

addEventHandler("onClientClick",root,function(buttonName,state,cx,cy)
    if buttonName~="left" or state~="down" or not page or R.playing or blocked() or isMTAWindowActive() then return end
    for _,b in ipairs(buttons) do
        if inside(b[2],b[3],b[4],b[5],cx,cy) then return choose(b[1]) end
    end
end)
