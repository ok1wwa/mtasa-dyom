-- The failsafe key (client/failsafe.lua): passes an objective that cannot be finished, for example because an actor is
-- stuck in a wall or a pick-up lies outside the map. What the rest of the mission counts on still happens: stuck
-- targets die, items and weapons go to the player, pick-ups count as collected. Only the host can use it, a cutscene is
-- skipped with Space instead, and a run that used it pays no reward and does not count as the author's own test.
DyomFailsafe = {AFTER_MS=5000}
local F,D = DyomFailsafe,DyomOptions

local function players(s)
    local list = {}
    for _,p in ipairs({s.player,unpack(s.members or {})}) do
        if isElement(p) and not isPedDead(p) and DyomCore.active(s,p) then list[#list+1] = p end
    end
    return list
end

local function give(s,weapon,ammo)
    for _,p in ipairs(players(s)) do giveWeapon(p,weapon,math.max(1,ammo or 1),true) end
end

local help = {}
-- actors who have to survive stay alive; the objective is passed without them
function help.kill(s)
    for _,id in ipairs(s.targets or {}) do
        local ped,row = s.peds[id],s.m.peds[id]
        if isElement(ped) and not isPedDead(ped) and row and not row.mustSurvive
            and not ((row.survive or 0) > 0 and s.idx <= row.survive) then killPed(ped) end
    end
end
function help.missionItemCollect(s,o)
    if s.items[o.itemId] then return end
    s.items[o.itemId] = {name=o.itemName,model=o.itemModel,carrier=s.player}
    DyomCore.reportInventory(s)
end
function help.collect(s,o)
    if (o.weapon or 0) > 0 then return give(s,o.weapon,o.ammo) end
    for _,p in ipairs(players(s)) do DyomCore.collectEffect(s,p,o.model) end
end
local function collectAll(s,o)
    for _,id in ipairs(D.ids(o.pickups,50)) do
        local row = s.m.pickups[id]
        if row and s.collected[id] ~= true then
            if s.personalPickups then
                local taken = type(s.collected[id]) == "table" and s.collected[id] or {}
                for _,slot in pairs(s.playerNumbers) do taken[slot] = true end
                s.collected[id] = taken
            else s.collected[id] = true end
            if row.kind == "weapon" and (row.weapon or 0) > 0 then give(s,row.weapon,row.ammo) end
        end
    end
end
help.collectSet = collectAll
function help.checkpoint(s,o) if o.pickups and o.pickups ~= "" then collectAll(s,o) end end

-- why it cannot be used now (a code for the player's game), or nil
function F.refuse(s,player)
    if not s or s.failed or s.done or s.restoring or s.pendingAssets then return "idle" end
    if s.player ~= player then return "host" end
    local o = s.m.objectives[s.idx]
    if not o then return "idle" end
    if o.type == "cutscene" then return "cutscene" end
    if getTickCount()-(s.objectiveAt or 0) < F.AFTER_MS then return "early" end
end

function F.pass(s)
    local index = s.idx
    local o = s.m.objectives[index]
    -- kept with the mission of this run, so a retry from a respawn point knows it too
    s.m.skipped = true
    s.m.unpaid = s.m.unpaid or s.pays
    s.pays = false
    if help[o.type] then help[o.type](s,o) end
    -- most objectives notice it themselves; the others are passed here
    DyomCore.after(s,700,function()
        if DyomCore.running[s.player] == s and s.idx == index and not s.failed and not s.done then DyomCore.advance(s.player) end
    end,s.objTimers)
    for _,p in ipairs({s.player,unpack(s.members or {})}) do
        if isElement(p) then triggerClientEvent(p,"dyom:failsafe",resourceRoot,"passed",index) end
    end
end

addEvent("dyom:failsafe",true)
DyomGame.on("dyom:failsafe",resourceRoot,function(index)
    if source ~= resourceRoot or not client then return end
    local s = DyomCore.running[client]
    for _,session in pairs(DyomCore.running) do
        for _,member in ipairs(not s and session.members or {}) do if member == client then s = session end end
    end
    local code = F.refuse(s,client)
    if not code and index ~= s.idx then code = "early" end
    if code then return triggerClientEvent(client,"dyom:failsafe",resourceRoot,code) end
    F.pass(s)
end)
