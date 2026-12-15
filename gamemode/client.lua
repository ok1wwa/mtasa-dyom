-- DX menu and native edit boxes (masked input, keyboard navigation, clipboard).
DyomHome = DyomHome or {}
local H,P,cfg = DyomHome,DyomPanorama,DyomConfig
local sw,sh = guiGetScreenSize()
local scale = math.min(sw/800,sh/650,1.35)
local w,h = sw/scale,sh/scale
local x,y = (w-386)/2,(h-466)/2
local page,server,sessionName,slot
local fields,buttons,focus = {},{},1
local registering,remember,reveal,busy,notice,preferences,input,chat
local lang = cfg.language=="auto" and getLocalization().code:sub(1,2):lower() or cfg.language
local function tr(en,pl) return lang=="pl" and pl or en end
local errors = {
    spawn=tr("Spawn failed. Reconnect.","Błąd spawnu. Połącz się ponownie."),
    logoutFailed=tr("Could not log out.","Nie udało się wylogować."),
    limit=tr("Too many attempts. Try later.","Za dużo prób. Spróbuj później."),
    invalid=tr("Check your account name and password.","Sprawdź nazwę konta i hasło."),
    acl=tr("Ask the server owner to check account ACLs.","Brak uprawnień ACL do obsługi kont."),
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
    input,chat=guiGetInputMode(),isChatVisible()
    showChat(false,false)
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
    showChat(chat)
end

function H.leave()
    if not page then return end
    page,buttons,slot,H.mine=nil,{},nil,nil
    clearFields()
    P.close()
    showCursor(false)
end

function H.loggedIn() return sessionName~=nil end
function H.inMenu() return page=="menu" end

addEvent("dyom:screen",true)
addEventHandler("dyom:screen",resourceRoot,function(state,name,host,port,rejoin)
    if state=="editor" then
        H.leave()
        DyomEditorApi.refreshDimension()
        return
    end
    if fields[1] and name then saveName(name) end
    clearFields()
    local first=name and not sessionName
    page,server,sessionName,slot=state,host,name or nil,rejoin
    busy,notice,buttons=false,nil,{}
    P.open()
    showCursor(true)
    if page=="login" then
        H.mine=nil
        DyomEditorApi.resetAccount()
        H.closeLegacy()
        preferences="@dyom-login-"..hash("sha256",host..":"..port)..".xml"
        login()
    elseif first then
        triggerServerEvent("dyom:clockAsk",resourceRoot)
        triggerServerEvent("dyom:garagesReady",resourceRoot)
    end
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
addEventHandler("dyom:started",resourceRoot,function()
    H.closeLegacy()
    H.leave()
end,true,"high+20")
addEventHandler("onClientResourceStop",resourceRoot,H.leave,true,"high+20")
addEventHandler("onClientPlayerDamage",localPlayer,function() if page then cancelEvent() end end)

local white,mint,soft,dark=tocolor(246,249,255),tocolor(124,239,210),tocolor(192,207,222),tocolor(9,20,32)
local function rect(a,b,c,d,col)
    dxDrawRectangle(a*scale,b*scale,c*scale,d*scale,col)
end
local function label(text,a,b,c,d,col,size,align,font)
    dxDrawText(text,a*scale,b*scale,(a+c)*scale,(b+d)*scale,col,size*scale,font or "default-bold",
        align or "left","center",true,false,false,false)
end
local function inside(a,b,c,d,mx,my)
    return mx and mx>=a and mx<a+c and my>=b and my<b+d
end
local function button(id,text,a,b,c,d,style)
    local mx,my=getCursorPosition()
    local over=mx and inside(a,b,c,d,mx*w,my*h)
    local primary=style=="main"
    if primary then rect(a,b,c,d,over and white or mint)
    elseif style=="row" then
        rect(a,b,c,d,over and tocolor(27,65,75,246) or tocolor(10,20,34,214))
        if over then rect(a,b,4,d,mint) end
    elseif over then rect(a,b,c,d,tocolor(98,226,205,32)) end
    local pad=style=="row" and 18 or 0
    label(text,a+pad,b,c-pad,d,primary and dark or (over or style=="link") and mint or white,
        style=="row" and 1.22 or 1.04,pad>0 and "left" or "center")
    buttons[#buttons+1]={id,a,b,c,d}
end

local function drawLogin()
    rect(x,y,386,466,tocolor(11,21,35,241))
    rect(x,y,386,3,mint)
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
    if cfg.registration then
        button("register",registering and tr("Back to sign in","Wróć do logowania")
            or tr("Create an account","Utwórz konto na tym serwerze"),x+20,y+390,346,45,"link")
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

local function drawMenu()
    if blocked() then return end
    local top=h/2-196
    if slot then
        local secs=math.ceil((slot.remaining-(getTickCount()-slot.at)%4294967296)/1000)
        if secs>0 then
            button("resume",tr("Rejoin","Wróć").." · "..slot.host.." · "..("%02d:%02d"):format(math.floor(secs/60),secs%60),
                42,top-49,312,43,"main")
        else slot=nil end
    end
    for i,entry in ipairs(entries) do button(entry[1],entry[2],42,top+(i-1)*49,312,44,"row") end
    label(sessionName, w-360,26,320,28,mint,1.2,"right")
    label(server,w-450,54,410,20,white,1,"right")
    if notice then label(notice,42,top+392,420,26,white,1) end
end

addEventHandler("onClientRender",root,function()
    if not page then return end
    buttons={}
    rect(0,0,w,h,tocolor(5,12,24,75+math.floor(180*(P.opacity or 1))))
    rect(0,0,w,78,tocolor(5,12,24,85))
    label("MTA",40,16,65,45,white,1.9,"left","default-bold")
    label("DYOM",106,16,151,45,mint,1.9)
    label("GAMEMODE FOUNDATION   /   0.9.5",42,51,320,20,soft,0.9)
    if page=="login" then drawLogin() else drawMenu() end
    local location,region,paused=P.caption()
    rect(0,h-76,w,76,tocolor(5,12,24,145))
    label(location,42,h-68,380,35,white,1.5)
    label(region,42,h-35,380,22,mint,1)
    button("pause",paused and tr("Resume","Wznów") or tr("Pause","Pauza"),w-145,h-60,110,40,"row")
end)

local function choose(id)
    if id=="pause" then return P.pause() end
    if busy then return end
    if page=="login" then
        if id=="submit" then submit()
        elseif id=="remember" then remember=not remember
        elseif id=="reveal" then reveal=not reveal; guiEditSetMasked(fields[2],not reveal)
        elseif id=="register" then
            registering,notice=not registering,nil
            guiSetText(fields[3],"")
            guiSetVisible(fields[3],registering)
        end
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
    if buttonName~="left" or state~="down" or not page or blocked() or isMTAWindowActive() then return end
    for _,b in ipairs(buttons) do
        if inside(b[2],b[3],b[4],b[5],cx/scale,cy/scale) then return choose(b[1]) end
    end
end)
