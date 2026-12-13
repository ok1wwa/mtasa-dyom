-- Actor AI (client)
-- Ped control states are driven from the client that syncs the ped. In a mission
-- the server assigns the host as the preferred syncer for mission actors.
--   enemy   -> attacks the player
--   friend  -> attacks the nearest enemy in range
--   follow  -> keeps near the host within its author-defined radius
--   neutral -> stands still

local FIRE_RANGE = 35
local MELEE_RANGE = 2.5
local D = DyomOptions
local C = DyomCombat
local tasks = {}
local alertUntil = setmetatable({},{__mode="k"})
local alarmState = setmetatable({},{__mode="k"})
local tactical = {}
local legacy = {}
local lead,partners = localPlayer,{}

-- the player this follower walks after (co-op shares the followers out, see server.lua)
local function followLead(ped)
    local player = getElementData(ped,"dyom:followPlayer")
    if isElement(player) and not getElementData(player,"dyom:incapacitated") then return player end
    return lead
end
-- a player waiting hidden at a cutscene camera (server.lua): followers stay where they are
local function leadAway(player)
    return not isElement(player) or getElementData(player,"dyom:parked")
end
-- an actor hit by a player turns on that player for a while, even from outside its attack radius
local provoked = setmetatable({},{__mode="k"})   -- [ped] = {by=player, untilT=tick}
local PROVOKE_MS,PROVOKE_RADIUS = 15000,60
-- NPC gunfire is only simulated in the game that syncs the ped, and damage to a player is decided in that player's
-- own game. An actor fighting another player tells the server (after 0.8 s on the same target); the server weighs
-- it and hands the actor to that player's game when it is close (server_ped_sync.lua).
local handover = setmetatable({},{__mode="k"})   -- [ped] = {target=player, since=tick, sent=tick}
local function checkHandover(ped,target)
    if not isElement(target) or getElementType(target) ~= "player" or target == localPlayer then
        handover[ped] = nil
        return
    end
    local now = getTickCount()
    local h = handover[ped]
    if not h or h.target ~= target then
        handover[ped] = {target=target,since=now,sent=0}
        return
    end
    if now-h.since >= 800 and now-h.sent >= 3000 then
        h.sent = now
        triggerServerEvent("dyom:pedHandover",resourceRoot,ped,target)
    end
end
-- Co-op: the server chooses whose game runs each actor and what each enemy fights (server_ped_sync.lua). This
-- game reports what its actors see and their AI state (so another game can take over where this one stopped),
-- and follows the server's target ("dyom:target").
local sawQueue,sawAt = {},setmetatable({},{__mode="k"})   -- [ped] = {[player] = tick of the last report}
local function reportSaw(ped,player)
    local now = getTickCount()
    local seen = sawAt[ped] or {}
    sawAt[ped] = seen
    if now-(seen[player] or 0) < 1000 then return end
    seen[player] = now
    sawQueue[#sawQueue+1] = ped
    sawQueue[#sawQueue+1] = player
end
local function serverTarget(ped)
    local player = getElementData(ped,"dyom:target")
    if isElement(player) and getElementType(player) == "player" and not isPedDead(player)
        and not getElementData(player,"dyom:incapacitated") then return player end
end
local jumped = setmetatable({},{__mode="k"})        -- [ped] = id of the jump step already performed
local moveProgress = setmetatable({},{__mode="k"})  -- [ped] = {id=step id, index=next point} of a "move" step
local routeBroken = setmetatable({},{__mode="k"})   -- [ped] = true once a route-first actor broke off its route / animation
function dyomProvokePed(ped,player)
    if isElement(ped) and isElement(player) and getElementType(player) == "player" then
        provoked[ped] = {by=player,untilT=getTickCount()+PROVOKE_MS}
        local ai = getElementData(ped,"dyom:ai")
        if type(ai) == "table" and ai.routeFirst and not routeBroken[ped] then
            -- shot at: it stops its route or animation now (the server ends an action sequence)
            routeBroken[ped] = true
            triggerServerEvent("dyom:actorNoticed",resourceRoot,ped)
        end
    end
end
addEventHandler("onClientPedDamage",resourceRoot,function(attacker)
    if not isElementSyncer(source) or not isElement(attacker) then return end
    local player = getElementType(attacker) == "vehicle" and getVehicleController(attacker) or attacker
    if isElement(player) and getElementType(player) == "player" then dyomProvokePed(source,player) end
end)
local remoteMovement = {}
local sentMovement = false
-- Co-op: an actor steered by another player's game is only moved by MTA's position updates here.
-- Pressing "forwards" on this copy (as before) made it run ahead on its own and then jump back to
-- where the other game had it. Now this copy only plays the walk / run animation in place, while its
-- position keeps coming from the other game, so it no longer slides or snaps back.
local MOVE_ANIM = {[1]="walk_civi",[2]="run_civi",[3]="sprint_civi"}
local function scripted(ped)
    if getElementData(ped,"dyom:anim") then return true end   -- a server animation (server_ped_sync.lua)
    local step = getElementData(ped,"dyom:actionStep")
    return getElementData(ped,"dyom:scriptedAnim") or (type(step)=="table" and step.kind=="animation")
end
local function clearMovement(ped)
    local state = remoteMovement[ped]
    if isElement(ped) then
        if not isElementSyncer(ped) then setPedControlState(ped,"fire",false) end
        -- A server animation may already have replaced our local gait.
        if state and state.anim then
            local block,anim = getPedAnimation(ped)
            if block and block:lower()=="ped" and anim and anim:lower()==state.anim then setPedAnimation(ped) end
        end
    end
    remoteMovement[ped] = nil
end
-- (server animations for players who see an actor later: client/anim_sync.lua)

local function resetMovement()
    for ped in pairs(remoteMovement) do clearMovement(ped) end
    sentMovement = false
end
addEventHandler("dyom:started",resourceRoot,function(host,guests)
    resetMovement()
    lead,partners = host or localPlayer,guests or {}
end)
addEventHandler("dyom:ended",resourceRoot,function()
    resetMovement()
    lead,partners = localPlayer,{}
end)
-- a partner who rejoined the running mission (/dyomrejoin)
addEvent("dyom:partnerJoined",true)
addEventHandler("dyom:partnerJoined",resourceRoot,function(player)
    if player == localPlayer or not isElement(player) then return end
    for _,partner in ipairs(partners) do if partner == player then return end end
    partners[#partners+1] = player
end)
addEvent("dyom:partnerLeft",true)
addEventHandler("dyom:partnerLeft",resourceRoot,function(player)
    for ped,state in pairs(remoteMovement) do
        if state.owner == player then clearMovement(ped) end
    end
    for i,partner in ipairs(partners) do
        if partner == player then table.remove(partners,i); return end
    end
end)
addEvent("dyom:pedMovement",true)
addEventHandler("dyom:pedMovement",resourceRoot,function(owner,movement)
    for ped,state in pairs(remoteMovement) do
        if state.owner == owner and not movement[ped] then clearMovement(ped) end
    end
    for ped,speed in pairs(movement) do
        if isElement(ped) and isElementStreamedIn(ped) and not isElementSyncer(ped)
            and not isPedDead(ped) and not isPedInVehicle(ped)
            and not scripted(ped) then
            local state = remoteMovement[ped] or {}
            state.owner,state.expires = owner,getTickCount()+900
            remoteMovement[ped] = state
            local gait = speed%10
            local punching = speed >= 10 and getPedWeapon(ped) <= 15
            local anim = not punching and MOVE_ANIM[gait] or nil
            local block,current = getPedAnimation(ped)
            if anim ~= state.anim or (anim and (not current or current:lower() ~= anim)) then
                if anim then setPedAnimation(ped,"ped",anim,-1,true,false,true,false)   -- in place: no root motion
                elseif state.anim and block and block:lower()=="ped" and current and current:lower()==state.anim then setPedAnimation(ped) end
                state.anim = anim
            end
            -- fist fights: mirror the swing so co-op partners see the punches (never mirror gunfire)
            setPedControlState(ped,"fire",punching)
        end
    end
end)

local function findRotation(x1, y1, x2, y2)
    local t = -math.deg(math.atan2(x2 - x1, y2 - y1))
    return t < 0 and t + 360 or t
end

local function idle(ped)
    setPedControlState(ped, "aim_weapon", false)
    setPedControlState(ped, "fire", false)
    setPedControlState(ped, "vehicle_fire", false)
    setPedControlState(ped, "vehicle_look_left", false)
    setPedControlState(ped, "vehicle_look_right", false)
    setPedControlState(ped, "forwards", false)
    setPedControlState(ped, "sprint", false)
    setPedControlState(ped, "walk", false)
end

-- Local controls survive a syncer change. Release them before showing remote movement.
local controlled = setmetatable({},{__mode="k"})
local function updateOwner(ped)
    if isElementSyncer(ped) then
        if remoteMovement[ped] then clearMovement(ped) end
        controlled[ped] = true
    elseif controlled[ped] then
        controlled[ped] = nil
        idle(ped)
        setPedControlState(ped,"jump",false)
        setPedControlState(ped,"crouch",false)
    end
end

local function attack(ped, target)
    local x, y, z = getElementPosition(ped)
    local tx, ty, tz = getElementPosition(target)
    local d = getDistanceBetweenPoints3D(x, y, z, tx, ty, tz)
    setPedRotation(ped, findRotation(x, y, tx, ty))
    local weapon = getPedWeapon(ped)
    local accuracy = getElementData(ped, "dyom:accuracy") or 50

    if weapon > 15 and (weapon < 22 or weapon > 34 or getPedTotalAmmo(ped) > 0) then   -- carries a usable gun
        local clear = C.lineOfFire(ped, target, x, y, z + 0.7, tx, ty, tz + 0.7)
        -- lower accuracy = wider aim spread and fewer shots
        local spread = (100 - accuracy) / 100 * 2.0
        setPedAimTarget(ped,
            tx + (math.random() - 0.5) * 2 * spread,
            ty + (math.random() - 0.5) * 2 * spread,
            tz + 0.3 + (math.random() - 0.5) * spread)
        setPedControlState(ped, "aim_weapon", true)
        setPedControlState(ped, "fire", clear and d < FIRE_RANGE and math.random(100) <= 40 + accuracy * 0.6)
        setPedControlState(ped, "forwards", false)
    else                  -- melee: run at the target, then keep swinging while pressed against it
        C.melee(ped, legacy[ped] or {}, x, y, z, tx, ty, tz)
    end
end

local driving = {}
local chasers = {}   -- [ped] = {vehicle,target,mode,expire}: drivers chasing / escorting the player
local function driveControl(ped,accelerator,brake,handbrake,left,right)
    setPedAnalogControlState(ped,"accelerate",accelerator)
    setPedAnalogControlState(ped,"brake_reverse",brake)
    setPedControlState(ped,"handbrake",handbrake)
    setPedAnalogControlState(ped,"vehicle_left",left)
    setPedAnalogControlState(ped,"vehicle_right",right)
end

local function driveToward(ped,vehicle,x,y,tx,ty,distance)
    if distance < 5 then
        driveControl(ped,0,0,true,0,0)
        return
    end
    local vx,vy,vz = getElementVelocity(vehicle)
    local speed = (vx*vx+vy*vy+vz*vz)^0.5*180
    local _,_,heading = getElementRotation(vehicle)
    local steering = (findRotation(x,y,tx,ty)-heading+180)%360-180
    local scale = math.min(0.65,math.abs(steering)/50)
    local cap = distance < 13 and 13 or 31
    driveControl(ped,speed < cap and 0.55 or 0,speed > cap+8 and 0.35 or 0,false,
        steering > 0 and scale or 0,steering < 0 and scale or 0)
end

local function followRoute(ped,route)
    if not isPedInVehicle(ped) then idle(ped) end
    if route[3] then
        local vehicle = getPedOccupiedVehicle(ped)
        if not isElement(vehicle) or getVehicleOccupant(vehicle,0) ~= ped then return end
        local x,y = getElementPosition(vehicle)
        local distance = getDistanceBetweenPoints2D(x,y,route[1],route[2])
        driveToward(ped,vehicle,x,y,route[1],route[2],distance)
        driving[ped] = true
    elseif not isPedInVehicle(ped) then
        local x,y = getElementPosition(ped)
        if getDistanceBetweenPoints2D(x,y,route[1],route[2]) > 1.5 then
            setPedRotation(ped,findRotation(x,y,route[1],route[2]))
            setPedControlState(ped,"forwards",true)
            setPedControlState(ped,"walk",true)
        end
        driving[ped] = false
    end
end

local function crouch(ped, enabled)
    if isPedDucked(ped) ~= enabled then
        setPedControlState(ped,"crouch",true)
        setTimer(function()
            if isElement(ped) and isElementSyncer(ped) then setPedControlState(ped,"crouch",false) end
        end,50,1)
    end
end

local function clearPath(ped,x,y,z,tx,ty,tz)
    return isLineOfSightClear(x,y,z,tx,ty,tz,true,true,false,true,false,false,false,ped)
end

local function safeShot(ped,target,x,y,z,tx,ty,tz)
    local hit,_,_,_,element = processLineOfSight(x,y,z,tx,ty,tz,
        true,true,true,true,false,false,false,false,ped)
    return not hit or element == target or (isPedInVehicle(target) and element == getPedOccupiedVehicle(target))
end

local function seekCover(ped,home,x,y,z,tx,ty,tz)
    for i=0,7 do
        local angle = i*math.pi/4
        local cx,cy = x+math.cos(angle)*3, y+math.sin(angle)*3
        if not home or getDistanceBetweenPoints2D(cx,cy,home[1],home[2]) <= D.holdRadius-1 then
            local ground = getGroundPosition(cx,cy,z+1.5)
            if ground and math.abs(ground-(z-1)) < 0.65
                and clearPath(ped,x,y,z,cx,cy,ground+1)
                and not clearPath(ped,cx,cy,ground+0.65,tx,ty,tz+0.4)
                and clearPath(ped,cx,cy,ground+1.55,tx,ty,tz+0.4) then
                return {cx,cy}
            end
        end
    end
end

local walkWatch = setmetatable({},{__mode="k"})   -- [ped] = progress watch (D.waypointStuck)
local function followWaypoints(ped,path,index,loop,speed,x,y,z)
    if not path or not path[index] then return index end
    local _,_,rot = getElementRotation(ped)
    local watch = walkWatch[ped] or {}
    walkWatch[ped] = watch
    for _=1,#path do
        local point = path[index]
        local horizontal = getDistanceBetweenPoints2D(x,y,point[1],point[2])
        if not D.waypointReached(x,y,z,point,speed,rot)
            and not D.waypointStuck(watch,point,horizontal,getTickCount(),6000) then
            setElementRotation(ped,0,0,findRotation(x,y,point[1],point[2]),"default",true)
            crouch(ped,speed=="crouch")
            -- slow down only for the last point of a route that ends (not at every point on the way)
            local arriving = index == #path and not loop and horizontal <= 2.5
            setPedControlState(ped,"walk",speed=="walk" or speed=="crouch" or arriving)
            setPedControlState(ped,"sprint",speed=="sprint" and not arriving)
            setPedControlState(ped,"forwards",true)
            return index
        end
        index = index + 1
        if index > #path then
            if not loop then
                if speed == "crouch" then crouch(ped,false) end
                return index
            end
            index = 1
        end
    end
    return index
end

local function updateTactical(ped,ai,target,task)
    local state = tactical[ped]
    local mode,now = ai.behaviour,getTickCount()
    local hold = mode == "GUARD" or mode == "ALLY_HOLD"
    local home = hold and ai.home
    local x,y,z = getElementPosition(ped)
    local range = home and getDistanceBetweenPoints2D(x,y,home[1],home[2])
    idle(ped)
    local function move(tx,ty,walk,sprint)
        crouch(ped,false)
        setElementRotation(ped,0,0,findRotation(x,y,tx,ty),"default",true)
        setPedControlState(ped,"walk",walk)
        setPedControlState(ped,"sprint",sprint)
        setPedControlState(ped,"forwards",true)
    end
    if home and range >= D.holdRadius-1 then
        state.cover = nil
        move(home[1],home[2],true,false)
        return
    end
    if target then
        local tx,ty,tz = getElementPosition(target)
        state.target,state.lastSeen,state.lastPosition = target,now,{tx,ty,tz}
        local distance = getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
        local flat = getDistanceBetweenPoints2D(x,y,tx,ty)
        local weapon = getPedWeapon(ped)
        local armed = C.isGun(weapon,getPedTotalAmmo(ped))
        local accuracy = getElementData(ped,"dyom:accuracy") or 50
        local canAdvance = not hold and (mode~="ALLY_FOLLOW" or flat<10)
        if armed then
            C.gunfight(ped,state,target,{
                home=home,radius=D.holdRadius-1,hold=hold,
                approach=canAdvance and distance>16,sprintFrom=22,
                spread=(100-accuracy)*0.006,range=FIRE_RANGE,accuracy=accuracy,
                coverChance=hold and 0.45 or 0.3,rush=D.enemy(getElementData(ped,"dyom:group")) and true or false})
        else
            idle(ped)
            -- hold units may step out to hit someone close by, but never leave their post
            local chase = canAdvance or (hold and distance<=12 and range<D.holdRadius-2)
            if chase or distance<=C.MELEE_REACH then
                C.melee(ped,state,x,y,z,tx,ty,tz)
            else
                C.crouch(ped,false)
                setElementRotation(ped,0,0,findRotation(x,y,tx,ty),"default",true)
            end
        end
        return
    end
    state.cover,state.coverWanted,state.fire,state.expose,state.rushUntil = nil,nil,nil,nil,nil
    C.release(ped)
    if state.lastPosition and now-state.lastSeen<3000 then
        local point = state.lastPosition
        if mode=="ASSAULT" and getDistanceBetweenPoints2D(x,y,point[1],point[2])>2 then
            move(point[1],point[2],false,false)
        else
            crouch(ped,true)
        end
        return
    end
    state.target = nil
    crouch(ped,false)
    if hold then
        if range>1 then move(home[1],home[2],true,false) end
        return
    end
    if type(task)=="table" then
        if task.mode=="move" or task.mode=="patrol" then
            state.waypoint = followWaypoints(ped,task.path,state.waypoint,task.mode=="patrol" and task.loop~=false,
                task.mode=="patrol" and task.speed or "walk",x,y,z)
        end
    elseif mode=="PATROL" then
        state.waypoint = followWaypoints(ped,ai.path,state.waypoint,ai.patrolLoop~=false,ai.patrolSpeed or "walk",x,y,z)
    elseif mode=="ALLY_FOLLOW" and not isPedDead(followLead(ped)) and not leadAway(followLead(ped)) then
        local tx,ty,tz = getElementPosition(followLead(ped))
        local distance = getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
        if distance>5 and math.abs(tz-z)<3 then move(tx,ty,distance<8,distance>18) end
    end
end

setTimer(function()
    local peds = getElementsByType("ped",resourceRoot,true)
    local interior,dimension = getElementInterior(localPlayer),getElementDimension(localPlayer)
    local activeDrivers = {}
    for _, ped in ipairs(peds) do
        local group = getElementData(ped, "dyom:group")
        if group then updateOwner(ped) end
        local ai = getElementData(ped,"dyom:ai") or {}
        local attackRadius = ai.attackRadius or D.attackRadius.default
        local anger = provoked[ped]
        if anger and getTickCount() < anger.untilT then
            attackRadius = math.max(attackRadius,PROVOKE_RADIUS)
            alertUntil[ped] = math.max(alertUntil[ped] or 0,anger.untilT)
        else provoked[ped],anger = nil,nil end
        local alarm = getElementData(ped,"dyom:alarm")
        if type(alarm) == "table" then
            -- a security camera raised the alarm: wider sight radius and alert state for the alarm duration
            local state = alarmState[ped]
            local tick = getTickCount()
            if not state or state.n ~= alarm.n then
                state = {n=alarm.n,expires=tick+(tonumber(alarm.seconds) or 20)*1000}
                alarmState[ped] = state
            end
            if tick < state.expires then
                attackRadius = math.max(attackRadius,tonumber(alarm.radius) or 60)
                alertUntil[ped] = math.max(alertUntil[ped] or 0,state.expires)
            end
        end
        local vehicle = getPedOccupiedVehicle(ped)
        if vehicle and group and isElementSyncer(ped) and not isPedDead(ped) then
            local target,best = nil,math.huge
            local x,y,z = getElementPosition(ped)
            if getElementData(ped,"dyom:vehicleFire") and getPedWeapon(ped)>15 then
                local function consider(other)
                    if not isElement(other) or isPedDead(other) or getElementData(other,"dyom:incapacitated") or getPedOccupiedVehicle(other)==vehicle
                        or getElementDimension(other)~=dimension or getElementInterior(other)~=interior then return end
                    local tx,ty,tz = getElementPosition(other)
                    local distance = getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
                    if distance<=attackRadius and distance<best then target,best=other,distance end
                end
                if D.enemy(group) then
                    consider(lead)
                    if not dyomCutsceneActive then
                        for _,partner in ipairs(partners) do consider(partner) end
                    end
                end
                for _,other in ipairs(peds) do
                    if other~=ped and D.hostile(group,getElementData(other,"dyom:group"),ai.fightRivals) then consider(other) end
                end
            end
            setPedDoingGangDriveby(ped,target~=nil)
            if target then
                local tx,ty,tz=getElementPosition(target)
                local clear=C.lineOfFire(vehicle,target,x,y,z+0.7,tx,ty,tz+0.7)
                local matrix=getElementMatrix(vehicle)
                local side=matrix and ((tx-x)*matrix[1][1]+(ty-y)*matrix[1][2]) or 0
                setPedAimTarget(ped,tx,ty,tz+0.3)
                setPedControlState(ped,"aim_weapon",true)
                setPedControlState(ped,"vehicle_look_left",side<0)
                setPedControlState(ped,"vehicle_look_right",side>=0)
                setPedControlState(ped,"vehicle_fire",clear)
            else
                setPedControlState(ped,"aim_weapon",false)
                setPedControlState(ped,"vehicle_fire",false)
                setPedControlState(ped,"vehicle_look_left",false)
                setPedControlState(ped,"vehicle_look_right",false)
            end
        end
        -- driver AI: follow / ram the player (from the actor property or a Sequence task)
        local chasing = false
        if vehicle and group and isElementSyncer(ped) and not isPedDead(ped) and getVehicleOccupant(vehicle,0) == ped then
            local chaseTask = getElementData(ped,"dyom:task")
            local chaseMode = ai.driveMode
            if type(chaseTask) == "table" and chaseTask.mode and chaseTask.mode:sub(1,5) == "drive" then
                chaseMode = chaseTask.mode:find("attack") and "attack player" or "follow player"
            end
            if chaseMode == "follow player" or chaseMode == "attack player" then
                chasing = true
                local x,y,z = getElementPosition(vehicle)
                local target,best = nil,math.huge
                local function candidate(other)
                    if not isElement(other) or isPedDead(other) or getElementData(other,"dyom:incapacitated") or getElementDimension(other)~=dimension
                        or getElementInterior(other)~=interior or getPedOccupiedVehicle(other)==vehicle then return end
                    local tx,ty,tz = getElementPosition(other)
                    local d = getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
                    if d < best then target,best = other,d end
                end
                candidate(lead)
                if not dyomCutsceneActive then for _,partner in ipairs(partners) do candidate(partner) end end
                -- attack: no radius limit; follow: within the attack radius (at least 100 m), DYOM drivers from anywhere
                local range = (chaseMode == "follow player" and not getElementData(ped,"dyom:chaseFar"))
                    and math.max(attackRadius,100) or math.huge
                if target and best <= range and not dyomCutsceneActive then
                    -- the actual driving runs every frame (see the pre-render handler below)
                    chasers[ped] = {vehicle=vehicle,target=target,mode=chaseMode == "follow player" and "follow" or "ram",
                        expire=getTickCount()+500}
                    activeDrivers[ped] = true
                    driving[ped] = vehicle
                else
                    chasers[ped] = nil
                    driveControl(ped,0,0,true,0,0)
                    activeDrivers[ped] = true
                    driving[ped] = vehicle
                end
            end
        end
        local route = getElementData(ped,"dyom:route")
        local task = getElementData(ped,"dyom:task")
        local board = getElementData(ped,"dyom:board") or getElementData(ped,"dyom:followBoard")
        local action = getElementData(ped,"dyom:actionStep")
        if type(action)=="table" and not vehicle and not isPedDead(ped) and isElementSyncer(ped) then
            if action.kind=="jump" then
                -- one jump per step: press jump briefly (and forwards for a leap), then let go
                if jumped[ped] ~= action.id then
                    jumped[ped] = action.id
                    idle(ped)
                    setPedControlState(ped,"jump",true)
                    if action.forward then setPedControlState(ped,"forwards",true) end
                    setTimer(function()
                        if isElement(ped) then setPedControlState(ped,"jump",false) end
                    end,180,1)
                    setTimer(function()
                        if isElement(ped) then setPedControlState(ped,"forwards",false) end
                    end,650,1)
                end
            else
                idle(ped)
            end
            if action.kind=="move" and type(action.path)=="table" and action.path[1] then
                -- the whole path: walk through the points, stop at the last one (or go round when it loops)
                local x,y,z = getElementPosition(ped)
                local progress = moveProgress[ped]
                if not progress or progress.id ~= action.id then
                    progress = {id=action.id,index=1}
                    moveProgress[ped] = progress
                end
                if progress.index <= #action.path then
                    progress.index = followWaypoints(ped,action.path,progress.index,action.loop,action.speed,x,y,z)
                end
            end
        elseif getElementData(ped,"dyom:scriptedAnim") and not vehicle and isElementSyncer(ped) then
            idle(ped)
        elseif type(board) == "table" and isElement(board.vehicle) and isElementSyncer(ped)
            and not isPedDead(ped) and not isPedInVehicle(ped) then
            idle(ped)
            local x,y = getElementPosition(ped)
            local vx,vy = getElementPosition(board.vehicle)
            setPedRotation(ped,findRotation(x,y,vx,vy))
            setPedControlState(ped,"forwards",true)
            setPedControlState(ped,"walk",board.speed == "walk")
            setPedControlState(ped,"sprint",board.speed == "sprint")
        elseif type(route) == "table" and isElementSyncer(ped) and not isPedDead(ped) and not chasing
            and (vehicle or (ai.behaviour~="GUARD" and ai.behaviour~="ALLY_HOLD")) then
            followRoute(ped,route)
            activeDrivers[ped] = true
        elseif group and isElementSyncer(ped)
            and not isPedDead(ped) and not isPedInVehicle(ped)
            and getElementInterior(ped) == interior and getElementDimension(ped) == dimension then
            local x,y,z = getElementPosition(ped)
            local useTactics = ai.behaviour and ai.behaviour~="Legacy"
            if useTactics and not tactical[ped] then tactical[ped]={waypoint=1,phase=math.random(0,1249)} end
            local function distance(other)
                local ox,oy,oz = getElementPosition(other)
                return getDistanceBetweenPoints3D(x,y,z,ox,oy,oz)
            end
            local target,best = nil,math.huge
            local function considerPlayer(other)
                if not isElement(other) or isPedDead(other) or getElementData(other,"dyom:incapacitated") or getElementDimension(other)~=dimension
                    or getElementInterior(other)~=interior or getElementData(other,"dyom:parked") then return end
                local d = distance(other)
                local tx,ty,tz = getElementPosition(other)
                local visible = true
                local chosen = other == serverTarget(ped)   -- the server's pick: it knows about this player
                if ai.sightMode == "cone" and chosen then
                    visible = C.lineOfFire(ped,other,x,y,z+0.7,tx,ty,tz+0.7)
                elseif ai.sightMode == "cone" then
                    -- unnoticed: must be inside the cone; alerted: attacks in all directions while it has a clear view,
                    -- and the alert timer counts down while the view is broken
                    local now = getTickCount()
                    local alert = alertUntil[ped] and now < alertUntil[ped]
                    local _,_,rz = getElementRotation(ped)
                    visible = (alert or D.inCone(x,y,rz,tx,ty,ai.coneAngle))
                        and C.lineOfFire(ped,other,x,y,z+0.7,tx,ty,tz+0.7)
                    if visible and d <= attackRadius then
                        if not alert then triggerServerEvent("dyom:actorNoticed",resourceRoot,ped) end
                        alertUntil[ped] = now+(tonumber(ai.alertSeconds) or 10)*1000
                    end
                end
                -- route / animation first: ignore players until one is close (or someone shot at it)
                if ai.routeFirst and not routeBroken[ped] then
                    if d > D.routeBreakRadius and not anger then return end
                    routeBroken[ped] = true
                end
                -- the player who just shot it counts as closer: it answers its attacker first
                local rank = (anger and anger.by == other) and d*0.5 or d
                if chosen then rank = -1 end   -- the server shares enemies out fairly: its pick wins when in sight
                local reach = chosen and math.max(attackRadius,PROVOKE_RADIUS) or attackRadius
                if visible and d <= reach and (not useTactics or C.lineOfFire(ped,other,x,y,z+0.75,tx,ty,tz+0.45)) then
                    reportSaw(ped,other)
                    if rank < best then target,best = other,rank end
                end
            end
            if D.enemy(group) then
                considerPlayer(lead)
                if not dyomCutsceneActive then
                    for _,partner in ipairs(partners) do considerPlayer(partner) end
                end
            end
            for _, other in ipairs(peds) do
                if other ~= ped and (not ai.routeFirst or routeBroken[ped])
                    and D.hostile(group,getElementData(other,"dyom:group"),ai.fightRivals)
                    and not isPedDead(other) and getElementInterior(other) == interior
                    and getElementDimension(other) == dimension then
                    local d = distance(other)
                    local tx,ty,tz = getElementPosition(other)
                    if d <= attackRadius and d < best and (not useTactics or C.lineOfFire(ped,other,x,y,z+0.75,tx,ty,tz+0.45)) then best,target = d,other end
                end
            end
            if not target and legacy[ped] and legacy[ped].fighting then
                local ls = legacy[ped]
                ls.fighting,ls.cover,ls.coverWanted,ls.fire,ls.expose,ls.rushUntil = nil,nil,nil,nil,nil,nil
                C.release(ped)
                crouch(ped,false)
            end
            if #partners > 0 then checkHandover(ped,target) end
            -- the server's target is out of sight: assault and patrol units go and look where it is
            if not target and useTactics and tactical[ped] and (ai.behaviour == "ASSAULT" or ai.behaviour == "PATROL")
                and (not ai.routeFirst or routeBroken[ped]) then
                local wanted = serverTarget(ped)
                if wanted and getElementDimension(wanted) == dimension and getElementInterior(wanted) == interior then
                    local tx,ty,tz = getElementPosition(wanted)
                    tactical[ped].lastPosition,tactical[ped].lastSeen = {tx,ty,tz},getTickCount()-1500
                end
            end
            if useTactics then
                updateTactical(ped,ai,target,task)
            elseif target then
                local st = legacy[ped]
                if not st then
                    st = {phase=math.random(0,1249),anchor={x,y}}
                    legacy[ped] = st
                end
                if C.isGun(getPedWeapon(ped),getPedTotalAmmo(ped)) then
                    -- legacy gunmen hold their ground but now use nearby low cover (within 8 m of their post)
                    idle(ped)
                    local accuracy = getElementData(ped,"dyom:accuracy") or 50
                    C.gunfight(ped,st,target,{home=st.anchor,radius=8,hold=false,approach=false,
                        spread=(100-accuracy)/100*2.0,range=FIRE_RANGE,accuracy=accuracy,
                        coverChance=0.3,rush=D.enemy(group) and true or false})
                    st.fighting = true
                else
                    attack(ped,target)
                end
            elseif type(task) == "table" then
                idle(ped)
                if task.mode=="move" or task.mode=="patrol" then
                    tasks[ped] = followWaypoints(ped,task.path,tasks[ped] or 1,task.mode=="patrol" and task.loop~=false,
                        task.mode=="patrol" and task.speed or "run",x,y,z)
                end
            elseif group == "follow" then
                idle(ped)
                local leader = followLead(ped)
                local tx,ty,tz = getElementPosition(leader)
                local d = distance(leader)
                local radius = tonumber(getElementData(ped,"dyom:follow")) or 20
                if d > 2.8 and d <= radius and not isPedDead(leader) and not leadAway(leader) then
                    setPedRotation(ped,findRotation(x,y,tx,ty))
                    setPedControlState(ped,"forwards",true)
                    setPedControlState(ped,"sprint",d > 10)
                end
            else idle(ped) end
        end
    end
    for ped,vehicle in pairs(driving) do
        if not isElement(ped) then
            driving[ped] = nil
        elseif not activeDrivers[ped] then
            if isElementSyncer(ped) then
                if vehicle then driveControl(ped,0,0,false,0,0)
                else
                    setPedControlState(ped,"walk",false)
                    setPedControlState(ped,"forwards",false)
                end
            end
            driving[ped] = nil
        end
    end
    local now = getTickCount()
    for ped,state in pairs(remoteMovement) do
        if now >= state.expires or not isElement(ped) or not isElementStreamedIn(ped)
            or isElementSyncer(ped) or isPedDead(ped) or isPedInVehicle(ped)
            or scripted(ped) then
            clearMovement(ped)
        end
    end
    -- (what this game's actors do is sent to the partners by client/ped_acts.lua)
end, 200, 0)

addEventHandler("onClientElementDataChange",resourceRoot,function(key)
    if key == "dyom:task" then
        tasks[source] = nil
        if tactical[source] then tactical[source].waypoint=1 end
    end
    if key == "dyom:board" and not getElementData(source,"dyom:board") and isElementSyncer(source) then idle(source) end
end)
addEventHandler("onClientElementDestroy",resourceRoot,function()
    tasks[source],tactical[source],driving[source],legacy[source] = nil,nil,nil,nil
end)

addEventHandler("onClientPlayerDamage",localPlayer,function(attacker)
    if not isElement(attacker) or getElementType(attacker)~="ped" then return end
    local group=getElementData(attacker,"dyom:group")
    if group=="friend" or group=="follow" then cancelEvent() end
end)

-- Chasing drivers move every frame (the 200 ms AI loop only picks the target)
addEventHandler("onClientPreRender",root,function(timeSlice)
    local now = getTickCount()
    for ped,chase in pairs(chasers) do
        if not isElement(ped) or not isElement(chase.vehicle) or not isElement(chase.target) or now > chase.expire
            or isPedDead(ped) or isPedDead(chase.target) or getPedOccupiedVehicle(ped) ~= chase.vehicle
            or not isElementSyncer(ped) or dyomCutsceneActive then
            chasers[ped] = nil
        elseif not isElementSyncer(chase.vehicle) then
            -- the server hands the vehicle to this client a moment after the actor starts; wait for it
        else
            local x,y,z = getElementPosition(chase.vehicle)
            local tx,ty,tz = getElementPosition(chase.target)
            dyomPursuitDrive(ped,chase.vehicle,chase.target,getDistanceBetweenPoints3D(x,y,z,tx,ty,tz),chase.mode,timeSlice)
        end
    end
end)

-- sightings for the server's threat lists (every 0.5 s, one message)
setTimer(function()
    if #sawQueue == 0 then return end
    local list = sawQueue
    sawQueue = {}
    triggerServerEvent("dyom:pedSaw",resourceRoot,list)
end,500,0)

-- AI state of the actors this game runs, for the game that takes one over next (only what changed, every second)
local sentState = setmetatable({},{__mode="k"})
setTimer(function()
    local list = {}
    local now = getTickCount()
    for _,ped in ipairs(getElementsByType("ped",resourceRoot,true)) do
        if isElementSyncer(ped) and not isPedDead(ped) and getElementData(ped,"dyom:group") then
            local st = {
                wp = tactical[ped] and tactical[ped].waypoint or nil,
                task = tasks[ped],
                broken = routeBroken[ped] or nil,
                alert = alertUntil[ped] and alertUntil[ped] > now and math.floor((alertUntil[ped]-now)/1000) or nil,
                anchor = legacy[ped] and legacy[ped].anchor or nil,
                mv = moveProgress[ped] and moveProgress[ped].index or nil,
                mvid = moveProgress[ped] and moveProgress[ped].id or nil,
            }
            local key = ("%s|%s|%s|%s|%s|%s"):format(tostring(st.wp),tostring(st.task),tostring(st.broken),tostring(st.alert),
                tostring(st.mv),
                st.anchor and (math.floor(st.anchor[1]).. "," ..math.floor(st.anchor[2])) or "")
            if sentState[ped] ~= key and #list < 120 then
                sentState[ped] = key
                list[#list+1] = ped
                list[#list+1] = st
            end
        end
    end
    if #list > 0 then triggerServerEvent("dyom:pedState",resourceRoot,list) end
end,1000,0)

-- this game takes over an actor: continue from the state the previous game reported
addEvent("dyom:pedResume",true)
addEventHandler("dyom:pedResume",resourceRoot,function(ped,st)
    if not isElement(ped) or type(st) ~= "table" then return end
    if st.wp then
        tactical[ped] = tactical[ped] or {waypoint=1,phase=math.random(0,1249)}
        tactical[ped].waypoint = st.wp
    end
    if st.task then tasks[ped] = st.task end
    if st.mv and st.mvid then moveProgress[ped] = {id=st.mvid,index=st.mv} end
    if st.broken then routeBroken[ped] = true end
    if st.alert then alertUntil[ped] = math.max(alertUntil[ped] or 0,getTickCount()+st.alert*1000) end
    if type(st.anchor) == "table" and st.anchor[1] then
        legacy[ped] = legacy[ped] or {phase=math.random(0,1249)}
        legacy[ped].anchor = {st.anchor[1],st.anchor[2]}
    end
    sentState[ped] = nil
end)
