-- Mission and player selection are local. Only the server can change the lobby.
DyomCoop={}
local C=DyomCoop
local missions,players,members={},{},{}
local lobby,mission,player,randomSkins
local picker,page,message,confirm,guestStatus
local perPage=6
local snowDefault=false
-- A partner's own pick of skin for the run (nil: the mission decides). The server keeps it per lobby member.
local mySkin,skinList

local function skins()
    if not skinList then
        skinList=getValidPedModels and getValidPedModels(false) or {}
        table.sort(skinList)
    end
    return skinList
end

local function skinText(id)
    if not id then return nil end
    local n=DyomSkinNames and DyomSkinNames[id]
    return n and (id.."  ·  "..n) or tostring(id)
end

local function stepSkin(dir)
    local list=skins()
    if #list==0 then return end
    local at
    for i,id in ipairs(list) do if id==mySkin then at=i; break end end
    if not at then at=dir>0 and 0 or #list+1 end
    at=(at-1+dir)%#list+1
    mySkin=list[at]
    triggerServerEvent("dyom:lobbySkin",resourceRoot,mySkin)
end

local function name(p)
    return isElement(p) and getPlayerName(p):gsub("#%x%x%x%x%x%x","") or "?"
end

local function guest()
    return lobby and lobby.host~=localPlayer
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

function C.open()
    picker,message,confirm=nil,nil,nil
    updatePlayers()
    triggerServerEvent("dyom:requestList",resourceRoot,"coop")
end

function C.reset()
    snowDefault=false
    missions,players,members={},{},{}
    lobby,mission,player,randomSkins,guestStatus=nil,nil,nil,false,nil
    picker,message,confirm,mySkin=nil,nil,nil,nil
end

function C.back()
    if picker then picker=nil; return true end
    if confirm then confirm=nil; return true end
    return false
end

addEvent("dyom:coopList",true)
addEventHandler("dyom:coopList",resourceRoot,function(rows)
    missions=rows or {}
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
    members,lobby=rows or {},info
    if lobby then randomSkins=lobby.randomSkins end
    -- the server's copy of this player's pick wins (a new lobby starts without one)
    mySkin=nil
    for _,row in ipairs(members) do
        if row.player==localPlayer then mySkin=row.skin end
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
    starting={"Starting mission...","Uruchamianie misji..."}
}

local function list()
    return picker=="mission" and missions or players
end

local function legacyLobby()
    return lobby and (lobby.key=="legacy-random:online" or lobby.key:match("^legacy:"))
end

function C.height()
    if picker then return 146+49*math.max(1,math.min(perPage,#list())) end
    if not lobby then return 372 end
    return (guest() and 312 or 406)+24*#members+(legacyLobby() and 44 or 0)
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
    label(page.." / "..pages,x+48,y+48,w-96,32,ui.gold,1.08,"center")
    if #rows==0 then
        label(picker=="mission" and tr("No saved missions","Brak zapisanych misji") or tr("No other players","Brak innych graczy"),
            x,y+95,w,36,ui.soft,1.15,"center")
    end
    for i=1,perPage do
        local row=rows[(page-1)*perPage+i]
        if not row then break end
        local top=y+92+(i-1)*49
        -- Bind to the item itself so a join or quit cannot redirect a click.
        local active=button({item=row},"",x,top,w,43,(row==mission or row==player) and "selected" or "row")
        if picker=="mission" then
            label(row.name,x+10,top,w-20,23,active and ui.ink or ui.white,1.1)
            label((row.author or "?").."   ·   "..tr("Objectives","Cele").." "..(row.count or 0),x+10,top+22,w-20,19,active and ui.ink or ui.soft,0.93)
        else
            label(name(row),x+10,top,w-20,43,active and ui.ink or ui.white,1.12)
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
    triggerServerEvent("dyom:invite",resourceRoot,key or "legacy-random:online",target,randomSkins==true)
    return "sent"
end

function C.drawRoster(ui,x,top)
    local tr,label,w,joined=ui.tr,ui.label,ui.width,C.joinedCount()
    ui.rule(x+8,top-5,w-16)
    label(("Lobby   %d / 4"):format(joined),x,top,w,27,ui.gold,1.12,"center")
    local function member(i,n,status,col)
        label(n,x+6,top+29+i*24,w-154,24,ui.white,1)
        label(status,x+w-146,top+29+i*24,140,24,col,1,"right")
    end
    member(0,name(lobby and lobby.host or localPlayer),tr("Host","Gospodarz"),ui.gold)
    for i,row in ipairs(members) do
        local shown=name(row.player)
        if row.skin then shown=shown.."  ("..skinText(row.skin)..")" end
        member(i,shown,row.joined and (tr("Joined","Dołączył").." · "..row.number) or tr("Invited","Zaproszono"),row.joined and ui.gold or ui.soft)
    end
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
        option(tr("Random skins","Losowe skiny"),"skins",randomSkins and tr("On","Wł.") or tr("Off","Wył."),134,true)
    else
        -- a partner picks their skin: < and > step through the skins, the middle goes back to the mission's choice
        label(tr("Skin","Skin"),x,y+90,150,37,ui.white,1.08)
        button("skinPrev","<",x+154,y+90,40,37,"row")
        button("skinDefault",skinText(mySkin) or tr("Mission default","Domyślny misji"),x+198,y+90,w-246,37,mySkin and "value" or "row")
        button("skinNext",">",x+w-44,y+90,44,37,"row")
    end
    local top=y+(hosting and 183 or 138)
    if legacyLobby() then
        ui.checkbox("snow",tr("Snow Mode","Tryb śniegu"),x,top-4,w,34,C.snowMode(),hosting)
        top=top+44
    end
    C.drawRoster(ui,x,top)
    local errorText=errors[message]
    local hint=errorText and tr(unpack(errorText)) or guest() and tr("Waiting for the host","Oczekiwanie na gospodarza")
        or joined==1 and #members>0 and tr(unpack(errors.wait)) or ""
    local actions=bottom-(lobby and 129 or 98)
    local status=guestStatus or hosting and (DyomRandom.loading or message=="starting") and DyomRandom.message
    label(status or hint,x,hosting and actions-32 or bottom-116,w,26,status and ui.gold or ui.soft,1,"center")
    if hosting then
        local half=(w-8)/2
        button("invite",tr("Invite","Zaproś"),x,actions,half,37,"row")
        if DyomRandom.loading then ui.loading(x+half+8,actions,half,37)
        else button("start",tr("Start co-op","Rozpocznij"),x+half+8,actions,half,37,joined>1 and "main" or "row") end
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
    elseif guest() then
        if id=="skinPrev" then stepSkin(-1)
        elseif id=="skinNext" then stepSkin(1)
        elseif id=="skinDefault" and mySkin then
            mySkin=nil
            triggerServerEvent("dyom:lobbySkin",resourceRoot,false)
        end
        return
    elseif (id=="mission" and not lobby) or (id=="player" and #members<3) then
        picker,page=id,1
        for i,row in ipairs(list()) do
            if row==mission or row==player then page=math.ceil(i/perPage); break end
        end
    elseif id=="snow" and legacyLobby() then C.toggleSnow()
    elseif id=="skins" then
        randomSkins=not randomSkins
        if lobby then triggerServerEvent("dyom:randomGuestSkins",resourceRoot,randomSkins) end
    elseif id=="invite" then
        if #members>=3 then message="full"; return end
        local key=lobby and lobby.key or mission and mission.key
        if not key or not isElement(player) then message="invite"; return end
        message="sent"
        triggerServerEvent("dyom:invite",resourceRoot,key,player,randomSkins==true)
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
