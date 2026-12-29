-- The player's sequence (Player tab): animations, walks and jumps the player's character does during the mission.
-- Every step is tied to an objective and plays once that objective has begun; steps tied to the same objective
-- follow one another. A step still playing when its objective ends finishes first, and the steps of the next
-- objective follow it. Co-op: every active player plays the step; the host's walk decides when it ends.
DyomPlayerSequence = {}
local PS = DyomPlayerSequence
local D = DyomOptions
local runs = setmetatable({},{__mode="k"})   -- mission -> {queue=,serial=,step=,idx=,walkers=,ticket=}
PS.JUMP_MS = 1400
local tickets = 0

local function players(s)
    local list = DyomCore.activePlayers(s)
    if #list == 0 then list = {s.player} end
    return list
end

local function onFoot(p)
    return isElement(p) and not isPedDead(p) and not isPedInVehicle(p)
end

-- A walk or a jump needs a player who can move: a cutscene freezes the host (and may park them hidden at the
-- camera); frozen, the player walked on the spot. The cutscene code asks PS.moving / PS.playing first; a step
-- that begins during a cutscene lets the host go here.
local function letMove(s)
    if s.hostPark and DyomCore.returnHost then DyomCore.returnHost(s) end
    if DyomCore.releaseCutsceneMotion then DyomCore.releaseCutsceneMotion(s) end
    for _,p in ipairs(players(s)) do
        if isElement(p) and isElementFrozen(p) and not getElementData(p,"dyom:parked")
            and not getElementData(p,"dyom:incapacitated") and not (s.downed and s.downed[p]) then
            setElementFrozen(p,false)
        end
    end
end

local nextStep

-- ends the step that is playing (its time is up, the walk arrived or timed out) and starts the next one
local function finish(s,run,serial)
    if run.serial ~= serial or runs[s] ~= run then return end
    for _,p in ipairs(run.animated or {}) do
        if onFoot(p) then setPedAnimation(p) end
    end
    for _,p in ipairs(run.walkers or {}) do
        -- a walk that timed out: the game stops walking and gives the controls back
        if isElement(p) and not run.arrived then triggerClientEvent(p,"dyom:playerRoute",resourceRoot,{stop=run.ticket}) end
    end
    run.step,run.animated,run.walkers,run.ticket,run.arrived = nil,nil,nil,nil,nil
    nextStep(s,run)
end

nextStep = function(s,run)
    local step = table.remove(run.queue,1)
    if not step then return end
    run.serial = run.serial+1
    local serial = run.serial
    run.step = step
    local function done() finish(s,run,serial) end
    if step.kind == "animation" then
        local ms = math.floor(step.seconds*1000+0.5)
        run.animated = {}
        for _,p in ipairs(players(s)) do
            -- an on-foot animation cannot play in a seat: a player in a vehicle keeps sitting
            if onFoot(p) and setPedAnimation(p,step.block,step.anim,step.loop and -1 or ms,step.loop,false,false,false) then
                run.animated[#run.animated+1] = p
            end
        end
        DyomCore.after(s,ms,done)
    elseif step.kind == "jump" then
        letMove(s)
        for _,p in ipairs(players(s)) do
            if onFoot(p) then triggerClientEvent(p,"dyom:playerJump",resourceRoot,step.forward and true or false) end
        end
        DyomCore.after(s,PS.JUMP_MS,done)
    else
        local points = D.waypoints(step.path or "")
        letMove(s)
        run.walkers = {}
        tickets = tickets+1
        run.ticket = "sequence"..tickets
        for _,p in ipairs(players(s)) do
            if points and #points > 0 and onFoot(p) then
                run.walkers[#run.walkers+1] = p
                triggerClientEvent(p,"dyom:playerRoute",resourceRoot,{ticket=run.ticket,points=points,
                    speed=step.speed,lock=true,objective=s.idx,sequence=true})
            end
        end
        if #run.walkers == 0 then return done() end
        if (step.timeout or 0) > 0 then DyomCore.after(s,step.timeout*1000,done) end
    end
end

-- an objective has begun (server.lua, right after "dyom:objective" went out)
function PS.objective(s)
    local steps = s.m.player and s.m.player.actions
    if not steps or #steps == 0 then return end
    local run = runs[s]
    if not run then
        run = {queue={},serial=0,idx=0}
        runs[s] = run
    end
    if s.idx <= run.idx then
        -- a retry from a checkpoint: the steps of the objectives from there play again
        run.queue,run.step,run.animated,run.walkers,run.ticket = {},nil,nil,nil,nil
        run.serial = run.serial+1
    end
    run.idx = s.idx
    -- a player route objective takes the controls: a sequence walk still going ends here
    local o = s.m.objectives[s.idx]
    if run.step and run.step.kind == "move" and o and o.type == "playerRoute" then finish(s,run,run.serial) end
    for _,step in ipairs(steps) do
        if step.objective == s.idx then run.queue[#run.queue+1] = step end
    end
    if not run.step then nextStep(s,run) end
end

-- a step is playing or waiting (the host is filmed where they are, not parked at the camera)
function PS.playing(s)
    local run = runs[s]
    return run and (run.step or run.queue[1]) and true or false
end

-- a walk or jump is playing or waiting (the cutscene must not freeze the player)
function PS.moving(s)
    local run = runs[s]
    if not run then return false end
    if run.step and run.step.kind ~= "animation" then return true end
    for _,step in ipairs(run.queue) do
        if step.kind ~= "animation" then return true end
    end
    return false
end

-- the walk of a sequence step reached its last point (client/player_route.lua)
DyomGame.on("dyom:playerRouteArrived",resourceRoot,function(_,ticket)
    if type(ticket) ~= "string" then return end
    for s,run in pairs(runs) do
        if run.ticket == ticket and run.walkers then
            -- the host's walk decides; a guest's only when the host is not walking
            local decides = run.walkers[1]
            for _,p in ipairs(run.walkers) do if p == s.player then decides = p end end
            if client ~= decides then return end
            run.arrived = true
            return finish(s,run,run.serial)
        end
    end
end)
