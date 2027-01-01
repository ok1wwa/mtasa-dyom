-- "Design together": two players build one mission in a world of their own. The server keeps the shared copy of the
-- mission and puts the changes in order.
--
-- A mission is kept in categories, each a list of rows in JSON (client/design.lua writes and reads them):
--   objectives, peds, vehicles, pickups   one row each
--   objects, mission                      one row: all placed objects; the player's and the mission's settings
-- Every change names the version it was made on. If the other player changed the same category in between, it is
-- refused and the sender gets the category as it stands. Whoever works on a category holds it (a "claim"); the other
-- one waits for it and can work on anything else. The host is the author: only the host saves.
DyomDesign = {}
local S = DyomDesign
local G,C = DyomGame,DyomCore
local LIMITS = {objectives=100,peds=100,vehicles=50,pickups=20,objects=1,mission=1}
local MAX_BYTES = 2*1024*1024
local RATE = 1000000            -- bytes a second; latent events so that a big change does not hold up the game
C.LIVE_KEY = "design:current"
C.DESIGN_KEY = "design:new"     -- a lobby for a mission that does not exist yet
local sessions = {}             -- player -> session

local function say(p,text) if isElement(p) then outputChatBox("[Editor] "..text,p,120,220,255) end end
local function plain(p) return (getPlayerName(p):gsub("#%x%x%x%x%x%x","")) end
local function partner(s,p) return p == s.host and s.guest or s.host end
local function send(p,name,...)
    if isElement(p) then triggerLatentClientEvent(p,name,RATE,false,resourceRoot,...) end
end

local function sendClaims(s)
    local claims = {}
    for p,claim in pairs(s.claims) do
        claims[#claims+1] = {player=p,section=claim.section or false,busy=claim.busy}
    end
    for _,p in ipairs({s.host,s.guest}) do
        if isElement(p) then triggerClientEvent(p,"dyom:designClaims",resourceRoot,claims) end
    end
end

function S.session(p) return sessions[p] end
function S.isGuest(p) return sessions[p] ~= nil and sessions[p].guest == p end

-- rows = {[index]=text}, count: a whole category (full) or the rows that changed
local function validRows(category,rows,count,have)
    local limit = LIMITS[category]
    if not limit or type(rows) ~= "table" or type(count) ~= "number" or count%1 ~= 0 or count < 0 or count > limit then return end
    local size = 0
    for i,text in pairs(rows) do
        if type(i) ~= "number" or i%1 ~= 0 or i < 1 or i > count or type(text) ~= "string" then return end
        size = size+#text
    end
    for i = 1,count do
        if not rows[i] then
            if not have or not have[i] then return end
            size = size+#have[i]
        end
    end
    return size
end

local function bytes(s,except)
    local total = 0
    for category,rows in pairs(s.rows) do
        if not except[category] then for _,text in ipairs(rows) do total = total+#text end end
    end
    return total
end

-- the two leave each other; `left` is the one who went (nil: both)
local function finish(s,left)
    if s.over then return end
    s.over = true
    if s.ready then C.clearEditing(s.guest) end
    for _,p in ipairs({s.host,s.guest}) do
        sessions[p] = nil
        G.designDone(p)
    end
    if not left then
        for _,p in ipairs({s.host,s.guest}) do triggerClientEvent(p,"dyom:designEnd",resourceRoot,true) end
    elseif left == s.guest then
        say(s.host,plain(left).." stopped designing with you. The mission stays open here.")
        if isElement(s.host) then triggerClientEvent(s.host,"dyom:designEnd",resourceRoot,false) end
    elseif isElement(s.guest) then
        say(s.guest,(isElement(s.host) and plain(s.host) or "The host").." ended the shared design.")
        triggerClientEvent(s.guest,"dyom:designEnd",resourceRoot,true)
    end
end

-- back in the main menu (gamemode/server.lua) or gone
function S.left(p)
    if sessions[p] then finish(sessions[p],p) end
end
addEventHandler("onPlayerQuit",root,function() S.left(source) end)

local function start(host)
    local lobby = C.lobby(host)
    local error = C.lobbyError
    if not lobby then return error(host,"invite","Open Co-op and invite a player first.") end
    if lobby.key == C.RANDOM_KEY or lobby.key:sub(1,7) == "legacy:" then
        return error(host,"designlegacy","Original DYOM missions cannot be designed together.")
    end
    local guest,count = nil,0
    for member,invite in pairs(lobby.members) do
        count = count+1
        if invite.accepted then guest = member end
    end
    if not guest then return error(host,"wait","Wait for a player to accept.") end
    if count > 1 then return error(host,"designtwo","Only two players can design together.") end
    local live=lobby.key==C.LIVE_KEY
    if sessions[host] or sessions[guest] then return error(host,"taken","A designer is already working with someone.") end
    if not C.playerFree(host) or not C.playerFree(guest) or not (G.inMenu(host) or live and G.editing(host))
        or not (G.inMenu(guest) or live and G.editing(guest)) then
        return error(host,"designmenu","Both players must be in the main menu.")
    end
    local keep=live and G.editing(host)
    local key = not live and lobby.key ~= C.DESIGN_KEY and lobby.key or nil
    C.closeLobby(host)
    local s = {host=host,guest=guest,rows={},versions={},claims={}}
    s.claims[host],s.claims[guest] = {},{}
    sessions[host],sessions[guest] = s,s
    for _,p in ipairs({host,guest}) do
        C.editorOpened(p)
        triggerClientEvent(p,"dyom:designBegin",resourceRoot,partner(s,p),p == host,key or false,keep)
    end
    G.design({host,guest})
    if key then
        -- the host's game gets the mission as when loading it, and sends the shared copy back
        local ok = C.openMission(host,key,true)
        if not ok then return finish(s) end
    end
end

addEvent("dyom:designStart",true)
G.on("dyom:designStart",resourceRoot,function()
    if source==resourceRoot and client then start(client) end
end)

-- Inviting during a run must not pull the host out of the mission. Keep
-- the accepted invitation until normal cleanup returns control to the editor.
function S.continueInvite(host)
    local lobby=C.lobby(host)
    if not lobby or lobby.key~=C.LIVE_KEY then return end
    for guest,invite in pairs(lobby.members) do
        if invite.accepted then
            if C.occupied(host) then
                invite.waiting=true
                say(host,"Invitation accepted. Design together will start when the mission ends.")
                return
            end
            if not C.playerFree(host) or not C.playerFree(guest) or invite.waiting and not G.inMenu(guest) then
                C.closeLobby(host)
                return say(host,"Both designers must be available and on foot.")
            end
            start(host)
            return true
        end
    end
end

-- the whole mission from the host's editor: the guest's editor opens with it
addEvent("dyom:designMission",true)
G.on("dyom:designMission",resourceRoot,function(rows,versions)
    local s = client and sessions[client]
    if source ~= resourceRoot or not s or client ~= s.host or s.ready or type(rows) ~= "table" or type(versions) ~= "table" then return end
    local total = 0
    for category in pairs(LIMITS) do
        local list = rows[category]
        local size = type(list) == "table" and validRows(category,list,#list)
        if not size or type(versions[category]) ~= "string" then return end
        total = total+size
    end
    if total > MAX_BYTES then
        say(s.host,"This mission is too large to design together.")
        say(s.guest,"This mission is too large to design together.")
        return finish(s)
    end
    for category in pairs(LIMITS) do s.rows[category],s.versions[category] = rows[category],versions[category] end
    s.ready = true
    local key,folder = C.shareEditing(s.host,s.guest)
    local x,y,z = getElementPosition(s.host)
    setElementInterior(s.guest,getElementInterior(s.host))
    setElementPosition(s.guest,x,y,z)
    send(s.guest,"dyom:designMission",s.rows,s.versions,key or false,folder or false)
    sendClaims(s)
end)

-- the guest's editor is open: now it can take the list of the mission's files
addEvent("dyom:designReady",true)
G.on("dyom:designReady",resourceRoot,function()
    if source == resourceRoot and client and S.isGuest(client) then C.sendEditingCatalog(client) end
end)

-- {category={base=version,version=new version,count=rows,rows={[index]=text}}}
addEvent("dyom:designChange",true)
G.on("dyom:designChange",resourceRoot,function(ticket,changes)
    local p = client
    local s = p and sessions[p]
    if source ~= resourceRoot or not s or not s.ready or type(changes) ~= "table" then return end
    local other = s.claims[partner(s,p)]
    local reason,size,names = nil,0,{}
    for category,change in pairs(changes) do
        if not LIMITS[category] or type(change) ~= "table" or type(change.version) ~= "string" or #change.version > 60 then return end
        names[category] = true
        local grown = validRows(category,change.rows,change.count,s.rows[category])
        if change.base ~= s.versions[category] then reason = reason or "changed"
        elseif not grown then reason = "invalid"
        elseif other.section == category and other.busy then reason = "busy" end
        size = size+(grown or 0)
    end
    if not reason and size+bytes(s,names) > MAX_BYTES then reason = "large" end
    if reason then
        local rows,versions = {},{}
        for category in pairs(names) do rows[category],versions[category] = s.rows[category],s.versions[category] end
        return send(p,"dyom:designAnswer",ticket,false,reason,rows,versions)
    end
    for category,change in pairs(changes) do
        local list = {}
        for i = 1,change.count do list[i] = change.rows[i] or s.rows[category][i] end
        s.rows[category],s.versions[category] = list,change.version
    end
    send(p,"dyom:designAnswer",ticket,true)
    send(partner(s,p),"dyom:designChange",changes)
end)

addEvent("dyom:designClaim",true)
G.on("dyom:designClaim",resourceRoot,function(section,busy)
    local p = client
    local s = p and sessions[p]
    if source ~= resourceRoot or not s or section ~= false and not LIMITS[section] then return end
    local other = s.claims[partner(s,p)]
    -- first come, first served: the second one gets the list of claims back and sees who has it
    if not section or other.section ~= section then
        s.claims[p] = {section=section or nil,busy=section and busy == true or false}
    end
    sendClaims(s)
end)

-- the guest pressed Save: the host's game saves, and the host stays the author
addEvent("dyom:designSave",true)
G.on("dyom:designSave",resourceRoot,function()
    local s = client and sessions[client]
    if source ~= resourceRoot or not s or client ~= s.guest or not s.ready then return end
    triggerClientEvent(s.host,"dyom:designSave",resourceRoot)
end)

-- the host saved (server.lua)
function S.saved(p,key,folder)
    local s = sessions[p]
    if not s or p ~= s.host or not s.ready then return end
    C.shareEditing(s.host,s.guest)
    triggerClientEvent(s.guest,"dyom:missionPackageSaved",resourceRoot,key,folder)
    C.sendEditingCatalog(s.guest)
    say(s.guest,"The mission is saved. "..plain(s.host).." is its author.")
end
