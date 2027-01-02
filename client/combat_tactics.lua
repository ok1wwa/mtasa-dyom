-- DyomCombat: shared on-foot fighting helpers used by mission actors (actors.lua)
-- and by the police (wanted_ai.lua).
--   * C.melee     : close-quarters attack that works while standing still too
--   * C.gunfight  : cover seeking (low cover: crouch to hide, stand to peek), burst fire
--   * C.moveTo    : movement with simple "stuck" recovery (hop over small obstacles)
-- Everything here only runs on the client that currently syncs the ped (the callers check this).

DyomCombat = {}
local C = DyomCombat

local sqrt, abs, max = math.sqrt, math.abs, math.max
local sin, cos, pi, deg, atan2 = math.sin, math.cos, math.pi, math.deg, math.atan2

C.MELEE_REACH = 2.3
C.COVER_SPRINT = 6     -- metres: sprint to cover from further than this
C.COVER_WALK = 1.4     -- metres: only the last step to the spot at a walk
C.claims = setmetatable({}, { __mode = "k" })   -- [ped] = {x, y} cover spot reserved by that ped
C.hurt = setmetatable({}, { __mode = "k" })     -- [ped] = { n = recent hit count, at = tick of the last hit }
C.budget = 1                                   -- cover searches allowed per 200 ms (ray budget)

local COVER_RINGS = { 2, 3.5, 5.5, 8 }
local PEEK_OFFSETS = { 1.4, -1.4, 2.2, -2.2 }
local CLAIM_SPACING = 1.8

local function rotationTo(x1, y1, x2, y2)
    local t = -deg(atan2(x2 - x1, y2 - y1))
    return t < 0 and t + 360 or t
end

local function dist2(x1, y1, x2, y2)
    return sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
end

local function dist3(x1, y1, z1, x2, y2, z2)
    return sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2 + (z2 - z1) ^ 2)
end

setTimer(function() C.budget = 1 end, 200, 0)

function C.takeBudget()
    if C.budget <= 0 then return false end
    C.budget = C.budget - 1
    return true
end

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------
-- The on-foot loop resolves one complete control set before touching the ped.
-- Timed releases and the independent police loop run outside this transaction.
local actor,controls
function C.beginControls(ped)
    actor,controls=ped,{aim_weapon=false,fire=false,forwards=false,left=false,right=false,backwards=false,walk=false,sprint=false,
        enter_exit=false,vehicle_fire=false,vehicle_look_left=false,vehicle_look_right=false}
end
function C.control(ped,key,value)
    value=value and true or false      -- callers pass nil for "no"; MTA only takes true or false
    if ped==actor then controls[key]=value
    else setPedControlState(ped,key,value) end
end
function C.commitControls()
    local ped,buttons=actor,controls
    actor,controls=nil,nil
    -- Release aim before toggling duck.
    setPedControlState(ped,"aim_weapon",buttons.aim_weapon)
    setPedControlState(ped,"fire",buttons.fire)
    buttons.aim_weapon,buttons.fire=nil,nil
    for key,value in pairs(buttons) do setPedControlState(ped,key,value) end
end

local function rnd(lo,hi) return lo+math.random()*(hi-lo) end
-- Choose a deadline representable by the 200 ms actor loop. Rounding a
-- continuous delay upwards would exceed e.g. the 1100 ms fist ceiling.
local function roll(pair)
    return 200*math.random(math.ceil(pair[1]/200),math.floor(pair[2]/200))
end
local fists={swing={700,1100}}
local blade={swing={900,1300}}
local club={swing={1100,1600}}
local smg={near=10,far=18,automatic=true,burst={400,800},pause={700,1500},range=35}
local rifle={automatic=true,burst={500,1300},pause={400,1200},range=35}
local assault={automatic=true,burst=rifle.burst,pause=rifle.pause,near=15,far=25,range=45}
local pistol={period=400,near=10,far=16,range=30}
local special={period=1000,range=35}
C.profiles={
    [0]=fists,[1]=fists,[2]=club,[3]=club,[4]=blade,[5]=club,[6]=club,[7]=club,[8]=blade,
    [9]={windup={600,900},active={500,800},hit={1000,1500},miss={1500,2000},turn=18},
    [16]=special,[17]=special,[18]=special,
    [22]=pistol,[23]=pistol,[24]={period=600,near=10,far=16,range=30},
    [25]={period=1000,near=7,far=10,range=22},
    [26]={period=1000,near=4,far=7,range=16},
    [27]={period=800,near=8,far=12,range=25},
    [28]=smg,[29]=smg,[30]=assault,[31]=assault,[32]=smg,[33]={period=800},
    [34]={period=1400,fixed=true},
    [35]=special,[36]=special,[37]={automatic=true,range=10,approach=10,stop=6},[38]=rifle,[39]=special,
    [41]={automatic=true,range=5,approach=5,stop=3},[42]={automatic=true,range=5,approach=5,stop=3}
}
function C.profile(w) return C.profiles[w] or fists end
function C.isGun(w,ammo)
    return w>=16 and C.profiles[w]~=nil and (ammo or 0)>0
end

C.styles={
    balanced={sprintAt=7,spacing=0.9,memory=3000,reach=12,cover=1,rush=1,charge=16,approach=1,pause=1},
    aggressive={sprintAt=4,spacing=0.65,memory=6000,reach=15,cover=0.6,rush=2,charge=20,approach=0.8,pause=0.85},
    defensive={sprintAt=12,spacing=1.3,memory=4500,reach=8,cover=1.6,rush=0,charge=10,approach=1.25,pause=1.2,morale=true},
    supportive={sprintAt=9,spacing=1.1,memory=5000,reach=10,cover=1.4,rush=0.5,charge=12,approach=1.1,pause=0.95,morale=true}
}

-- Choose the fast/slow end of the weapon profile on the same tick grid.
local function meleeDelay(pair,style)
    if style==C.styles.aggressive then return 200*math.ceil(pair[1]/200) end
    if style==C.styles.defensive then return 200*math.floor(pair[2]/200) end
    return roll(pair)
end

local function clearTurn(st)
    st.slot,st.entered,st.admitted,st.strikes=nil,nil,nil,nil
    st.waitSince,st.sector,st.turnStart,st.shiftWait=nil,nil,nil,nil
end

C.slots={}
C.engaged={}
local function rest(st,now)
    local p=C.profiles[9]
    st.saw="rest"
    st.nextSwing=now+meleeDelay(st.hit and p.hit or p.miss,st.style)
    st.cooldown,st.hit=st.nextSwing,nil
end

-- Detection and attack commands are specific to the current target and weapon.
-- A switch cannot cancel the recovery time of a completed attack.
function C.engage(ped,st,target,weapon,now,keepCover)
    local leavingCover=st.hidden and not keepCover and st.hidden~=target
    st.hidden=keepCover and (st.target or st.hidden) or nil
    if target~=st.target or weapon~=st.weapon or leavingCover then
        if st.saw=="active" then rest(st,now) end
        -- A brief loss of sight clears the target and weapon. Reacquiring
        -- one must still leave a full windup after the previous recovery.
        st.saw=weapon==9 and st.enhanced and now<(st.cooldown or 0) and "rest" or nil
        st.nextSwing=st.saw=="rest" and st.cooldown or nil
        st.hit,st.triedBlock=nil,nil
        st.target,st.weapon,st.since=target,weapon,now
        local reaction=target and st.enhanced and (weapon<16 and meleeDelay({400,800},st.style) or rnd(300,800))
        st.readyAt=reaction and now+reaction or nil
        st.fire,st.punch,st.entered,st.rushUntil,st.blocked,st.step=nil,nil,nil,nil,nil,nil
        st.makeRoomUntil=nil
        clearTurn(st)
        st.action,st.closing,st.shiftAt,st.underFire=nil,nil,nil,nil
        st.mvT,st.detour=nil,nil
        if not keepCover and (leavingCover or not target or weapon<16) then
            st.cover,st.coverWanted,st.expose,st.coverTrip=nil,nil,nil,nil
            C.release(ped)
        end
    end
    -- Keep hidden actors in the cleanup pass for interrupted tasks.
    C.engaged[ped]=(target or st.hidden) and st or nil
end
-- "crouch" toggles ducking (press one frame, release). MTA peds are fragile here (mtasa-blue #488): the duck
-- is aborted when aim is pressed while GTA is still ducking, and a press held too long stands them up again.
-- So: the button is down for two frames only, aim and fire stay released until GTA reports the ped ducked
-- (or standing) plus a short settle, and a ped GTA keeps standing back up stops trying for a while instead of
-- twitching up and down.
C.duck = setmetatable({}, { __mode = "k" })
C.DUCK_WINDOW_MS = 1500   -- longest a duck / stand-up may take
C.DUCK_SETTLE_MS = 350    -- aim stays released this long after GTA finished
C.DUCK_GIVE_UP_MS = 30000 -- after two failed crouches
local pressed = {}        -- [ped] = frames left before the crouch button is released

addEventHandler("onClientPreRender", root, function()
    for ped, frames in pairs(pressed) do
        if frames <= 1 or not isElement(ped) then
            pressed[ped] = nil
            if isElement(ped) and isElementSyncer(ped) then C.control(ped, "crouch", false) end
        else
            pressed[ped] = frames - 1
        end
    end
end)

local function failed(d, now)
    d.fails = (d.fails or 0) + 1
    d.sawDown = false
    if d.fails >= 2 then d.fails, d.offUntil = 0, now + C.DUCK_GIVE_UP_MS end
end

-- Returns true while a duck / stand-up is in progress: the caller must not aim or fire meanwhile.
function C.crouch(ped, enabled)
    enabled = enabled and true or false
    local now = getTickCount()
    local d = C.duck[ped]
    if not d then d = {}; C.duck[ped] = d end
    local ducked = isPedDucked(ped) and true or false
    if ducked then d.sawDown = true end
    -- GTA stood a ped up that was asked to stay down, or a duck never happened
    if d.want and not ducked and not pressed[ped] then
        if d.sawDown and d.doneAt then failed(d, now); d.want = false
        elseif d.at and now - d.at >= C.DUCK_WINDOW_MS and not d.doneAt then failed(d, now); d.want = false end
    end
    if enabled and d.offUntil and now < d.offUntil then enabled = false end
    if d.at and now - d.at < C.DUCK_WINDOW_MS then
        if ducked == d.want then
            d.doneAt = d.doneAt or now
            if now - d.doneAt < C.DUCK_SETTLE_MS then return true end
        else
            return true
        end
    end
    if ducked == enabled then return false end
    d.want, d.at, d.doneAt = enabled, now, nil
    if enabled then d.sawDown = false end
    C.control(ped, "aim_weapon", false)
    C.control(ped, "fire", false)
    C.control(ped, "crouch", true)
    pressed[ped] = 2
    return true
end

-- Can a ped on foot get to the target's height? Without a path map, a target well above (a roof, a ledge,
-- a balcony) or far below counts as out of reach: the ped fights from where it is instead of running at it.
function C.reachable(z, tz)
    return tz - z <= 2.0 and z - tz <= 4.0
end

-- An actor glued to a vehicle (a gunner on a boat deck or a pickup bed) stands inside that vehicle's collision, so
-- every sight line from it hit its own vehicle first: it never saw anyone and never fired. Its own vehicle is the
-- element left out of the check instead (these checks do not test peds, so the actor itself is not in the way).
function C.ignoredFor(shooter)
    if isElement(shooter) and getElementType(shooter) == "ped" and getElementAttachedTo then
        local carrier = getElementAttachedTo(shooter)
        if carrier and isElement(carrier) and getElementType(carrier) == "vehicle" then return carrier end
    end
    return shooter
end

function C.clearPath(ped, x, y, z, tx, ty, tz)
    if C.metrics then C.metrics.rays=C.metrics.rays+1 end
    return isLineOfSightClear(x, y, z, tx, ty, tz, true, true, false, true, false, false, false, C.ignoredFor(ped))
end

-- will a shot reach the target (and not a friend standing in between)?
-- Can a shooter at x,y,z hit the target? The target's own car does not count as an obstacle: a player in a car
-- is shot through it (the car takes the bullets, as in single player).
function C.lineOfFire(shooter, target, x, y, z, tx, ty, tz)
    if C.metrics then C.metrics.rays=C.metrics.rays+1 end
    local car = isElement(target) and getElementType(target) ~= "vehicle" and getPedOccupiedVehicle(target)
    local ignored = C.ignoredFor(shooter)
    if not car then
        return isLineOfSightClear(x, y, z, tx, ty, tz, true, true, false, true, false, false, false, ignored)
    end
    local hit, _, _, _, element = processLineOfSight(x, y, z, tx, ty, tz, true, true, false, true, false, false,
        false, false, ignored)
    return not hit or element == car or element == target
end

function C.safeShot(ped, target, x, y, z, tx, ty, tz)
    if C.metrics then C.metrics.rays=C.metrics.rays+1 end
    local ignored = C.ignoredFor(ped)
    local hit, hx, hy, hz, element = processLineOfSight(x, y, z, tx, ty, tz,
        true, true, true, true, false, false, false, false, ignored)
    if hit and element == ped and ignored ~= ped then
        -- a glued actor's own body (the vehicle is the ignored element): look on from just past it
        local dx, dy, dz = tx - x, ty - y, tz - z
        local len = math.sqrt(dx * dx + dy * dy + dz * dz)
        if len > 0 then
            hit, hx, hy, hz, element = processLineOfSight(hx + dx / len * 0.1, hy + dy / len * 0.1, hz + dz / len * 0.1,
                tx, ty, tz, true, true, true, true, false, false, false, false, ignored)
        end
    end
    return not hit or element == target or (isPedInVehicle(target) and element == getPedOccupiedVehicle(target))
end

function C.release(ped)
    C.claims[ped] = nil
end

-------------------------------------------------------------------------------
-- Movement
-------------------------------------------------------------------------------
-- Obstacles right in front of a walking ped (rays at knee, chest and head height, buildings, cars and objects):
-- the hit element too, a car is walked round rather than climbed over.
local function probe(ped, x, y, z, heading, len, dz)
    local r = math.rad(heading)
    local hit, _, _, _, element = processLineOfSight(x, y, z + dz, x - math.sin(r) * len, y + math.cos(r) * len, z + dz,
        true, true, false, true, false, true, false, false, ped)
    return hit and true or false, element
end
C.probe = probe

local function hop(ped, st, now)
    if st.jumpAt and now - st.jumpAt < 1100 then return end
    st.jumpAt = now
    C.control(ped, "jump", true)
    setTimer(function()
        if isElement(ped) and (ped == localPlayer or isElementSyncer(ped)) then C.control(ped, "jump", false) end
    end, 160, 1)
end

-- the heading closest to the wanted one that is free for a few metres; keeps to one side while going round
function C.detourHeading(ped, x, y, z, heading, st)
    local side = st.side or (math.random() < 0.5 and 1 or -1)
    for _, offset in ipairs({35, 70, 105, 140}) do
        for _, sign in ipairs({side, -side}) do
            local h = heading + offset * sign
            if not probe(ped, x, y, z, h, 2.6, 0.25) and not probe(ped, x, y, z, h, 2.0, -0.55) then
                st.side = sign
                return h % 360
            end
        end
    end
end

-- st: the caller's per-ped state table (obstacle and stuck state)
-- direct: the last metres to a spot (cover): straight there, no probing, detours, hops or sidesteps (the cover
-- itself is right beside the spot, and probing it sent the ped round it and back: the shuffle before taking cover)
function C.moveTo(ped, st, x, y, tx, ty, walk, sprint, grounded, direct)
    local now = getTickCount()
    local _, _, z = getElementPosition(ped)
    local heading = rotationTo(x, y, tx, ty)
    local away = dist2(x, y, tx, ty)

    -- A new order, a reversal or a pause starts a new progress sample.
    -- Crowding and short corrective steps are never reasons to vault.
    if not st.mvLast or now-st.mvLast>350 or st.mvGrounded~=grounded
        or abs((heading-st.mvHeading+180)%360-180)>90 then
        st.mvT,st.detour=nil,nil
    end
    st.mvLast,st.mvHeading,st.mvGrounded=now,heading,grounded
    -- Hold a detour around a wall or car long enough to clear it.
    local detour = st.detour
    if direct or (detour and now > detour.untilT) then st.detour, detour = nil, nil end
    if detour then
        heading = detour.h
    elseif not direct and away > 1.2 and now >= (st.probeAt or 0) then
        st.probeAt = now + 200
        local len = math.min(away, sprint and 2.2 or 1.5)
        local low, element = probe(ped, x, y, z, heading, len, -0.55)
        if low then
            local isCar = isElement(element) and getElementType(element) == "vehicle"
            if not grounded and not isCar and not probe(ped, x, y, z, heading, len, 0.85) then
                hop(ped, st, now)
            else
                local h = C.detourHeading(ped, x, y, z, heading, st)
                if h then
                    st.detour = { h = h, untilT = now + 900 }
                    heading = h
                elseif not grounded and not isCar then
                    hop(ped, st, now)
                end
            end
        else
            st.side = nil
        end
    end

    setElementRotation(ped, 0, 0, heading, "default", true)
    C.control(ped, "walk", walk and true or false)
    C.control(ped, "sprint", sprint and true or false)
    C.control(ped, "forwards", true)

    -- Without a detected obstacle prefer a sidestep to a blind jump.
    if grounded or direct then st.mvT = nil return end
    if not st.mvT or now - st.mvT > 1600 then
        if st.mvT and dist2(x, y, st.mvX, st.mvY) < 0.5 then
            local side = st.side or (math.random() < 0.5 and 1 or -1)
            st.side = -side
            st.detour = { h = (heading + 90 * side) % 360, untilT = now + 1400 }
        end
        st.mvT, st.mvX, st.mvY = now, x, y
    end
end

-------------------------------------------------------------------------------
-- Melee
-------------------------------------------------------------------------------
-- Keep the same grace period in the queue and the movement controller.
local function correctingRange(st,d,now)
    return st.entered and not st.saw and d<=C.MELEE_REACH+0.3 and now-(st.lastContact or 0)<=200
end

-- A single press for melee, a bounded stream for the active chainsaw phase.
function C.melee(ped,st,x,y,z,tx,ty,tz,opts)
    opts=opts or {}
    local now=getTickCount()
    local d=dist3(x,y,z,tx,ty,tz)
    local inReach=d<=(opts.reach or C.MELEE_REACH) and C.reachable(z,tz)
    local heading=rotationTo(x,y,tx,ty)
    if opts.stepX and not inReach and not st.saw then
        heading=rotationTo(x,y,opts.stepX,opts.stepY)
    end
    local w=getPedWeapon(ped)
    if w>=16 and not C.isGun(w,getPedTotalAmmo(ped)) then
        if getPedWeaponSlot(ped)~=0 then setPedWeaponSlot(ped,0) end
        w=0
    end
    local p=C.profile(w)
    local style=st.enhanced and st.style
    C.crouch(ped,false)
    C.control(ped,"aim_weapon",false)
    C.control(ped,"fire",false)
    C.control(ped,"sprint",false)
    C.control(ped,"walk",false)
    C.control(ped,"forwards",false)
    local starting=st.saw=="windup" and now>=st.nextSwing
    if starting or st.saw=="active" then
        local _,_,rz=getElementRotation(ped)
        local diff=(heading-rz+180)%360-180
        -- A last-moment sidestep can miss. Never snap to a player behind us
        -- on the very tick the saw starts.
        if starting and abs(diff)>p.turn then rest(st,now) end
        heading=(rz+max(-p.turn,math.min(p.turn,diff)))%360
    end
    -- Hard difficulty has a way of fighting of its own: no queue, no pauses (client/melee_hard.lua)
    if opts.hard and w~=9 and DyomMeleeHard then return DyomMeleeHard.fight(ped,st,x,y,z,tx,ty,tz,opts,w,now) end
    setElementRotation(ped,0,0,heading,"default",true)
    if st.saw=="rest" then return inReach end
    if st.saw=="windup" and not inReach then
        rest(st,now)
        return false
    end
    if not inReach and st.saw~="active" then
        if not correctingRange(st,d,now) then st.entered=nil end
        if C.reachable(z,tz) and (not opts.stay or opts.stepX) then
            C.control(ped,"walk",opts.slow)
            C.control(ped,"sprint",not opts.slow and d>(style and style.sprintAt or 7))
            C.control(ped,"forwards",true)
            st.action="approach"
        end
        return false
    end
    st.lastContact=now
    if st.enhanced and not st.entered then
        st.entered=now
        local delay=opts.opening or meleeDelay(p.windup or {400,800},style)
        st.nextSwing=max(st.cooldown or 0,st.readyAt or 0,now+delay)
        if p.windup then st.saw="windup" end
    end
    if st.saw=="windup" then
        if now<st.nextSwing then return true end
        st.saw,st.activeUntil,st.hit="active",now+roll(p.active),false
        st.contacts,st.accepted=0,0
    end
    C.control(ped,"walk",true)
    C.control(ped,"forwards",not opts.stay and d>(style and style.spacing or 0.6))
    if st.saw=="active" then
        C.control(ped,"fire",true)
        return true
    end
    local swing
    if st.enhanced or opts.interval then
        swing=now>=(st.nextSwing or 0)
        if swing then
            st.nextSwing=now+(opts.interval or meleeDelay(p.swing,style))
            if st.slot then st.turnStart=st.turnStart or now end
            st.cooldown,st.hit=st.nextSwing,false
        elseif w==0 and st.style==C.styles.defensive and not st.triedBlock then
            -- One experimental unarmed guard input. GTA may ignore it.
            st.triedBlock=true
            C.control(ped,"aim_weapon",true)
            hop(ped,st,now)
        end
    else
        st.punch=not st.punch
        swing=st.punch
    end
    st.action=swing and "swing" or "ready"
    C.control(ped,"fire",swing)
    return true
end

-------------------------------------------------------------------------------
-- Cover
-------------------------------------------------------------------------------
function C.spotTaken(ped, cx, cy)
    for other, c in pairs(C.claims) do
        if other ~= ped and isElement(other) and not isPedDead(other)
            and dist2(cx, cy, c[1], c[2]) < CLAIM_SPACING then
            return true
        end
    end
    return false
end

-- Cover is either
--   low : hidden from the target when crouched, able to shoot when standing up, or
--   wall: hidden even when standing; the ped steps out to a "peek" spot to the side to fire.
function C.coverValid(ped, c, tx, ty, tz)
    if C.clearPath(ped, c[1], c[2], c[3] + 0.65, tx, ty, tz + 0.4) then return false end
    if c.peek then
        return C.clearPath(ped, c.peek[1], c.peek[2], c.peek[3] + 1.55, tx, ty, tz + 0.4)
    end
    return C.clearPath(ped, c[1], c[2], c[3] + 1.55, tx, ty, tz + 0.4)
end

local function evaluateSpot(ped, cx, cy, gz, tx, ty, tz, available)
    if C.clearPath(ped, cx, cy, gz + 0.65, tx, ty, tz + 0.4) then return nil end
    if C.clearPath(ped, cx, cy, gz + 1.55, tx, ty, tz + 0.4) then return { cx, cy, gz }, 0 end
    -- full cover: look for a spot beside it from which the target can be shot
    local dx, dy = tx - cx, ty - cy
    local len = sqrt(dx * dx + dy * dy)
    if len < 1 then return nil end
    local ux, uy = -dy / len, dx / len
    for _, off in ipairs(PEEK_OFFSETS) do
        local px, py = cx + ux * off, cy + uy * off
        local pgz = getGroundPosition(px, py, gz + 1.5)
        if pgz and abs(pgz - gz) < 0.6 and available(px,py)
            and C.clearPath(ped, cx, cy, gz + 1, px, py, pgz + 1)
            and C.clearPath(ped, px, py, pgz + 1.55, tx, ty, tz + 0.4) then
            return { cx, cy, gz, peek = { px, py, pgz } }, 1.5
        end
    end
    return nil
end

-- Solid mission objects (placed in the DYOM editor) near the ped that are tall enough to hide behind.
-- Returns a list of { x, y, halfSize } (halfSize = bounding radius).
local function nearbyCoverObjects(ped, x, y, maxDist)
    local list = {}
    local dim, int = getElementDimension(ped), getElementInterior(ped)
    for _, el in ipairs(getElementsByType("object", resourceRoot, true)) do
        local info = getElementData(el, "dyom:mapObj")
        if type(info) == "table" and not info.broken and not info.explosive
            and getElementDimension(el) == dim and getElementInterior(el) == int
            and getElementAlpha(el) > 40 and getElementCollisionsEnabled(el) then
            local ox, oy = getElementPosition(el)
            if dist2(x, y, ox, oy) <= maxDist then
                local minX, minY, minZ, maxX, maxY, maxZ = getElementBoundingBox(el)
                if minX then
                    local sx, sy, sz = getObjectScale(el)
                    sx = sx or 1
                    sy, sz = sy or sx, sz or sx
                    local height = (maxZ - minZ) * sz
                    local halfX, halfY = (maxX - minX) * 0.5 * sx, (maxY - minY) * 0.5 * sy
                    if height >= 0.8 and max(halfX, halfY) >= 0.25 then
                        list[#list + 1] = {
                            ox, oy, max(halfX, halfY), math.min(halfX, halfY),
                            dist = dist2(x, y, ox, oy),
                        }
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

-- home = {x, y} and radius limit the search (hold units); returns {x, y, groundZ} or nil
function C.findCover(ped, x, y, z, tx, ty, tz, home, radius, avoid)
    local function available(cx,cy)
        return (not home or dist2(cx,cy,home[1],home[2])<=(radius or 9))
            and (not avoid or dist2(cx,cy,avoid[1],avoid[2])>1.5)
            and not C.spotTaken(ped,cx,cy)
    end
    local base = dist2(x, y, tx, ty)

    -- 1) editor objects: stand on the far side of the object, as seen from the target
    local bestObj, bestObjScore
    local objects = nearbyCoverObjects(ped, x, y, 14)
    for i = 1, math.min(#objects, 6) do
        local o = objects[i]
        local dx, dy = o[1] - tx, o[2] - ty
        local len = sqrt(dx * dx + dy * dy)
        if len > 0.5 then
            dx, dy = dx / len, dy / len
            for _, reach in ipairs({ o[3] + 0.9, o[4] + 0.9 }) do
                local cx, cy = o[1] + dx * reach, o[2] + dy * reach
                if available(cx,cy) then
                    local gz = getGroundPosition(cx, cy, z + 1.5)
                    if gz and abs(gz - (z - 1)) < 0.8
                        and C.clearPath(ped, x, y, z, cx, cy, gz + 1) then
                        local spot, penalty = evaluateSpot(ped, cx, cy, gz, tx, ty, tz, available)
                        if spot then
                            -- editor objects are deliberate cover: favour them, nearest first
                            local score = dist2(x, y, cx, cy) * 0.5 + penalty - 3
                            if not bestObjScore or score < bestObjScore then
                                bestObj, bestObjScore = spot, score
                            end
                        end
                    end
                end
            end
        end
    end
    if bestObj then return bestObj end

    -- 2) anything else in the world (walls, cars, ...): search rings around the ped
    local jitter = math.random() * pi / 8
    for _, r in ipairs(COVER_RINGS) do
        local best, bestScore
        for i = 0, 15 do
            local a = jitter + i * pi / 8
            local cx, cy = x + cos(a) * r, y + sin(a) * r
            if available(cx,cy) then
                local gz = getGroundPosition(cx, cy, z + 1.5)
                if gz and abs(gz - (z - 1)) < 0.8
                    and C.clearPath(ped, x, y, z, cx, cy, gz + 1) then
                    local spot, penalty = evaluateSpot(ped, cx, cy, gz, tx, ty, tz, available)
                    if spot then
                        -- prefer spots that do not bring us closer to the enemy
                        local score = max(0, base - dist2(cx, cy, tx, ty)) + penalty
                        if not bestScore or score < bestScore then
                            best, bestScore = spot, score
                        end
                    end
                end
            end
        end
        if best then return best end
    end
    return nil
end

-------------------------------------------------------------------------------
-- Gun fight
-------------------------------------------------------------------------------
-- Classic and police keep their original burst timing.
local function rhythm(st,weapon,o,now)
    local p=C.profile(weapon)
    local f=st.fire
    if not f then
        f={mode="pause",startT=now,untilT=st.readyAt or now+rnd(300,900)}
        st.fire=f
    end
    if o.suppress and f.mode=="pause" and not f.shortened and f.afterBurst then
        f.untilT=now+max(0,f.untilT-now)*0.55
        f.shortened=true
    end
    if now>=f.untilT then
        f.duck=nil
        if f.mode=="pause" then
            if o.reloading and not f.waited then
                f.untilT,f.waited=now+400,true
                return false,f
            end
            f.mode,f.startT,f.waited="burst",now,nil
            if st.enhanced then
                f.untilT=now+(p.burst and roll(p.burst) or (p.automatic and rnd(500,1300) or 200))
            else
                f.untilT=now+(p.automatic and rnd(500,1300) or rnd(900,2200))
            end
        else
            f.mode,f.afterBurst,f.shortened="pause",true,nil
            local pause
            if st.enhanced and p.period then
                pause=max(200,p.period-(now-f.startT))
            elseif st.enhanced and p.pause then
                pause=roll(p.pause)
            else
                pause=rnd(900,2300)*(1.4-(o.accuracy or 50)/100*0.6)
            end
            f.untilT=now+pause*(o.pauseScale or 1)
        end
    end
    return f.mode=="burst",f
end

local function replaceCover(ped,st,now)
    st.cover,st.expose,st.coverTrip=nil,nil,nil
    st.coverWanted,st.nextCover,st.noCoverUntil,st.coverRollAt=true,now,nil,now+3000
    C.release(ped)
end

local function stepAside(ped,st,x,y,z,tx,ty,o,now)
    if not st.step then
        local angle=rotationTo(x,y,tx,ty)
        local len=rnd(1.5,3)
        for _,sign in ipairs({1,-1}) do
            local h=angle+90*sign
            local a,b=x-sin(math.rad(h))*len,y+cos(math.rad(h))*len
            if (not o.home or dist2(a,b,o.home[1],o.home[2])<=o.radius)
                and not C.probe(ped,x,y,z,h,len,0.25) and not C.probe(ped,x,y,z,h,len,-0.55)
                and not C.spotTaken(ped,a,b) then
                st.step={a,b,expires=now+1400}
                st.cover,st.coverTrip,st.expose,st.detour=nil,nil,nil,nil
                C.release(ped)
                break
            end
        end
    end
    local step=st.step
    if not step or now>=step.expires or dist2(x,y,step[1],step[2])<0.6 then
        st.step,st.blocked=nil,nil
        return false
    end
    C.crouch(ped,false)
    C.control(ped,"aim_weapon",false)
    C.control(ped,"fire",false)
    C.moveTo(ped,st,x,y,step[1],step[2],true,false)
    return true
end

-- o.approach : run at the target instead of fighting from where we are
-- o.hold     : walk (not run) between positions (guards / hold allies)
-- o.home, o.radius : keep cover spots within this circle
-- o.noCover  : never seek cover (police); o.coverChance : odds that this ped wants cover at all
-- o.rush     : may rarely charge a target that is close by / hiding (o.rushOpen / o.rushHidden: the odds)
-- o.spread, o.range, o.accuracy, o.pauseScale
-- Returns "approach", "advance", "sidestep", "rush", "toCover" or "fire".
function C.gunfight(ped, st, target, o)
    local now = getTickCount()
    local x, y, z = getElementPosition(ped)
    local tx, ty, tz = getElementPosition(target)
    local distance = dist3(x, y, z, tx, ty, tz)

    local weapon=getPedWeapon(ped)
    local profile=C.profile(weapon)
    if st.enhanced then
        local style=st.style or C.styles.balanced
        o.coverChance=(o.coverChance or 0.3)*style.cover
        o.rushHidden=(o.rushHidden or 0.10)*style.rush
        o.rushOpen=(o.rushOpen or 0.03)*style.rush
        o.rushRange=style.charge
        o.pauseScale=(o.pauseScale or 1)*style.pause
        -- A clear shot takes priority over a random charge. Close the gap
        -- between shots instead, and leave the last tick free to aim.
        if profile.near then
            o.rush,st.rushUntil=false,nil
            if st.underFire and now<st.underFire and st.step and st.step.optional then st.step=nil end
        end
        if profile.fixed then
            o.approach,o.rush,o.noCover=false,false,true
        end
        if o.hold then o.rush=false end
        if o.noCover then
            st.cover,st.rushUntil,st.step=nil,nil,nil
            C.release(ped)
        end
        if o.retreat and not o.noCover then
            o.approach,o.rush,st.rushUntil,st.step=false,false,nil,nil
            if st.cover and o.home and dist2(st.cover[1],st.cover[2],o.home[1],o.home[2])>o.radius then
                replaceCover(ped,st,now)
            end
            st.coverWanted,st.coverRollAt,st.noCoverUntil=true,now+3000,nil
        end
        if st.step and stepAside(ped,st,x,y,z,tx,ty,o,now) then return "sidestep" end
    end
    local reachable = C.reachable(z, tz)
    if o.approach and reachable then
        st.cover = nil
        C.release(ped)
        C.crouch(ped, false)
        C.control(ped, "aim_weapon", false)
        C.moveTo(ped, st, x, y, tx, ty, false, distance > (o.sprintFrom or 22))
        return "approach"
    end

    -- rare charge: forget cover and close in for a few seconds
    if st.rushUntil then
        if now < st.rushUntil and distance > (st.enhanced and profile.stop or 6.5) and reachable then
            st.cover = nil
            C.release(ped)
            C.crouch(ped, false)
            C.control(ped, "aim_weapon", false)
            C.control(ped, "fire", false)
            C.moveTo(ped, st, x, y, tx, ty, false, true)
            return "rush"
        end
        st.rushUntil = nil
        st.noCoverUntil = now + 6000
    elseif o.rush and reachable and distance <= (o.rushRange or 16) and now >= (st.rushRollAt or 0) then
        st.rushRollAt = now + 4000
        if now >= (st.rushCooldown or 0) then
            local hidden = not C.clearPath(ped, x, y, z + 0.7, tx, ty, tz + 0.5)
            if math.random() < (hidden and (o.rushHidden or 0.10) or (o.rushOpen or 0.03)) then
                st.rushUntil = now + rnd(3500, 5500)
                st.rushCooldown = now + 30000
            end
        end
    end

    -- Does this ped want cover at all? Hits make it want some; otherwise it only rolls now and then.
    local hits = C.hurt[ped]
    local hurtNow = false
    if hits then
        if now - hits.at > 5000 then C.hurt[ped] = nil
        elseif hits.n >= 2 then hurtNow = true end
    end
    if not o.noCover and not st.cover and now >= (st.noCoverUntil or 0) then
        if hurtNow then
            st.coverWanted = true
        elseif now >= (st.coverRollAt or 0) then
            st.coverRollAt = now + 9000
            st.coverWanted = distance <= 30 and math.random() < (o.coverChance or 0.3)
        end
    end

    -- Revalidate and look for a replacement under the same global ray budget.
    if not o.noCover and (st.cover or st.coverWanted) and now >= (st.nextCover or 0) then
        if st.cover then
            if C.coverValid(ped, st.cover, tx, ty, tz) then
                st.invalid = 0
            elseif st.enhanced then
                replaceCover(ped,st,now)
            else
                st.invalid = (st.invalid or 0) + 1
                if st.invalid >= 2 then st.cover, st.invalid, st.expose = nil, 0, nil end
            end
        end
        if not st.cover and st.coverWanted then
            if C.takeBudget() then
                st.cover = C.findCover(ped, x, y, z, tx, ty, tz, o.home, o.radius, st.avoid)
                st.avoid=nil
                C.claims[ped] = st.cover and { st.cover[1], st.cover[2] } or nil
                if not st.cover then st.coverWanted = false end
                C.hurt[ped] = nil
                st.expose = nil
                st.nextCover = now + (st.cover and 5000 or 3000)
            else
                st.nextCover = now + 200
            end
        elseif st.cover then
            st.nextCover = now + 4000
        end
    end

    -- where should we be standing?
    local spot = st.cover
    local exposed = true
    if spot then
        local goalX, goalY = spot[1], spot[2]
        if spot.peek then
            -- full cover: stay hidden for a while, then step out and shoot for several bursts
            local e = st.expose
            if not e then
                e = { out = false, untilT = now + rnd(800, 1800) }
                st.expose = e
            end
            if now >= e.untilT then
                e.out = not e.out
                e.untilT = now + (e.out and rnd(4500, 7000) or rnd(1500, 3000))
                e.duck = not e.out and math.random() < 0.5
            end
            exposed = e.out
            if e.out then goalX, goalY = spot.peek[1], spot.peek[2] end
        end
        local away = dist2(x, y, goalX, goalY)
        -- once there it stays put: small drifts (a nudge, the crouch) do not send it walking back and forth
        local settled = st.coverAt and st.coverAt[1] == goalX and st.coverAt[2] == goalY
        if away > (settled and 1.6 or 0.9) then
            st.coverAt = nil
            -- watch the trip: a spot it does not get closer to (a fence, a car in the way) is given up
            local trip = st.coverTrip
            if not trip or trip.goalX ~= goalX or trip.goalY ~= goalY then
                trip = { goalX = goalX, goalY = goalY, best = away, at = now }
                st.coverTrip = trip
            elseif away < trip.best - 0.4 then
                trip.best, trip.at = away, now
            end
            if now - trip.at > 3000 and st.enhanced then
                replaceCover(ped,st,now)
                -- Exclude the blocked spot for the next search.
                st.avoid=spot
                spot,exposed=nil,true
            elseif now - trip.at > 3000 then
                st.cover, st.coverWanted, st.expose, st.coverTrip = nil, false, nil, nil
                st.noCoverUntil = now + 8000
                C.release(ped)
                spot, exposed = nil, true
            else
                C.crouch(ped, false)
                C.control(ped, "aim_weapon", false)
                C.control(ped, "fire", false)
                -- walk the last metres: running at a spot a metre away made peds circle around it
                -- quickly: sprint from afar, run, and only the last step at a walk (it used to walk the last 4 m,
                -- and guards the whole way); the last 2.5 m straight to the spot
                C.moveTo(ped, st, x, y, goalX, goalY, away < C.COVER_WALK, away > C.COVER_SPRINT, away < 2.5, away < 2.5)
                return "toCover"
            end
        else
            st.coverTrip = nil
            st.coverAt = {goalX, goalY}
        end
    end

    local bursting, f = false, nil
    if exposed then bursting, f = rhythm(st,weapon,o,now) end
    local aimStep=false
    if f and f.afterBurst and f.mode=="pause" and st.enhanced and o.advance
        and profile.near and reachable and not spot and not o.noCover and not o.hold
        and not o.retreat and not st.blocked and now>=(st.underFire or 0) and not isPedDucked(ped) then
        local style=st.style or C.styles.balanced
        local stop=style==C.styles.aggressive and profile.near
            or style==C.styles.balanced and (profile.near+profile.far)/2 or profile.far
        if distance>stop+0.5 then
            if f.untilT-now>=400 then
                C.crouch(ped,false)
                C.control(ped,"aim_weapon",false)
                C.control(ped,"fire",false)
                C.moveTo(ped,st,x,y,tx,ty,distance<stop+2,false,true)
                return "advance"
            end
            -- A pistol may have only a single tick between shots.
            aimStep=profile.period==400
        elseif f.untilT-now>=400 and distance>=profile.near and distance<=profile.range-1
            and now>=(st.shiftAt or st.since+3600) then
            st.shiftAt=now+rnd(3500,6500)
            if stepAside(ped,st,x,y,z,tx,ty,o,now) then
                st.step.expires,st.step.optional=f.untilT-200,true
                return "sidestep"
            end
        end
    end
    local aiming = bursting or (f and f.mode == "pause" and f.untilT - now < 400)

    -- Crouching is the exception, not the rhythm (ducking after every burst looked restless): behind low cover
    -- only in some of the longer pauses (a reload), behind a wall in some of the hidden spells, and in the open
    -- only a few fighters (more of the ones holding a post) fire from a crouch, and only from a distance.
    if st.kneels == nil then st.kneels = math.random() < (o.hold and 0.3 or 0.12) end
    if f and f.mode == "pause" and f.duck == nil then f.duck = f.untilT - now > 1800 and math.random() < 0.5 end
    local pressing
    if spot then
        if spot.peek then pressing = C.crouch(ped, not exposed and st.expose and st.expose.duck)
        else pressing = C.crouch(ped, f and f.mode == "pause" and f.duck or false) end
    else
        pressing = C.crouch(ped, st.kneels and distance > 10 and (not st.enhanced or (f and f.afterBurst)))
    end
    if pressing then aiming, bursting = false, false end
    setElementRotation(ped, 0, 0, rotationTo(x, y, tx, ty), "default", true)
    local spread = o.spread or 0.3
    if o.actorSpread then
        -- Mission actors lose precision with distance and sustained automatic fire.
        local duration = bursting and math.max(0,now-f.startT-250) or 0
        local recoil = profile.automatic and math.min(0.8,duration/850) or 0
        spread = (100-o.accuracy)*0.02 * (1 + math.min(distance,35)/25 + recoil)
    end
    setPedAimTarget(ped, tx + (math.random() - 0.5) * spread, ty + (math.random() - 0.5) * spread,
        tz + 0.35 + (math.random() - 0.5) * spread * 0.5)
    C.control(ped, "aim_weapon", aiming and true or false)

    local shoot=false
    local range=o.range or 35
    if st.enhanced then
        range=profile.fixed and (o.attackRadius or range) or (profile.range or range)
        if exposed and distance<=range then
            local safe=C.safeShot(ped,target,x,y,z+0.55,tx,ty,tz+0.35)
            if not safe then
                -- A friendly body in the lane interrupts the current burst.
                if bursting then
                    f.untilT=now
                    rhythm(st,weapon,o,now)
                end
                st.blocked=st.blocked or now
                if now-st.blocked>=1500 and not o.noCover and not o.retreat
                    and stepAside(ped,st,x,y,z,tx,ty,o,now) then return "sidestep" end
            else
                st.blocked=nil
                shoot=bursting
            end
        else st.blocked=nil end
    elseif bursting and now-f.startT>=250 and distance<=range then
        shoot=profile.automatic or (now-f.startT)%(profile.period or 600)<200
        shoot=shoot and C.safeShot(ped,target,x,y,z+0.55,tx,ty,tz+0.35)
    end
    C.control(ped,"fire",shoot)
    if aimStep and aiming and not st.blocked and not probe(ped,x,y,z,rotationTo(x,y,tx,ty),0.7,-0.55) then
        C.control(ped,"walk",true)
        C.control(ped,"forwards",true)
        return "advance"
    end
    return "fire"
end

-- Called before guarded-health scaling and the co-op relay. The victim's game
-- decides player damage. A guest's attacks on actors are also checked server-side.
local sawHits=setmetatable({},{__mode="k"})
-- MTA's wasEventCancelled() reports the last *completed* event. Share the
-- verdict explicitly with later handlers that relay hits or edit health.
local rejected=setmetatable({},{__mode="k"})
function C.reject(victim,attacker) rejected[victim]=attacker end
function C.damageRejected(victim,attacker,weapon)
    return weapon and weapon<=15 and rejected[victim]~=nil and rejected[victim]==attacker
end

local function sameSide(attacker,victim)
    local ai=getElementData(attacker,"dyom:ai")
    if type(ai)~="table" or ai.combatMode=="Classic" then return false end
    local a,b=getElementData(attacker,"dyom:group"),getElementData(victim,"dyom:group")
    local enemy=DyomOptions.enemy(a)
    if enemy then return enemy==DyomOptions.enemy(b) end
    return (a=="friend" or a=="follow") and (b=="friend" or b=="follow")
end

-- Count at most one contact per issued swing, even if several body parts
-- report damage. A late hit on the old target cannot consume a new turn.
local function contact(st,victim,weapon)
    if not st or not weapon or st.weapon~=weapon or weapon>15 then return end
    if weapon==9 then
        if st.saw=="active" then st.hit=true end
    elseif st.target==victim and st.slot and st.turnStart and not st.hit then
        st.strikes=(st.strikes or 0)+1
        st.hit=true
    end
end

local function damage(attacker,weapon,_,loss)
    rejected[source]=nil
    if source==localPlayer and dyomMissionDamageBlocked and dyomMissionDamageBlocked() then return end
    if not isElement(attacker) or (tonumber(loss) or 0)<=0 then return end
    local st=C.engaged[attacker]
    if weapon and weapon<=15 and getElementType(source)=="ped" and getElementType(attacker)=="ped"
        and sameSide(attacker,source) then
        rejected[source]=attacker
        cancelEvent()
        if C.metrics and C.recordDamage then C.recordDamage(attacker,source,weapon,loss,"friendly blocked") end
        return
    end
    if weapon==9 then
        local actorHit=getElementType(source)=="ped"
        local npc=getElementType(attacker)=="ped"
        local ai=getElementData(npc and attacker or source,"dyom:ai")
        if type(ai)~="table" or ai.combatMode=="Classic" then return end
        if actorHit and not isElementSyncer(source) and attacker~=localPlayer then return end
        local m=C.metrics
        if m then m.contacts=m.contacts+1 end
        if st and st.saw=="active" then st.contacts=st.contacts+1 end
        local now=getTickCount()
        local times=sawHits[source]
        if not times then times=setmetatable({},{__mode="k"}); sawHits[source]=times end
        -- A remote copy already receives the host's fire bit via pedActs.
        local active=not npc or (st and st.saw=="active" and now<st.activeUntil)
            or (not isElementSyncer(attacker) and getPedControlState(attacker,"fire"))
        if not active or (times[attacker] and now-times[attacker]<250) then
            rejected[source]=attacker
            cancelEvent()
            return
        end
        times[attacker]=now
        if m then m.accepted=m.accepted+1 end
        if st and st.saw=="active" then st.accepted=st.accepted+1 end
    end
    contact(st,source,weapon)
    if C.metrics and C.recordDamage then C.recordDamage(attacker,source,weapon,loss) end
end
addEventHandler("onClientPedDamage",resourceRoot,damage,true,"high+10")
addEventHandler("onClientPlayerDamage",localPlayer,damage,false,"high+10")
addEventHandler("onClientPlayerDamage",root,function(attacker,weapon,_,loss)
    -- The host also needs feedback on a partner's melee contacts.
    local st=C.engaged[attacker]
    if source~=localPlayer and st and st.target==source and (tonumber(loss) or 0)>0 then
        contact(st,source,weapon)
    end
end)

-- hits make a ped re-think its cover immediately
addEventHandler("onClientPedDamage", root, function(attacker,weapon)
    if C.damageRejected(source,attacker,weapon) then return end
    local now = getTickCount()
    local st=C.engaged[source]
    if st and attacker==st.target then st.underFire=now+1200 end
    local h = C.hurt[source]
    if h and now - h.at < 5000 then h.n, h.at = h.n + 1, now
    else C.hurt[source] = { n = 1, at = now } end
end)

addEventHandler("onClientElementDestroy", root, function()
    if C.claims[source] then C.claims[source] = nil end
    if C.hurt[source] then C.hurt[source] = nil end
end)

-- Share the initial reaction among simultaneous arrivals. Independent
-- delays plus a fractional offset can round back onto the very same tick.
local function stagger(queue,now)
    local arrivals={}
    for _,j in ipairs(queue) do
        local st=j.state
        if st.slot and not st.entered and not st.saw and j.distance<=C.MELEE_REACH then
            arrivals[#arrivals+1]=j
        end
    end
    if #arrivals<2 then return end
    table.sort(arrivals,function(a,b) return a.state.slot<b.state.slot end)
    local first=C.profile(arrivals[1].weapon)
    -- Each fighter observes their own reaction deadline. A slower ally
    -- must not stretch the warning of a faster saw in the first slot.
    local delay=meleeDelay(first.windup or {400,800},arrivals[1].state.style)
    local taken={}
    for i,j in ipairs(arrivals) do
        local offset=0
        if i>1 then
            local interval=meleeDelay(C.profile(j.weapon).swing,j.state.style)
            offset=200*math.floor(interval/i/200+0.5)
        end
        local ready=max(j.state.cooldown or now,j.state.readyAt or now)
        local at=max(delay+offset,200*math.ceil((ready-now)/200))
        while taken[at] do at=at+200 end
        j.opening,taken[at]=at,true
    end
end

-- Keep a committed attack through small distance changes. After two blows
-- (one active window for a saw), let a nearby waiter take the next turn.
-- An approach reservation expires if the actor cannot close the gap.
local function turnPriority(j,now)
    local st=j.state
    if st.saw=="rest" then return 5 end
    if j.distance>6.5 then return 4 end
    -- Misses still yield a turn, including on clients without partner hit events.
    if (st.strikes or 0)>=2 or (st.turnStart and now-st.turnStart>=3000) then return 3 end
    if st.slot then
        if j.distance<=C.MELEE_REACH or correctingRange(st,j.distance,now) then return 0 end
        if now-st.admitted<2000 then return 1 end
    end
    return 2
end

local function earlier(a,b)
    if a.priority~=b.priority then return a.priority<b.priority end
    if a.priority==2 and a.since~=b.since then return a.since<b.since end
    if a.distance~=b.distance then return a.distance<b.distance end
    return a.order<b.order
end

-- Keep the same direction when the queue changes. Use 16 directions, then
-- stagger the overflow around the same perimeter.
local sectors=16
local arc=2*pi/sectors
local function reserveSector(j,used)
    local x,y=getElementPosition(j.ped)
    local tx,ty=getElementPosition(j.target)
    local nearest=math.floor(atan2(y-ty,x-tx)/arc+0.5)
    for i=0,sectors-1 do
        local offset=math.ceil(i/2)*(i%2==0 and 1 or -1)
        local k=(nearest+offset)%sectors
        if not used[k] then
            used[k]=true
            return k
        end
    end
    local k=used.extra or sectors
    while used[k] do k=k+1 end
    used[k],used.extra=true,k+1
    return k
end

function C.allocate(jobs,now)
    local queues={}
    C.slots={}
    for i,j in ipairs(jobs) do
        local st=j.state
        if j.melee and st.enhanced then
            if st.saw=="active" and now>=st.activeUntil then rest(st,now) end
            if st.saw=="rest" and now>=st.nextSwing then st.saw,st.entered=nil,nil end
            if not j.canReach or j.retreat then
                if st.saw=="active" or st.saw=="windup" then rest(st,now) end
                clearTurn(st)
            elseif j.ai.meleeHard and j.weapon~=9 and (j.ai.meleeLimit or 0)==0 then
                -- Hard fighters never wait for their turn, unless the mission sets a number of attackers.
                clearTurn(st)
            else
                local queue=queues[j.target] or {}
                queues[j.target]=queue
                j.priority,j.since,j.order=turnPriority(j,now),st.waitSince or now,i
                queue[#queue+1]=j
            end
        end
    end
    for target,queue in pairs(queues) do
        local limit=queue[1].ai.meleeLimit or 0
        local crowd=#queue>=6
        if crowd then
            for _,j in ipairs(queue) do
                if j.weapon~=0 or j.state.emptyGun then crowd=false; break end
            end
        end
        if limit==0 then
            if crowd then limit=#queue>=12 and 5 or 4
            else limit=#queue>=6 and 3 or 2 end
        end
        local slots={limit=limit}
        C.slots[target]=slots
        table.sort(queue,earlier)
        local saw
        local used={}
        for i,j in ipairs(queue) do
            local st=j.state
            if #slots<limit and (j.weapon~=9 or not saw) then
                slots[#slots+1]=j.ped
                st.slot,st.admitted=#slots,st.admitted or now
                st.waitSince,st.sector,st.shiftWait=nil,nil,nil
                if j.weapon==9 then saw=j end
            else
                if st.saw=="active" or st.saw=="windup" then rest(st,now) end
                st.slot,st.entered,st.admitted,st.strikes,st.turnStart=nil,nil,nil,nil,nil
                st.waitSince=st.waitSince or now
                if st.sector and not used[st.sector] then used[st.sector]=true
                else st.sector=nil end
                j.wait,j.crowd=i,crowd
            end
        end
        for _,j in ipairs(queue) do
            if j.wait and not j.state.sector then j.state.sector=reserveSector(j,used) end
        end
        -- Give the admitted saw the first beat so that staggering never
        -- extends its warning phase.
        if saw and saw.state.slot~=1 and saw.distance<=C.MELEE_REACH then
            local index=saw.state.slot
            slots[1],slots[index]=slots[index],slots[1]
            saw.state.slot,queue[1].state.slot=1,index
        end
        if #slots>1 then stagger(queue,now) end
    end
end

function C.circle(j)
    local st=j.state
    st.action="waiting"
    if st.saw=="rest" then return end
    local x,y,z=getElementPosition(j.ped)
    local tx,ty,tz=getElementPosition(j.target)
    local angle=atan2(y-ty,x-tx)
    local goal=st.sector*arc+math.floor(st.sector/sectors)*arc/2
    local radius=4+st.sector%3
    if j.crowd then
        local now=getTickCount()
        if not st.shiftWait or now>=st.shiftWait then
            st.shiftWait=now+roll({1500,3500})
            st.offset=rnd(-0.4,0.4)*arc
            -- Alternate inner and outer positions within the assigned sector.
            st.waitRadius=(st.waitRadius or 4)>3.25 and rnd(2.5,2.9) or rnd(3.6,4)
        end
        goal,radius=goal+st.offset,st.waitRadius
    end
    local diff=(goal-angle+pi)%(2*pi)-pi
    -- Follow an arc instead of cutting through the active fighters.
    local a=angle+max(-0.75,math.min(diff,0.75))
    -- Waiting should not move an actor out of its own detection radius.
    local horizontal=sqrt(max(0,j.attackRadius^2-(tz-z)^2))
    local r=math.min(radius,max(0,horizontal-0.5))
    local gx,gy=tx+r*cos(a),ty+r*sin(a)
    C.crouch(j.ped,false)
    if not j.glued and dist2(x,y,gx,gy)>0.55
        and (not j.home or dist2(gx,gy,j.home[1],j.home[2])<=j.radius-0.5) then
        if j.crowd and j.distance<4.5 and not j.home and not st.detour then
            -- Back away or sidestep without turning our back to the player.
            local facing=rotationTo(x,y,tx,ty)
            local heading=rotationTo(x,y,gx,gy)
            local turn=math.rad(heading-facing)
            if not probe(j.ped,x,y,z,heading,0.7,-0.55) then
                setElementRotation(j.ped,0,0,facing,"default",true)
                C.control(j.ped,"walk",true)
                C.control(j.ped,"forwards",cos(turn)>0.38)
                C.control(j.ped,"backwards",cos(turn)<-0.38)
                C.control(j.ped,"left",sin(turn)>0.38)
                C.control(j.ped,"right",sin(turn)<-0.38)
                return
            end
        end
        C.moveTo(j.ped,st,x,y,gx,gy,j.distance<7 or j.slow,false,true)
    else
        setElementRotation(j.ped,0,0,rotationTo(x,y,tx,ty),"default",true)
    end
end
