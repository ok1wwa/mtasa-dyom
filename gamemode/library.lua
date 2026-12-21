-- Mission browsers over the panorama. The editor keeps its own file dialogs.
DyomMenuLibrary={}
local L,ui=DyomMenuLibrary,DyomMenuUI
local state,cache
local perPage,height=5,486
local filterWidth=154

local function filter()
    local b=state
    local q=utf8.lower(guiGetText(b.search))
    b.rows,b.selected,b.message,b.popup={},nil,nil,nil
    for _,row in ipairs(b.all or {}) do
        if (not b.mine or b.account==row.author) and
            utf8.lower((row.name or "").." "..(row.author or "")):find(q,1,true) then
            b.rows[#b.rows+1]=row
        end
    end
    b.page=math.min(b.page,math.max(1,math.ceil(#b.rows/perPage)))
end

local function refresh()
    triggerServerEvent(state.legacy and "dyom:legacyRequest" or "dyom:requestList",resourceRoot,"home")
end

function L.open(id,account)
    local legacy=id=="legacy"
    local b={legacy=legacy,account=account,mine=false,page=1,rows={}}
    state=b
    if legacy then DyomRandom.dismissError() end
    if not legacy then
        local unit=ui.scale
        local x,y=(ui.screenWidth-ui.width)/2,ui.top(height,162)
        b.search=guiCreateEdit((x+98)*unit,(y+51)*unit,(ui.width-98-filterWidth-8)*unit,34*unit,"",false)
        guiEditSetMaxLength(b.search,64)
        addEventHandler("onClientGUIChanged",b.search,function()
            b.page=1
            filter()
        end,false)
        b.all=cache
        filter()
    end
    refresh()
end

local function dropOnlineSearch(b)
    local o=b and b.online
    if o and o.box then
        if isElement(o.box) then destroyElement(o.box) end
        if o.timer and isTimer(o.timer) then killTimer(o.timer) end
        o.box,o.timer=nil,nil
    end
end

function L.close(reset)
    dropOnlineSearch(state)
    if state and state.search then destroyElement(state.search) end
    state=nil
    if reset then cache=nil end
end

local menuWidth,menuHeight=160,36
local function dismiss()
    if not state or not state.popup then return false end
    state.popup,state.message=nil,nil
    return true
end

function L.context(id,x,y)
    local b=state
    dismiss()
    if not b or b.picking or type(id)~="table" then return end
    for i=(b.page-1)*perPage+1,b.page*perPage do
        local row=b.rows[i]
        if row and row==id.item then
            if b.legacy then
                DyomRandom.dismissError()
                if not b.manage or not row.filename then
                    b.message=DyomHome.legacyDeleteText("denied")
                    return true
                end
            elseif not row.canDelete then
                b.message=ui.tr("You cannot delete this mission.","Nie możesz usunąć tej misji.")
                return true
            end
            b.selected,b.message=row,nil
            b.popup={x=math.min(x/ui.scale,ui.screenWidth-menuWidth-6),
                     y=math.min(y/ui.scale,ui.screenHeight-menuHeight-6)}
            return true
        end
    end
end

function L.popupClick(x,y)
    local p=state and state.popup
    if not p then return false end
    x,y=x/ui.scale-p.x,y/ui.scale-p.y
    if x>=0 and x<menuWidth and y>=0 and y<menuHeight then
        dyomInterfaceClick()
        L.choose("delete")
    else dismiss() end
    return true
end

function L.visible(visible)
    if not visible then dismiss() end
    if state and state.search then guiSetVisible(state.search,visible) end
    if state and state.online and isElement(state.online.box) then guiSetVisible(state.online.box,visible) end
end

function L.back()
    if dismiss() then return true end
    if state and state.online and not state.picking then
        dropOnlineSearch(state)
        state.online,state.selected,state.page=nil,nil,state.online.localPage or 1
        return true
    end
    if not state or not state.picking then return false end
    state.picking,state.page=nil,state.previous
    return true
end

addEvent("dyom:homeList",true)
addEventHandler("dyom:homeList",resourceRoot,function(rows)
    cache=rows
    if not state or state.legacy then return end
    state.all=rows
    filter()
end)

-------------------------------------------------------------------------------
-- DYOM website browser (Legacy page > Browse online): mission names from the website's list pages, read by the
-- server (or by this game when the server has no internet, client/legacy_random.lua). Choosing a name downloads
-- that mission and plays it (a co-op lobby plays it together). One website page holds many missions; they are
-- shown a few at a time, and paging past the last ones reads the next website page.
-------------------------------------------------------------------------------
local function requestOnline(page,atEnd)
    local o=state and state.online
    if not o or o.search then return end
    o.want,o.loading,o.err,o.atEnd=page,true,nil,atEnd
    triggerServerEvent("dyom:legacyOnlineList",resourceRoot,page)
end

-- Search by name: typing waits a moment (or Enter) and asks the server, which uses the website's own search or,
-- without one, the names of the pages read so far. An empty box shows the website's list again.
local function search(query,again)
    local b=state
    local o=b and b.online
    if not o then return end
    local key
    query,key=DyomSite.searchKey(query)
    if not query then
        if o.search then
            o.search,o.note,o.err,o.loading,o.want=nil,nil,nil,false,o.site
            o.rows,b.page,b.selected=o.siteRows or {},o.sitePage or 1,nil
        end
        return
    end
    if o.search==query and not again then return end
    if not o.search then o.sitePage=b.page end
    o.search,o.want,o.loading,o.err,o.note=query,key,true,nil,nil
    o.rows,b.page,b.selected={},1,nil
    triggerServerEvent("dyom:legacyOnlineSearch",resourceRoot,query)
end

local function createSearchBox(o)
    local box=guiCreateEdit(0,0,10,10,"",false)
    guiEditSetMaxLength(box,40)
    o.box,o.boxAt=box,nil
    addEventHandler("onClientGUIChanged",box,function()
        if o.timer and isTimer(o.timer) then killTimer(o.timer) end
        o.timer=setTimer(function() o.timer=nil; if isElement(box) then search(guiGetText(box)) end end,700,1)
    end,false)
    addEventHandler("onClientGUIAccepted",box,function()
        if o.timer and isTimer(o.timer) then killTimer(o.timer) end
        o.timer=nil
        search(guiGetText(box))
    end,false)
end

-- the box follows the panel (the classic look puts it at the left)
local function placeSearchBox(o,x,y,w,h)
    if not isElement(o.box) then return end
    local at=x..":"..y..":"..w
    if o.boxAt==at then return end
    o.boxAt=at
    local unit=ui.scale
    guiSetPosition(o.box,x*unit,y*unit,false)
    guiSetSize(o.box,w*unit,h*unit,false)
end

function L.openOnline()
    local b=state
    if not b or not b.legacy then return end
    b.online={site=1,rows={},localPage=b.page}
    b.page,b.selected,b.popup=1,nil,nil
    createSearchBox(b.online)
    requestOnline(1)
end
L._search=search

addEventHandler("dyom:legacyOnlineRows",resourceRoot,function(page,rows,pages,err)
    local o=state and state.online
    if not o or o.want~=page then return end
    o.loading=false
    if type(page)=="string" then
        -- search results
        o.rows,o.note=type(rows)=="table" and rows or {},err=="local" and "local" or nil
        o.err=#o.rows==0 and (err=="offline" and "offline" or "nomatch") or nil
        state.page,state.selected=1,nil
        return
    end
    if type(rows)~="table" or #rows==0 then
        o.err=err or "empty"
        return
    end
    o.site,o.rows,o.siteRows,o.pages=page,rows,rows,tonumber(pages) or o.pages
    state.selected=nil
    state.page=o.atEnd and math.max(1,math.ceil(#rows/perPage)) or 1
end)

local function onlinePage(dir)
    local b,o=state,state.online
    local pages=math.max(1,math.ceil(#o.rows/perPage))
    local nextPage=b.page+dir
    if nextPage>=1 and nextPage<=pages then
        b.page,b.selected=nextPage,nil
    elseif o.search then return
    elseif dir>0 and (not o.pages or o.site<o.pages) then requestOnline(o.site+1,false)
    elseif dir<0 and o.site>1 then requestOnline(o.site-1,true) end
end

local function playOnline(row)
    if not row or not row.id or DyomRandom.loading then return end
    DyomRandom.dismissError()
    DyomRandom.message=nil
    triggerServerEvent("dyom:legacyOnlinePlay",resourceRoot,row.id)
end

addEventHandler("dyom:legacyList",resourceRoot,function(rows,manage)
    if not state or not state.legacy then return end
    state.rows,state.message=rows,nil
    if not state.online then state.selected=nil end
    state.manage,state.popup=manage,nil
end)

addEventHandler("dyom:legacyDeleteResult",resourceRoot,function(code)
    if state and state.legacy then state.message=DyomHome.legacyDeleteText(code) end
end)

addEventHandler("dyom:lobby",resourceRoot,function(rows,info)
    if not state or not state.legacy then return end
    state.message=nil
    if not info then state.inviting=nil; return end
    if not state.inviting or info.host~=localPlayer then return end
    for _,row in ipairs(rows) do
        if row.player==state.inviting then
            state.inviting,state.player=nil,nil
            state.message=ui.tr("Invitation sent. Start from Co-op.","Wysłano zaproszenie. Uruchom w Kooperacji.")
            return
        end
    end
end)

addEventHandler("dyom:coopError",resourceRoot,function(code)
    if state and state.inviting then
        state.inviting=nil
        state.message=DyomCoop.errorText(code)
    end
end)

local function playerName(p)
    return isElement(p) and getPlayerName(p):gsub("#%x%x%x%x%x%x","") or "?"
end

function L.draw()
    local b,tr,w=state,ui.tr,ui.width
    local online=not b.picking and b.online
    local rows=b.picking or online and online.rows or b.rows
    local panelHeight=b.picking and 190+40*math.max(1,math.min(#rows,perPage)) or height
    local lobby,members=DyomCoop.roster()
    if b.legacy and not b.picking then panelHeight=panelHeight+62+24*#members+(online and 0 or 37) end
    local x,y=ui.panel(w,panelHeight)
    local pages=math.max(1,math.ceil(#rows/perPage))
    b.page=math.min(b.page,pages)
    local title=b.picking and tr("Choose a player","Wybierz gracza") or online and tr("DYOM website","Strona DYOM")
        or b.legacy and "DYOM Legacy" or tr("Play missions","Graj w misje")
    ui.title(title,x,y,w)
    if online then
        ui.label(tr("Search","Szukaj"),x,y+51,94,34,ui.white,1.14)
        placeSearchBox(online,x+98,y+51,w-98,34)
    elseif b.legacy then
        local partner=isElement(b.player) and playerName(b.player)
        local partnerWidth=b.picking and w or w-162
        ui.button("player",partner or tr("Co-op partner","Partner do gry"),x,y+51,partnerWidth,34,partner and "value" or "row")
        if not b.picking then
            ui.checkbox("snow",tr("Snow Mode","Tryb śniegu"),x+w-154,y+51,154,34,DyomCoop.snowMode(),not lobby or lobby.host==localPlayer)
        end
    else
        ui.label(tr("Search","Szukaj"),x,y+51,94,34,ui.white,1.14)
        ui.checkbox("mine",tr("My missions","Moje misje"),x+w-filterWidth,y+51,filterWidth,34,b.mine,true)
    end
    if pages>1 then
        ui.button("prev","<",x,y+94,44,30,"row")
        ui.button("next",">",x+w-44,y+94,44,30,"row")
    end
    if online and online.search then
        local label=online.loading and tr("Searching...","Szukanie...")
            or (online.note=="local" and tr("Read pages","Wczytane strony") or tr("Results","Wyniki")).."  "..#rows
        if pages>1 then label=label.."  ·  "..b.page.."/"..pages end
        ui.label(label,x+48,y+94,w-96,30,ui.gold,1.08,"center")
    elseif online then
        -- the website page, and which part of it is shown
        local label=tr("Page","Strona").." "..online.site..(online.pages and (" / "..online.pages) or "")
        if pages>1 then label=label.."  ·  "..b.page.."/"..pages end
        ui.label(label,x+48,y+94,w-96,30,ui.gold,1.08,"center")
        local hasMore=b.page<pages or not online.pages or online.site<online.pages
        if pages==1 and (online.site>1 or hasMore) then
            ui.button("prev","<",x,y+94,44,30,"row")
            ui.button("next",">",x+w-44,y+94,44,30,"row")
        end
    else
        ui.label(b.page.." / "..pages,x+48,y+94,w-96,30,ui.gold,1.08,"center")
    end
    if #rows==0 then
        local empty=b.picking and tr("No other players","Brak innych graczy") or tr("No missions found","Nie znaleziono misji")
        if online then
            empty=online.loading and (online.search and tr("Searching the DYOM website...","Szukanie na stronie DYOM...")
                    or tr("Reading the DYOM website...","Wczytywanie strony DYOM..."))
                or online.err=="offline" and tr("The DYOM website cannot be reached.","Brak połączenia ze stroną DYOM.")
                or online.search and (online.note=="local"
                    and tr("No match in the pages read so far.","Brak wyników na wczytanych stronach.")
                    or tr("No mission with that name.","Brak misji o tej nazwie."))
                or tr("No missions on this page.","Brak misji na tej stronie.")
        end
        ui.label(empty,x,y+130,w,36,ui.soft,1.15,"center")
    elseif online and online.loading and not online.search then
        ui.label(tr("Reading the DYOM website...","Wczytywanie strony DYOM..."),x,y+94,w,30,ui.gold,1.08,"center")
    end
    for i=1,perPage do
        local row=rows[(b.page-1)*perPage+i]
        if not row then break end
        local top=y+130+(i-1)*40
        local selected=b.picking and b.player==row or b.selected==row
        local active=ui.button({item=row},"",x,top,w,36,selected and "selected" or "row")
        local color=active and ui.ink or ui.itemColor()
        ui.label(b.picking and playerName(row) or row.name,x+8,top,(b.picking or online) and w-16 or 236,36,color,1.1)
        if not b.picking and not online then
            ui.label(row.error and tr("Error","Błąd") or row.author or "?",x+248,top,w-256,36,
                active and ui.ink or ui.soft,1,"right")
        end
    end
    if online then
        -- names only: choose one, then Download & play (or choose it again)
        local row=b.selected
        local status=DyomRandom.message
        local hint=row and (row.name.."  ·  #"..row.id) or tr("Choose a mission","Wybierz misję")
        ui.label(status or b.message or hint,x,y+331,w,26,DyomRandom.loading and ui.gold or status and tocolor(255,169,137) or ui.soft,1,"center")
        local step=(w+10)/2
        if DyomRandom.loading then ui.loading(x,y+361,step-10,32)
        else ui.button("onlinePlay",tr("Download & play","Pobierz i graj"),x,y+361,step-10,32,"main") end
        ui.button("onlineRefresh",tr("Refresh","Odśwież"),x+step,y+361,step-10,32,"row")
        DyomCoop.drawRoster(ui,x,y+441)
    elseif not b.picking then
        local row=b.selected
        local hint=row and (row.error or (tr("Objectives","Cele").."  "..(row.count or 0)))
            or b.legacy and tr("No selection invites to a random mission","Bez wyboru zapraszasz do losowej misji")
            or tr("Select a mission","Wybierz misję")
        if b.legacy and lobby and not row then hint=lobby.name end
        local status=b.legacy and DyomRandom.message
        local loading=b.legacy and DyomRandom.loading
        local color=loading and ui.gold or status and tocolor(255,169,137) or ui.soft
        ui.label(status or b.message or hint,x,y+331,w,26,color,1,"center")
        local function action(id,text,col,line)
            local step=(w+10)/2
            local left,top=x+col*step,y+361+line*37
            if loading and id=="random" then return ui.loading(left,top,step-10,32) end
            ui.button(id,text,left,top,step-10,32,id=="play" and "main" or "row")
        end
        action("play",tr("Play","Graj"),0,b.legacy and 0 or 1)
        action("refresh",tr("Refresh","Odśwież"),1,b.legacy and 0 or 1)
        if b.legacy then
            DyomCoop.drawRoster(ui,x,y+478)
            action("invite",tr("Invite","Zaproś"),0,1)
            action("skins",tr("Player skins","Skiny graczy"),1,1)
            action("online",tr("Browse online","Przeglądaj online"),0,2)
            action("random",tr("Random online","Losuj online"),1,2)
        else
            action("edit",tr("Edit","Edytuj"),1,0)
            action("new",tr("New","Nowa"),0,0)
        end
    end
    ui.back(y+panelHeight)
    if b.popup then
        local px,py=b.popup.x,b.popup.y
        dxDrawRectangle((px-4)*ui.scale,(py-4)*ui.scale,(menuWidth+8)*ui.scale,(menuHeight+8)*ui.scale,ui.ink)
        ui.rule(px,py-2,menuWidth)
        ui.button("delete",tr("Delete","Usuń"),px,py,menuWidth,menuHeight,"row")
    end
end

function L.choose(id)
    local b,tr=state,ui.tr
    if b.legacy then DyomRandom.dismissError() end
    local row=b.selected
    b.message=nil
    local online=not b.picking and b.online
    if type(id)=="table" then
        for _,item in ipairs(b.picking or online and online.rows or b.rows) do
            if item==id.item then
                if b.picking then
                    if isElement(item) then b.player=item end
                    L.back()
                elseif online then
                    -- choosing the chosen name again downloads it
                    if item==row then playOnline(item) else b.selected=item end
                elseif item==row then b.selected=nil
                else b.selected=item end
                return
            end
        end
    elseif online and (id=="prev" or id=="next") then
        onlinePage(id=="next" and 1 or -1)
    elseif id=="online" and b.legacy then L.openOnline()
    elseif online and id=="onlineRefresh" then
        if online.search then search(online.search,true)
        else requestOnline(online.site,false) end
    elseif online and id=="onlinePlay" then
        if row then playOnline(row) else b.message=tr("Choose a mission","Wybierz misję") end
    elseif id=="prev" or id=="next" then
        local pages=math.max(1,math.ceil(#(b.picking or b.rows)/perPage))
        b.page=(b.page-1+(id=="next" and 1 or -1))%pages+1
        if not b.picking then b.selected=nil end
    elseif id=="mine" and not b.legacy then
        b.mine,b.page=not b.mine,1
        filter()
    elseif id=="skins" and b.legacy then DyomCoop.openSkins("legacy:")
    elseif id=="snow" and b.legacy then DyomCoop.toggleSnow()
    elseif id=="player" then
        if L.back() then return end
        b.previous,b.page,b.picking=b.page,1,{}
        for _,p in ipairs(getElementsByType("player")) do
            if p~=localPlayer and not DyomCoop.inLobby(p) then table.insert(b.picking,p) end
        end
    elseif id=="refresh" then refresh()
    elseif id=="new" then
        if not DyomEditorApi.newFromLibrary() then b.message=tr("Check unsaved changes","Sprawdź niezapisane zmiany") end
    elseif id=="random" then DyomRandom.request()
    elseif id=="invite" and not isElement(b.player) then b.message=tr("Select a player","Wybierz gracza")
    elseif id=="delete" then
        if not b.popup or not row then return end
        b.popup=nil
        if b.legacy and b.manage and row.filename then
            triggerServerEvent("dyom:legacyDelete",resourceRoot,row.filename,row.digest)
        elseif not b.legacy and row.canDelete then
            triggerServerEvent("dyom:delete",resourceRoot,row.key,"home")
        end
    elseif row and row.error then b.message=row.error
    elseif id=="invite" then
        local code=DyomCoop.inviteLegacy(row and row.key,b.player)
        b.message=DyomCoop.errorText(code)
        if code=="sent" then b.inviting=b.player end
    elseif not row then b.message=tr("Select a mission","Wybierz misję")
    elseif id=="play" then
        triggerServerEvent(b.legacy and "dyom:legacyPlay" or "dyom:playSaved",resourceRoot,row.key)
    elseif id=="edit" then
        if not DyomEditorApi.loadMission(row.key) then b.message=tr("Check unsaved changes","Sprawdź niezapisane zmiany") end
    end
end
function L.isOpen() return state~=nil end
