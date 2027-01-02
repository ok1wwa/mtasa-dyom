-- Mission and player selection are local. Only the server can change the lobby.
DyomCoop={}
local C=DyomCoop
local missions,players,members={},{},{}
local lobby,mission,player,randomSkins
local picker,page,message,confirm,guestStatus
local perPage=6
local NEW="design:new"          -- a lobby for a mission that does not exist yet (server/server_design.lua)
local snowDefault=false
-- Assignments are keyed by mission player number. Before the first invitation
-- the host keeps a draft. Afterwards the server distributes it with the roster.
local assignments,skinMenu,catalog={},nil,nil

local function skinText(pick,tr)
    if not pick then return tr("Mission default","Domyślny z misji") end
    if pick=="random" then return tr("Random skin","Losowy skin") end
    if type(pick)=="table" then return tr("Custom","Własny").." · "..pick.customModel end
    local n=DyomSkinNames and DyomSkinNames[pick]
    return n and (pick.." · "..n) or tostring(pick)
end

local function name(p)
    return isElement(p) and getPlayerName(p):gsub("#%x%x%x%x%x%x","") or "?"
end

local function guest()
    return lobby and lobby.host~=localPlayer
end

local function memberAt(number)
    for _,row in ipairs(members) do if row.number==number then return row end end
end

local function locked(number)
    return randomSkins or assignments[number]~=nil
end

local function assignedByHost(tr)
    for _,row in ipairs(members) do
        if row.player==localPlayer and locked(row.number) then
            return tr("Assigned by host","Przypisano przez gospodarza")
        end
    end
end

local function editable(number,row)
    if number<2 or number>4 or randomSkins then return false end
    return not guest() or row and row.player==localPlayer and not locked(number)
end

local function effective(number,row)
    return randomSkins and "random" or assignments[number] or row and row.skin
end

local function selectCatalog(key)
    if key and (key:sub(1,7)=="legacy:" or key=="legacy-random:online") then key="legacy:" end
    if catalog and catalog.key==key then return end
    -- A custom model belongs to one mission folder, even if its name
    -- happens to match a model in the next mission.
    if not lobby then
        for number,pick in pairs(assignments) do
            if type(pick)=="table" then assignments[number]=nil end
        end
    end
    catalog={key=key}
    function catalog.rows()
        if not catalog.items then return {},DyomMenuUI.tr("Reading mission files...","Odczytywanie plików misji...") end
        return catalog.items,catalog.reason
    end
    function catalog.scan(refresh)
        if catalog.key and (refresh or not catalog.items) then
            triggerServerEvent("dyom:scanLobbySkins",resourceRoot,catalog.key)
        end
    end
end

addEvent("dyom:lobbyCatalog",true)
addEventHandler("dyom:lobbyCatalog",resourceRoot,function(key,rows,reason)
    if not catalog or catalog.key~=key then return end
    catalog.items=rows or {}
    catalog.reason=reason or (#catalog.items==0 and DyomMenuUI.tr("No mission skins available.","Brak skinów w tej misji."))
    DyomAssetPreview.refreshCatalog(catalog)
end)

function C.skinsOpen() return skinMenu~=nil end
function C.previewing() return skinMenu and skinMenu.preview end

function C.closeSkins()
    local old=skinMenu
    if not old then return end
    skinMenu=nil
    if old.preview then DyomAssetPreview.close() end
    if old.onClose then old.onClose() end
end

function C.openSkins(key,onClose)
    selectCatalog(lobby and lobby.key or key)
    skinMenu={onClose=onClose}
end

local function skinTitle(number,tr)
    local row=memberAt(number)
    local p=number==1 and (lobby and lobby.host or localPlayer) or row and row.player
    return tr("Player ","Gracz ")..number..(p and " · "..name(p) or "")
end

function C.drawSkins(ui)
    local tr,w,number=ui.tr,ui.width,skinMenu.number
    local height=number and 256 or 400
    local x,y=ui.panel(w,height)
    ui.back(y+height)
    if number then
        ui.title(skinTitle(number,tr),x,y,w)
        local pick=assignments[number]
        if guest() then pick=memberAt(number).skin end
        ui.button("default",skinText(nil,tr),x,y+54,w,39,not pick and "selected" or "row")
        ui.button("random",skinText("random",tr),x,y+101,w,39,pick=="random" and "selected" or "row")
        ui.button("select",tr("Select skin","Wybierz skin"),x,y+148,w,39,pick and pick~="random" and "selected" or "row")
        return
    end
    ui.title(tr("Player skins","Skiny graczy"),x,y,w)
    ui.checkbox("randomAll",tr("Random skins for guests","Losowe skiny dla gości"),x,y+50,w,36,randomSkins,not guest())
    for i=1,4 do
        local row=memberAt(i)
        local top=y+96+(i-1)*47
        local value=skinText(i>1 and effective(i,row),tr)
        local own=row and row.skin and not locked(i)
        ui.label(skinTitle(i,tr),x,top,168,own and 22 or 39,ui.white,1)
        if own then ui.label(tr("Guest choice","Wybór gościa"),x,top+21,168,18,ui.soft,0.88,"left","default") end
        if editable(i,row) then
            ui.button(i,value,x+172,top,w-172,39,"row")
        else
            ui.label(value,x+172,top,w-172,39,ui.soft,1,"center")
        end
    end
    ui.rule(x+8,y+287,w-16)
    if guest() then
        local hint=assignedByHost(tr) or tr("Choose your own skin","Wybierz swój skin")
        ui.label(hint,x,y+300,w,37,ui.soft,1,"center")
    else
        ui.button("reset",tr("Restore defaults","Przywróć domyślne"),x,y+300,w,37,"row")
    end
end

local function setPick(number,pick)
    if guest() then
        triggerServerEvent("dyom:lobbySkin",resourceRoot,pick)
    elseif lobby then
        triggerServerEvent("dyom:assignLobbySkin",resourceRoot,number,pick)
    else
        assignments[number]=pick or nil
    end
    skinMenu.number=nil
end

function C.chooseSkin(id)
    local menu=skinMenu
    local number=menu.number
    if id=="back" then
        if number then menu.number=nil else C.closeSkins() end
    elseif id=="randomAll" and not guest() then
        randomSkins=not randomSkins
        if lobby then triggerServerEvent("dyom:randomGuestSkins",resourceRoot,randomSkins) end
    elseif id=="reset" and not guest() then
        assignments,randomSkins={},false
        if lobby then triggerServerEvent("dyom:assignLobbySkin",resourceRoot,"reset") end
    elseif type(id)=="number" and editable(id,memberAt(id)) then
        menu.number=id
    elseif number and (id=="default" or id=="random") then
        setPick(number,id=="random" and "random" or false)
    elseif number and id=="select" then
        local pick=effective(number,memberAt(number))
        local custom=type(pick)=="table" and pick.customModel
        local preview=DyomAssetPreview
        menu.preview=preview.browse(DyomMenuUI.tr("Player skins","Skiny graczy"),"ped",preview.skins(),
            type(pick)=="number" and pick or 0,function(item)
                if skinMenu==menu and menu.number==number then
                    setPick(number,item.customModel and {customModel=item.customModel} or item.model)
                end
            end,function() menu.preview=nil end,{customModel=custom,catalog=catalog})
    end
end

local function updatePlayers(excluded)
    local skip={[localPlayer]=true}
    for _,row in ipairs(members) do if row.player then skip[row.player]=true end end
    players={}
    for _,p in ipairs(getElementsByType("player")) do
        if p~=excluded and not skip[p] then players[#players+1]=p end
    end
    table.sort(players,function(a,b) return name(a):lower()<name(b):lower() end)
    if player==excluded or skip[player] or not isElement(player) then player=nil end
end

function C.selectMission(row)
    if lobby and lobby.key~=row.key then return false end
    mission=row
    return true
end
function C.picking() return picker~=nil end

function C.open()
    picker,message,confirm=nil,nil,nil
    updatePlayers()
    triggerServerEvent("dyom:requestList",resourceRoot,"coop")
end

function C.reset()
    snowDefault=false
    missions,players,members={},{},{}
    lobby,mission,player,randomSkins,guestStatus=nil,nil,nil,false,nil
    picker,message,confirm=nil,nil,nil
    C.closeSkins()
    assignments,catalog={},nil
end

function C.removeMission(key)
    if mission and mission.key==key then mission=nil end
    if catalog and catalog.key==key then
        C.closeSkins()
        selectCatalog(nil)
    end
    for i,row in ipairs(missions) do
        if row.key==key then table.remove(missions,i); break end
    end
end

function C.back()
    if picker then picker=nil; return true end
    if confirm then confirm=nil; return true end
    return false
end

addEvent("dyom:coopList",true)
addEventHandler("dyom:coopList",resourceRoot,function(rows)
    missions={{key=NEW,name=DyomMenuUI.tr("New mission","Nowa misja"),
        note=DyomMenuUI.tr("Only for Design together","Tylko dla Design together")}}
    for _,row in ipairs(rows or {}) do missions[#missions+1]=row end
    local key=mission and mission.key
    mission=nil
    for _,row in ipairs(missions) do
        if row.key==key then mission=row; break end
    end
end)

addEvent("dyom:lobby",true)
addEventHandler("dyom:lobby",resourceRoot,function(rows,info,personalSnow)
    if personalSnow~=nil then snowDefault=personalSnow==true end
    local wasGuest=guest()
    if not info or not lobby or lobby.host~=info.host then guestStatus=nil end
    if (lobby and (not info or lobby.host~=info.host)) or (not lobby and info and info.host~=localPlayer) then
        C.closeSkins()
        assignments,randomSkins,catalog={},false,nil
    end
    members,lobby=rows or {},info
    if lobby then
        assignments,randomSkins=lobby.assignments or {},lobby.randomSkins==true
        if skinMenu and skinMenu.number then
            local n=skinMenu.number
            local row=memberAt(n)
            if not editable(n,row) then C.closeSkins() end
        end
    end
    message,confirm=nil,nil
    if guest() or (picker=="mission" and lobby) then picker=nil end
    if DyomHome.refreshLegacyLobby then DyomHome.refreshLegacyLobby() end
    if DyomHome.coopOpen() then updatePlayers() end
    if guest() and not wasGuest then DyomHome.joinedCoop() end
end)

addEventHandler("dyom:legacyRandomStatus",resourceRoot,function(host,code,attempt,total)
    if guest() and lobby.host==host then
        guestStatus=DyomRandom.translate(code,attempt,total)
    end
end)

addEvent("dyom:coopError",true)
addEventHandler("dyom:coopError",resourceRoot,function(code)
    message=code
    if DyomHome.legacyOpen() then DyomHome.legacyError(C.errorText(code)) end
end)
for _,event in ipairs({"onClientPlayerJoin","onClientPlayerChangeNick","onClientPlayerQuit"}) do
    addEventHandler(event,root,function()
        if DyomHome.coopOpen() then updatePlayers(eventName=="onClientPlayerQuit" and source or nil) end
    end)
end

local errors={
    unavailable={"Player unavailable.","Gracz niedostępny."},
    busy={"Players must be available and on foot.","Gracze muszą być dostępni i poza pojazdem."},
    taken={"Player already in a lobby.","Gracz jest już w lobby."},
    locked={"Cancel the lobby to change missions.","Anuluj lobby, aby zmienić misję."},
    full={"Lobby full.","Lobby jest pełne."},
    missing={"Mission unavailable.","Misja niedostępna."},
    invite={"Choose a mission and a player.","Wybierz misję i gracza."},
    wait={"Waiting for a player to accept.","Poczekaj na przyjęcie zaproszenia."},
    sent={"Sending invitation...","Wysyłanie zaproszenia..."},
    designtwo={"Only two players can design together.","Design together jest dla dwóch graczy."},
    designmenu={"Both players must be in the main menu.","Obaj gracze muszą być w menu głównym."},
    private={"Publish your mission before inviting players.","Opublikuj misję przed zaproszeniem graczy."},
    designonly={"A new mission can only be designed.","Nowa misja działa tylko z Design together."},
    designlegacy={"Original DYOM missions cannot be edited.","Misji z DYOM nie można edytować."},
    starting={"Starting mission...","Uruchamianie misji..."}
}

local function list()
    return picker=="mission" and missions or players
end

local function legacyLobby()
    return lobby and (lobby.key=="legacy-random:online" or lobby.key:match("^legacy:"))
end

-- the host of a lobby for one of our own missions can design it with the guest
local function designLobby()
    return lobby and not guest() and not legacyLobby()
end

function C.height()
    if picker then return 156+49*math.max(1,math.min(perPage,#list())) end
    if not lobby then return 372 end
    return (guest() and 349 or 443)+36*#members+(legacyLobby() and 44 or 0)+(designLobby() and 45 or 0)
end

local function drawPicker(ui,x,y)
    local tr,label,button,w=ui.tr,ui.label,ui.button,ui.width
    local rows=list()
    local pages=math.max(1,math.ceil(#rows/perPage))
    page=math.min(page,pages)
    local title=picker=="mission" and tr("Choose a mission","Wybierz misję") or tr("Choose a player","Wybierz gracza")
    ui.title(title,x,y,w)
    if pages>1 then
        button("prev","<",x,y+48,44,32,"row")
        button("next",">",x+w-44,y+48,44,32,"row")
    end
    label(page.." / "..pages,x+48,y+48,w-96,32,ui.soft,1,"center")
    if #rows==0 then
        label(picker=="mission" and tr("No saved missions","Brak zapisanych misji") or tr("No other players","Brak innych graczy"),
            x,y+95,w,36,ui.soft,1,"center")
    end
    for i=1,perPage do
        local row=rows[(page-1)*perPage+i]
        if not row then break end
        local top=y+92+(i-1)*49
        -- Bind to the item itself so a join or quit cannot redirect a click.
        local active=button({item=row},"",x,top,w,43,(row==mission or row==player) and "pick" or "row")
        if picker=="mission" then
            label(row.name,x+12,top+1,w-24,23,active and ui.ink or ui.white,1)
            label(row.note or (row.published==false and tr("Private draft","Prywatny szkic") or row.author or "?").."   ·   "..tr("Objectives","Cele").." "..(row.count or 0),x+12,top+22,w-24,19,ui.soft,0.9,"left","default")
        else
            label(name(row),x+12,top,w-24,43,active and ui.ink or ui.white,1)
        end
    end
end

function C.errorText(code)
    return DyomMenuUI.tr(unpack(errors[code] or errors.unavailable))
end

function C.joinedCount()
    local joined=1
    for _,row in ipairs(members) do if row.joined then joined=joined+1 end end
    return joined
end

function C.roster()
    return lobby,members
end

function C.snowMode()
    if lobby then return lobby.snowMode==true end
    return snowDefault
end

function C.toggleSnow()
    if not guest() then triggerServerEvent("dyom:snowMode",resourceRoot,not C.snowMode()) end
end

function C.inLobby(p)
    if lobby and lobby.host==p then return true end
    for _,row in ipairs(members) do if row.player==p then return true end end
    return false
end

function C.inviteLegacy(key,target)
    if guest() or C.inLobby(target) then return "taken" end
    if not isElement(target) or target==localPlayer then return "unavailable" end
    if lobby then
        if not (lobby.key:match("^legacy:") or lobby.key=="legacy-random:online")
            or key and lobby.key~=key then return "locked" end
        key=lobby.key
    end
    selectCatalog(key or "legacy-random:online")
    triggerServerEvent("dyom:invite",resourceRoot,key or "legacy-random:online",target,randomSkins==true,assignments)
    return "sent"
end

function C.rosterHeight() return 46+(1+#members)*36+8 end

local function status(ui,row)
    local tr=ui.tr
    if not row.joined then return tr("Invited","Zaproszono"),ui.soft end
    return tr("Joined","Dołączył").."  ·  "..row.number,ui.green
end

-- One player of the lobby: a green light when in, the name (with a chosen skin) and what they are.
local function member(ui,x,y,w,h,title,text,color,joined)
    ui.box("inset",x,y,w,h)
    if joined then ui.box("online",x+12,y+h/2-4,8,8) end
    ui.label(title,x+(ui.classic() and 12 or 30),y,w-200,h,ui.white,1)
    ui.label(text,x+w-172,y,160,h,color,0.92,"right")
end

-- rows of the lobby, used by every page that shows one
local function drawMembers(ui,x,y,w,h,step)
    local tr=ui.tr
    member(ui,x,y,w,h,name(lobby and lobby.host or localPlayer),tr("Host","Gospodarz"),ui.star,true)
    for i,row in ipairs(members) do
        local pick=row.joined and effective(row.number,row)
        local text,color=status(ui,row)
        member(ui,x,y+i*step,w,h,name(row.player)..(pick and "  ("..skinText(pick,tr)..")" or ""),text,color,row.joined)
    end
end

function C.drawRoster(ui,x,top,width)
    local w=width or ui.width
    ui.box("panel",x,top,w,C.rosterHeight())
    ui.label("Lobby",x+12,top+6,w-120,32,ui.white,1)
    ui.label(C.joinedCount().." / 4",x+w-92,top+6,80,32,ui.star,1,"right")
    drawMembers(ui,x+10,top+42,w-20,32,36)
end

function C.draw(ui,x,y)
    local tr,label,button,w=ui.tr,ui.label,ui.button,ui.width
    local bottom=y+C.height()
    ui.back(bottom)
    if picker then return drawPicker(ui,x,y) end
    local joined=C.joinedCount()
    local hosting=not guest()
    ui.title(tr("Co-op","Kooperacja"),x,y,w)
    local function option(title,id,value,offset,enabled)
        label(title,x,y+offset,150,37,ui.white,1.08)
        local custom=id=="mission" and mission or id=="player" and player
        if enabled then button(id,value,x+154,y+offset,w-154,37,custom and "value" or "row")
        else label(value,x+154,y+offset,w-154,37,ui.soft,1.07,"center") end
    end
    option(tr("Mission","Misja"),"mission",lobby and lobby.name or mission and mission.name or tr("Select mission","Wybierz misję"),46,not lobby)
    if hosting then
        option(tr("Player","Gracz"),"player",#members>=3 and tr("Lobby full","Lobby pełne")
            or player and name(player) or tr("Select player","Wybierz gracza"),90,#members<3)
    end
    local caption=assignedByHost(tr) or tr("Configure","Ustawienia")
    local new=(lobby and lobby.key or mission and mission.key)==NEW
    option(tr("Player skins","Skiny graczy"),"skins",new and "-" or caption,hosting and 134 or 90,not new)
    local top=y+(hosting and 183 or 138)
    if legacyLobby() then
        ui.checkbox("snow",tr("Snow Mode","Tryb śniegu"),x,top-4,w,34,C.snowMode(),hosting)
        top=top+44
    end
    C.drawRoster(ui,x,top)
    local errorText=errors[message]
    local hint=errorText and tr(unpack(errorText)) or guest() and tr("Waiting for the host","Oczekiwanie na gospodarza")
        or joined==1 and #members>0 and tr(unpack(errors.wait)) or ""
    local design=designLobby()
    local actions=bottom-(design and 174 or lobby and 129 or 98)
    local status=guestStatus or hosting and (DyomRandom.loading or message=="starting") and DyomRandom.message
    label(status or hint,x,hosting and actions-32 or bottom-116,w,26,status and ui.gold or ui.soft,1,"center")
    if hosting then
        local half=(w-8)/2
        button("invite",tr("Invite","Zaproś"),x,actions,half,37,"row")
        if DyomRandom.loading then ui.loading(x+half+8,actions,half,37)
        else button("start",tr("Start co-op","Rozpocznij"),x+half+8,actions,half,37,joined>1 and not new and "main" or "row") end
        if design then button("design",tr("Design together (2 players)","Design together (2 graczy)"),x,actions+45,w,37,joined==2 and "main" or "row") end
    end
    if lobby then
        local leave=hosting and tr("Cancel lobby","Anuluj lobby") or tr("Leave lobby","Opuść lobby")
        button("leave",confirm and tr("Confirm","Potwierdź") or leave,x,bottom-84,w,25,"link")
    end
end

function C.choose(id)
    local confirmed=confirm
    confirm,message=nil,nil
    if picker then
        if type(id)=="table" then
            for _,row in ipairs(list()) do
                if row==id.item then
                    if picker=="mission" then mission=row else player=row end
                    picker=nil
                    return
                end
            end
        elseif id=="next" or id=="prev" then
            page=(page-1+(id=="next" and 1 or -1))%math.max(1,math.ceil(#list()/perPage))+1
        end
        return
    end
    if id=="leave" and lobby then
        if not confirmed then confirm=true; return end
        triggerServerEvent("dyom:leaveLobby",resourceRoot)
    elseif id=="skins" then C.openSkins(mission and mission.key)
    elseif guest() then return
    elseif (id=="mission" and not lobby) or (id=="player" and #members<3) then
        picker,page=id,1
        for i,row in ipairs(list()) do
            if row==mission or row==player then page=math.ceil(i/perPage); break end
        end
    elseif id=="snow" and legacyLobby() then C.toggleSnow()
    elseif id=="invite" then
        if #members>=3 then message="full"; return end
        local key=lobby and lobby.key or mission and mission.key
        if not key or not isElement(player) then message="invite"; return end
        if not lobby and mission.published==false then message="private"; return end
        message="sent"
        selectCatalog(key)
        triggerServerEvent("dyom:invite",resourceRoot,key,player,randomSkins==true,assignments)
    elseif id=="design" and designLobby() then
        if C.joinedCount()<2 then message="wait"
        elseif #members>1 then message="designtwo"
        else message="starting"; triggerServerEvent("dyom:designStart",resourceRoot) end
    elseif id=="start" then
        for _,row in ipairs(members) do
            if row.joined then
                DyomRandom.dismissError()
                message="starting"
                triggerServerEvent("dyom:startCoop",resourceRoot)
                return
            end
        end
        message=lobby and "wait" or "invite"
    end
end

-- Wide layout for the integrated lobby. The picker, skin permissions and
-- actions are shared with the keyboard-style menu and the Legacy lobby.
function C.drawLobby(ui)
    local tr,label,button=ui.tr,ui.label,ui.button
    local x,y=ui.panel(1024,682,0)
    DyomMenuLibrary.tabs(x,y,1024,true)
    local top=y+114
    ui.box("panel",x,top,480,504)
    ui.box("panel",x+492,top,532,504)
    local hosting=not guest()
    local key=lobby and lobby.key or mission and mission.key
    local new=key==NEW
    label(tr("Configuration","Konfiguracja"),x+18,top+10,444,36,ui.white,1.2)
    ui.rule(x+1,top+54,478)
    local function option(title,id,text,at,enabled,chosen)
        label(title,x+18,top+at,444,24,ui.soft,1,"left","default")
        if enabled then ui.select(id,text,x+18,top+at+28,444,40)
        else
            ui.box("inset",x+18,top+at+28,444,40)
            label(text,x+30,top+at+28,420,40,chosen and ui.white or ui.soft,1)
        end
    end
    option(tr("Mission","Misja"),"mission",lobby and lobby.name or mission and mission.name or tr("Select mission","Wybierz misję"),68,not lobby,true)
    local about=mission and not lobby and (mission.note or (mission.author or "")
        ..(#(mission.tags or {})>0 and "  ·  "..ui.capital(table.concat(mission.tags,", ")) or "")) or ""
    label(about,x+18,top+138,444,22,ui.soft,0.92,"left","default")
    if hosting then
        option(tr("Player","Gracz"),"player",#members>=3 and tr("Lobby full","Lobby pełne")
            or player and name(player) or tr("Select player","Wybierz gracza"),168,#members<3)
    end
    option(tr("Player skins","Skiny graczy"),"skins",new and "—" or assignedByHost(tr) or tr("Configure","Ustawienia"),hosting and 252 or 168,not new)
    if legacyLobby() then
        ui.checkbox("snow",tr("Snow Mode","Tryb śniegu"),x+14,top+336,444,36,C.snowMode(),hosting)
    end
    local joined=C.joinedCount()
    local right=x+510
    label("Lobby",right,top+10,340,36,ui.white,1.2)
    label(joined.." / 4",right+396,top+10,100,36,ui.star,1.1,"right")
    ui.rule(x+493,top+54,530)
    drawMembers(ui,right,top+70,496,46,54)
    for i=#members+1,3 do
        ui.box("inset",right,top+70+i*54,496,46)
        label(tr("Free place","Wolne miejsce"),right+(ui.classic() and 12 or 30),top+70+i*54,300,46,ui.dim,1,"left","default")
    end
    if hosting then
        button("invite",tr("Invite","Zaproś"),right,top+444,244,42,"row")
        if DyomRandom.loading then ui.loading(right+252,top+444,244,42)
        else button("start",tr("Start co-op","Rozpocznij"),right+252,top+444,244,42,joined>1 and not new and "main" or "row") end
        if designLobby() then button("design",tr("Design together (2 players)","Design together (2 graczy)"),right,top+394,496,42,joined==2 and "main" or "row") end
    end
    local hint=guestStatus or hosting and (DyomRandom.loading or message=="starting") and DyomRandom.message
        or errors[message] and C.errorText(message) or guest() and tr("Waiting for the host","Oczekiwanie na gospodarza")
        or joined==1 and #members>0 and C.errorText("wait") or ""
    label(hint,right,top+(hosting and designLobby() and 346 or 398),496,40,errors[message] and message~="sent" and message~="starting" and ui.danger or ui.star,1,"center")
    local foot=y+632
    ui.rule(x-15,foot,1054)
    button("back","←  "..tr("Back to main menu","Wróć do menu głównego"),x,foot+9,210,34,"row")
    if lobby then
        local leave=hosting and tr("Cancel lobby","Anuluj lobby") or tr("Leave lobby","Opuść lobby")
        button("leave",confirm and tr("Confirm","Potwierdź") or leave,x+844,foot+9,180,34,"danger")
    end
end
