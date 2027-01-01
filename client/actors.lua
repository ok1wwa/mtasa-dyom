-- Actor AI (client)
-- Ped control states are driven from the client that syncs the ped. In a mission
-- the server assigns the host as the preferred syncer for mission actors.
--   enemy   -> attacks players, their allies and rival gangs
--   friend  -> attacks the nearest enemy in range
--   follow  -> keeps near the host within its author-defined radius
--   neutral -> stands still

local D = DyomOptions
local C = DyomCombat
local retaliation=setmetatable({},{__mode="k"})
local observations=setmetatable({},{__mode="k"})
local alertUntil = setmetatable({},{__mode="k"})
local alarmState = setmetatable({},{__mode="k"})
local states = {}
local lead,partners = localPlayer,{}

-- the player this follower walks after (host first, see server.lua)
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
-- Report sustained attention to the threat manager without changing ownership.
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
-- Sightings feed the server threat list.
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
local routeBroken = setmetatable({},{__mode="k"})   -- [ped] = true once a route-first actor broke off its route / animation
function dyomProvokePed(ped,player,indirect)
    if isElement(ped) and isElement(player) and getElementType(player) == "player" then
        local now=getTickCount()
        provoked[ped] = {by=player,untilT=now+PROVOKE_MS}
        if not indirect then retaliation[ped]=provoked[ped] end
        local ai = getElementData(ped,"dyom:ai")
        if type(ai) == "table" and ai.routeFirst and not routeBroken[ped] then
            -- shot at: it stops its route or animation now (the server ends an action sequence)
            routeBroken[ped] = true
            triggerServerEvent("dyom:actorNoticed",resourceRoot,ped)
        end
    end
end
addEventHandler("onClientPedDamage",resourceRoot,function(attacker,weapon)
    if C and C.damageRejected(source,attacker,weapon) then return end
    if not isElementSyncer(source) or not isElement(attacker) then return end
    local player = getElementType(attacker) == "vehicle" and getVehicleController(attacker) or attacker
    if isElement(player) and getElementType(player)=="player" then
        dyomProvokePed(source,player)
    elseif isElement(player) and getElementType(player)=="ped" then
        retaliation[source]={by=player,untilT=getTickCount()+PROVOKE_MS}
    end
end)
-- Gunfire is heard: enemies around a mission player who fires turn on that player (a silenced pistol only
-- close by, a sniper rifle far away), also while walking a route or playing an animation.
local function missionPlayer(player)
    if player == lead then return true end
    for _,partner in ipairs(partners) do if partner == player then return true end end
    return false
end
local function markIncomingFire(ped,player,now)
    local st=ped and C and C.engaged[ped]
    if st and st.target==player and st.enhanced then st.underFire=now+1200 end
end
local heardAt = setmetatable({},{__mode="k"})
addEventHandler("onClientPlayerWeaponFire",root,function(weapon,_,_,_,_,_,hit)
    local player,now = source,getTickCount()
    if not missionPlayer(player) then return end
    -- Evaluate the direct threat for each round. Only the area-wide hearing
    -- scan is throttled, since a burst can sweep across several actors.
    local aimed=getPedTarget and getPedTarget(player)
    markIncomingFire(hit,player,now)
    if aimed~=hit then markIncomingFire(aimed,player,now) end
    if now-(heardAt[player] or 0) < 400 then return end
    heardAt[player] = now
    local radius = weapon == 23 and 6 or weapon == 34 and 45 or 30
    local x,y,z = getElementPosition(player)
    local dim,int = getElementDimension(player),getElementInterior(player)
    for _,ped in ipairs(getElementsByType("ped",resourceRoot,true)) do
        if isElementSyncer(ped) and not isPedDead(ped) and D.enemy(getElementData(ped,"dyom:group"))
            and getElementDimension(ped) == dim and getElementInterior(ped) == int then
            local px,py,pz = getElementPosition(ped)
            if getDistanceBetweenPoints3D(x,y,z,px,py,pz) <= radius then
                observations[ped]={at=now,point={x,y,z}}
                dyomProvokePed(ped,player,true)
            end
        end
    end
end)
-- An enemy that starts fighting a player calls the others of its group close by (15 m) into the fight.
local calledAt = setmetatable({},{__mode="k"})
local function callFriends(ped,group,x,y,z,player,peds)
    local now = getTickCount()
    if now-(calledAt[ped] or 0) < 2000 then return end
    calledAt[ped] = now
    local report={at=now,point={getElementPosition(player)}}
    for _,other in ipairs(peds) do
        if other ~= ped and getElementData(other,"dyom:group") == group and isElementSyncer(other)
            and not isPedDead(other) and getElementDimension(other) == getElementDimension(ped)
            and getElementInterior(other)==getElementInterior(ped) then
            local ox,oy,oz = getElementPosition(other)
            if getDistanceBetweenPoints3D(x,y,z,ox,oy,oz) <= 15 then
                -- Freeze a witnessed location. Never resolve a reported
                -- position from the player's element on a later tick.
                observations[other]=report
                if not provoked[other] then dyomProvokePed(other,player,true) end
            end
        end
    end
end

local remoteMovement = {}
local sentMovement = false
-- Co-op: an actor steered by another player's game is only moved by MTA's position updates here.
-- Pressing "forwards" on this copy (as before) made it run ahead on its own and then jump back to
-- where the other game had it. Now this copy only plays the walk / run animation in place, while its
-- position keeps coming from the other game, so it no longer slides or snaps back.
local MOVE_ANIM = {[1]="walk_civi",[2]="run_civi",[3]="sprint_civi"}
local function scripted(ped)
    if getElementData(ped,"dyom:anim") then return true end   -- a server animation (server_ped_sync.lua)
    -- any other clip than this file's own walk on the spot: a server animation that arrived before its data
    local block,current = getPedAnimation(ped)
    if block and not (block:lower()=="ped" and current and (current:lower()=="walk_civi" or current:lower()=="run_civi"
        or current:lower()=="sprint_civi")) then return true end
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
-- The roster can change while this client is downloading the mission.
addEventHandler("dyom:playStarted",resourceRoot,function(host,guests)
    lead,partners=host or localPlayer,guests or {}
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

-- Drive-by actors: they used to fire without pause and aim dead on, from a moving car, which made them
-- deadlier than anyone on foot. Now, as the police do: a moment to lean out and aim when a target is new,
-- bursts of 0.7-1.4 s with pauses of 2-4 s, and a spread that grows with distance, the car's speed and a
-- low accuracy setting (only beyond 45 m they do not shoot at all).
local drivebyState = setmetatable({}, {__mode = "k"})
function dyomDrivebyAim(ped, vehicle, target, distance, x, y, tx, ty, tz)
    if not target then drivebyState[ped] = nil return end
    local now = getTickCount()
    local st = drivebyState[ped]
    if not st or st.target ~= target then
        st = {target = target, fireUntil = 0, nextAt = now + math.random(900, 1600)}
        drivebyState[ped] = st
    end
    if now >= st.nextAt then
        st.fireUntil = now + math.random(700, 1400)
        st.nextAt = st.fireUntil + math.random(2000, 4000)
    end
    local accuracy = tonumber(getElementData(ped, "dyom:accuracy")) or 50
    local vx, vy = getElementVelocity(vehicle)
    local speed = math.sqrt(vx * vx + vy * vy) * 50
    local spread = (0.6 + (100 - accuracy) / 100 * 2.2) * (1 + distance / 25) * (1 + math.min(speed, 25) / 12)
    if now >= (st.jitterAt or 0) then
        st.jitterAt = now + 250
        st.dx, st.dy, st.dz = (math.random() - 0.5) * spread, (math.random() - 0.5) * spread, (math.random() - 0.5) * spread * 0.4
    end
    return {x = tx + st.dx, y = ty + st.dy, z = tz + 0.3 + st.dz, fire = now < st.fireUntil and distance <= 45}
end

-- A sequence animation the actor is not playing: GTA dropped it (it came while the walk before it was still
-- being let go, or a skin swap rebuilt the ped). The actor's game plays it again: a looping one as long as the
-- step lasts, a one-shot only in its first second (later it may simply have ended).
DyomActorClip = {seen = setmetatable({}, {__mode = "k"}), RETRY_MS = 1000}
function DyomActorClip.playing(ped,block,anim)
    local b,a = getPedAnimation(ped)
    return b and a and b:lower() == block:lower() and a:lower() == anim:lower()
end
function DyomActorClip.check(ped,action)
    if type(action.block) ~= "string" or type(action.anim) ~= "string" or isPedDead(ped) or isPedInVehicle(ped) then return end
    local seen = DyomActorClip.seen[ped]
    local now = getTickCount()
    if not seen or seen.id ~= action.id then
        seen = {id = action.id, at = now}
        DyomActorClip.seen[ped] = seen
    end
    local age = now - seen.at
    local ms = tonumber(action.ms) or -1
    if ms > 0 and age >= ms then return end
    if not action.loop and age > DyomActorClip.RETRY_MS then return end
    if DyomActorClip.playing(ped,action.block,action.anim) then return end
    setPedAnimation(ped,action.block,action.anim,ms > 0 and math.max(100,ms-age) or -1,action.loop,false,false,false)
end

local function idle(ped)
    setPedControlState(ped, "aim_weapon", false)
    setPedControlState(ped, "fire", false)
    setPedControlState(ped, "vehicle_fire", false)
    setPedControlState(ped, "vehicle_look_left", false)
    setPedControlState(ped, "vehicle_look_right", false)
    setPedControlState(ped, "forwards", false)
    setPedControlState(ped, "backwards", false)
    setPedControlState(ped, "left", false)
    setPedControlState(ped, "right", false)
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

-- one crouch toggle for all actor code (client/combat_tactics.lua: at most one press per 900 ms)
local function crouch(ped, enabled)
    if C and C.crouch then return C.crouch(ped, enabled) end
    if isPedDucked(ped) ~= enabled then
        setPedControlState(ped,"crouch",true)
        setTimer(function()
            if isElement(ped) and isElementSyncer(ped) then setPedControlState(ped,"crouch",false) end
        end,50,1)
    end
end

local function clearPath(ped,x,y,z,tx,ty,tz)
    if C and C.clearPath then return C.clearPath(ped,x,y,z,tx,ty,tz) end
    return isLineOfSightClear(x,y,z,tx,ty,tz,true,true,false,true,false,false,false,ped)
end

local walkWatch = setmetatable({},{__mode="k"})   -- [ped] = progress watch (D.waypointStuck)
local walkMove = setmetatable({},{__mode="k"})    -- [ped] = C.moveTo state: detours round walls and cars, hops
-- Walk towards a route point: a low obstacle (a kerb wall, a bench, a fence) is hopped over, a wall or a car is
-- walked round (C.moveTo). Tight points (indoors, or close together) are walked to directly: the feelers would
-- take a corridor's walls for obstacles.
local function walkToward(ped,x,y,z,point,walk,sprint,crouched,tight)
    if tight then
        setElementRotation(ped,0,0,findRotation(x,y,point[1],point[2]),"default",true)
        C.control(ped,"walk",walk)
        C.control(ped,"sprint",sprint)
        C.control(ped,"forwards",true)
        return
    end
    local st = walkMove[ped] or {}
    walkMove[ped] = st
    C.moveTo(ped,st,x,y,point[1],point[2],walk,sprint,crouched)
end
DyomWalkToward = walkToward
local routeWalk = setmetatable({},{__mode="k"})   -- [ped] = {id = the server's walk, passed = points passed}
local function followWaypoints(ped,path,index,loop,speed,x,y,z,continues,serverTight)
    if not path or not path[index] then return index end
    local watch = walkWatch[ped] or {}
    walkWatch[ped] = watch
    for _=1,#path do
        local point = path[index]
        local horizontal = getDistanceBetweenPoints2D(x,y,point[1],point[2])
        -- Queued steps only send one point. Patrols have the whole path here.
        local tight = serverTight
        if type(tight) == "table" then tight = tight[index] end   -- one per point of a whole route
        if tight == nil then tight = D.tightActorPoint(path,index,loop,getElementInterior(ped)) end
        if not D.actorPointReached(x,y,z,point,speed,tight)
            and not D.waypointStuck(watch,point,horizontal,getTickCount(),6000) then
            -- Directly above or below the target, there is no horizontal heading.
            if tight and horizontal < 0.1 then return index end
            crouch(ped,speed=="crouch")
            -- Brake close to tight turns so a sprint does not overshoot the smaller radius.
            local arriving = not continues and index == #path and not loop and horizontal <= 2.5
            arriving = arriving or (tight and horizontal <= 1.7)
            walkToward(ped,x,y,z,point,speed=="walk" or speed=="crouch" or arriving,speed=="sprint" and not arriving,
                speed=="crouch",tight)
            return index
        end
        index = index + 1
        if index > #path then
            if not loop then
                if speed == "crouch" and not continues then crouch(ped,false) end
                return index
            end
            index = 1
        end
    end
    return index
end

-- Keep a short trail so a follower can retrace a turn behind a wall.
local trails = setmetatable({},{__mode="k"})
local function followOnFoot(ped,x,y,z,stop,radius)
    local leader = followLead(ped)
    if leadAway(leader) or isPedDead(leader) or getElementDimension(leader) ~= getElementDimension(ped)
        or getElementInterior(leader) ~= getElementInterior(ped) then return end
    local tx,ty,tz = getElementPosition(leader)
    local d = getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
    local trail,now = trails[ped],getTickCount()
    if not trail or trail.leader ~= leader or now-trail.time > 2000 then
        trail = {leader=leader}
        trails[ped] = trail
    end
    trail.time = now
    local last = trail[#trail]
    if not last or getDistanceBetweenPoints3D(tx,ty,tz,unpack(last)) > 1 then
        if #trail == 24 then table.remove(trail,1) end
        trail[#trail+1] = {tx,ty,tz}
    end
    if d > radius then return end
    local function clear(a,b,c)
        return math.abs(c-z)<2 and clearPath(ped,x,y,z-0.35,a,b,c-0.35)
    end
    if clear(tx,ty,tz) then
        if d <= stop then trail.mvT = nil; return end
    else
        local found = false
        for i=#trail,1,-1 do
            local a,b,c = unpack(trail[i])
            if getDistanceBetweenPoints2D(x,y,a,b)>0.8 and clear(a,b,c) then
                tx,ty,found = a,b,true
                break
            end
        end
        if not found and (math.abs(tz-z)>2 or getDistanceBetweenPoints2D(x,y,tx,ty)<0.8) then return end
    end
    crouch(ped,false)
    C.moveTo(ped,trail,x,y,tx,ty,d<stop+2,d>10)
end

-- Friends fight for the player, not on their own: they live longer (cover first, more of it and no charging
-- when hurt or when the mission needs them alive), now and then charge an enemy close by when healthy, only
-- close in on enemies near the player, and a follower takes cover around the player and runs back to them when
-- the fight pulled it away. Returns true when the follower should regroup instead of fighting.
local friendTop = setmetatable({},{__mode="k"})
local function friendOptions(ped,x,y,z,tx,ty,tz,o,follows)
    local health = getElementHealth(ped)
    local top = math.max(friendTop[ped] or 100,health)
    friendTop[ped] = top
    local careful = health < top*0.55 or getElementData(ped,"dyom:guarded")
    o.coverChance = careful and 1 or 0.6
    o.rush,o.rushOpen,o.rushHidden = not careful,0.08,0.18
    if careful then o.approach,o.pauseScale = false,1.25 end
    local lead = followLead(ped)
    if not isElement(lead) or isPedDead(lead) or leadAway(lead) or getElementDimension(lead) ~= getElementDimension(ped)
        or getElementInterior(lead) ~= getElementInterior(ped) then return false end
    local lx,ly = getElementPosition(lead)
    if getDistanceBetweenPoints2D(tx,ty,lx,ly) > 22 then o.approach = false end
    if not follows then return false end
    o.home,o.radius = {lx,ly},9
    return getDistanceBetweenPoints2D(x,y,lx,ly) > 14 and getDistanceBetweenPoints3D(x,y,z,tx,ty,tz) > 8
end
dyomFriendOptions = friendOptions -- tests

-- Heavy NPC scans rotate between groups. Current targets, players and actual
-- movement/fire decisions are still checked on every 200 ms tick.
local cycle=0
local casualties={}
addEventHandler("onClientPedWasted",resourceRoot,function()
    local group=getElementData(source,"dyom:group")
    if group and isElementSyncer(source) then casualties[group]=(casualties[group] or 0)+1 end
    if C then C.release(source); C.engaged[source]=nil end
end)
addEventHandler("dyom:ended",resourceRoot,function()
    casualties,sawQueue={},{}
    states={}
    if C then
        C.slots,C.engaged={},{}
        C.claims=setmetatable({},{__mode="k"})
    end
end)

-- Distinguish the direction we may walk from the real target of the
-- swing. A projected point inside the post is never used for hit range.
local function meleeReachable(j,x,y,tx,ty)
    local st,home=j.state,j.home
    local inReach=j.distance<=C.MELEE_REACH
    if j.glued then return inReach end
    if j.role=="ALLY_FOLLOW" and j.distance>=10 then return false end
    if not home then return true end

    local hx,hy=home[1],home[2]
    local range=getDistanceBetweenPoints2D(x,y,hx,hy)
    if not st.enhanced then
        return range<j.radius and (inReach or (j.distance<=st.style.reach and range<j.radius-1))
    end
    if range>=j.radius then
        -- A push across the soft return line may leave room for the
        -- current swing, but the hard post boundary still takes priority.
        j.finishSwing=j.hold and not j.retreat and range<D.holdRadius and inReach and st.entered
            and (st.actionLast=="ready" or st.saw=="windup" or st.saw=="active")
        j.stay=true
        return j.finishSwing
    end

    local targetRange=getDistanceBetweenPoints2D(hx,hy,tx,ty)
    -- A target crossing the post is reachable even from the far side.
    if j.distance>st.style.reach and targetRange>=j.radius then return false end
    j.slow=range>=j.radius-1.6
    local inward=(tx-x)*(x-hx)+(ty-y)*(y-hy)<0
    if range<j.radius-0.5 or inward then return true end
    j.stay=true
    if inReach then return true end

    -- Follow a lateral target along the inside of the post. Never reverse
    -- towards home to chase a target directly beyond the boundary.
    local scale=(j.radius-0.5)/targetRange
    local gx,gy=hx+(tx-hx)*scale,hy+(ty-hy)*scale
    if (gx-x)*(tx-x)+(gy-y)*(ty-y)<=0 or getDistanceBetweenPoints2D(x,y,gx,gy)<=0.3 then return false end
    j.stepX,j.stepY=gx,gy
    return true
end

local function prepareJob(ped,group,ai,task,target,st,frame)
    local now=frame.now
    local x,y,z=getElementPosition(ped)
    local mode=ai.behaviour or "Legacy"
    local enhanced=ai.combatMode~="Classic"
    if mode=="Legacy" and not st.target and (task or group=="follow") then st.anchor={x,y} end
    st.enhanced=enhanced
    st.style=enhanced and C.styles[ai.combatStyle] or C.styles.balanced
    local weapon=target and getPedWeapon(ped) or 0
    local armed=target and C.isGun(weapon,getPedTotalAmmo(ped))
    -- GTA can select fists on the last round. Remember the fallback even
    -- across a lost target or our own setPedWeaponSlot(0) in C.melee.
    if target and enhanced and mode=="Legacy" then
        if weapon~=0 then
            st.emptyGun=weapon>=16 and C.profiles[weapon]~=nil and not armed
        elseif st.hadGun then
            st.emptyGun=true
        end
        st.hadGun=armed
    end
    if not armed and weapon>=16 then weapon=0 end
    -- A wall deliberately breaks sight while ducking behind it. Keep
    -- only the claimed exit and the observation made before hiding.
    local previous=st.target or st.hidden
    local keepCover=enhanced and not target and st.cover and st.cover.peek
        and now-st.lastSeen<st.style.memory and isElement(previous) and not isPedDead(previous)
        and not getElementData(previous,"dyom:incapacitated")
    C.engage(ped,st,target,weapon,now,keepCover)
    st.action=nil
    local j={ped=ped,state=st,group=group,role=mode,ai=ai,task=task,target=target,weapon=weapon,
        melee=target and not armed,attackRadius=ai.attackRadius or D.attackRadius.default,glued=isElementAttached(ped)}
    frame.jobs[#frame.jobs+1]=j
    frame.active[ped]=true
    j.support=mode=="ALLY_HOLD" and st.style==C.styles.supportive
    j.hold=j.glued or mode=="GUARD" or mode=="ALLY_HOLD"
    j.home=j.glued and {x,y} or (j.hold and ai.home or nil)
    j.radius=D.holdRadius-1
    if mode=="Legacy" and enhanced and st.emptyGun and j.melee and not j.glued then
        j.home,j.radius=st.anchor,8
    end
    if not target then
        if st.retreat and now-st.lastSeen>=6000 then st.retreat=nil end
        return
    end
    local tx,ty,tz=getElementPosition(target)
    st.lastSeen,st.lastPosition=now,{tx,ty,tz}
    local distance=getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
    j.distance=distance
    if j.support and not j.glued then
        local player=followLead(ped)
        if not leadAway(player) and not isPedDead(player) and getElementDimension(player)==getElementDimension(ped)
            and getElementInterior(player)==getElementInterior(ped) then
            local px,py=getElementPosition(player)
            j.home,j.radius={px,py},9
            j.regroup=getDistanceBetweenPoints2D(x,y,px,py)>14 and distance>8
        end
    end
    if st.style.morale and mode~="Legacy" and not ai.imported and not j.glued
        and (casualties[group] or 0)>=(frame.living[group] or 1)
        and getElementHealth(ped)<(ai.health or 100)*0.3 then st.retreat=true end
    j.retreat=st.retreat
    if j.retreat then
        j.home,j.radius=ai.home,ai.attackRadius or D.attackRadius.default
        if j.hold then j.radius=math.min(j.radius,D.holdRadius-1) end
        j.regroup=false
    end
    if DyomMeleeHard and DyomMeleeHard.stumbling(ped) then j.down=true; return end
    if j.melee then
        if enhanced then
            local motion=getPedSimplestTask(ped)
            if motion=="TASK_SIMPLE_FALL" or motion=="TASK_SIMPLE_GET_UP" then
                j.down=true
                return
            end
        end
        j.canReach=C.reachable(z,tz) and not j.regroup and meleeReachable(j,x,y,tx,ty)
    elseif enhanced then
        frame.load[target]=(frame.load[target] or 0)+1
        if st.actionLast=="toCover" then frame.moving[group]=ped end
        if getPedAmmoInClip(ped)==0 then
            local list=frame.reloading[group] or {}
            frame.reloading[group]=list
            list[#list+1]={ped,x,y,z}
        end
    end
end

-- Within a horizontal metre GTA can interpret fire as a blow with the gun,
-- even while aiming. Keep facing the other actor and make room for the shot.
local function makeRoomForShot(j,x,y,z,tx,ty,tz)
    local ped,st=j.ped,j.state
    local facing=findRotation(x,y,tx,ty)
    st.cover,st.coverTrip,st.expose,st.step,st.rushUntil=nil,nil,nil,nil,nil
    C.release(ped)
    st.action="sidestep"
    if C.crouch(ped,false) then return end
    setElementRotation(ped,0,0,facing,"default",true)
    setPedAimTarget(ped,tx,ty,tz+0.35)
    C.control(ped,"aim_weapon",true)
    -- Check a short step behind us first, then either side at walls or drops.
    for _,turn in ipairs({180,90,-90}) do
        local heading=facing+turn
        local px,py=x-math.sin(math.rad(heading))*0.6,y+math.cos(math.rad(heading))*0.6
        local ground=getGroundPosition(px,py,z+0.5)
        if ground and math.abs(z-ground-1)<0.6
            and (not j.home or getDistanceBetweenPoints2D(px,py,j.home[1],j.home[2])<j.radius)
            and not C.probe(ped,x,y,z,heading,0.6,-0.55) and not C.probe(ped,x,y,z,heading,0.6,0.25) then
            C.control(ped,"walk",true)
            C.control(ped,turn==180 and "backwards" or turn==90 and "left" or "right",true)
            return
        end
    end
end

local function fight(j,frame)
    local ped,st,target,mode=j.ped,j.state,j.target,j.role
    local x,y,z=getElementPosition(ped)
    local tx,ty,tz=getElementPosition(target)
    local home,style=j.home,st.style
    local legacyMode=mode=="Legacy"
    local support=j.support
    if j.down then st.action="down"; return end
    if j.regroup then
        st.action="regroup"
        st.cover=nil
        C.release(ped)
        followOnFoot(ped,x,y,z,4,math.huge)
        return
    end
    if home and not j.finishSwing and (not support or j.retreat) and getDistanceBetweenPoints2D(x,y,home[1],home[2])>=j.radius then
        st.action="return"
        st.cover=nil
        C.release(ped)
        C.crouch(ped,false)
        C.moveTo(ped,st,x,y,home[1],home[2],true,false,j.melee and st.enhanced)
        return
    end
    if j.retreat and j.melee then
        local origin=j.home or {x,y}
        if not st.cover and frame.now>=(st.nextCover or 0) and C.takeBudget() then
            st.cover=C.findCover(ped,x,y,z,tx,ty,tz,origin,j.radius)
            C.claims[ped]=st.cover
            st.nextCover=frame.now+3000
        end
        local point=st.cover or origin
        st.action="retreat"
        if getDistanceBetweenPoints2D(x,y,point[1],point[2])>1 then C.moveTo(ped,st,x,y,point[1],point[2],false,false)
        else crouch(ped,true) end
        return
    end
    if j.wait then return C.circle(j) end
    if j.melee then
        if j.canReach then
            C.melee(ped,st,x,y,z,tx,ty,tz,{stay=j.glued or j.stay,slow=j.slow,hard=j.ai.meleeHard,target=target,
                stepX=j.stepX,stepY=j.stepY,opening=j.opening})
        else
            st.action,st.entered="hold",nil
            C.crouch(ped,false)
            setElementRotation(ped,0,0,findRotation(x,y,tx,ty),"default",true)
        end
        return
    end
    if dyomCutsceneActive and not j.glued and (j.weapon>=22 and j.weapon<=34 or j.weapon==38)
        and (tx-x)^2+(ty-y)^2<1.15^2 and math.abs(tz-z)<1
        and getElementType(target)=="ped" and not isPedInVehicle(target) then
        -- A pinned shooter or a target pressing forward cannot keep the
        -- actor retreating for the entire shot.
        st.makeRoomUntil=st.makeRoomUntil or frame.now+1400
        if frame.now<st.makeRoomUntil then return makeRoomForShot(j,x,y,z,tx,ty,tz) end
    else st.makeRoomUntil=nil end
    local profile=C.profile(j.weapon)
    local distance=j.distance
    local approach=distance>(legacyMode and 28 or 16)*style.approach
    if st.enhanced and profile.near then
        approach=distance>profile.range
    elseif st.enhanced and profile.approach then
        st.closing=distance>profile.approach or (st.closing and distance>profile.stop)
        approach=st.closing
    end
    if legacyMode and approach and not profile.fixed then st.anchor={x,y} end
    if mode=="ALLY_FOLLOW" and distance>=10 then approach=false end
    local o={home=home or (legacyMode and st.anchor),radius=legacyMode and 8 or j.radius,hold=j.hold,
        approach=not j.hold and approach,sprintFrom=legacyMode and 40 or 22,
        actorSpread=true,range=35,accuracy=getElementData(ped,"dyom:accuracy") or 50,
        attackRadius=j.attackRadius,coverChance=j.hold and 0.45 or 0.3,
        rush=D.enemy(j.group) and true or false,noCover=j.glued,retreat=j.retreat}
    if j.glued then o.rush=false end
    if not j.retreat and (j.group=="friend" or j.group=="follow") and (not j.hold or support) and not j.glued
        and friendOptions(ped,x,y,z,tx,ty,tz,o,support or mode=="ALLY_FOLLOW" or j.group=="follow") then
        st.cover,st.action=nil,"regroup"
        C.release(ped)
        followOnFoot(ped,x,y,z,4,math.huge)
        return
    end
    if st.enhanced then
        local moving=frame.moving[j.group]
        o.suppress=moving and moving~=ped
        for _,ally in ipairs(frame.reloading[j.group] or {}) do
            if ally[1]~=ped and getDistanceBetweenPoints3D(x,y,z,ally[2],ally[3],ally[4])<=10 then
                o.reloading=true
                break
            end
        end
    end
    o.advance=D.enemy(j.group) and not j.hold
    st.action=C.gunfight(ped,st,target,o)
    if legacyMode and st.action=="advance" then st.anchor={x,y} end
    if st.action=="fire" then st.action=nil end
end

local function resume(j,now)
    local ped,st,ai,task,mode=j.ped,j.state,j.ai,j.task,j.role
    local x,y,z=getElementPosition(ped)
    local point=st.lastPosition
    if j.hold and not j.glued and j.home
        and getDistanceBetweenPoints2D(x,y,j.home[1],j.home[2])>=j.radius then
        st.action="return"
        crouch(ped,false)
        C.moveTo(ped,st,x,y,j.home[1],j.home[2],true,false)
        return
    end
    if st.retreat then
        st.action="retreat"
        crouch(ped,true)
        return
    end
    if st.hidden and st.cover and not j.glued then
        local peek=st.cover.peek
        st.action="peek"
        if st.expose and not st.expose.out and now<st.expose.untilT then
            crouch(ped,st.expose.duck)
        elseif getDistanceBetweenPoints2D(x,y,peek[1],peek[2])>0.6 then
            crouch(ped,false)
            C.moveTo(ped,st,x,y,peek[1],peek[2],true,false)
        end
        return
    end
    if mode~="Legacy" and point and now-st.lastSeen<st.style.memory then
        st.action="search"
        local sniper=st.enhanced and C.profile(getPedWeapon(ped)).fixed
        if not j.glued and not sniper and (mode=="ASSAULT" or (st.enhanced and mode=="PATROL"))
            and getDistanceBetweenPoints2D(x,y,point[1],point[2])>2 then
            crouch(ped,false)
            C.moveTo(ped,st,x,y,point[1],point[2],false,false)
        else crouch(ped,true) end
        return
    end
    crouch(ped,false)
    if j.hold then
        local home=j.home
        if home and getDistanceBetweenPoints2D(x,y,home[1],home[2])>1 then
            st.action="return"
            C.moveTo(ped,st,x,y,home[1],home[2],true,false)
        end
    elseif type(task)=="table" then
        if task.mode=="move" or task.mode=="patrol" then
            st.action=task.mode
            st.waypoint=followWaypoints(ped,task.path,st.waypoint,task.mode=="patrol" and task.loop~=false,
                task.mode=="patrol" and task.speed or (mode=="Legacy" and "run" or "walk"),x,y,z)
        end
    elseif mode=="PATROL" then
        st.action="patrol"
        st.waypoint=followWaypoints(ped,ai.path,st.waypoint,ai.patrolLoop~=false,ai.patrolSpeed or "walk",x,y,z)
    elseif mode=="ALLY_FOLLOW" or j.group=="follow" then
        st.action="follow"
        if mode=="Legacy" then followOnFoot(ped,x,y,z,2.8,tonumber(getElementData(ped,"dyom:follow")) or 20)
        else followOnFoot(ped,x,y,z,3.5,math.huge) end
    end
end

local function resolve(frame)
    for ped,st in pairs(C.engaged) do
        if not frame.active[ped] then
            C.engage(ped,st,nil,0,frame.now)
            if isElement(ped) and isElementSyncer(ped) then
                C.control(ped,"fire",false)
                C.control(ped,"left",false)
                C.control(ped,"right",false)
                C.control(ped,"backwards",false)
                if not isPedInVehicle(ped) then C.control(ped,"aim_weapon",false) end
            end
        end
    end
    C.allocate(frame.jobs,frame.now)
    for _,j in ipairs(frame.jobs) do
        C.beginControls(j.ped)
        if j.target then fight(j,frame) else resume(j,frame.now) end
        C.commitControls()
        j.state.actionLast=j.state.action
    end
end

setTimer(function()
    local frame={now=getTickCount(),jobs={},active={},load={},npc={},candidates={},moving={},living={},reloading={}}
    local peds = getElementsByType("ped",resourceRoot,true)
    local interior,dimension = getElementInterior(localPlayer),getElementDimension(localPlayer)
    -- The local player's weapon is checked each frame. Also watch the
    -- streamed co-op partners and the AI passengers synced by their games.
    if DyomWeaponVariants then
        if lead~=localPlayer and isElement(lead) then DyomWeaponVariants.trackRifle(lead) end
        for _,partner in ipairs(partners) do
            if partner~=localPlayer and isElement(partner) then DyomWeaponVariants.trackRifle(partner) end
        end
    end
    local activeDrivers = {}
    local distantEscorts = {}
    cycle=cycle+1
    for _,ped in ipairs(peds) do
        local group=getElementData(ped,"dyom:group")
        if group and group~="neutral" and not isPedDead(ped) and getElementInterior(ped)==interior
            and getElementDimension(ped)==dimension then
            local x,y,z=getElementPosition(ped)
            local row={ped=ped,group=group,x=x,y=y,z=z}
            frame.npc[ped]=row
            frame.candidates[#frame.candidates+1]=row
            frame.living[group]=(frame.living[group] or 0)+1
        end
    end
    local count=#frame.candidates
    frame.batches=count>=80 and 4 or count>=40 and 3 or count>=20 and 2 or 1
    for index,ped in ipairs(peds) do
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
                    if distance<=attackRadius and distance<best
                        and C.lineOfFire(vehicle,other,x,y,z+0.7,tx,ty,tz+0.7) then
                        target,best=other,distance
                    end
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
                local matrix=getElementMatrix(vehicle)
                local side=matrix and ((tx-x)*matrix[1][1]+(ty-y)*matrix[1][2]) or 0
                local aim=dyomDrivebyAim(ped,vehicle,target,best,x,y,tx,ty,tz)
                setPedAimTarget(ped,aim.x,aim.y,aim.z)
                setPedControlState(ped,"aim_weapon",true)
                setPedControlState(ped,"vehicle_look_left",side<0)
                setPedControlState(ped,"vehicle_look_right",side>=0)
                setPedControlState(ped,"vehicle_fire",aim.fire)
            else
                dyomDrivebyAim(ped)
                setPedControlState(ped,"aim_weapon",false)
                setPedControlState(ped,"vehicle_fire",false)
                setPedControlState(ped,"vehicle_look_left",false)
                setPedControlState(ped,"vehicle_look_right",false)
            end
        end
        if vehicle and group and DyomWeaponVariants then DyomWeaponVariants.trackRifle(ped) end
        -- driver AI: follow / ram the player (from the actor property or a Sequence task)
        local chasing = false
        if vehicle and group and isElementSyncer(ped) and not isPedDead(ped) and getVehicleOccupant(vehicle,0) == ped then
            local chaseTask = getElementData(ped,"dyom:task")
            local chaseMode = ai.driveMode
            local followDistance = ai.followDistance
            if type(chaseTask) == "table" and chaseTask.mode and chaseTask.mode:sub(1,5) == "drive" then
                chaseMode = chaseTask.mode:find("attack") and "attack player" or "follow player"
                followDistance = chaseTask.followDistance or followDistance
            end
            if getElementData(vehicle,"dyom:boarding") then
                chasing = true
                chasers[ped] = nil
                activeDrivers[ped],driving[ped] = true,vehicle
                driveControl(ped,0,0,true,0,0)
            elseif chaseMode == "follow player" or chaseMode == "attack player" then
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
                candidate(localPlayer) -- the host runs this driver
                -- attack: no radius limit; follow: within the attack radius (at least 100 m), DYOM drivers from anywhere
                local range = (chaseMode == "follow player" and not getElementData(ped,"dyom:chaseFar"))
                    and math.max(attackRadius,100) or math.huge
                if target and not dyomCutsceneActive then
                    -- the actual driving runs every frame (see the pre-render handler below)
                    local chase = {vehicle=vehicle,target=target,mode=chaseMode == "follow player" and "follow" or "ram",
                        followDistance=followDistance,actorId=ai.actorId or index,expire=frame.now+500}
                    if best <= range then
                        chasers[ped] = chase
                    else
                        chasers[ped] = nil
                        distantEscorts[#distantEscorts+1] = {ped=ped,chase=chase,distance=best,range=range}
                    end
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
        local clip = getElementData(ped,"dyom:anim")
        if not vehicle and isElementSyncer(ped) and (isElementFrozen(ped)
            or (clip and clip.b=="ped" and (clip.a=="CAR_getin_LHS" or clip.a=="CAR_getin_RHS"
                or clip.a=="CAR_open_LHS" or clip.a=="CAR_open_RHS"
                or clip.a=="CAR_getout_LHS" or clip.a=="CAR_getout_RHS"
                or clip.a=="CAR_close_LHS" or clip.a=="CAR_close_RHS"))) then
            idle(ped)
        elseif type(action)=="table" and not vehicle and not isPedDead(ped) and isElementSyncer(ped) then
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
                if action.kind=="animation" then DyomActorClip.check(ped,action) end
            end
            if action.kind=="move" and type(action.path)=="table" and action.path[1] then
                local x,y,z = getElementPosition(ped)
                if action.passed == nil then
                    -- one point at a time (an older server)
                    followWaypoints(ped,action.path,1,false,action.speed,x,y,z,action.continues,action.tight)
                else
                    -- the whole route: walk through its points without stopping (the server's count of passed
                    -- points only moves us on, e.g. when this game takes over an actor another game was walking)
                    local n,loop = #action.path,action.loop
                    local walk = routeWalk[ped]
                    if not walk or walk.id ~= action.id then walk = {id=action.id,passed=0}; routeWalk[ped] = walk end
                    walk.passed = math.max(walk.passed,tonumber(action.passed) or 0)
                    if loop or walk.passed < n then
                        local index = loop and (walk.passed%n)+1 or walk.passed+1
                        local reached = followWaypoints(ped,action.path,index,loop,action.speed,x,y,z,false,action.tights)
                        local moved = reached-index
                        if loop and moved < 0 then moved = moved+n end
                        walk.passed = walk.passed+moved
                    end
                end
            end
        elseif getElementData(ped,"dyom:scriptedAnim") and not vehicle and isElementSyncer(ped) then
            idle(ped)
        elseif type(board) == "table" and isElement(board.vehicle) and isElementSyncer(ped)
            and not isPedDead(ped) and not isPedInVehicle(ped) then
            idle(ped)
            local x,y = getElementPosition(ped)
            local vx,vy = getElementPosition(board.vehicle)
            if board.seat and board.seat<=3 and getVehicleType(board.vehicle)=="Automobile" then
                local matrix = getElementMatrix(board.vehicle)
                if matrix then
                    local minX,rear,_,maxX,front = getElementBoundingBox(board.vehicle)
                    local width = minX and (maxX-minX)/2 or 1
                    vx,vy = DyomDoors.approach(matrix,board.seat,x,y,rear or -2.5,front or 2.5,width)
                end
            end
            local d2 = (vx-x)^2+(vy-y)^2
            if d2 > 0.35^2 then
                setPedRotation(ped,findRotation(x,y,vx,vy))
                setPedControlState(ped,"forwards",true)
                setPedControlState(ped,"walk",board.speed == "walk" or d2 < 1)
                setPedControlState(ped,"sprint",board.speed == "sprint" and d2 >= 1)
            end
        elseif type(route) == "table" and isElementSyncer(ped) and not isPedDead(ped) and not chasing
            and (vehicle or (ai.behaviour~="GUARD" and ai.behaviour~="ALLY_HOLD")) then
            followRoute(ped,route)
            activeDrivers[ped] = true
        elseif group and isElementSyncer(ped)
            and not isPedDead(ped) and not isPedInVehicle(ped)
            and getElementInterior(ped) == interior and getElementDimension(ped) == dimension then
            local x,y,z = getElementPosition(ped)
            local enhanced=ai.combatMode~="Classic"
            local st=states[ped]
            if not st then
                st={waypoint=1,anchor={x,y}}
                states[ped]=st
            end
            local target,best=nil,math.huge
            local assigned=serverTarget(ped)
            local attacker=enhanced and retaliation[ped]
            if attacker and frame.now>=attacker.untilT then retaliation[ped],attacker=nil,nil end
            local direct=attacker
            if not enhanced then direct=anger end
            local function considerPlayer(other)
                if not isElement(other) or isPedDead(other) or getElementData(other,"dyom:incapacitated")
                    or getElementDimension(other)~=dimension or getElementInterior(other)~=interior
                    or getElementData(other,"dyom:parked") then return end
                local tx,ty,tz=getElementPosition(other)
                local d=getDistanceBetweenPoints3D(x,y,z,tx,ty,tz)
                local chosen=other==assigned
                local reach=chosen and math.max(attackRadius,PROVOKE_RADIUS) or attackRadius
                local close=ai.routeFirst and not routeBroken[ped] and d<=D.routeBreakRadius
                if close then routeBroken[ped]=true end
                if d>reach then return end
                local alert=alertUntil[ped] and frame.now<alertUntil[ped]
                if ai.sightMode=="cone" and not alert then
                    local _,_,rz=getElementRotation(ped)
                    if not D.inCone(x,y,rz,tx,ty,ai.coneAngle) then return end
                end
                if not C.lineOfFire(ped,other,x,y,z+0.75,tx,ty,tz+0.45) then return end
                if ai.sightMode=="cone" and d<=attackRadius then
                    if not alert then triggerServerEvent("dyom:actorNoticed",resourceRoot,ped) end
                    alertUntil[ped]=frame.now+(tonumber(ai.alertSeconds) or 10)*1000
                end
                if ai.routeFirst and not routeBroken[ped] then
                    if not anger and not (ai.routeSight and d<=attackRadius) then return end
                    routeBroken[ped]=true
                    triggerServerEvent("dyom:actorNoticed",resourceRoot,ped)
                end
                reportSaw(ped,other)
                local rank=direct and direct.by==other and d*0.5 or d
                if chosen or (rank<best and (not assigned or target~=assigned)) then
                    target,best=other,rank
                end
            end
            if D.enemy(group) then
                considerPlayer(lead)
                if not dyomCutsceneActive then
                    for _,partner in ipairs(partners) do considerPlayer(partner) end
                end
            end

            -- Honour the server's pick among visible players. When weighing
            -- that player against NPCs, apply the same shooter load to both.
            if enhanced and target then best=best+2*(frame.load[target] or 0) end
            local current=enhanced and frame.npc[st.target]
            local previous
            local function considerNPC(row)
                local other=row.ped
                if other==ped or not D.hostile(group,row.group,ai.fightRivals) then return end
                local d=getDistanceBetweenPoints3D(x,y,z,row.x,row.y,row.z)
                if d>attackRadius then return end
                local rank=(attacker and attacker.by==other) and d*0.5 or d
                if enhanced then rank=rank+2*(frame.load[other] or 0) end
                if rank>=best and current~=row then return end
                if not C.lineOfFire(ped,other,x,y,z+0.75,row.x,row.y,row.z+0.45) then return end
                if current==row then previous=rank end
                if ai.routeFirst and not routeBroken[ped] then
                    routeBroken[ped]=true
                    triggerServerEvent("dyom:actorNoticed",resourceRoot,ped)
                end
                if rank<best then best,target=rank,other end
            end
            if group~="neutral" and (not ai.routeFirst or routeBroken[ped] or ai.routeSight) then
                if current then considerNPC(current) end
                local scan=not enhanced or (index+cycle)%frame.batches==0
                if scan then
                    for _,row in ipairs(frame.candidates) do if row~=current then considerNPC(row) end end
                elseif attacker and frame.npc[attacker.by] and frame.npc[attacker.by]~=current then
                    considerNPC(frame.npc[attacker.by])
                end
                if previous and (frame.now-st.since<2000 or best>previous*0.7) then target=st.target end
            end
            if #partners>0 then checkHandover(ped,target) end
            if target and getElementType(target)=="player" and D.enemy(group) then
                callFriends(ped,group,x,y,z,target,peds)
            end
            -- Only observations and the position of an audible shot enter memory.
            -- An assignment alone never reveals where a hidden player moved.
            local report=observations[ped]
            if not target and enhanced and report and (not st.lastSeen or report.at>st.lastSeen)
                and (not ai.routeFirst or routeBroken[ped]) then
                st.lastSeen,st.lastPosition=report.at,report.point
            end
            prepareJob(ped,group,ai,task,target,st,frame)
        end
    end
    -- A long convoy can extend beyond the player's pursuit radius. Admit
    -- each further driver only within range of an already active escort.
    table.sort(distantEscorts,function(a,b) return a.distance < b.distance end)
    for _,entry in ipairs(distantEscorts) do
        local x,y,z = getElementPosition(entry.chase.vehicle)
        for other,front in pairs(chasers) do
            if activeDrivers[other] and front.mode=="follow" and front.target==entry.chase.target then
                local fx,fy,fz = getElementPosition(front.vehicle)
                if getDistanceBetweenPoints3D(x,y,z,fx,fy,fz)<=entry.range then
                    chasers[entry.ped] = entry.chase
                    break
                end
            end
        end
        if not chasers[entry.ped] then driveControl(entry.ped,0,0,true,0,0) end
    end
    resolve(frame)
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
    if C.metrics then
        C.metrics.actors,C.metrics.ids=frame.jobs,{}
        for i,j in ipairs(frame.jobs) do C.metrics.ids[j.ped]=i end
        table.insert(C.metrics.loops,getTickCount()-frame.now)
    end
    -- (what this game's actors do is sent to the partners by client/ped_acts.lua)
end, 200, 0)

addEventHandler("onClientElementDataChange",resourceRoot,function(key,old)
    -- Stop the approach immediately, before the next 200 ms AI tick.
    if key=="dyom:anim" and (getElementData(source,"dyom:board") or getElementData(source,"dyom:followBoard"))
        and isElementSyncer(source) then idle(source) end
    -- The server can finish a route between AI ticks. Release movement before the next clip.
    if key == "dyom:actionStep" and type(old)=="table" and old.kind=="move" then
        local step = getElementData(source,key)
        if (not step or step.kind~="move") and isElementStreamedIn(source) and isElementSyncer(source) then
            idle(source)
            if old.speed=="crouch" and not isPedInVehicle(source) then crouch(source,false) end
        end
    end
    if key == "dyom:task" then
        if states[source] then states[source].waypoint=1 end
    end
    if key == "dyom:board" and not getElementData(source,"dyom:board") and isElementSyncer(source) then idle(source) end
end)
addEventHandler("onClientElementDestroy",resourceRoot,function()
    states[source],driving[source] = nil,nil
    if C then C.engaged[source]=nil end
end)

addEventHandler("onClientPlayerDamage",localPlayer,function(attacker)
    if not isElement(attacker) or getElementType(attacker)~="ped" then return end
    local group=getElementData(attacker,"dyom:group")
    if group=="friend" or group=="follow" then cancelEvent() end
end,false,"high+20")

-- Chasing drivers move every frame (the 200 ms AI loop only picks the target)
addEventHandler("onClientPreRender",root,function(timeSlice)
    local now = getTickCount()
    for ped,chase in pairs(chasers) do
        if not isElement(ped) or not isElement(chase.vehicle) or not isElement(chase.target) or now > chase.expire
            or isPedDead(ped) or isPedDead(chase.target) or getPedOccupiedVehicle(ped) ~= chase.vehicle
            or not isElementSyncer(ped) or dyomCutsceneActive then
            chasers[ped] = nil
        elseif getElementData(chase.vehicle,"dyom:boarding") then
            driveControl(ped,0,0,true,0,0)
        elseif not isElementSyncer(chase.vehicle) then
            -- the server hands the vehicle to this client a moment after the actor starts; wait for it
        else
            local x,y,z = getElementPosition(chase.vehicle)
            local tx,ty,tz = getElementPosition(chase.target)
            dyomPursuitDrive(ped,chase.vehicle,chase.target,getDistanceBetweenPoints3D(x,y,z,tx,ty,tz),
                chase.mode,timeSlice,chase.followDistance,chase.actorId)
        end
    end
end)

-- The server accepts at most 60 actor/player pairs per sighting report.
setTimer(function()
    if #sawQueue == 0 then return end
    local list = sawQueue
    sawQueue = {}
    for i=1,#list,120 do
        triggerServerEvent("dyom:pedSaw",resourceRoot,{unpack(list,i,math.min(i+119,#list))})
    end
end,500,0)
