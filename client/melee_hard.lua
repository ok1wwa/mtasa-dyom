-- Hard melee difficulty (actor setting "Melee difficulty"), for enemies and friends alike:
--   * no queue and no pauses: the fighter runs up to its target, stays right on it and strikes all the time
--   * special moves: combos of the actor's fighting style. GTA only does these for players (aim and enter), so they
--     are played here as animations, and every blow of them that reaches the victim counts
--   * parrying part of the blows that come from in front (very little gets through), without stopping its own attack
--   * a shove: a short push that sends the victim stumbling backwards for two seconds
-- The game that runs the actor decides (combat_tactics.lua calls fight); the server checks and passes shoves, special
-- moves and parries on (server/server_melee.lua), so every co-op player sees them.
-- "Melee damage (%)" of an actor is counted here too, for both difficulties.
DyomMeleeHard = {}
local H = DyomMeleeHard
local C = DyomCombat

H.PLAYER_DAMAGE = 1.8          -- times the usual damage of a mission actor's blow on a player
H.ACTOR_DAMAGE = 1.6           -- the same on another actor
H.PARRY = 0.5                  -- chance to parry a blow from in front, higher when it is not busy striking
H.PARRY_READY = 0.7
H.BLOCKED_DAMAGE = 0.15        -- what still gets through
H.FACING = 75                  -- degrees to either side: blows from behind are not blocked
H.STUMBLE_MS = 2000
H.SHOVE_REACH = 1.9
H.CONTACT = 1.0                -- metres: it closes in to this distance
H.STRIKE = 1.6                 -- metres: it strikes from here on
H.SPECIAL_REACH = 1.9
H.SPECIAL_MS = {1800, 3800}    -- between two special moves
H.STEP_MS = 520                -- one blow of a combo; it lands after HIT_MS
H.HIT_MS = 230
-- fighting style -> its combo: {block, clip, damage (of 100 health), the victim's clip}
local function boxer(i, damage) return {"fight_b", "FightB_" .. i, damage, "fight_b", "HitB_" .. i} end
local function kungfu(i, damage) return {"fight_c", "FightC_" .. i, damage, "fight_c", "HitC_" .. i} end
local function knees(i, damage) return {"fight_d", "FightD_" .. i, damage, "fight_d", "HitD_" .. i} end
local kick = {"fight_e", "FightKick", 13, "fight_e", "Hit_fightkick"}
local kickB = {"fight_e", "FightKick_B", 13, "fight_e", "Hit_fightkick_B"}
H.COMBOS = {
    [5] = {{boxer(1, 6), boxer(2, 6), boxer(3, 10)}, {boxer(1, 6), boxer(3, 10)}},
    [6] = {{kungfu(1, 6), kungfu(2, 6), kungfu(3, 10)}, {kungfu(2, 6), kungfu(3, 10)}},
    [7] = {{knees(1, 6), knees(2, 6), knees(3, 10)}, {knees(1, 6), knees(3, 10)}},
    [15] = {{kick}, {kickB}, {boxer(1, 6), kick}},
    -- GTA has no clips of its own for elbows
    [16] = {{knees(1, 6), boxer(3, 10)}, {boxer(2, 6), knees(3, 10)}},
}
-- the default style mixes them
H.COMBOS[4] = {H.COMBOS[5][1], H.COMBOS[6][1], H.COMBOS[7][1], {kick}, {boxer(1, 6), kickB}}

local stumbles = setmetatable({}, {__mode = "k"})   -- [victim] = {from, untilT, dx, dy, clip}
local clips = setmetatable({}, {__mode = "k"})      -- [ped] = {block, anim, untilT}: a clip this file plays
local combos = setmetatable({}, {__mode = "k"})     -- [ped] = {victim, steps, from, done, struck}

local function rnd(lo, hi) return lo + math.random() * (hi - lo) end

local function settings(ped)
    local ai = isElement(ped) and getElementType(ped) == "ped" and getElementData(ped, "dyom:ai")
    return type(ai) == "table" and ai or nil
end

function H.isHard(ped)
    local ai = settings(ped)
    return ai ~= nil and ai.meleeHard == true
end

-- times the usual damage of this actor's blows: its percentage, and more for a hard one
function H.scale(ped, hard)
    local ai = settings(ped)
    if not ai then return 1 end
    return (tonumber(ai.meleeDamage) or 100) / 100 * (ai.meleeHard and hard or 1)
end
function H.playerScale(ped) return H.scale(ped, H.PLAYER_DAMAGE) end

function H.stumbling(ped) return stumbles[ped] ~= nil end

local function play(ped, anim, ms, loop, block, moves)
    block = block or "ped"
    setPedAnimation(ped, block, anim, loop and -1 or ms, loop or false, loop or moves or false, false, false)
    clips[ped] = {block = block, anim = anim:lower(), untilT = getTickCount() + ms}
end

-- stop a clip of ours, never one that replaced it (a scripted animation, a death)
local function clear(ped)
    local clip = clips[ped]
    clips[ped] = nil
    if not clip or not isElement(ped) or isPedDead(ped) then return end
    local block, anim = getPedAnimation(ped)
    if block and block:lower() == clip.block and anim and anim:lower() == clip.anim then setPedAnimation(ped) end
end

-- can this one be shoved now?
local function shovable(victim)
    if not isElement(victim) or isPedDead(victim) or getPedOccupiedVehicle(victim) or stumbles[victim]
        or getElementData(victim, "dyom:incapacitated") or getElementData(victim, "dyom:anim")
        or isElementAttached(victim) or isElementFrozen(victim) or dyomCutsceneActive then return false end
    return isPedOnGround(victim)
end

-- One tick (200 ms) of a hard fighter against its target; stands in for the regular melee of combat_tactics.lua,
-- which has already released its controls.
function H.fight(ped, st, x, y, z, tx, ty, tz, opts, weapon, now)
    local target = opts.target
    local dx, dy = tx - x, ty - y
    local d = math.sqrt(dx * dx + dy * dy)
    local level = math.abs(tz - z) < 1.4
    local inCar = isElement(target) and isPedInVehicle(target)
    -- someone in a car is as far away as its side
    local contact, strike = inCar and 1.7 or H.CONTACT, inCar and 2.4 or H.STRIKE
    local gx, gy = tx, ty
    if opts.stepX and d > strike then gx, gy = opts.stepX, opts.stepY end
    setElementRotation(ped, 0, 0, -math.deg(math.atan2(gx - x, gy - y)) % 360, "default", true)
    if (st.busyUntil or 0) > now then
        st.action = "special"
        return true
    end
    local moving = (not opts.stay or opts.stepX) and C.reachable(z, tz)
    if d > strike or not level then
        st.action = "approach"
        if moving then
            C.control(ped, "forwards", true)
            C.control(ped, "walk", opts.slow and true or false)
            C.control(ped, "sprint", not opts.slow and d > 3.5)
        end
        return false
    end
    -- on it: keep closing in while striking, so that the blows land
    if moving and d > contact then C.control(ped, "forwards", true) end
    if not inCar and isElement(target) then
        st.nextShove = st.nextShove or now + rnd(4000, 8000)
        if now >= st.nextShove and d <= H.SHOVE_REACH and shovable(target) then
            st.nextShove = now + rnd(9000, 15000)
            st.busyUntil = now + 600
            st.action = "shove"
            C.control(ped, "forwards", false)
            triggerServerEvent("dyom:meleeShove", resourceRoot, ped, target)
            return true
        end
        st.nextSpecial = st.nextSpecial or now + rnd(800, 1800)
        if weapon <= 1 and now >= st.nextSpecial and d <= H.SPECIAL_REACH and not stumbles[target]
            and not getElementData(ped, "dyom:anim") then
            local list = H.COMBOS[getPedFightingStyle(ped)] or H.COMBOS[4]
            local pick = math.random(#list)
            local length = #list[pick] * H.STEP_MS
            st.nextSpecial = now + length + rnd(H.SPECIAL_MS[1], H.SPECIAL_MS[2])
            st.busyUntil = now + length
            st.action = "special"
            C.control(ped, "forwards", false)
            triggerServerEvent("dyom:meleeSpecial", resourceRoot, ped, target, pick)
            return true
        end
    end
    -- the button goes down every other tick: GTA joins the blows into its own combo
    st.punch = not st.punch
    st.action = st.punch and "swing" or "ready"
    C.control(ped, "fire", st.punch)
    return true
end

local function facing(ped, other)
    local x, y = getElementPosition(ped)
    local ox, oy = getElementPosition(other)
    local _, _, rz = getElementRotation(ped)
    local toward = -math.deg(math.atan2(ox - x, oy - y))
    return math.abs((toward - rz + 180) % 360 - 180) <= H.FACING
end

-- Blows that land on a hard actor. A player's blow is decided in their own game, an actor's by the game that runs
-- the victim (the same games that count the damage).
addEventHandler("onClientPedDamage", resourceRoot, function(attacker, weapon, bodypart, loss)
    if C.damageRejected(source, attacker, weapon) or isPedDead(source) then return end
    loss = tonumber(loss) or 0
    if not weapon or weapon > 15 or weapon == 9 or loss <= 0 or not isElement(attacker) then return end
    local kind, mine = getElementType(attacker), isElementSyncer(source)
    if kind == "player" and attacker ~= localPlayer or kind == "ped" and not mine
        or kind ~= "player" and kind ~= "ped" then return end
    local victim, now = source, getTickCount()
    if H.isHard(victim) and not stumbles[victim] and not getPedOccupiedVehicle(victim) and facing(victim, attacker) then
        -- someone who has not noticed the attacker yet does not block
        if not mine or C.engaged[victim] then
            if math.random() < (combos[victim] and H.PARRY or H.PARRY_READY) then
                cancelEvent()
                C.reject(victim, attacker)
                local rest = loss * H.BLOCKED_DAMAGE
                if mine then setElementHealth(victim, math.max(1, getElementHealth(victim) - rest))
                else triggerServerEvent("dyom:coopPedHit", resourceRoot, victim, weapon, bodypart or 3, math.max(0.5, rest)) end
                if not combos[victim] then triggerServerEvent("dyom:meleeBlock", resourceRoot, victim) end
                if mine and kind == "player" and dyomProvokePed then dyomProvokePed(victim, attacker) end
                return
            end
        end
    end
    -- an actor's blow on another actor: its percentage, and more when it is hard
    if kind == "ped" then
        local scale = H.scale(attacker, H.ACTOR_DAMAGE)
        if scale == 1 then return end
        local health = getElementHealth(victim)
        if health <= loss and health > loss * scale then
            -- GTA's own blow would kill, the reduced one does not
            cancelEvent()
            C.reject(victim, attacker)
            return setElementHealth(victim, health - loss * scale)
        end
        local extra = loss * (scale - 1) * (getElementData(victim, "dyom:guarded") and (DYOM_GUARDED_DAMAGE or 1) or 1)
        -- GTA has already taken its own share when the timer runs
        setTimer(function()
            if not isElement(victim) or isPedDead(victim) or not isElementSyncer(victim) then return end
            setElementHealth(victim, math.max(1, getElementHealth(victim) - extra))
        end, 50, 1)
    end
end, true, "high+5")

-------------------------------------------------------------------------------
-- Special moves
-------------------------------------------------------------------------------
-- is the player holding the guard up against this one?
local function guarding(ped)
    return getPedControlState(localPlayer, "aim_weapon") and not getPedControlState(localPlayer, "fire")
        and getPedWeapon(localPlayer) <= 15 and facing(localPlayer, ped)
end

local function strike(ped, victim, damage)
    if victim == localPlayer then
        if DyomTools and DyomTools.invulnerable() or dyomMissionDamageBlocked and dyomMissionDamageBlocked() then return end
        damage = damage * H.scale(ped)
        if guarding(ped) then damage = damage * 0.25 end
        local armour = getPedArmor(localPlayer)
        local absorbed = math.min(armour, damage)
        if armour > 0 then setPedArmor(localPlayer, armour - absorbed) end
        -- (the last bit of health is for a regular blow: that one counts as the attacker's)
        setElementHealth(localPlayer, math.max(1, getElementHealth(localPlayer) - damage + absorbed))
    elseif getElementType(victim) == "ped" and isElementSyncer(victim) then
        damage = damage * H.scale(ped) * (getElementData(victim, "dyom:guarded") and (DYOM_GUARDED_DAMAGE or 1) or 1)
        setElementHealth(victim, math.max(1, getElementHealth(victim) - damage))
    end
end

addEvent("dyom:meleeSpecial", true)
addEventHandler("dyom:meleeSpecial", resourceRoot, function(ped, victim, style, pick)
    if not isElement(ped) or not isElement(victim) or isPedDead(ped) or stumbles[ped] then return end
    local list = H.COMBOS[style] or H.COMBOS[4]
    combos[ped] = {victim = victim, steps = list[pick] or list[1], from = getTickCount(), done = 0, struck = 0}
end)

local function endCombo(ped)
    combos[ped] = nil
    clear(ped)
end

local function runCombos(now)
    for ped, combo in pairs(combos) do
        local victim = combo.victim
        if not isElement(ped) then combos[ped] = nil
        elseif isPedDead(ped) or stumbles[ped] or not isElement(victim) or isPedDead(victim) or getPedOccupiedVehicle(victim) then endCombo(ped)
        else
            local age = now - combo.from
            local index = math.floor(age / H.STEP_MS) + 1
            local step = combo.steps[index]
            if not step then endCombo(ped)
            else
                if combo.done < index then
                    combo.done = index
                    if isElementStreamedIn(ped) then play(ped, step[2], H.STEP_MS, false, step[1], true) end
                end
                if combo.struck < index and age - (index - 1) * H.STEP_MS >= H.HIT_MS then
                    combo.struck = index
                    local x, y, z = getElementPosition(ped)
                    local vx, vy, vz = getElementPosition(victim)
                    if getDistanceBetweenPoints2D(x, y, vx, vy) <= H.SPECIAL_REACH + 0.2 and math.abs(vz - z) < 1.3 and facing(ped, victim) then
                        strike(ped, victim, step[3])
                        -- the reaction, unless something else is playing on the victim
                        if not stumbles[victim] and not combos[victim] and not getElementData(victim, "dyom:anim")
                            and not (victim == localPlayer and (guarding(ped) or dyomCutsceneActive))
                            and (isElementStreamedIn(victim) or victim == localPlayer) then
                            play(victim, step[5], 300, false, step[4])
                        end
                    end
                end
            end
        end
    end
end

addEvent("dyom:meleeBlock", true)
addEventHandler("dyom:meleeBlock", resourceRoot, function(ped)
    if not isElement(ped) or not isElementStreamedIn(ped) or isPedDead(ped) or stumbles[ped] then return end
    if getElementData(ped, "dyom:anim") then return end
    if combos[ped] then return end
    play(ped, "FightA_block", 300)
end)

addEvent("dyom:meleeShove", true)
addEventHandler("dyom:meleeShove", resourceRoot, function(ped, victim)
    if not isElement(ped) or not isElement(victim) then return end
    if not isPedDead(ped) and isElementStreamedIn(ped) then play(ped, "Shove_Partial", 500) end
    if isPedDead(victim) or getPedOccupiedVehicle(victim) or not isElementStreamedIn(victim) and victim ~= localPlayer then return end
    if victim == localPlayer and dyomMissionDamageBlocked and dyomMissionDamageBlocked() then return end
    local x, y = getElementPosition(ped)
    local vx, vy = getElementPosition(victim)
    local dx, dy = vx - x, vy - y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.05 then
        local _, _, rz = getElementRotation(ped)
        dx, dy, length = -math.sin(math.rad(rz)), math.cos(math.rad(rz)), 1
    end
    dx, dy = dx / length, dy / length
    local now = getTickCount()
    combos[victim] = nil
    -- facing the one who pushed, going backwards
    if victim == localPlayer or getElementType(victim) == "ped" and isElementSyncer(victim) then
        setElementRotation(victim, 0, 0, (-math.deg(math.atan2(-dx, -dy))) % 360, "default", true)
    end
    stumbles[victim] = {from = now, untilT = now + H.STUMBLE_MS, dx = dx, dy = dy}
    play(victim, "HitA_3", 350)
end)

local function finish(victim)
    stumbles[victim] = nil
    clear(victim)
end

addEventHandler("onClientPreRender", root, function()
    local now = getTickCount()
    runCombos(now)
    for victim, state in pairs(stumbles) do
        if not isElement(victim) then stumbles[victim] = nil
        elseif isPedDead(victim) or getPedOccupiedVehicle(victim) or now >= state.untilT
            or victim == localPlayer and dyomCutsceneActive then finish(victim)
        else
            local age = now - state.from
            if age >= 350 and not state.back then
                state.back = true
                play(victim, "FightSh_BWD", H.STUMBLE_MS, true)
            end
            -- moved by the game it belongs to; fast at first, then slower. Not in the air: a fall is a fall.
            if (victim == localPlayer or getElementType(victim) == "ped" and isElementSyncer(victim)) and isPedOnGround(victim) then
                local left = 1 - age / H.STUMBLE_MS
                local speed = (0.5 + 3 * left * left) / 50
                local _, _, vz = getElementVelocity(victim)
                setElementVelocity(victim, state.dx * speed, state.dy * speed, vz)
            end
        end
    end
    for ped, clip in pairs(clips) do
        if not isElement(ped) then clips[ped] = nil
        elseif not stumbles[ped] and now >= clip.untilT then clear(ped) end
    end
end)

local function reset()
    for ped in pairs(combos) do combos[ped] = nil end
    for victim in pairs(stumbles) do if isElement(victim) then finish(victim) end end
    for ped in pairs(clips) do clear(ped) end
end
for _, name in ipairs({"dyom:ended", "dyom:banner"}) do
    addEvent(name, true)
    addEventHandler(name, resourceRoot, reset)
end
