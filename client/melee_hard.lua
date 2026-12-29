-- Hard melee difficulty (actor setting "Melee difficulty"), for enemies and friends alike:
--   * quicker blows that hurt more (players and actors), and the chosen fighting style's special attack
--   * blocking: between its own blows, and when somebody swings at it, the actor raises its guard; it also parries
--     part of the blows that come from in front. A blocked blow does very little.
--   * a shove: a short push that sends the victim stumbling backwards for two seconds
-- The game that runs the actor decides (combat_tactics.lua calls act / swung); the server checks and passes shoves
-- and blocks on (server/server_melee.lua), so every co-op player sees them.
DyomMeleeHard = {}
local H = DyomMeleeHard
local C = DyomCombat

H.PLAYER_DAMAGE = 1.8          -- times the usual damage of a mission actor's blow on a player
H.ACTOR_DAMAGE = 0.6           -- extra share of a blow on another actor
H.BLOCK_GUARDING = 0.85        -- chance to block with the guard up / with the guard down
H.BLOCK_OPEN = 0.4
H.BLOCKED_DAMAGE = 0.15        -- what still gets through
H.FACING = 75                  -- degrees to either side: blows from behind are not blocked
H.STUMBLE_MS = 2000
H.SHOVE_REACH = 1.9
local stumbles = setmetatable({}, {__mode = "k"})   -- [victim] = {from, untilT, dx, dy, clip}
local clips = setmetatable({}, {__mode = "k"})      -- [ped] = {block, anim, untilT}: a clip this file plays

local function rnd(lo, hi) return lo + math.random() * (hi - lo) end

function H.isHard(ped)
    local ai = isElement(ped) and getElementData(ped, "dyom:ai")
    return type(ai) == "table" and ai.meleeHard == true
end

function H.stumbling(ped) return stumbles[ped] ~= nil end

local function play(ped, anim, ms, loop)
    setPedAnimation(ped, "ped", anim, loop and -1 or ms, loop or false, loop or false, false, false)
    clips[ped] = {anim = anim:lower(), untilT = getTickCount() + ms}
end

-- stop a clip of ours, never one that replaced it (a scripted animation, a death)
local function clear(ped)
    local clip = clips[ped]
    clips[ped] = nil
    if not clip or not isElement(ped) or isPedDead(ped) then return end
    local block, anim = getPedAnimation(ped)
    if block and block:lower() == "ped" and anim and anim:lower() == clip.anim then setPedAnimation(ped) end
end

-- can this one be shoved now?
local function shovable(victim)
    if not isElement(victim) or isPedDead(victim) or getPedOccupiedVehicle(victim) or stumbles[victim]
        or getElementData(victim, "dyom:incapacitated") or getElementData(victim, "dyom:anim")
        or isElementAttached(victim) or isElementFrozen(victim) or dyomCutsceneActive then return false end
    return isPedOnGround(victim)
end

-- One tick of a hard fighter within reach. Returns true when it did something else than getting ready for a blow.
function H.act(ped, st, d, now, target)
    if not isElement(target) then return false end
    if st.guardUntil then
        if now < st.guardUntil then
            C.control(ped, "forwards", false)
            C.control(ped, "aim_weapon", true)
            st.action = "guard"
            return true
        end
        st.guardUntil = nil
    end
    st.nextShove = st.nextShove or now + rnd(2500, 6000)
    if now >= st.nextShove and d <= H.SHOVE_REACH and shovable(target) then
        st.nextShove = now + rnd(9000, 15000)
        st.nextSwing = math.max(st.nextSwing or 0, now + 1000)
        st.action = "shove"
        C.control(ped, "forwards", false)
        triggerServerEvent("dyom:meleeShove", resourceRoot, ped, target)
        return true
    end
    -- somebody swings at it: guard up, but not over and over (it would never hit back)
    if now >= (st.nextGuard or 0) and getPedControlState(target, "fire") and math.random() < 0.5 then
        st.guardUntil, st.nextGuard = now + 400, now + 1200
        C.control(ped, "forwards", false)
        C.control(ped, "aim_weapon", true)
        st.action = "guard"
        return true
    end
    return false
end

-- A blow was just started: returns when the next one may come. Some are the fighting style's special attack
-- (aim and enter together), and often the guard goes up between two blows.
function H.swung(ped, st, weapon, now)
    local wait = math.max(600, (st.nextSwing or now) - now - 200)
    if weapon == 0 and math.random() < 0.3 then
        C.control(ped, "aim_weapon", true)
        C.control(ped, "enter_exit", true)
    elseif math.random() < 0.45 then
        st.guardUntil = now + math.min(wait, 600)
        st.nextGuard = now + 1200
    end
    return now + wait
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
        local st = C.engaged[victim]
        if not mine or st then
            local guarding = st and st.guardUntil and now < st.guardUntil or getPedControlState(victim, "aim_weapon")
            if math.random() < (guarding and H.BLOCK_GUARDING or H.BLOCK_OPEN) then
                cancelEvent()
                C.reject(victim, attacker)
                local rest = loss * H.BLOCKED_DAMAGE
                if mine then setElementHealth(victim, math.max(1, getElementHealth(victim) - rest))
                else triggerServerEvent("dyom:coopPedHit", resourceRoot, victim, weapon, bodypart or 3, math.max(0.5, rest)) end
                triggerServerEvent("dyom:meleeBlock", resourceRoot, victim)
                if mine and kind == "player" and dyomProvokePed then dyomProvokePed(victim, attacker) end
                return
            end
        end
    end
    -- a hard fighter hits other actors harder; GTA has already taken its own share when the timer runs
    if kind == "ped" and H.isHard(attacker) then
        local extra = loss * H.ACTOR_DAMAGE * (getElementData(victim, "dyom:guarded") and (DYOM_GUARDED_DAMAGE or 1) or 1)
        setTimer(function()
            if not isElement(victim) or isPedDead(victim) or not isElementSyncer(victim) then return end
            setElementHealth(victim, math.max(1, getElementHealth(victim) - extra))
        end, 50, 1)
    end
end, true, "high+5")

addEvent("dyom:meleeBlock", true)
addEventHandler("dyom:meleeBlock", resourceRoot, function(ped)
    if not isElement(ped) or not isElementStreamedIn(ped) or isPedDead(ped) or stumbles[ped] then return end
    if getElementData(ped, "dyom:anim") then return end
    play(ped, "FightA_block", 450)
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
    for victim in pairs(stumbles) do if isElement(victim) then finish(victim) end end
    for ped in pairs(clips) do clear(ped) end
end
for _, name in ipairs({"dyom:ended", "dyom:banner"}) do
    addEvent(name, true)
    addEventHandler(name, resourceRoot, reset)
end
