-- Designers in one world, and "Design together": two players build one mission (server/server_design.lua).
--
-- The mission is kept in categories (objectives, peds, vehicles, pickups, objects, mission = player and settings).
-- Whoever has a category's page open holds it: the other player reads who is designing it and works on something else.
-- A change is sent when it is made, as the rows that differ; changes of the other player are put into the mission as
-- soon as no form or camera is open here.
DyomDesign = {}
local A = DyomDesign
local L = DyomLayout
local LISTS = {"objectives","peds","vehicles","pickups"}
local CATEGORIES = {"objectives","peds","vehicles","pickups","objects","mission"}
local LABELS = {objectives="objectives",peds="actors",vehicles="vehicles",pickups="pick-ups",objects="objects",mission="the player and the settings"}
local IDLE = 60000              -- a page left open without touching anything is given up after this long
local RATE = 1000000
local state                     -- the running session
local lastInput = getTickCount()

local function api() return DyomEditorApi end
local function shared() return DyomEditorApi.shared end
local function say(text) api().say(text) end
local function ago(at) return (getTickCount()-at)%4294967296 end
local function name(p) return isElement(p) and (getPlayerName(p):gsub("#%x%x%x%x%x%x","")) or "The other player" end
local function groupCategory(group) return (group == "settings" or group == "player") and "mission" or group end

-------------------------------------------------------------------------------
-- The mission as categories
-------------------------------------------------------------------------------
local separate = {objectives=true,peds=true,vehicles=true,pickups=true,packageFolder=true}
local function encode(category)
    local m = api().mission()
    if category == "objects" then return {m.player.mapObjects or ""} end
    if category == "mission" then
        local out = {player={}}
        for key,value in pairs(m) do if not separate[key] and key ~= "player" then out[key] = value end end
        for key,value in pairs(m.player) do if key ~= "mapObjects" then out.player[key] = value end end
        return {toJSON(out,true)}
    end
    local rows = {}
    for i,row in ipairs(m[category]) do rows[i] = toJSON(row,true) end
    return rows
end

-- equal apart from the order of keys and the last digits of a number
local function same(a,b)
    if type(a) ~= type(b) then return false end
    if type(a) == "number" then return math.abs(a-b) < 0.0001 end
    if type(a) ~= "table" then return a == b end
    for key,value in pairs(a) do if not same(value,b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

-- the rows of `new` that differ from `old`, or nil
local function differences(category,old,new)
    local rows,changed = {},#old ~= #new
    for i,text in ipairs(new) do
        if text ~= old[i] and not (old[i] and category ~= "objects" and same(fromJSON(old[i]),fromJSON(text))) then
            rows[i],changed = text,true
        end
    end
    return changed and rows or nil
end

-- puts lists of rows into the edited mission. Rows that stay as they are remain the same tables.
local function put(lists,all)
    local m = api().mission()
    for category,list in pairs(lists) do
        if category == "objects" then m.player.mapObjects = list[1]
        elseif category == "mission" then
            local values,objects = fromJSON(list[1]),m.player.mapObjects
            for key in pairs(m) do if not separate[key] and values[key] == nil then m[key] = nil end end
            for key,value in pairs(values) do m[key] = value end
            m.player.mapObjects = objects
        else
            local rows,old = {},state.known[category]
            for i,text in ipairs(list) do
                rows[i] = not all[category] and old[i] == text and m[category][i] or fromJSON(text)
            end
            m[category] = rows
        end
    end
    local count,models = 0,false
    for _,list in pairs(lists) do
        count = count+1
        for _,text in ipairs(list) do models = models or text:find("customModel",1,true) ~= nil end
    end
    shared().redraw(lists.mission ~= nil,count > 1)
    shared().syncMeta()
    if models then shared().loadModels() end
end

-------------------------------------------------------------------------------
-- Changes
-------------------------------------------------------------------------------
local function other() return state.claims[state.partner] or {} end
local function nextTag() state.tag = state.tag+1; return state.tag end

-- the other player's changes (and what the server keeps after refusing ours)
local function flush()
    if not next(state.waiting) or not shared().free() then return end
    local lists,all = state.waiting,state.replace
    state.waiting,state.replace = {},{}
    put(lists,all)
    for category,list in pairs(lists) do
        state.known[category],state.sent[category] = list,encode(category)
        state.tags[category] = nextTag()
    end
end

-- back to the shared copy; what was just changed here is given up
local function revert(changes)
    for category in pairs(changes) do
        state.waiting[category] = state.waiting[category] or state.known[category]
        state.replace[category] = true
    end
    flush()
    return false
end

-- Sends what has changed in this editor. false when it had to be taken back.
function A.commit(fromHistory)
    if not state or not state.open then return true end
    state.dirty = false
    local changes,fresh = {},{}
    for _,category in ipairs(CATEGORIES) do
        fresh[category] = encode(category)
        local rows = differences(category,state.sent[category],fresh[category])
        if rows then changes[category] = {rows=rows,count=#fresh[category]}
        else state.sent[category] = fresh[category] end
    end
    if not next(changes) then return true end
    for category in pairs(changes) do
        if state.replace[category] then return false end      -- being taken back already
        if state.waiting[category] then
            say(("%s has just changed the %s. Try again."):format(name(state.partner),LABELS[category]))
            return revert(changes)
        elseif other().section == category and other().busy then
            say(("%s is working on %s, and this would change them too. Try again in a moment."):format(name(state.partner),LABELS[category]))
            return revert(changes)
        end
    end
    local entry = {}
    for category,change in pairs(changes) do
        local before,after = state.known[category],{}
        for i = 1,change.count do after[i] = change.rows[i] or before[i] end
        local tag = nextTag()
        entry[category] = {before=before,after=after,from=state.tags[category],to=tag}
        change.base,change.version = state.versions[category],(state.host and "h" or "g")..tag
        state.known[category],state.sent[category] = after,fresh[category]
        state.tags[category],state.versions[category] = tag,change.version
    end
    if not fromHistory then
        state.undo[#state.undo+1] = entry
        if #state.undo > 30 then table.remove(state.undo,1) end
        state.redo = {}
    end
    state.ticket = state.ticket+1
    state.flying[state.ticket] = true
    triggerLatentServerEvent("dyom:designChange",RATE,false,resourceRoot,state.ticket,changes)
    return true
end

local refusals = {changed="%s changed the same thing a moment earlier. Your last change was taken back.",
    busy="%s is working on something this would change. Your last change was taken back.",
    large="The mission would be too large. Your last change was taken back."}
addEvent("dyom:designAnswer",true)
addEventHandler("dyom:designAnswer",resourceRoot,function(ticket,ok,reason,rows,versions)
    if not state or not state.flying[ticket] then return end
    state.flying[ticket] = nil
    if ok then return end
    say((refusals[reason] or "Your last change could not be shared and was taken back."):format(name(state.partner)))
    for category,list in pairs(rows) do
        state.waiting[category],state.replace[category],state.versions[category] = list,true,versions[category]
    end
    state.undo,state.redo = {},{}
    flush()
end)

addEvent("dyom:designChange",true)
addEventHandler("dyom:designChange",resourceRoot,function(changes)
    if not state or not state.open then return end
    A.commit()
    local mine = state.claims[localPlayer] or {}
    for category,change in pairs(changes) do
        local before,after = state.waiting[category] or state.known[category],{}
        for i = 1,change.count do after[i] = change.rows[i] or before[i] end
        state.waiting[category],state.versions[category] = after,change.version
        -- only when both started at the same moment: what is open here belongs to rows that are no longer the same
        if mine.section == category and shared().busy() then
            say(("%s has just changed the %s. Please start again."):format(name(state.partner),LABELS[category]))
            shared().close()
        end
    end
    flush()
end)

-- every place in the editor that records a step for Undo ends up here
function A.changed() state.dirty = true end

-- Undo and redo take back one's own changes only, and only while nobody has changed the same thing since
function A.history(back)
    if not A.commit() then return end
    flush()
    if next(state.waiting) then return say("Finish what is open first.") end
    local from,to = back and state.undo or state.redo,back and state.redo or state.undo
    local entry = from[#from]
    if not entry then return say(back and "Nothing of yours to undo." or "Nothing to redo.") end
    local lists,names = {},{}
    for category,step in pairs(entry) do
        if state.tags[category] ~= (back and step.to or step.from) then
            from[#from] = nil
            return say(("%s has changed the %s since. Your change stays."):format(name(state.partner),LABELS[category]))
        end
        if other().section == category and other().busy then
            return say(("%s is working on %s. Try again in a moment."):format(name(state.partner),LABELS[category]))
        end
        lists[category],names[#names+1] = back and step.before or step.after,LABELS[category]
    end
    from[#from] = nil
    put(lists,{})
    A.commit(true)
    for category,step in pairs(entry) do state.tags[category] = back and step.from or step.to end
    to[#to+1] = entry
    table.sort(names)
    say((back and "Undo: " or "Redo: ")..table.concat(names,", ")..".")
end

-------------------------------------------------------------------------------
-- Who designs what
-------------------------------------------------------------------------------
function A.active() return state ~= nil end
function A.guest() return state ~= nil and not state.host end

local function blocked()
    if not state or not state.open then return end
    local section = shared().section()
    if section and other().section == section and (state.claims[localPlayer] or {}).section ~= section then return section end
end

function A.blockedText()
    local section = blocked()
    return section and ("%s is designing %s."):format(name(state.partner),LABELS[section])
end

-- may this player start something in a group of rows now? Says why not.
function A.ready(group)
    if not state or not state.open then return true end
    local category = groupCategory(group)
    if other().section ~= category then return true end
    state.asked[category] = true
    say(("%s is designing %s. You can work on anything else meanwhile."):format(name(state.partner),LABELS[category]))
    return false
end

-- " (Kuba)" behind a page of the classic menu
function A.mark(group)
    return state and state.open and other().section == groupCategory(group) and "  ("..name(state.partner)..")" or ""
end

addEvent("dyom:designClaims",true)
addEventHandler("dyom:designClaims",resourceRoot,function(claims)
    if not state then return end
    state.claims = {}
    for _,claim in ipairs(claims) do state.claims[claim.player] = {section=claim.section or nil,busy=claim.busy} end
    state.asking = nil
    for category in pairs(state.asked) do
        if other().section ~= category then
            state.asked[category] = nil
            say(("%s: free now."):format((LABELS[category]:gsub("^%l",string.upper))))
        end
    end
end)

local function claim()
    local busy = shared().busy()
    local section = not api().testing() and shared().section() or nil
    if section and not busy and (not shared().menuOpen() or ago(lastInput) > IDLE) then section = nil end
    if section and blocked() then
        state.asked[section] = true
        section = nil
    end
    -- our last changes arrive before the page is given away
    local mine = state.claims[localPlayer] or {}
    if mine.section and mine.section ~= section and (state.dirty or next(state.flying)) then return end
    busy = section ~= nil and busy
    local wanted = tostring(section)..tostring(busy)
    if wanted == tostring(mine.section)..tostring(mine.section ~= nil and mine.busy or false) then return end
    if state.asking == wanted and ago(state.askedAt) < 1500 then return end
    state.asking,state.askedAt = wanted,getTickCount()
    triggerServerEvent("dyom:designClaim",resourceRoot,section or false,busy)
end

addEventHandler("onClientKey",root,function() lastInput = getTickCount() end)
addEventHandler("onClientCursorMove",root,function() if isCursorShowing() then lastInput = getTickCount() end end)

-------------------------------------------------------------------------------
-- Session
-------------------------------------------------------------------------------
local function begin(partner,host)
    state = {partner=partner,host=host,claims={},asked={},waiting={},replace={},flying={},ticket=0,
        known={},sent={},versions={},tags={},tag=0,undo={},redo={},polled=getTickCount()}
end

-- the host's editor has the mission: share it
local function publish()
    shared().syncMeta()
    local rows,versions = {},{}
    for _,category in ipairs(CATEGORIES) do
        rows[category],versions[category] = encode(category),"start"
        state.known[category],state.sent[category],state.versions[category],state.tags[category] = rows[category],rows[category],"start",0
    end
    state.open = true
    triggerLatentServerEvent("dyom:designMission",RATE,false,resourceRoot,rows,versions)
    say(("Designing together with %s. You are the author: only your game saves the mission."):format(name(state.partner)))
end

local function leave()
    state = nil
    if L.setPageBlocked then L.setPageBlocked() end
    L.markedPages = nil
    shared().resetHistory()
end

addEvent("dyom:designBegin",true)
addEventHandler("dyom:designBegin",resourceRoot,function(partner,host,key,keep)
    begin(partner,host)
    if not host then return end
    if keep then publish()
    elseif key then state.expecting = true
    else shared().newMission(); publish() end
end)

addEvent("dyom:missionData",true)
addEventHandler("dyom:missionData",resourceRoot,function()
    if state and state.host and state.expecting then state.expecting = nil; publish() end
end,true,"low")

addEvent("dyom:designMission",true)
addEventHandler("dyom:designMission",resourceRoot,function(rows,versions,key,folder)
    if not state or state.host or state.open then return end
    local m = fromJSON(rows.mission[1])
    m.player.mapObjects = rows.objects[1]
    for _,category in ipairs(LISTS) do
        m[category] = {}
        for i,text in ipairs(rows[category]) do m[category][i] = fromJSON(text) end
    end
    m.packageFolder = folder or nil
    triggerEvent("dyom:missionData",resourceRoot,m,key or nil)
    shared().syncMeta()
    for _,category in ipairs(CATEGORIES) do
        state.known[category],state.versions[category],state.tags[category] = rows[category],versions[category],0
        state.sent[category] = encode(category)
    end
    state.open = true
    triggerServerEvent("dyom:designReady",resourceRoot)
    say(("Designing together with %s, who is the author. Ctrl+S asks their game to save."):format(name(state.partner)))
end)

-- close: this player goes back to the main menu. Otherwise the host goes on alone.
addEvent("dyom:designEnd",true)
addEventHandler("dyom:designEnd",resourceRoot,function(close)
    if not state then return end
    if not close then
        flush()
        return leave()
    end
    local guest = not state.host
    leave()
    A.closing = {guest=guest}
end)

-- the editor was closed on this side
addEvent("dyom:screen",true)
addEventHandler("dyom:screen",resourceRoot,function(screen)
    if screen == "editor" or not state then return end
    local guest = not state.host
    leave()
    if guest then api().resetAccount() end      -- the mission belongs to the host
end,true,"low")

function A.requestSave()
    A.commit()
    triggerServerEvent("dyom:designSave",resourceRoot)
    say(("Asked %s's game to save the mission."):format(name(state.partner)))
end
addEvent("dyom:designSave",true)
addEventHandler("dyom:designSave",resourceRoot,function()
    if state and state.host then state.saving = true end
end)

setTimer(function()
    local closing = A.closing
    if closing then
        if not api().active() then
            A.closing = nil
            triggerServerEvent("dyom:editor",resourceRoot,false)
            return
        end
        if api().testing() then return end
        shared().close()
        if not shared().free() then return end
        A.closing = nil
        if closing.guest then DyomDrafts.baseline(shared().snapshot()) end      -- no local draft of someone else's mission
        api().returnHome(true)
        if closing.guest and not api().active() then api().resetAccount() end
        return
    end
    if not state or not state.open or not api().active() then return end
    if not api().testing() then
        -- fields of the settings pages are read from time to time, everything else reports its changes
        if ago(state.polled) > (shared().fieldsOpen() and 1500 or 10000) then
            state.polled = getTickCount()
            if not state.waiting.mission then shared().syncMeta() end
            state.dirty = true
        end
        if state.dirty then A.commit() end
        flush()
        if state.saving and shared().free() and not next(state.waiting) then
            state.saving = nil
            if not api().save() then say("Could not save for "..name(state.partner)..". Press Ctrl+S.") end
        end
    end
    claim()
    local text = A.blockedText()
    if L.setPageBlocked then L.setPageBlocked(text) end
    L.markedPages = shared().pages(other().section)
end,200,0)

-------------------------------------------------------------------------------
-- On the screen
-------------------------------------------------------------------------------
addEventHandler("onClientRender",root,function()
    if not state or not state.open or not api().active() or api().testing() or dyomCutsceneActive
        or DyomTools and DyomTools.cleanView and DyomTools.cleanView() then return end
    local section = other().section
    local text = section and ("%s is designing %s"):format(name(state.partner),LABELS[section])
        or ("Designing together with %s"):format(name(state.partner))
    local w,h = guiGetScreenSize()
    local size = 1.1*math.max(0.85,h/1080)*(DyomTextScale or 1)
    dxDrawText(text,1,h*0.02+1,w+1,h,tocolor(0,0,0,230),size,"default-bold","center","top")
    dxDrawText(text,0,h*0.02,w,h,section and tocolor(255,214,102) or tocolor(200,212,240),size,"default-bold","center","top")
end)

-------------------------------------------------------------------------------
-- Several designers in one world: they see each other, but do not push or hurt each other
-------------------------------------------------------------------------------
local ghosts = {}
local function designing() return api() and api().active() and not api().testing() end

setTimer(function()
    local now = {}
    if designing() then
        local dimension = getElementDimension(localPlayer)
        local own = {localPlayer,getPedOccupiedVehicle(localPlayer) or nil}
        for _,p in ipairs(getElementsByType("player",root,true)) do
            if p ~= localPlayer and getElementDimension(p) == dimension then
                for _,theirs in ipairs({p,getPedOccupiedVehicle(p) or nil}) do
                    for _,mine in ipairs(own) do
                        now[theirs] = now[theirs] or {}
                        now[theirs][mine] = true
                        setElementCollidableWith(theirs,mine,false)
                    end
                end
            end
        end
    end
    for theirs,list in pairs(ghosts) do
        for mine in pairs(list) do
            if not (now[theirs] and now[theirs][mine]) and isElement(theirs) and isElement(mine) then
                setElementCollidableWith(theirs,mine,true)
            end
        end
    end
    ghosts = now
end,500,0)

addEventHandler("onClientPlayerDamage",localPlayer,function(attacker)
    if not designing() or not isElement(attacker) or attacker == localPlayer then return end
    local kind = getElementType(attacker)
    local driver = kind == "vehicle" and getVehicleOccupant(attacker,0)
    if kind == "player" or driver and driver ~= localPlayer and getElementType(driver) == "player" then cancelEvent() end
end)

addCommandHandler("dyomworld",function()
    if not designing() then return end
    if A.active() then return say("You already share a world with "..name(state.partner).." only.") end
    local private = not api().privateWorld()
    api().privateWorld(private)
    say(private and "Private world: nobody else is here." or "Shared world: you see the other designers, but not what they build.")
end)

function A.invite(player)
    if state or not DyomHome.loggedIn() or not isElement(player) or player==localPlayer then return end
    if api().active() and not api().testing() and not shared().free() then
        return say("Apply or cancel the current edit before inviting a designer.")
    end
    triggerServerEvent("dyom:invite",resourceRoot,"design:current",player)
end

addCommandHandler("dyomdesign",function(_,...)
    local nick=table.concat({...}," ")
    local player=nick~="" and getPlayerFromName(nick)
    if not player then return say("Usage: /dyomdesign <player name>") end
    A.invite(player)
end)
