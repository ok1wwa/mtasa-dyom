-- Mission browsers over the panorama. The editor keeps its own file dialogs.
DyomMenuLibrary={}
local L,ui=DyomMenuLibrary,DyomMenuUI
local state,cache,lastBrowse
local perPage=5                 -- Legacy and the player picker
local width,browseHeight=1024,682
local listRows=9                -- missions on one page of the browser
local function selectMission(row)
    state.selected,state.details,state.description=row,nil,nil
    state.unavailable,state.pending,state.rating,state.scroll=nil,nil,0,0
    if state.memo and not state.prompt then guiSetText(state.memo,"") end
    if row then triggerServerEvent("dyom:missionDetails",resourceRoot,row.key,1) end
end

local function owned(row,b)
    return row.owned~=false and row.author==b.account
end

local function filter(keep)
    local b=state
    local q=utf8.lower(guiGetText(b.search))
    b.rows,b.message,b.popup={},nil,nil
    for _,row in ipairs(b.all or {}) do
        local text=(row.name or "").." "..(row.author or "").." "..table.concat(row.tags or {}," ")
        local matches=not b.tag
        for _,name in ipairs(row.tags or {}) do if name==b.tag then matches=true end end
        if matches and (not b.mine or owned(row,b)) and utf8.lower(text):find(q,1,true) then
            b.rows[#b.rows+1]=row
        end
    end
    table.sort(b.rows,function(a,c)
        if b.rated and a.rating~=c.rating then return (a.rating or 0)>(c.rating or 0) end
        if a.created~=c.created then return (a.created or 0)>(c.created or 0) end
        return a.key<c.key
    end)
    b.page=math.min(b.page,math.max(1,math.ceil(#b.rows/listRows)))
    if keep then
        for i,row in ipairs(b.rows) do
            if row.key==keep then
                b.page,b.selected=math.ceil(i/listRows),row
                return
            end
        end
    end
    selectMission(nil)
end

local function subpage(id)
    local b=state
    if b.search then guiSetVisible(b.search,not id and not b.hidden) end
    b.sub,b.message,b.popup,b.pending,b.drop=id,nil,nil,nil,nil
end

-- The review text: a native field drawn by ui.area. It is shown only while its place on the page is in view.
local function createMemo(b)
    b.memo=guiCreateEdit(0,0,20,20,"",false)
    ui.styleEdit(b.memo)
    guiEditSetMaxLength(b.memo,400)
    guiSetVisible(b.memo,false)
    -- the native field is one long line: a click puts the caret at the end instead of somewhere random
    addEventHandler("onClientGUIClick",b.memo,function() guiEditSetCaretIndex(b.memo,utf8.len(guiGetText(b.memo))) end,false)
end

local function placeMemo(x,y,w,h)
    local b,unit=state,ui.scale
    local at=x and x..":"..y..":"..w..":"..unit
    if b.memoAt==at then return end
    b.memoAt=at
    guiSetVisible(b.memo,at~=nil)
    if not at then return end
    guiSetPosition(b.memo,x*unit,y*unit,false)
    guiSetSize(b.memo,w*unit,h*unit,false)
end

function L.reviewPrompt(key,name,account)
    L.close()
    state={account=account,prompt=true,page=1,rows={},selected={key=key,name=name,published=true},rating=0}
    createMemo(state)
    subpage("write")
    guiFocus(state.memo)
    triggerServerEvent("dyom:missionDetails",resourceRoot,key,1)
end

local function refresh()
    triggerServerEvent(state.legacy and "dyom:legacyRequest" or "dyom:requestList",resourceRoot,"home")
end

function L.open(id,account)
    local legacy=id=="legacy"
    local b={legacy=legacy,account=account,mine=false,page=1,rows={},rating=0,scroll=0}
    state=b
    ui.fit()
    if legacy then DyomRandom.dismissError() end
    if not legacy then
        local unit=ui.scale
        local x,y=ui.panelLeft(width),ui.top(browseHeight,0)
        local previous=lastBrowse
        lastBrowse=nil
        if previous then
            b.page,b.mine,b.tag,b.rated=previous.page,previous.mine,previous.tag,previous.rated
        end
        b.search=guiCreateEdit((x+36)*unit,(y+123)*unit,436*unit,32*unit,previous and previous.query or "",false)
        ui.styleEdit(b.search)
        guiEditSetMaxLength(b.search,64)
        createMemo(b)
        addEventHandler("onClientGUIChanged",b.search,function()
            b.page=1
            filter()
        end,false)
        b.all=cache
        filter(previous and previous.selected)
        if b.selected then selectMission(b.selected) end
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

function L.close(reset,nextPage)
    -- Preserve the browser only when moving between the two Play tabs.
    -- The native edit box must be destroyed while the lobby is open.
    if nextPage=="coop" and state and state.search then
        local b=state
        lastBrowse={query=guiGetText(b.search),page=b.page,mine=b.mine,tag=b.tag,rated=b.rated,
            selected=b.selected and b.selected.key}
    elseif nextPage~="missions" then lastBrowse=nil end
    dropOnlineSearch(state)
    if state and state.search then destroyElement(state.search) end
    if state and state.memo then destroyElement(state.memo) end
    state=nil
    if reset then cache,lastBrowse=nil,nil end
end

local menuWidth,menuHeight=160,36
local function dismiss()
    if not state or not state.popup then return false end
    state.popup,state.message=nil,nil
    return true
end
local function rowsPerPage(b) return b.legacy and perPage or listRows end

function L.context(id,x,y)
    local b=state
    dismiss()
    if b then b.drop=nil end
    if not b or b.sub or b.picking or type(id)~="table" then return end
    local size=rowsPerPage(b)
    for i=(b.page-1)*size+1,b.page*size do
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
            if not b.legacy then selectMission(row) end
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
    if state then state.hidden=not visible end
    if not visible then dismiss(); if state then state.drop=nil end end
    if state and state.search then guiSetVisible(state.search,visible and not state.sub) end
    if state and state.memo and not visible then placeMemo(nil) end
    if state and state.online and isElement(state.online.box) then guiSetVisible(state.online.box,visible) end
end

function L.back()
    if dismiss() then return true end
    if state and state.drop then state.drop=nil; return true end
    if state and state.sub and not state.prompt then subpage(nil); return true end
    if state and state.online and not state.picking then
        dropOnlineSearch(state)
        state.online,state.selected,state.page=nil,nil,state.online.localPage or 1
        return true
    end
    if not state or not state.picking then return false end
    state.picking,state.page=nil,state.previous
    return true
end

-- The ID column: missions numbered by age, so a number does not change with the sorting.
local function numberRows(rows)
    local order={unpack(rows or {})}
    table.sort(order,function(a,b)
        if (a.created or 0)~=(b.created or 0) then return (a.created or 0)<(b.created or 0) end
        return a.key<b.key
    end)
    for i,row in ipairs(order) do row.number=i end
end

local function updateRows(rows)
    cache=rows
    numberRows(rows)
    if not state or state.legacy then return end
    if state.prompt then return end
    state.all=rows
    local key=state.selected and state.selected.key
    filter(key)
    if state.selected and not state.sub then
        -- the same mission again: fresh details, but a review being written stays
        triggerServerEvent("dyom:missionDetails",resourceRoot,key,state.details and state.details.page or 1)
    elseif state.sub and not state.selected then subpage(nil) end
end
addEvent("dyom:homeList",true)
addEventHandler("dyom:homeList",resourceRoot,updateRows)

local function unavailable(b)
    b.unavailable=ui.tr("Mission unavailable.","Misja niedostępna.")
    b.pending,b.details=nil,nil
end

addEvent("dyom:missionHidden",true)
addEventHandler("dyom:missionHidden",resourceRoot,function(key)
    DyomCoop.removeMission(key)
    if state and state.prompt and state.selected.key==key then unavailable(state) end
    for i,row in ipairs(cache or {}) do
        if row.key==key then
            table.remove(cache,i)
            updateRows(cache)
            break
        end
    end
end)

addEvent("dyom:missionDetails",true)
addEventHandler("dyom:missionDetails",resourceRoot,function(key,data)
    local b=state
    if not b or not b.selected or b.selected.key~=key then return end
    if data.mine and not b.details then
        if b.rating==0 then b.rating=data.mine.rating end
        if guiGetText(b.memo)=="" then guiSetText(b.memo,(data.mine.text:gsub("%s+"," "))) end
    end
    b.details,b.unavailable=data,nil
    if data.description then b.description=data.description; b.lines=nil end
end)

addEvent("dyom:libraryResult",true)
addEventHandler("dyom:libraryResult",resourceRoot,function(key,status)
    local b,tr=state,ui.tr
    if not b or not b.selected or b.selected.key~=key then return end
    if status=="unavailable" then return unavailable(b) end
    if not b.pending then return end
    b.pending=nil
    if status=="reviewed" and b.prompt then return DyomHome.closeReview() end
    if status=="reviewed" or status=="private" or status=="published" then
        subpage(nil)
        if status=="reviewed" then
            local scroll=b.scroll
            selectMission(b.selected)
            b.scroll=scroll
        end
    else
        b.message=status=="wait" and tr("Try again in a moment.","Spróbuj ponownie za chwilę.")
            or status=="checklist" and tr("Complete the checklist first.","Najpierw spełnij wszystkie warunki.")
            or tr("Could not save. Check the form and try again.","Nie udało się zapisać. Sprawdź dane.")
    end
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
    ui.styleEdit(box)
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
    local at=x..":"..y..":"..w..":"..ui.scale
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

local function drawLegacy()
    local b,tr,w=state,ui.tr,ui.classic() and ui.width or 628
    local online=not b.picking and b.online
    local rows=b.picking or online and online.rows or b.rows
    local lobby=DyomCoop.roster()
    local modern=not ui.classic()
    local function caps(text) return modern and utf8.upper(text) or text end
    local panelHeight=b.picking and 191+40*math.max(1,math.min(#rows,perPage))
        or (online and 417 or 501)+DyomCoop.rosterHeight()+58
    local pages=math.max(1,math.ceil(#rows/perPage))
    b.page=math.min(b.page,pages)
    local title=b.picking and tr("Choose a player","Wybierz gracza") or online and tr("DYOM website","Strona DYOM")
        or "DYOM Legacy"
    local x,y=ui.subpanel(title,w,panelHeight,not b.picking and (online and "dyom.gtagames.nl" or tr("Classic San Andreas missions","Klasyczne misje z San Andreas")) or nil)
    if online then
        if not modern then ui.label(tr("Search","Szukaj"),x,y+53,94,36,ui.white,1.14) end
        local left=modern and x or x+98
        placeSearchBox(online,left+(modern and 26 or 0),y+53,w-(left-x)-(modern and 26 or 0),36)
        ui.box("inset",left,y+53,w-(left-x),36)
        ui.icon("search",left+11,y+63,16,ui.soft)
        ui.edit(online.box,left+(modern and 26 or 0),y+53,w-(left-x)-(modern and 26 or 0),36,tr("Search online","Szukaj online"),nil,modern)
    else
        local partner=isElement(b.player) and playerName(b.player)
        local partnerWidth=b.picking and w or w-162
        ui.button("player",partner or caps(tr("Co-op partner: none","Partner do gry: brak")),x,y+53,partnerWidth,36,partner and "value" or "row")
        if not b.picking then
            ui.box("panel",x+w-152,y+53,152,36)
            ui.checkbox("snow",tr("Snow Mode","Tryb śniegu"),x+w-148,y+53,146,36,DyomCoop.snowMode(),not lobby or lobby.host==localPlayer)
        end
    end
    -- what the list shows on the left, its pages on the right
    local function pager(text,more)
        local gap=text=="" and 8 or 72
        if text~="" then ui.label(text,more and x+w-104 or x+w-80,y+97,more and 72 or 76,28,ui.star,1,more and "center" or "right") end
        if more then
            ui.button("prev","<",x+w-64-gap,y+97,32,28,"row")
            ui.button("next",">",x+w-32,y+97,32,28,"row")
        end
    end
    local part=pages>1 and b.page.." / "..pages or ""
    local caption
    if online and online.search then
        caption=online.loading and tr("Searching...","Szukanie...")
            or (online.note=="local" and tr("Read pages","Wczytane strony") or tr("Results","Wyniki")).."  "..#rows
        pager(part,pages>1)
    elseif online then
        -- the website page, and which part of it is shown
        caption=online.loading and tr("Reading the DYOM website...","Wczytywanie strony DYOM...")
            or tr("Page","Strona").." "..online.site..(online.pages and (" / "..online.pages) or "")
        local hasMore=b.page<pages or not online.pages or online.site<online.pages
        pager(part,pages>1 or online.site>1 or hasMore)
    else
        caption=b.picking and tr("Players on the server","Gracze na serwerze") or tr("Classic DYOM library","Biblioteka klasycznych misji")
        pager(b.page.." / "..pages,pages>1)
    end
    ui.label(caption,x,y+97,w-176,28,ui.soft,1,"left","default")
    ui.box("inset",x,y+131,w,2+40*(b.picking and math.max(1,math.min(#rows,perPage)) or perPage))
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
        ui.label(empty,x+10,y+133,w-20,36,ui.soft,1,"center")
    end
    local nameWidth=math.floor(w*0.60)
    for i=1,perPage do
        local row=rows[(b.page-1)*perPage+i]
        if not row then break end
        local top=y+132+(i-1)*40
        local selected=b.picking and b.player==row or b.selected==row
        local active=ui.button({item=row},"",x+1,top,w-2,40,selected and "pick" or "line")
        local color=active and ui.ink or ui.itemColor()
        ui.label(b.picking and playerName(row) or row.name,x+16,top,(b.picking or online) and w-32 or nameWidth-20,40,color,1)
        if not b.picking and not online then
            ui.label(row.error and tr("Error","Błąd") or row.author or "?",x+nameWidth,top,w-nameWidth-14,40,
                ui.soft,1,"right","default")
        end
        if modern and i<perPage and rows[(b.page-1)*perPage+i+1] then ui.rule(x+1,top+39,w-2) end
    end
    if online then
        -- names only: choose one, then Download & play (or choose it again)
        local row=b.selected
        local status=DyomRandom.message
        local hint=row and (row.name.."  ·  #"..row.id) or tr("Choose a mission","Wybierz misję")
        ui.label(status or b.message or hint,x,y+337,w,26,DyomRandom.loading and ui.gold or status and ui.danger or ui.soft,0.96,"center","default")
        local step=(w+10)/2
        if DyomRandom.loading then ui.loading(x,y+367,step-10,36)
        else ui.button("onlinePlay",caps(tr("Download & play","Pobierz i graj")),x,y+367,step-10,36,"main") end
        ui.button("onlineRefresh",caps(tr("Refresh","Odśwież")),x+step,y+367,step-10,36,"row")
        DyomCoop.drawRoster(ui,x,y+417,w)
    elseif not b.picking then
        local row=b.selected
        local hint=row and (row.error or (tr("Objectives","Cele").."  "..(row.count or 0)))
            or tr("No selection invites to a random mission","Bez wyboru zapraszasz do losowej misji")
        if lobby and not row then hint=lobby.name end
        local status,loading=DyomRandom.message,DyomRandom.loading
        local color=loading and ui.gold or status and ui.danger or ui.soft
        ui.label(status or b.message or hint,x,y+337,w,26,color,0.96,"center","default")
        local function action(id,text,col,line)
            local step=(w+10)/2
            local left,top=x+col*step,y+367+line*42
            if loading and id=="random" then return ui.loading(left,top,step-10,36) end
            ui.button(id,caps(text),left,top,step-10,36,id=="play" and "main" or "row")
        end
        action("play",tr("Play","Graj"),0,0)
        action("refresh",tr("Refresh","Odśwież"),1,0)
        DyomCoop.drawRoster(ui,x,y+501,w)
        action("invite",tr("Invite","Zaproś"),0,1)
        action("skins",tr("Player skins","Skiny graczy"),1,1)
        action("online",tr("Browse online","Przeglądaj online"),0,2)
        action("random",tr("Random online","Losuj online"),1,2)
    end
    ui.back(y+panelHeight,nil,caps(tr("Back","Wróć")))
end

local function chooseCommon(id)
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
                elseif not b.legacy then selectMission(item~=row and item or nil)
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
        local pages=math.max(1,math.ceil(#(b.picking or b.rows)/rowsPerPage(b)))
        b.page=(b.page-1+(id=="next" and 1 or -1))%pages+1
        if b.legacy and not b.picking then b.selected=nil end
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
function L.writing() return state and state.sub=="write" end

-- The play screen and lobby share tabs. Only the browser owns the native search box.
function L.tabs(x,y,w,coop)
    local tr=ui.tr
    local who=DyomHome.identity and DyomHome.identity()
    ui.title(tr("Play missions","Graj w misje"),x,y,w,150,who)
    if ui.classic() then ui.button("help",tr("Help (F9)","Pomoc (F9)"),x+w-140,y+3,104,30,"link")
    else
        ui.button("help",tr("Help (F9)","Pomoc (F9)"),x+w-136,y+3,98,28,"row")
        ui.button("back","×",x+w-28,y+3,28,28,"link")
    end
    ui.button("browse",tr("Browse missions","Lista misji"),x,y+55,160,36,coop and "row" or "main")
    ui.button("coop","",x+170,y+55,204,36,coop and "main" or "row")
    ui.label(tr("Co-op lobby","Lobby kooperacji"),x+178,y+55,138,36,ui.itemColor(),1,"center")
    ui.chip(DyomCoop.joinedCount().." / 4",x+364,y+73,"count",ui.star,"right")
    ui.rule(x-15,y+103,w+30)
end

-- The line above the bottom of the window: back on the left, a word of help or a message on the right.
function L.footer(x,y,w,message)
    local tr=ui.tr
    ui.rule(x-15,y,w+30)
    ui.button("back","←  "..tr("Back to main menu","Wróć do menu głównego"),x,y+9,ui.classic() and 240 or 210,34,"row")
    if message and message~="" then ui.label(message,x+250,y+9,w-250,34,ui.danger,1,"right")
    else ui.label(tr("Tip: Drafts are only visible to their author.","Szkice widzi tylko ich autor."),x+250,y+9,w-250,34,ui.soft,0.92,"right","default") end
end

local function day(stamp)
    if not stamp or stamp<=0 then return end
    local t=getRealTime(stamp)
    return ("%04d-%02d-%02d"):format(t.year+1900,t.month+1,t.monthday)
end

local function wrap(text,w)
    local lines={}
    for line in (text.."\n"):gmatch("(.-)\n") do
        for _,part in ipairs(ui.breaks(line,w)) do lines[#lines+1]=utf8.sub(line,part[1],part[2]) end
    end
    return lines
end

-- "4.5" with a star in the modern look
local function score(value,votes,x,y,w,h,color)
    local text=votes and votes>0 and ("%.1f"):format(value) or "—"
    if ui.icon("filled",x,y+h/2-7,13,ui.star) then x,w=x+19,w-19 end
    ui.label(text,x,y,w,h,color or ui.star,1)
end

-- The form for one's own review. Returns its height.
local function drawReviewForm(b,x,y,w,top,bottom)
    local tr=ui.tr
    ui.box("inset",x,y,w,162)
    ui.label(tr("Your rating","Twoja ocena"),x+12,y+6,w-170,30,ui.soft,1)
    for n=1,5 do
        local left=x+w-150+(n-1)*28
        ui.hit("rate"..n,left-4,y+6,28,30)
        local on=n<=b.rating or ui.over(left-4,y+6,28,30)
        if not ui.icon("filled",left,y+11,20,on and ui.star or ui.dim) then
            ui.label(n<=b.rating and "*" or "-",left-4,y+6,28,30,on and ui.star or ui.soft,1.2,"center")
        end
    end
    local h=70
    ui.area(b.memo,x+10,y+40,w-20,h,tr("Write a short review...","Napisz krótką recenzję..."))
    local shown=not b.hidden and not b.drop and y+40>=top and y+40+h<=bottom
    if shown then placeMemo(x+10,y+40,w-20,h) else placeMemo(nil) end
    if b.details and not b.pending then
        ui.button("post",b.details.mine and tr("Update review","Zmień recenzję") or tr("Post review","Dodaj recenzję"),x+10,y+119,w-20,34,"main")
    else ui.label(b.unavailable or tr("Loading...","Ładowanie..."),x+10,y+119,w-20,34,ui.soft,1,"center") end
    return 162
end

local detailTop,detailHeight=178,440

-- Everything about the chosen mission on one scrolled sheet. Returns its full height.
local function drawSheet(b,x,y,w,top,bottom)
    local tr,row=ui.tr,b.selected
    local start=y
    ui.label(row.name,x,y,w,30,ui.white,1.25)
    y=y+30
    local meta=tr("by ","autor: ")..row.author.."  ·  "..(row.count or 0).." "..tr("objectives","celów")
    local date=day(row.created)
    ui.label(date and meta.."  ·  "..date or meta,x,y,w,22,ui.soft,0.92,"left","default")
    y=y+28
    if #(row.tags or {})>0 then
        local left=x
        for _,tag in ipairs(row.tags) do left=left+ui.chip(ui.capital(tag),left,y+11,"chip",ui.gold)+6 end
        y=y+30
    end
    if owned(row,b) then
        local public=row.published
        ui.box("inset",x,y,w,46)
        ui.label(public and tr("Published","Opublikowana") or tr("Draft, only you see it","Szkic, widzisz go tylko Ty"),x+12,y,w-212,46,
            public and ui.green or ui.star,1)
        if public then
            ui.button("publish",tr("Tags","Tagi"),x+w-194,y+8,70,30,"row")
            ui.button("unpublish",tr("Unpublish","Wycofaj"),x+w-116,y+8,106,30,"row")
        else ui.button("publish",tr("Publish","Opublikuj"),x+w-126,y+8,116,30,"main") end
        y=y+56
    end
    if b.unavailable then
        ui.label(b.unavailable,x,y,w,30,ui.danger,1)
        return y+30-start
    end
    if b.description and not b.lines then
        b.lines=wrap(b.description~="" and b.description or tr("No description","Brak opisu"),w-24)
    end
    local lines=b.lines or {tr("Loading...","Ładowanie...")}
    ui.box("inset",x,y,w,#lines*21+18)
    for i,line in ipairs(lines) do ui.label(line,x+12,y+9+(i-1)*21,w-20,21,ui.white,1,"left","default") end
    y=y+#lines*21+28
    local half=(w-8)/2
    if row.published~=false then
        ui.button("play",tr("Play solo","Graj solo"),x,y,half,38,"main")
        ui.button("sendCoop",tr("Play co-op","Graj w kooperacji"),x+half+8,y,half,38,"row")
    else ui.button("play",tr("Play","Graj"),x,y,w,38,"main") end
    y=y+46
    local third=(w-16)/3
    ui.button("edit",tr("Edit","Edytuj"),x,y,third,34,"row")
    ui.button("new",tr("New","Nowa"),x+third+8,y,third,34,"row")
    ui.button("refresh",tr("Refresh","Odśwież"),x+2*(third+8),y,third,34,"row")
    y=y+46
    if row.published==false then placeMemo(nil); return y-start end
    ui.rule(x,y,w)
    y=y+8
    local votes=row.votes or 0
    ui.label(tr("Reviews and rating","Recenzje i ocena"),x,y,w-170,32,ui.white,1.05)
    ui.stars(votes>0 and row.rating or 0,x+w-166,y+9,13)
    ui.label(votes>0 and ("%.1f / 5"):format(row.rating) or "—",x+w-88,y,52,32,ui.white,1,"right")
    ui.label("("..votes..")",x+w-34,y,34,32,ui.soft,0.92,"right","default")
    y=y+38
    y=y+drawReviewForm(b,x,y,w,top,bottom)+10
    local data=b.details
    if data and #data.reviews==0 then
        ui.label(tr("No reviews yet","Brak recenzji"),x,y,w,34,ui.soft,1,"center","default")
        y=y+34
    end
    for _,review in ipairs(data and data.reviews or {}) do
        if not review.lines then review.lines=review.text~="" and wrap(review.text:gsub("%s+"," "),w-24) or {} end
        local date=day(review.created)
        local h=38+#review.lines*20+(date and 20 or 0)
        ui.box("inset",x,y,w,h)
        ui.label(review.author,x+12,y+5,w-110,26,ui.white,1)
        if ui.classic() then ui.label(review.rating.." / 5",x+w-82,y+5,70,26,ui.star,1,"right")
        else ui.stars(review.rating,x+w-86,y+11,13) end
        for i,line in ipairs(review.lines) do ui.label(line,x+12,y+10+i*20,w-20,20,ui.white,0.96,"left","default") end
        if date then ui.label(date,x+12,y+30+#review.lines*20,120,20,ui.soft,0.86,"left","default") end
        y=y+h+8
    end
    if data and data.pages>1 then
        ui.button("older","<",x+w/2-70,y,34,30,"row")
        ui.label(data.page.." / "..data.pages,x+w/2-34,y,68,30,ui.soft,1,"center")
        ui.button("newer",">",x+w/2+36,y,34,30,"row")
        y=y+38
    end
    return y-start
end

local function drawDetails(b,x,y,w)
    local tr=ui.tr
    ui.box("panel",x,y,w,detailHeight)
    if not b.selected then
        placeMemo(nil)
        ui.label(tr("Select a mission","Wybierz misję"),x+16,y+140,w-32,34,ui.white,1.25,"center")
        ui.label(tr("Its description and reviews appear here.","Tutaj pojawi się jej opis i recenzje."),x+16,y+174,w-32,26,ui.soft,1,"center","default")
        ui.button("new",tr("New","Nowa"),x+w/2-128,y+222,124,36,"row")
        ui.button("refresh",tr("Refresh","Odśwież"),x+w/2+4,y+222,124,36,"row")
        return
    end
    local top,bottom=y+2,y+detailHeight-2
    local span=bottom-top
    local limit=math.max(0,(b.sheet or 0)-span+24)
    if b.dragging then
        local _,my=ui.mouse()
        if my and getKeyState("mouse1") then b.scroll=limit*math.max(0,math.min(1,(my-top-span*0.1)/(span*0.8)))
        else b.dragging=nil end
    end
    b.scroll=math.max(0,math.min(limit,b.scroll))
    ui.clip(top,bottom)
    b.sheet=drawSheet(b,x+14,top+12-b.scroll,w-40,top,bottom)
    ui.clip(nil)
    if limit>0 then
        local size=math.max(40,span*span/(span+limit))
        ui.box("bar",x+w-13,top+4+(span-8-size)*b.scroll/limit,7,size)
        if ui.classic() then
            ui.label(math.floor(b.scroll/limit*100+0.5).."%",x+w-60,y+detailHeight,56,20,ui.soft,0.9,"right")
        end
        ui.hit("scroll",x+w-18,top,18,span)
    end
end

local function drawBrowse(b)
    local tr=ui.tr
    local x,y=ui.panel(width,browseHeight,0)
    ui.modal(b.drop~=nil)
    L.tabs(x,y,width,false)
    local at=x..":"..y..":"..ui.scale
    if at~=b.searchAt then
        guiSetPosition(b.search,(x+36)*ui.scale,(y+123)*ui.scale,false)
        guiSetSize(b.search,436*ui.scale,32*ui.scale,false)
        b.searchAt=at
    end
    ui.box("panel",x,y+114,width,50)
    ui.box("inset",x+9,y+123,466,32)
    ui.icon("search",x+20,y+131,16,ui.soft)
    ui.edit(b.search,x+36,y+123,436,32,tr("Search by mission, author or tag","Szukaj po nazwie misji, autorze lub tagu"),nil,true)
    local sorted=b.rated and tr("Highest rated","Najlepsze") or tr("Newest","Najnowsze")
    ui.select("sort",tr("Sort: ","Kolejność: ")..sorted,x+484,y+123,216,32)
    ui.select("tags",tr("Tag: ","Tag: ")..(ui.capital(b.tag) or tr("All","Wszystkie")),x+708,y+123,164,32)
    ui.box("inset",x+880,y+123,135,32)
    ui.checkbox("mine",tr("My missions","Moje misje"),x+884,y+123,128,32,b.mine,true)
    -- the table
    local w,rowHeight,top=600,43,y+detailTop
    ui.box("inset",x,top,w,detailHeight)
    ui.box("head",x,top,w,34)
    local cols={id=14,name=58,author=312,rating=414}
    ui.label("ID",x+cols.id,top,40,34,ui.soft,0.9)
    ui.label(tr("Mission name","Nazwa misji"),x+cols.name,top,240,34,ui.soft,0.9)
    ui.label(tr("Author","Autor"),x+cols.author,top,96,34,ui.soft,0.9)
    ui.label(tr("Rating","Ocena"),x+cols.rating,top,70,34,ui.soft,0.9)
    ui.label("Tag",x+w-94,top,80,34,ui.soft,0.9,"right")
    for i=1,listRows do
        local row=b.rows[(b.page-1)*listRows+i]
        if not row then break end
        local line=top+35+(i-1)*rowHeight
        local middle=line+rowHeight/2
        local chosen=row==b.selected
        local hot=ui.button({item=row},"",x+1,line,w-2,rowHeight-1,chosen and "pick" or "line")
        ui.rule(x+1,line+rowHeight-1,w-2)
        ui.label("#"..(row.number or i),x+cols.id,line,42,rowHeight,ui.soft,0.9,"left","default")
        local count=(row.count or 0).." "..tr("obj.","celów")
        local space=ui.classic() and 240 or 240-ui.measure(count,0.86)-22
        local color=hot and ui.ink or ui.itemColor()
        ui.label(row.name,x+cols.name,line,space,rowHeight,color,1)
        if not ui.classic() then ui.chip(count,x+cols.name+math.min(space,ui.measure(row.name,1))+8,middle,"chip",ui.gold) end
        ui.label(row.author,x+cols.author,line,94,rowHeight,ui.soft,1,"left","default")
        if row.published==false then
            if ui.classic() then ui.label(tr("Draft","Szkic"),x+cols.rating,line,70,rowHeight,ui.star,1)
            else ui.chip(tr("Draft","Szkic"),x+cols.rating,middle,"amber",ui.star) end
        else score(row.rating,row.votes,x+cols.rating,line,70,rowHeight) end
        local tags=row.tags or {}
        if tags[1] then
            if ui.classic() then ui.label(ui.capital(tags[1]),x+w-114,line,100,rowHeight,ui.soft,1,"right")
            else ui.chip(ui.capital(tags[1]),x+w-12,middle,"tag",ui.soft,"right") end
        end
    end
    if #b.rows==0 then ui.label(tr("No missions found","Nie znaleziono misji"),x,top+150,w,44,ui.soft,1.1,"center") end
    local pages=math.max(1,math.ceil(#b.rows/listRows))
    drawDetails(b,x+612,top,width-612)
    local foot=y+browseHeight-50
    L.footer(x,foot,width,b.message)
    if pages>1 then
        ui.button("prev","<",x+462,foot+9,36,34,"row")
        ui.label(b.page.." / "..pages,x+500,foot+9,62,34,ui.soft,1,"center")
        ui.button("next",">",x+564,foot+9,36,34,"row")
    end
    if b.drop=="sort" then
        ui.options({{"newest",tr("Newest","Najnowsze"),not b.rated},{"best",tr("Highest rated","Najlepsze"),b.rated}},x+484,y+157,216)
    elseif b.drop=="tags" then
        local rows={{"all",tr("All","Wszystkie"),not b.tag}}
        for i,tag in ipairs(DyomOptions.genres) do rows[#rows+1]={"tag"..i,ui.capital(tag),b.tag==tag} end
        ui.options(rows,x+708,y+157,164)
    end
end

-- What a mission needs before it is published for the first time (the server checks the same): {label, done, what to do}
local function checklist(b)
    local tr=ui.tr
    return {
        {tr("Description","Opis"),b.description and b.description:find("%S")~=nil,
            b.description and tr("Write one in the editor","Napisz go w edytorze") or tr("Loading...","Ładowanie...")},
        {tr("Tags","Tagi"),#b.tags>0,tr("Choose at least one","Wybierz co najmniej jeden")},
        {tr("Completed once by the author","Ukończona raz przez autora"),b.selected.completed==true,tr("Play it to the end","Przejdź ją do końca")},
    }
end
local function publishable(b)
    if b.selected.published then return true end
    for _,entry in ipairs(checklist(b)) do if not entry[2] then return false end end
    return true
end

-- Publishing: choose up to three genres. Withdrawing a mission is a button next to it.
local function drawTags(b)
    local tr=ui.tr
    local first=not b.selected.published
    local more=first and 112 or 0
    local x,y=ui.panel(528,452+more,0)
    ui.title(tr("Publication and tags","Publikacja i tagi"),x,y,528,36)
    if not ui.classic() then ui.button("back","×",x+500,y+3,28,28,"link") end
    ui.label(b.selected.name,x,y+50,340,30,ui.white,1.1)
    ui.label(tr("Up to 3 genres","Do 3 gatunków").."   "..#b.tags.." / 3",x+340,y+50,188,30,ui.soft,1,"right","default")
    for i,tag in ipairs(DyomOptions.genres) do
        local on=false
        for _,value in ipairs(b.tags) do if tag==value then on=true end end
        ui.button("tag"..i,ui.capital(tag),x+(i-1)%2*268,y+88+math.floor((i-1)/2)*40,260,34,on and "selected" or "row")
    end
    if first then
        ui.box("inset",x,y+372,528,104)
        for i,entry in ipairs(checklist(b)) do
            local line=y+376+(i-1)*32
            ui.label(entry[1],x+14,line,270,32,ui.white,1)
            ui.label(entry[2] and tr("Done","Gotowe") or entry[3],x+284,line,230,32,entry[2] and ui.green or ui.star,1,"right")
        end
    end
    y=y+more
    ui.label(b.unavailable or b.message or "",x,y+370,528,28,ui.danger,1,"center")
    ui.button("back",tr("Back","Wróć"),x,y+404,260,38,"row")
    if not b.unavailable then
        ui.button("publishNow",b.selected.published and tr("Save tags","Zapisz tagi") or tr("Publish","Opublikuj"),x+268,y+404,260,38,publishable(b) and "main" or "row")
    end
end

-- Only after a mission: the same form as in the browser, on its own.
local function drawPrompt(b)
    local tr=ui.tr
    local x,y=ui.panel(460,306,130)
    ui.title(tr("Rate mission","Oceń misję"),x,y,460)
    ui.label(b.selected.name,x,y+48,460,32,ui.white,1.2,"center")
    drawReviewForm(b,x,y+86,460,0,ui.screenHeight)
    ui.label(b.message or "",x,y+250,300,38,ui.danger,1)
    ui.button("back",tr("Skip","Pomiń"),x+320,y+254,140,36,"row")
end

function L.draw()
    local b=state
    if b.legacy then drawLegacy()
    elseif b.sub=="write" then drawPrompt(b)
    elseif b.sub then placeMemo(nil); drawTags(b)
    else drawBrowse(b) end
    if b.popup then
        local px,py=b.popup.x,b.popup.y
        ui.box("window",px-4,py-4,menuWidth+8,menuHeight+8)
        ui.button("delete",ui.tr("Delete","Usuń"),px,py,menuWidth,menuHeight,"danger")
    end
end

-- The wheel scrolls the mission sheet and turns the pages of the table.
addEventHandler("onClientKey",root,function(key,down)
    local b=state
    if not down or not b or b.legacy or b.sub or b.hidden or b.drop or key~="mouse_wheel_up" and key~="mouse_wheel_down"
        or isMTAWindowActive() or DyomHelp and DyomHelp.isOpen() then return end
    local mx=ui.mouse()
    if not mx then return end
    local step=key=="mouse_wheel_down" and 1 or -1
    if mx>=ui.panelLeft(width)+606 then b.scroll=b.scroll+step*56
    else b.page=math.max(1,math.min(math.ceil(#b.rows/listRows),b.page+step)) end
end)

function L.choose(id)
    local b,tr=state,ui.tr
    if b.legacy then return chooseCommon(id) end
    local row=b.selected
    if b.pending then return end
    local listed=b.drop
    b.drop=nil
    if listed or id=="close" then
        -- an open list: a click elsewhere only closes it
        if listed=="sort" and (id=="newest" or id=="best") then b.rated=id=="best"
        elseif listed=="tags" and id=="all" then b.tag=nil
        elseif listed=="tags" and type(id)=="string" and id:match("^tag%d+$") then b.tag=DyomOptions.genres[tonumber(id:sub(4))]
        else return end
        b.page=1
        return filter(row and row.key)
    end
    if type(id)=="string" and id:match("^rate%d$") or id=="post" then
        if id~="post" then b.rating,b.message=tonumber(id:sub(5)),nil
        elseif b.details then
            local body=guiGetText(b.memo)
            if b.rating==0 then b.message=tr("Choose a rating.","Wybierz ocenę.")
            elseif (utf8.len(body) or 401)>400 then b.message=tr("Use up to 400 characters.","Maksymalnie 400 znaków.")
            else b.pending=triggerServerEvent("dyom:review",resourceRoot,row.key,b.rating,body) end
        end
    elseif id=="scroll" then b.dragging=true
    elseif b.details and (id=="older" or id=="newer") then
        local page=b.details.page+(id=="older" and -1 or 1)
        triggerServerEvent("dyom:missionDetails",resourceRoot,row.key,(page-1)%b.details.pages+1)
    elseif b.sub then
        local i=tonumber(id:match("^tag(%d+)$"))
        local tag=DyomOptions.genres[i]
        if tag then
            b.message=nil
            for n,value in ipairs(b.tags) do if value==tag then table.remove(b.tags,n); return end end
            if #b.tags<3 then table.insert(b.tags,tag) else b.message=tr("Maximum 3 genres","Maksymalnie 3 gatunki") end
        elseif not b.unavailable and id=="publishNow" and not publishable(b) then
            b.message=tr("Complete the checklist first.","Najpierw spełnij wszystkie warunki.")
        elseif not b.unavailable and (id=="publishNow" or id=="withdraw") then
            b.pending=triggerServerEvent("dyom:publish",resourceRoot,row.key,id=="publishNow",b.tags)
        end
    elseif id=="sort" or id=="tags" then b.drop=id
    elseif id=="browse" then return
    elseif id=="coop" then DyomHome.showLibrary("coop")
    elseif id=="publish" and row and owned(row,b) then
        b.tags={unpack(row.tags or {})}
        subpage("publish")
    elseif id=="unpublish" and row and owned(row,b) then
        b.pending=triggerServerEvent("dyom:publish",resourceRoot,row.key,false,row.tags or {})
    elseif id=="sendCoop" and row then
        if DyomCoop.selectMission(row) then DyomHome.showLibrary("coop")
        else b.message=DyomCoop.errorText("locked") end
    else chooseCommon(id) end
end
