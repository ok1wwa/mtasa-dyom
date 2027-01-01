-- This resource owns the player outside a mission. The existing runtime owns the
-- spawn, retry and restore snapshots inside a mission, including co-op guests.
DyomGame = {}
local G, cfg = DyomGame, DyomConfig
local sessions, attempts = {}, {}

local function account(p)
    local a = getPlayerAccount(p)
    return a and not isGuestAccount(a) and a or nil
end

function G.authorized(p)
    local s = sessions[p]
    return s and s.account and s.account == account(p)
end

-- Register every gameplay RPC here. Only the ready and account endpoints are public.
function G.on(name, element, handler, ...)
    return addEventHandler(name,element,function(...)
        if client and source == resourceRoot and G.authorized(client) then
            return handler(...)
        end
    end,...)
end

function G.command(name, handler)
    return addCommandHandler(name,function(p,...)
        if G.authorized(p) or getElementType(p) == "console" then return handler(p,...) end
    end)
end

function G.editing(p)
    return sessions[p] and sessions[p].state=="editor"
end

function G.ownsEditor(p,dim)
    return G.editing(p) and sessions[p].editor==dim
end

function G.reserve(used)
    -- An editor is temporarily empty while its owner is testing or playing.
    for _,s in pairs(sessions) do
        if s.editor and s.editor ~= cfg.sharedEditor then used[s.editor] = true end
    end
    return cfg.firstDimension
end

local function message(p,key)
    triggerClientEvent(p,"dyom:accountResult",resourceRoot,key)
end

local function visible(p,show)
    setElementAlpha(p,show and 255 or 0)
    setElementCollisionsEnabled(p,show)
    setElementFrozen(p,not show)
end

-- The world a designer works in: the shared one, or one of their own (a choice, the traffic preview, a world for two).
function G.sharedWorld(p)
    local s = sessions[p]
    return s and s.editor and s.editor == cfg.sharedEditor or false
end

-- (apart: still in the world of a shared design after the other player has left)
local function inShared(s) return cfg.sharedEditor and not s.private and not s.traffic and not s.apart or false end
local function editorWorld(s) return inShared(s) and cfg.sharedEditor or DyomCore.nextDim() end

local function moveEditor(p)
    local s = sessions[p]
    if not s or s.state ~= "editor" or s.design then return end
    if (s.editor == cfg.sharedEditor) == inShared(s) then return end
    s.editor = editorWorld(s)
    if G.moveTools then G.moveTools(p,s.editor) end
    setElementDimension(p,s.editor)
    triggerClientEvent(p,"dyom:screen",resourceRoot,"editor")
end

-- traffic is real for everyone in a world, so its preview takes place in a private one
function G.trafficWorld(p,on)
    local s = sessions[p]
    if not s or s.design then return end
    s.traffic = on or nil
    moveEditor(p)
end

-- "Design together" (server/server_design.lua): both players in a world of their own, out of the main menu
function G.inMenu(p) return sessions[p] and sessions[p].state == "menu" or false end
function G.design(players)
    local dim = DyomCore.nextDim()
    for _,p in ipairs(players) do
        local s = sessions[p]
        s.editor,s.state,s.design = dim,"editor",true
        setElementDimension(p,dim)
        visible(p,true)
        setCameraTarget(p,p)
        triggerClientEvent(p,"dyom:screen",resourceRoot,"editor")
    end
    return dim
end
-- the one who stays keeps the world
function G.designDone(p)
    local s = sessions[p]
    if s and s.design then s.design,s.apart = nil,true end
end

-- Personal CJ is an account preference for the editor world. Mission
-- characters still use their authored clothes and stats.
local function applyCJ(p,look)
    if getElementModel(p)~=0 then setElementModel(p,0) end
    for slot=0,17 do if getPedClothes(p,slot) then removePedClothes(p,slot) end end
    for _,part in ipairs(DyomOptions.clothing(look.clothes)) do addPedClothes(p,part[2],part[3],part[1]) end
    setPedStat(p,21,look.fat)
    setPedStat(p,23,look.muscle)
end

-- Build each category once from the same catalogue the client cycles through.
local clothing={}
local function validCJ(look)
    if type(look)~="table" or type(look.clothes)~="string" or #look.clothes>1000 then return false end
    for _,n in ipairs({look.fat or false,look.muscle or false}) do
        if type(n)~="number" or n%1~=0 or n<0 or n>1000 then return false end
    end
    local pieces=DyomOptions.clothing(look.clothes)
    if not pieces then return false end
    for _,part in ipairs(pieces) do
        local slot=part[1]
        if not clothing[slot] then
            local choices,i={},0
            while true do
                local texture,model=getClothesByTypeIndex(slot,i)
                if not texture or not model then break end
                choices[texture..","..model]=true
                i=i+1
            end
            clothing[slot]=choices
        end
        if not clothing[slot][part[2]..","..part[3]] then return false end
    end
    return true
end

local function loadCJ(p,a)
    local raw=a and getAccountData and getAccountData(a,"dyom.cj")
    local look=type(raw)=="string" and fromJSON(raw)
    if not validCJ(look) then look={clothes=DyomOptions.defaultCJ,fat=0,muscle=0} end
    applyCJ(p,look)
    if a then triggerClientEvent(p,"dyom:cj",resourceRoot,look) end
end

addEvent("dyom:cj",true)
G.on("dyom:cj",resourceRoot,function(clothes,fat,muscle)
    local p=client
    if not G.inMenu(p) then return end
    local look={clothes=clothes,fat=fat,muscle=muscle}
    if not validCJ(look) then return triggerClientEvent(p,"dyom:cj",resourceRoot,false) end
    if not setAccountData(account(p),"dyom.cj",toJSON(look,true)) then
        return triggerClientEvent(p,"dyom:cj",resourceRoot,false)
    end
    applyCJ(p,look)
    triggerClientEvent(p,"dyom:cj",resourceRoot,look,true)
end)

local function spawn(p,dim)
    local pos = cfg.editorSpawn
    if isPedInVehicle(p) then removePedFromVehicle(p) end
    if not spawnPlayer(p,pos[1],pos[2],pos[3],pos[4],0,0,dim) then
        outputServerLog("[DYOM] Could not spawn "..getPlayerName(p))
        return false
    end
    if sessions[p] and account(p) then loadCJ(p,account(p))
    else addPedClothes(p,"vest","vest",0) end
    setCameraTarget(p,p)
    fadeCamera(p,true,0)
    return true
end

local function canCreateAccount()
    return hasObjectPermissionTo(getThisResource(),"function.addAccount",false)
end

local function menu(p)
    local s = sessions[p]
    if G.clearTools then G.clearTools(p,true) end
    s.editor,s.traffic,s.design,s.apart = nil,nil,nil,nil
    if DyomDesign then DyomDesign.left(p) end
    local previous=s.account
    s.account = account(p)
    if s.account~=previous and getAccountData then loadCJ(p,s.account) end
    s.state = s.account and "menu" or "login"
    if isPedInVehicle(p) then removePedFromVehicle(p) end
    setPedWearingJetpack(p,false)
    setElementDimension(p,0)
    setElementInterior(p,0)
    local pos = cfg.editorSpawn
    setElementPosition(p,pos[1],pos[2],pos[3])
    visible(p,false)
    local rejoin = s.account and DyomCore.rejoinInfo(p)
    triggerClientEvent(p,"dyom:screen",resourceRoot,s.state,s.account and getAccountName(s.account),
        getServerName(),getServerPort(),rejoin,not s.account and cfg.registration and canCreateAccount())
end

function G.editor(p,open)
    local s = sessions[p]
    if open and s.state == "menu" then
        s.editor = editorWorld(s)
        s.state = "editor"
        setElementDimension(p,s.editor)
        visible(p,true)
        setCameraTarget(p,p)
        triggerClientEvent(p,"dyom:screen",resourceRoot,"editor")
    elseif not open and s.state == "editor" then
        menu(p)
    end
end

function G.loading(p)
    sessions[p].state = "loading"
end

function G.playing(p)
    local s = sessions[p]
    s.state = s.editor and "testing" or "playing"
    visible(p,true)
end

function G.finished(p)
    local s = sessions[p]
    if not s then return end
    if s.editor and G.authorized(p) then
        s.state = "editor"
        setElementDimension(p,s.editor)
        moveEditor(p)       -- out of a traffic preview that the test ended
    else
        menu(p)
    end
    if DyomDesign then DyomDesign.continueInvite(p) end
end

addEvent("dyom:world",true)
addEventHandler("dyom:world",resourceRoot,function(private)
    local p = client
    if not p or source ~= resourceRoot or type(private) ~= "boolean" or not sessions[p] or not G.authorized(p) then return end
    sessions[p].private,sessions[p].apart = private,nil
    moveEditor(p)
end)

addEvent("dyom:ready",true)
addEventHandler("dyom:ready",resourceRoot,function()
    local p = client
    if not p or source ~= resourceRoot or sessions[p] then return end
    if not spawn(p,0) then return message(p,"spawn") end
    sessions[p] = {}
    menu(p)
end)

local function syncAccount(p)
    local s = sessions[p]
    if s and s.account ~= account(p) then
        DyomCore.accountChanged(p)
        menu(p)
    end
end

-- Native /login and /logout also work. Check the committed result after
-- cancellable account events. Never switch accounts in the middle of a run.
addEventHandler("onPlayerLogin",root,function()
    setTimer(syncAccount,50,1,source)
end)
addEventHandler("onPlayerLogout",root,function()
    local s = sessions[source]
    if s and s.state ~= "menu" and s.state ~= "login" then
        outputChatBox("[DYOM] Return to the main menu before logging out.",source)
        return cancelEvent()
    end
    setTimer(syncAccount,50,1,source)
end)

local function limited(p)
    local key, now = getPlayerSerial(p),getTickCount()
    local entry = attempts[key]
    if not entry or (now-entry.start)%4294967296 >= cfg.cooldownSeconds*1000 then
        entry = {start=now,count=0}
        attempts[key] = entry
        setTimer(function()
            if attempts[key] == entry then attempts[key] = nil end
        end,cfg.cooldownSeconds*1000,1)
    end
    entry.count = entry.count+1
    return entry.count > cfg.attempts
end

addEvent("dyom:account",true)
addEventHandler("dyom:account",resourceRoot,function(action,name,password)
    local p = client
    local s = sessions[p]
    if source ~= resourceRoot or not s then return end
    local function allowed(fn)
        return hasObjectPermissionTo(getThisResource(),"function."..fn,true)
    end
    if action == "logout" then
        if s.state ~= "menu" or not G.authorized(p) then return end
        if not allowed("logOut") then return message(p,"aclLogout") end
        if not logOut(p) then return message(p,"logoutFailed") end
        return syncAccount(p)
    end
    if s.state ~= "login" or account(p) then return end
    if action ~= "login" and action ~= "register" then return end
    if limited(p) then return message(p,"limit") end
    if type(name) ~= "string" or #name < 1 or #name > 64 or name:find("%c")
        or type(password) ~= "string" or #password < 1 or #password > 128 or password:find("%z") then
        return message(p,"invalid")
    end
    if not allowed("logIn") then return message(p,"aclLogin") end
    local a
    if action == "register" then
        if not cfg.registration then return message(p,"closed") end
        if not name:match("^[%w_.%-]+$") or #name < 3 or #name > 32 or #password < 8 then
            return message(p,"format")
        end
        if not canCreateAccount() then return message(p,"aclRegister") end
        a = addAccount(name,password)
        if not a then return message(p,"createFailed") end
    else
        a = getAccount(name)
    end
    if not a or not logIn(p,a,password) then
        return message(p,action == "register" and "created" or "invalid")
    end
    attempts[getPlayerSerial(p)] = nil
    syncAccount(p)
end)

addEventHandler("onPlayerWasted",root,function()
    local p = source
    local s = sessions[p]
    if not s or (s.state ~= "login" and s.state ~= "menu" and s.state ~= "editor") then return end
    setTimer(function()
        if sessions[p] ~= s or not isPedDead(p) or DyomCore.occupied(p) then return end
        if spawn(p,s.editor or 0) then visible(p,s.editor ~= nil) end
    end,1000,1)
end)

addEventHandler("onPlayerQuit",root,function() sessions[source] = nil end)
addEventHandler("onResourceStart",resourceRoot,function()
    local resource=getThisResource()
    setGameType("DYOM "..getResourceInfo(resource,"version"))
    if cfg.registration and not canCreateAccount() then
        local name = getResourceName(resource)
        outputServerLog("[DYOM] To enable registration, run: aclrequest allow "..name.." function.addAccount (then restart "..name..")")
    end
end)
addEventHandler("onResourceStop",resourceRoot,function()
    for p in pairs(sessions) do
        if isElement(p) then
            visible(p,true)
            setElementDimension(p,0)
            setCameraTarget(p,p)
        end
    end
end,true,"low-100")
