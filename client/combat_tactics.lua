-- DyomCombat: shared on-foot fighting helpers used by mission actors (actors.lua)
-- and by the police (wanted_ai.lua).
--   * C.melee     : close-quarters attack that works while standing still too
--   * C.gunfight  : cover seeking (low cover: crouch to hide, stand to peek), burst fire
--   * C.moveTo    : movement with simple "stuck" recovery (hop over small obstacles)
-- Everything here only runs on the client that currently syncs the ped (the callers check this).

DyomCombat = {}
local C = DyomCombat

local floor, sqrt, abs, max = math.floor, math.sqrt, math.abs, math.max
local sin, cos, pi, deg, atan2 = math.sin, math.cos, math.pi, math.deg, math.atan2

C.MELEE_REACH = 2.3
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
function C.isGun(weapon, ammo)
    return weapon >= 22 and weapon <= 34 and (ammo or 0) > 0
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
            if isElement(ped) and isElementSyncer(ped) then setPedControlState(ped, "crouch", false) end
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
    setPedControlState(ped, "aim_weapon", false)
    setPedControlState(ped, "fire", false)
    setPedControlState(ped, "crouch", true)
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
    return isLineOfSightClear(x, y, z, tx, ty, tz, true, true, false, true, false, false, false, C.ignoredFor(ped))
end

-- will a shot reach the target (and not a friend standing in between)?
-- Can a shooter at x,y,z hit the target? The target's own car does not count as an obstacle: a player in a car
-- is shot through it (the car takes the bullets, as in single player).
function C.lineOfFire(shooter, target, x, y, z, tx, ty, tz)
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
    setPedControlState(ped, "jump", true)
    setTimer(function()
        if isElement(ped) and isElementSyncer(ped) then setPedControlState(ped, "jump", false) end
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
function C.moveTo(ped, st, x, y, tx, ty, walk, sprint)
    local now = getTickCount()
    local _, _, z = getElementPosition(ped)
    local heading = rotationTo(x, y, tx, ty)
    local away = dist2(x, y, tx, ty)

    -- in front: hop over a low obstacle (kerb, fence, crate), jump at a chest-high one (GTA climbs it), walk
    -- round a wall or a car, holding the detour a moment so it really gets round
    local detour = st.detour
    if detour and now > detour.untilT then st.detour, detour = nil, nil end
    if detour then
        heading = detour.h
    elseif away > 1.2 and now >= (st.probeAt or 0) then
        st.probeAt = now + 200
        local len = math.min(away, sprint and 2.2 or 1.5)
        local low, element = probe(ped, x, y, z, heading, len, -0.55)
        if low then
            local isCar = isElement(element) and getElementType(element) == "vehicle"
            if not isCar and not probe(ped, x, y, z, heading, len, 0.85) then
                hop(ped, st, now)
            else
                local h = C.detourHeading(ped, x, y, z, heading, st)
                if h then
                    st.detour = { h = h, untilT = now + 900 }
                    heading = h
                elseif not isCar then
                    hop(ped, st, now)
                end
            end
        else
            st.side = nil
        end
    end

    setElementRotation(ped, 0, 0, heading, "default", true)
    setPedControlState(ped, "walk", walk and true or false)
    setPedControlState(ped, "sprint", sprint and true or false)
    setPedControlState(ped, "forwards", true)

    -- stuck: pressed forwards but hardly moved for ~1.6 s -> hop; stuck again right after -> go round
    if not st.mvT or now - st.mvT > 1600 then
        if st.mvT and dist2(x, y, st.mvX, st.mvY) < 0.5 then
            st.stuck = (st.stuck or 0) + 1
            if st.stuck >= 2 then
                local side = (st.side or (math.random() < 0.5 and 1 or -1))
                st.side = -side
                st.detour = { h = (rotationTo(x, y, tx, ty) + 90 * st.side) % 360, untilT = now + 1400 }
                st.stuck = 0
            else
                hop(ped, st, now)
            end
        else
            st.stuck = 0
        end
        st.mvT, st.mvX, st.mvY = now, x, y
    end
end

-------------------------------------------------------------------------------
-- Melee
-------------------------------------------------------------------------------
-- Returns true when the ped is within striking reach. opts.interval (ms) slows the swing rate.
-- The ped keeps pushing forward while striking and the fire button is pulsed
-- (a held button only produces a single swing for a ped without a lock-on).
function C.melee(ped, st, x, y, z, tx, ty, tz, opts)
    local reach = (opts and opts.reach) or C.MELEE_REACH
    local d = dist3(x, y, z, tx, ty, tz)
    C.crouch(ped, false)
    setPedControlState(ped, "aim_weapon", false)
    setElementRotation(ped, 0, 0, rotationTo(x, y, tx, ty), "default", true)
    local w = getPedWeapon(ped)
    if w >= 16 and getPedWeaponSlot(ped) ~= 0 and not C.isGun(w, getPedTotalAmmo(ped)) then
        setPedWeaponSlot(ped, 0)   -- out of ammo: fall back to fists
    end
    if d > reach then
        setPedControlState(ped, "fire", false)
        setPedControlState(ped, "walk", false)
        if not C.reachable(z, tz) then
            -- the target is up on something we cannot climb: wait below instead of running into the wall
            setPedControlState(ped, "sprint", false)
            setPedControlState(ped, "forwards", false)
            return false
        end
        setPedControlState(ped, "sprint", d > 7)
        setPedControlState(ped, "forwards", true)
        return false
    end
    setPedControlState(ped, "sprint", false)
    setPedControlState(ped, "walk", true)
    setPedControlState(ped, "forwards", d > 0.6)
    local swing
    if opts and opts.interval and opts.interval > 0 then
        -- slow, deliberate attacker (police nightstick): one swing every `interval` ms or so
        local now = getTickCount()
        swing = now >= (st.nextSwing or 0)
        if swing then st.nextSwing = now + opts.interval * (0.8 + math.random() * 0.5) end
    else
        st.punch = not st.punch
        swing = st.punch
    end
    setPedControlState(ped, "fire", swing and true or false)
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

local function evaluateSpot(ped, cx, cy, gz, tx, ty, tz)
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
        if pgz and abs(pgz - gz) < 0.6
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
function C.findCover(ped, x, y, z, tx, ty, tz, home, radius)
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
                if (not home or dist2(cx, cy, home[1], home[2]) <= (radius or 9))
                    and not C.spotTaken(ped, cx, cy) then
                    local gz = getGroundPosition(cx, cy, z + 1.5)
                    if gz and abs(gz - (z - 1)) < 0.8
                        and C.clearPath(ped, x, y, z, cx, cy, gz + 1) then
                        local spot, penalty = evaluateSpot(ped, cx, cy, gz, tx, ty, tz)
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
            if (not home or dist2(cx, cy, home[1], home[2]) <= (radius or 9))
                and not C.spotTaken(ped, cx, cy) then
                local gz = getGroundPosition(cx, cy, z + 1.5)
                if gz and abs(gz - (z - 1)) < 0.8
                    and C.clearPath(ped, x, y, z, cx, cy, gz + 1) then
                    local spot, penalty = evaluateSpot(ped, cx, cy, gz, tx, ty, tz)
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
local AUTO = { [28] = true, [29] = true, [30] = true, [31] = true, [32] = true }
local SEMI_PERIOD = { [22] = 400, [23] = 400, [24] = 600, [25] = 1000, [26] = 1000, [27] = 800, [33] = 800, [34] = 1400 }

local function rnd(lo, hi) return lo + math.random() * (hi - lo) end

-- Natural rhythm: a burst of fire (held for automatics, evenly spaced shots for the rest),
-- then a pause. Returns true while a burst is in progress. Accurate shooters pause less.
local function rhythm(st, weapon, accuracy, pauseScale, now)
    local f = st.fire
    if not f then
        f = { mode = "pause", startT = now, untilT = now + rnd(300, 900) }
        st.fire = f
    end
    if now >= f.untilT then
        f.duck = nil
        if f.mode == "pause" then
            f.mode, f.startT = "burst", now
            f.untilT = now + (AUTO[weapon] and rnd(500, 1300) or rnd(900, 2200))
        else
            f.mode = "pause"
            f.untilT = now + rnd(900, 2300) * (1.4 - (accuracy or 50) / 100 * 0.6) * (pauseScale or 1)
        end
    end
    return f.mode == "burst", f
end

-- o.approach : run at the target instead of fighting from where we are
-- o.hold     : walk (not run) between positions (guards / hold allies)
-- o.home, o.radius : keep cover spots within this circle
-- o.noCover  : never seek cover (police); o.coverChance : odds that this ped wants cover at all
-- o.rush     : may rarely charge a target that is close by / hiding (o.rushOpen / o.rushHidden: the odds)
-- o.spread, o.range, o.accuracy, o.pauseScale
-- Returns "approach", "rush", "toCover" or "fire".
function C.gunfight(ped, st, target, o)
    local now = getTickCount()
    local x, y, z = getElementPosition(ped)
    local tx, ty, tz = getElementPosition(target)
    local distance = dist3(x, y, z, tx, ty, tz)

    local reachable = C.reachable(z, tz)
    if o.approach and reachable then
        st.cover = nil
        C.release(ped)
        C.crouch(ped, false)
        setPedControlState(ped, "aim_weapon", false)
        C.moveTo(ped, st, x, y, tx, ty, false, distance > (o.sprintFrom or 22))
        return "approach"
    end

    -- rare charge: forget cover and close in for a few seconds
    if st.rushUntil then
        if now < st.rushUntil and distance > 6.5 and reachable then
            st.cover = nil
            C.release(ped)
            C.crouch(ped, false)
            setPedControlState(ped, "aim_weapon", false)
            setPedControlState(ped, "fire", false)
            C.moveTo(ped, st, x, y, tx, ty, false, true)
            return "rush"
        end
        st.rushUntil = nil
        st.noCoverUntil = now + 6000
    elseif o.rush and reachable and distance <= 16 and now >= (st.rushRollAt or 0) then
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

    -- Cover is a commitment: re-check it rarely, drop it only when it stayed useless twice.
    if not o.noCover and (st.cover or st.coverWanted) and now >= (st.nextCover or 0) then
        if st.cover then
            if C.coverValid(ped, st.cover, tx, ty, tz) then
                st.invalid = 0
            else
                st.invalid = (st.invalid or 0) + 1
                if st.invalid >= 2 then st.cover, st.invalid, st.expose = nil, 0, nil end
            end
        end
        if not st.cover and st.coverWanted then
            if C.takeBudget() then
                st.cover = C.findCover(ped, x, y, z, tx, ty, tz, o.home, o.radius)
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
        if away > 0.9 then
            -- watch the trip: a spot it does not get closer to (a fence, a car in the way) is given up
            local trip = st.coverTrip
            if not trip or trip.goalX ~= goalX or trip.goalY ~= goalY then
                trip = { goalX = goalX, goalY = goalY, best = away, at = now }
                st.coverTrip = trip
            elseif away < trip.best - 0.4 then
                trip.best, trip.at = away, now
            end
            if now - trip.at > 3000 then
                st.cover, st.coverWanted, st.expose, st.coverTrip = nil, false, nil, nil
                st.noCoverUntil = now + 8000
                C.release(ped)
                spot, exposed = nil, true
            else
                C.crouch(ped, false)
                setPedControlState(ped, "aim_weapon", false)
                setPedControlState(ped, "fire", false)
                -- walk the last metres: running at a spot a metre away made peds circle around it
                C.moveTo(ped, st, x, y, goalX, goalY, (o.hold and not spot.peek) or away < 4, false)
                return "toCover"
            end
        else
            st.coverTrip = nil
        end
    end

    local weapon = getPedWeapon(ped)
    local bursting, f = false, nil
    if exposed then bursting, f = rhythm(st, weapon, o.accuracy, o.pauseScale, now) end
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
        pressing = C.crouch(ped, st.kneels and distance > 10)
    end
    if pressing then aiming, bursting = false, false end
    setElementRotation(ped, 0, 0, rotationTo(x, y, tx, ty), "default", true)
    local spread = o.spread or 0.3
    if o.actorSpread then
        -- Mission actors lose precision with distance and sustained automatic fire.
        local duration = bursting and math.max(0,now-f.startT-250) or 0
        local recoil = AUTO[weapon] and math.min(0.8,duration/850) or 0
        spread = (100-o.accuracy)*0.02 * (1 + math.min(distance,35)/25 + recoil)
    end
    setPedAimTarget(ped, tx + (math.random() - 0.5) * spread, ty + (math.random() - 0.5) * spread,
        tz + 0.35 + (math.random() - 0.5) * spread * 0.5)
    setPedControlState(ped, "aim_weapon", aiming and true or false)

    local shoot = false
    if bursting and now - f.startT >= 250 and distance <= (o.range or 35) then
        if AUTO[weapon] then
            shoot = true
        else
            shoot = (now - f.startT) % (SEMI_PERIOD[weapon] or 600) < 200
        end
        shoot = shoot and C.safeShot(ped, target, x, y, z + 0.55, tx, ty, tz + 0.35)
    end
    setPedControlState(ped, "fire", shoot and true or false)
    return "fire"
end

-- hits make a ped re-think its cover immediately
addEventHandler("onClientPedDamage", root, function()
    local now = getTickCount()
    local h = C.hurt[source]
    if h and now - h.at < 5000 then h.n, h.at = h.n + 1, now
    else C.hurt[source] = { n = 1, at = now } end
end)

addEventHandler("onClientElementDestroy", root, function()
    if C.claims[source] then C.claims[source] = nil end
    if C.hurt[source] then C.hurt[source] = nil end
end)
