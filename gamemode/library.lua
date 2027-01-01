-- Mission browsers over the panorama. The editor keeps its own file dialogs.
DyomMenuLibrary={}
local L,ui=DyomMenuLibrary,DyomMenuUI
local state,cache,lastBrowse
local perPage,height=5,486
local width,browseHeight=1024,604
local function selectMission(row)
    state.selected,state.details,state.description,state.offset,state.lines=row,nil,nil,1,nil
    state.unavailable,state.pending=nil,nil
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
    b.page=math.min(b.page,math.max(1,math.ceil(#b.rows/perPage)))
    if keep then
        for i,row in ipairs(b.rows) do
            if row.key==keep then
                b.page,b.selected=math.ceil(i/perPage),row
                return
            end
        end
    end
    selectMission(nil)
end

local function subpage(id)
    local b=state
    if b.memo then destroyElement(b.memo); b.memo=nil end
    if b.search then guiSetVisible(b.search,not id and not b.hidden) end
    b.sub,b.message,b.popup,b.pending=id,nil,nil,nil
end

local function writeReview(row)
    local b,unit=state,ui.scale
    subpage("write")
    b.selected=row
    local mine=b.details and b.details.mine
    b.rating=mine and mine.rating or 0
    local x,y=ui.panelLeft(506),ui.top(396,110)
    b.memo=guiCreateMemo(x*unit,(y+165)*unit,506*unit,115*unit,mine and mine.text or "",false)
    guiFocus(b.memo)
end

function L.reviewPrompt(key,name,account)
    L.close()
    state={account=account,prompt=true,page=1,rows={}}
    writeReview({key=key,name=name,published=true})
    triggerServerEvent("dyom:missionDetails",resourceRoot,key,1)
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
        local x,y=ui.panelLeft(width),ui.top(browseHeight,0)
        local previous=lastBrowse
        lastBrowse=nil
        if previous then
            b.page,b.mine,b.tag,b.rated=previous.page,previous.mine,previous.tag,previous.rated
        end
        b.search=guiCreateEdit(x*unit,(y+106)*unit,448*unit,38*unit,previous and previous.query or "",false)
        ui.styleEdit(b.search)
        guiEditSetMaxLength(b.search,64)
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

function L.context(id,x,y)
    local b=state
    dismiss()
    if not b or b.sub or b.picking or type(id)~="table" then return end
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
    if not visible then dismiss() end
    if state and state.search then guiSetVisible(state.search,visible and not state.sub) end
    if state and state.memo then guiSetVisible(state.memo,visible) end
    if state and state.online and isElement(state.online.box) then guiSetVisible(state.online.box,visible) end
end

function L.back()
    if dismiss() then return true end
    if state and state.expanded then state.expanded=nil; return true end
    if state and state.sub and not state.prompt then
        subpage(state.sub=="write" and "reviews" or nil)
        return true
    end
    if state and state.online and not state.picking then
        dropOnlineSearch(state)
        state.online,state.selected,state.page=nil,nil,state.online.localPage or 1
        return true
    end
    if not state or not state.picking then return false end
    state.picking,state.page=nil,state.previous
    return true
end

local function updateRows(rows)
    cache=rows
    if not state or state.legacy then return end
    if state.prompt then return end
    state.all=rows
    filter(state.selected and state.selected.key)
    if not state.sub then selectMission(state.selected)
    elseif not state.selected and state.sub~="tags" then subpage(nil) end
end
addEvent("dyom:homeList",true)
addEventHandler("dyom:homeList",resourceRoot,updateRows)

local function unavailable(b)
    b.unavailable=ui.tr("Mission unavailable.","Misja niedostępna.")
    b.pending,b.details,b.expanded=nil,nil,nil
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
    if b.sub=="write" and data.mine and not b.details then
        if b.rating==0 then b.rating=data.mine.rating end
        if guiGetText(b.memo)=="" then guiSetText(b.memo,data.mine.text) end
    end
    b.details,b.expanded,b.unavailable=data,nil,nil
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
        subpage(status=="reviewed" and "reviews" or nil)
        if status=="reviewed" then selectMission(b.selected) end
    else
        b.message=status=="wait" and tr("Try again in a moment.","Spróbuj ponownie za chwilę.")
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

local function drawLegacy()
    local b,tr,w=state,ui.tr,ui.classic() and ui.width or 628
    local online=not b.picking and b.online
    local rows=b.picking or online and online.rows or b.rows
    local panelHeight=b.picking and 190+40*math.max(1,math.min(#rows,perPage)) or height
    local lobby,members=DyomCoop.roster()
    if not b.picking then panelHeight=panelHeight+62+24*#members+(online and 0 or 37) end
    local pages=math.max(1,math.ceil(#rows/perPage))
    b.page=math.min(b.page,pages)
    local title=b.picking and tr("Choose a player","Wybierz gracza") or online and tr("DYOM website","Strona DYOM")
        or "DYOM Legacy"
    local x,y=ui.subpanel(title,w,panelHeight)
    if online then
        ui.label(tr("Search","Szukaj"),x,y+51,94,34,ui.white,1.14)
        placeSearchBox(online,x+98,y+51,w-98,34)
        ui.edit(online.box,x+98,y+51,w-98,34,tr("Search online","Szukaj online"))
    else
        local partner=isElement(b.player) and playerName(b.player)
        local partnerWidth=b.picking and w or w-162
        ui.button("player",partner or tr("Co-op partner","Partner do gry"),x,y+51,partnerWidth,34,partner and "value" or "row")
        if not b.picking then
            ui.checkbox("snow",tr("Snow Mode","Tryb śniegu"),x+w-154,y+51,154,34,DyomCoop.snowMode(),not lobby or lobby.host==localPlayer)
        end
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
    local nameWidth=math.floor(w*0.60)
    for i=1,perPage do
        local row=rows[(b.page-1)*perPage+i]
        if not row then break end
        local top=y+130+(i-1)*40
        local selected=b.picking and b.player==row or b.selected==row
        local active=ui.button({item=row},"",x,top,w,36,selected and "selected" or "row")
        local color=active and ui.ink or ui.itemColor()
        ui.label(b.picking and playerName(row) or row.name,x+8,top,(b.picking or online) and w-16 or nameWidth-12,36,color,1.1)
        if not b.picking and not online then
            ui.label(row.error and tr("Error","Błąd") or row.author or "?",x+nameWidth,top,w-nameWidth-8,36,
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
        DyomCoop.drawRoster(ui,x,y+441,w)
    elseif not b.picking then
        local row=b.selected
        local hint=row and (row.error or (tr("Objectives","Cele").."  "..(row.count or 0)))
            or tr("No selection invites to a random mission","Bez wyboru zapraszasz do losowej misji")
        if lobby and not row then hint=lobby.name end
        local status,loading=DyomRandom.message,DyomRandom.loading
        local color=loading and ui.gold or status and tocolor(255,169,137) or ui.soft
        ui.label(status or b.message or hint,x,y+331,w,26,color,1,"center")
        local function action(id,text,col,line)
            local step=(w+10)/2
            local left,top=x+col*step,y+361+line*37
            if loading and id=="random" then return ui.loading(left,top,step-10,32) end
            ui.button(id,text,left,top,step-10,32,id=="play" and "main" or "row")
        end
        action("play",tr("Play","Graj"),0,0)
        action("refresh",tr("Refresh","Odśwież"),1,0)
        DyomCoop.drawRoster(ui,x,y+478,w)
        action("invite",tr("Invite","Zaproś"),0,1)
        action("skins",tr("Player skins","Skiny graczy"),1,1)
        action("online",tr("Browse online","Przeglądaj online"),0,2)
        action("random",tr("Random online","Losuj online"),1,2)
    end
    ui.back(y+panelHeight)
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
function L.writing() return state and state.sub=="write" end

-- The play screen and lobby share tabs. Only the browser owns the native search box.
function L.tabs(x,y,w,coop)
    local tr=ui.tr
    ui.title(tr("Play missions","Graj w misje"),x,y,w,140)
    ui.button("help",tr("Help (F9)","Pomoc (F9)"),x+w-140,y+3,104,30,"link")
    if not ui.classic() then ui.button("back","×",x+w-30,y+3,30,30,"row") end
    ui.button("browse",tr("Browse missions","Lista misji"),x,y+53,186,38,coop and "row" or "main")
    ui.button("coop",tr("Co-op lobby","Lobby kooperacji"),x+195,y+53,183,38,coop and "main" or "row")
    ui.label(DyomCoop.joinedCount().." / 4",x+385,y+53,58,38,ui.star,1,"center")
    ui.rule(x,y+98,w)
end

local function rating(row)
    if not row.votes or row.votes==0 then return "—" end
    return ("%.1f  (%d)"):format(row.rating,row.votes)
end

-- Cache wrapped descriptions. Long single words and manual line breaks
-- must remain readable on subsequent pages as well.
local function wrap(text,w)
    local lines={}
    for line in (text.."\n"):gmatch("(.-)\n") do
        local part=""
        for word in line:gmatch("%S+") do
            if part~="" and ui.measure(part.." "..word,1,"default")>w then
                table.insert(lines,part)
                part=""
            end
            while ui.measure(word,1,"default")>w do
                local n=math.min(utf8.len(word),math.floor(w/6))
                while n>1 and ui.measure(utf8.sub(word,1,n),1,"default")>w do n=n-1 end
                table.insert(lines,utf8.sub(word,1,n))
                word=utf8.sub(word,n+1)
            end
            part=part=="" and word or part.." "..word
        end
        table.insert(lines,part)
    end
    return lines
end

local function drawDetails(b,x,y,w)
    local row,tr=b.selected,ui.tr
    ui.box("panel",x,y,w,383)
    x,w=x+16,w-32
    if not row then
        ui.label(tr("Select a mission","Wybierz misję"),x,y+136,w,40,ui.white,1.22,"center")
        ui.label(tr("View its description, tags and reviews.","Zobacz opis, tagi i recenzje."),x,y+176,w,26,ui.soft,1,"center","default")
        return
    end
    ui.label(row.name,x,y+12,w,36,ui.white,1.37)
    ui.label(tr("By ","Autor  ")..row.author,x,y+48,w-110,24,ui.soft,1,"left","default")
    ui.label(rating(row),x+w-107,y+48,107,24,ui.star,1.03,"right")
    ui.label(table.concat(row.tags or {},"   /   "),x,y+75,w,22,ui.gold,0.96)
    ui.rule(x,y+103,w)
    if b.unavailable then
        ui.label(b.unavailable,x,y+116,w,22,ui.danger,1)
        return
    end
    local description=b.description
    if not description then
        ui.label(tr("Loading...","Ładowanie..."),x,y+116,w,22,ui.soft,1)
    else
        if not b.lines then b.lines=wrap(description~="" and description or tr("No description","Brak opisu"),w-2) end
        for i=0,4 do
            local line=b.lines[b.offset+i]
            if line then ui.label(line,x,y+112+i*22,w,22,ui.white,1,"left","default") end
        end
        if #b.lines>5 then
            ui.button("earlier","−",x+w-72,y+227,33,25,"row")
            ui.button("later","+",x+w-34,y+227,33,25,"row")
            ui.label(math.ceil(b.offset/5).." / "..math.ceil(#b.lines/5),x+w-140,y+227,60,25,ui.soft,0.9,"right")
        end
    end
    ui.label(tr("Objectives","Cele").."   "..(row.count or 0),x,y+227,w-150,25,ui.soft,0.95)
    local half=(w-8)/2
    ui.button("play",tr("Play","Graj"),x,y+265,half,42,"main")
    if row.published~=false then
        ui.button("sendCoop",tr("Play co-op","Graj w kooperacji"),x+half+8,y+265,half,42,"row")
        ui.button("reviews",tr("Reviews","Recenzje"),x,y+318,half,42,"row")
    else
        ui.label(tr("Private draft","Prywatny szkic"),x+half+8,y+265,half,42,ui.star,1,"center")
    end
    if owned(row,b) then
        ui.button("publish",row.published and tr("Publication & tags","Publikacja i tagi") or tr("Publish","Opublikuj"),
            x+half+8,y+318,half,42,"row")
    end
end

local function drawBrowse(b)
    local tr=ui.tr
    local x,y=ui.panel(width,browseHeight,0)
    L.tabs(x,y,width,false)
    if x~=b.searchX then
        guiSetPosition(b.search,x*ui.scale,(y+106)*ui.scale,false)
        b.searchX=x
    end
    ui.edit(b.search,x,y+106,448,38,tr("Search by mission, author or tag","Szukaj po nazwie misji, autorze lub tagu"))
    ui.button("sort",b.rated and tr("Highest rated","Najwyżej oceniane") or tr("Newest first","Od najnowszych"),x+458,y+106,198,38,"row")
    ui.button("tags",b.tag or tr("All genres","Wszystkie gatunki"),x+666,y+106,185,38,"row")
    ui.checkbox("mine",tr("My missions","Moje misje"),x+868,y+106,156,38,b.mine,true)
    local w=574
    ui.box("inset",x,y+158,w,383)
    ui.box("header",x,y+158,w,39)
    local headers={{"ID",11,34},{tr("Mission name","Nazwa misji"),51,194},
        {tr("Author","Autor"),257,114},{tr("Rating","Ocena"),382,78},{"Tag",473,90}}
    for _,col in ipairs(headers) do ui.label(col[1],x+col[2],y+158,col[3],39,ui.soft,0.92) end
    for i=1,perPage do
        local n=(b.page-1)*perPage+i
        local row=b.rows[n]
        if not row then break end
        local top=y+202+(i-1)*56
        local hot=ui.button({item=row},"",x+4,top,w-8,52,row==b.selected and "selected" or "row")
        local tags=row.tags or {}
        local tag=row.published==false and tr("Draft","Szkic") or tags[1] or "—"
        for j,value in ipairs({tostring(n),row.name,row.author,rating(row),tag}) do
            local col=headers[j]
            local color=j==4 and ui.star or j==5 and ui.gold or j==2 and ui.white or ui.soft
            ui.label(value,x+col[2],top,col[3],52,hot and ui.ink or color,j==2 and 1.04 or 0.96)
        end
    end
    if #b.rows==0 then ui.label(tr("No missions found","Nie znaleziono misji"),x,y+300,w,44,ui.soft,1.08,"center") end
    local pages=math.max(1,math.ceil(#b.rows/perPage))
    if pages>1 then
        ui.button("prev","<",x+12,y+493,44,36,"row")
        ui.button("next",">",x+w-56,y+493,44,36,"row")
    end
    ui.label(b.page.." / "..pages,x+64,y+493,w-128,36,ui.soft,1,"center")
    drawDetails(b,x+588,y+158,width-588)
    ui.button("new",tr("New","Nowa"),x,y+553,129,38,"row")
    ui.button("edit",tr("Edit","Edytuj"),x+138,y+553,129,38,"row")
    ui.button("refresh",tr("Refresh","Odśwież"),x+276,y+553,129,38,"row")
    ui.label(b.message or "",x+418,y+553,445,38,ui.danger,1,"center")
    ui.button("back",tr("Back","Wróć"),x+880,y+553,144,38,"row")
end

local function drawTags(b)
    local tr,publish=ui.tr,b.sub=="publish"
    local x,y=ui.panel(528,466,96)
    ui.title(publish and tr("Publication & tags","Publikacja i tagi") or tr("Filter by genre","Filtruj według gatunku"),x,y,528)
    if publish then
        ui.label(b.selected.name,x,y+49,305,32,ui.white,1.08)
        ui.label(tr("Up to 3 genres","Do 3 gatunków").."   "..#b.tags.."/3",x+310,y+49,218,32,ui.gold,1,"right")
    else ui.button("all",tr("All genres","Wszystkie gatunki"),x,y+47,528,35,"row") end
    for i,tag in ipairs(DyomOptions.genres) do
        local on=not publish and b.tag==tag
        for _,value in ipairs(b.tags or {}) do if publish and tag==value then on=true end end
        ui.button("tag"..i,tag,x+(i-1)%2*269,y+90+math.floor((i-1)/2)*38,259,34,on and "selected" or "row")
    end
    if publish and not b.unavailable then
        local active=b.selected.published
        ui.button("publishNow",active and tr("Save tags","Zapisz tagi") or tr("Publish","Opublikuj"),x,y+365,active and 259 or 528,38,"main")
        if active then ui.button("withdraw",tr("Unpublish","Cofnij publikację"),x+269,y+365,259,38,"danger") end
    end
    ui.back(y+466)
    ui.label(publish and b.unavailable or b.message or "",x,y+420,190,34,ui.danger,0.94)
end

local function drawReviews(b)
    local tr,row,data=ui.tr,b.selected,b.details
    local x,y=ui.panel(752,620,72)
    ui.title(tr("Reviews","Recenzje").."   /   "..row.name,x,y,752,142)
    ui.label(rating(row),x+598,y,154,36,ui.star,1.1,"right")
    if b.expanded then
        local review=b.expanded
        ui.box("panel",x,y+52,752,448)
        ui.label(review.author,x+17,y+61,550,34,ui.white,1.12)
        ui.label(review.rating.." / 5",x+595,y+61,140,34,ui.star,1.12,"right")
        for i,line in ipairs(review.lines) do
            ui.label(line,x+17,y+78+i*25,718,25,ui.white,1,"left","default")
        end
        ui.back(y+620)
        return
    end
    if not data or #data.reviews==0 then
        ui.label(b.unavailable or data and tr("No reviews yet","Brak recenzji") or tr("Loading...","Ładowanie..."),x,y+140,752,40,ui.soft,1.15,"center")
    else
        for i,review in ipairs(data.reviews) do
            local top=y+52+(i-1)*113
            ui.box("panel",x,top,752,106)
            ui.label(review.author,x+12,top+3,500,24,ui.white,1.04)
            ui.label(review.rating.." / 5",x+602,top+3,136,24,ui.star,1.08,"right")
            if not review.lines then review.lines=wrap(review.text:gsub("%s+"," "),712) end
            for j=1,math.min(5,#review.lines) do
                ui.label(review.lines[j],x+12,top+26+15*(j-1),728,15,ui.soft,0.88,"left","default")
            end
            if #review.lines>5 then
                ui.button({review=review},tr("Read more","Czytaj dalej"),x+492,top+3,130,24,"link")
            end
        end
        if data.pages>1 then
            ui.button("older","<",x,y+514,42,38,"row")
            ui.button("newer",">",x+164,y+514,42,38,"row")
            ui.label(data.page.." / "..data.pages,x+44,y+514,118,38,ui.white,1,"center")
        end
    end
    if data then
        ui.button("write",data.mine and tr("Edit review","Edytuj recenzję") or tr("Rate mission","Oceń misję"),x+514,y+514,238,38,"main")
    end
    ui.back(y+620)
end

local function drawForm(b)
    local tr=ui.tr
    local x,y=ui.panel(506,396,110)
    ui.title(tr("Rate mission","Oceń misję"),x,y,506)
    ui.label(b.selected.name,x,y+48,506,34,ui.white,1.25,"center")
    for n=1,5 do
        local left=x+105+(n-1)*61
        ui.button(n,"",left,y+89,52,42,n<=b.rating and "selected" or "row")
        local tint=n<=b.rating and ui.star or ui.soft
        if not ui.icon("star",left+13,y+97,26,tint) then
            ui.label(n.." *",left,y+89,52,42,tint,1.2,"center")
        end
    end
    ui.label(tr("Review (optional)","Recenzja (opcjonalna)"),x,y+136,340,26,ui.soft,0.98)
    ui.box("focus",x-2,y+163,510,119)
    local len=utf8.len(guiGetText(b.memo)) or 0
    ui.label(len.." / 400",x+355,y+136,151,26,len>400 and ui.danger or ui.soft,0.96,"right")
    ui.label(b.unavailable or b.message or "",x,y+283,506,24,ui.danger,0.96,"center")
    if b.details and not b.pending then
        ui.button("post",tr("Submit review","Wyślij recenzję"),x,y+310,506,38,"main")
    elseif not b.unavailable then
        ui.label(tr("Loading...","Ładowanie..."),x,y+310,506,38,ui.soft,1,"center")
    end
    ui.button("back",b.prompt and tr("Skip","Pomiń") or tr("Back","Wróć"),x,y+355,506,32,"link")
end

function L.draw()
    local b=state
    if b.legacy then drawLegacy()
    elseif b.sub=="write" then drawForm(b)
    elseif b.sub=="reviews" then drawReviews(b)
    elseif b.sub then drawTags(b)
    else drawBrowse(b) end
    if b.popup then
        local px,py=b.popup.x,b.popup.y
        ui.box("window",px-4,py-4,menuWidth+8,menuHeight+8)
        ui.button("delete",ui.tr("Delete","Usuń"),px,py,menuWidth,menuHeight,"danger")
    end
end

function L.choose(id)
    local b,tr=state,ui.tr
    if b.legacy then return chooseCommon(id) end
    local row=b.selected
    if b.pending then return end
    if b.sub=="write" then
        if type(id)=="number" then b.rating,b.message=id,nil
        elseif id=="post" and b.details then
            local body=guiGetText(b.memo)
            if b.rating==0 then b.message=tr("Choose a rating.","Wybierz ocenę.")
            elseif (utf8.len(body) or 401)>400 then b.message=tr("Use up to 400 characters.","Maksymalnie 400 znaków.")
            else b.pending=triggerServerEvent("dyom:review",resourceRoot,row.key,b.rating,body) end
        end
    elseif b.sub=="reviews" then
        if type(id)=="table" then b.expanded=id.review
        elseif id=="write" and b.details then writeReview(row)
        elseif b.details and (id=="older" or id=="newer") then
            local page=b.details.page+(id=="older" and -1 or 1)
            triggerServerEvent("dyom:missionDetails",resourceRoot,row.key,(page-1)%b.details.pages+1)
        end
    elseif b.sub then
        local i=tonumber(id:match("^tag(%d+)$"))
        local tag=DyomOptions.genres[i]
        if b.sub=="tags" then
            b.tag,b.page=tag,1
            subpage(nil)
            filter()
        elseif tag then
            b.message=nil
            for n,value in ipairs(b.tags) do if value==tag then table.remove(b.tags,n); return end end
            if #b.tags<3 then table.insert(b.tags,tag) else b.message=tr("Maximum 3 genres","Maksymalnie 3 gatunki") end
        elseif not b.unavailable and (id=="publishNow" or id=="withdraw") then
            b.pending=triggerServerEvent("dyom:publish",resourceRoot,row.key,id=="publishNow",b.tags)
        end
    elseif id=="sort" then b.rated,b.page=not b.rated,1; filter()
    elseif id=="tags" then subpage("tags")
    elseif id=="browse" then return
    elseif id=="coop" then DyomHome.showLibrary("coop")
    elseif id=="earlier" then b.offset=math.max(1,b.offset-5)
    elseif id=="later" then if b.lines and b.offset+5<=#b.lines then b.offset=b.offset+5 end
    elseif id=="publish" and row and owned(row,b) then
        b.tags={unpack(row.tags or {})}
        subpage("publish")
    elseif id=="reviews" and row then subpage("reviews")
    elseif id=="sendCoop" and row then
        if DyomCoop.selectMission(row) then DyomHome.showLibrary("coop")
        else b.message=DyomCoop.errorText("locked") end
    else chooseCommon(id) end
end
