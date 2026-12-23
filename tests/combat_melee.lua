-- Replay the reported symptoms against the 200 ms actor loop. This is a
-- flat-ground control model, not GTA animation, collision or damage physics.
math.randomseed(970)
local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
local function reset(x)
    W.emit("dyom:ended",resourceRoot)
    W.peds={}
    localPlayer.x,localPlayer.y=x,0
end
local function spawn(w,style,role,y)
    local p,ai=W.ped("enemy1",0,y or 0,w,role or "Legacy")
    ai.combatMode,ai.combatStyle="Enhanced",style or "balanced"
    ai.imported,ai.attackRadius=true,45
    return p,ai
end
local function move(p)
    local forward=p.forwards and 1 or p.backwards and -1 or 0
    local left=p.left and 1 or p.right and -1 or 0
    if forward~=0 or left~=0 then
        local step=p.walk and 0.26 or p.sprint and 1.08 or 0.78
        local heading=math.rad(p.rot)+math.atan2(left,forward)
        p.x=p.x-step*math.sin(heading)
        p.y=p.y+step*math.cos(heading)
    end
end

-- Stationary player on the far side of the old eight-metre boundary.
for _,w in ipairs({5,6,9}) do
    for _,style in ipairs({"aggressive","balanced","defensive"}) do
        for _,imported in ipairs({false,true}) do
            reset(9.25)
            local p,ai=spawn(w,style)
            ai.imported=imported
            W.tick()
            p.x=7.9
            local fired,followed=false,false
            for i=1,55 do
                if i==22 then localPlayer.x=16 end
                W.tick()
                local st=C.engaged[p]
                assert(st.target==localPlayer and not p.jump)
                assert(st.action~="return" and st.action~="hold","lost pursuit at the old post")
                if p.fire and i<22 then fired=true end
                if p.fire and p.x>13.7 then followed=true end
                move(p)
            end
            assert(fired and followed,"must attack and reacquire with weapon "..w.." "..style)
        end
    end
end

-- A guard closes inward, and attacks outward without stepping off the post.
for _,w in ipairs({0,5,6,9}) do
    reset(6.1)
    local p=spawn(w,"aggressive","GUARD")
    p.x=4.9
    local strikes=0
    for i=1,22 do
        W.tick()
        if p.fire then strikes=strikes+1 end
        assert(not p.forwards and not p.jump and p.rot==270)
        move(p)
    end
    assert(strikes>0)
    localPlayer.x=0
    for i=1,15 do W.tick(); move(p) end
    assert(p.x<3,"guard trapped at the edge")
    p.x=5.4
    W.tick()
    assert(C.engaged[p].action=="return" and p.forwards and not p.fire)
end

-- The empty-gun restriction survives the switch to fists and lost sight.
reset(1)
local p=spawn(24)
W.tick()
p.ammo=0
W.tick()
assert(p.weapon==0)
W.wall=function() return true end
W.tick()
W.wall=nil
p.x,localPlayer.x=8.2,12
W.tick()
assert(C.engaged[p].action=="return")
p.weapon=6
W.tick()
assert(p.forwards and C.engaged[p].action=="approach")

-- Reordering by a few centimetres must not cancel an opening swing.
for _,w in ipairs({6,9}) do
    reset(0)
    local a,ai=spawn(w)
    local b,bi=spawn(w)
    ai.meleeLimit,bi.meleeLimit=1,1
    a.x,b.x=1,1.1
    W.tick()
    local deadline=C.engaged[a].nextSwing
    b.x=0.9
    repeat
        W.tick()
        assert(C.slots[localPlayer][1]==a and not b.fire)
    until W.now>=deadline
    assert(a.fire)
end

-- Waiting in a packed crowd does not justify jumping on clear ground.
reset(0)
for i=1,9 do spawn(0,"balanced","Legacy",i*0.1) end
for i=1,60 do
    W.tick()
    for _,npc in ipairs(W.peds) do assert(not npc.jump) end
end

-- Pursuit speeds, personal space, swing period and saw timing vary by style.
local function duel(style,w,x)
    reset(x)
    local npc=spawn(w,style)
    W.tick()
    return npc,C.engaged[npc]
end
local function period(style)
    local npc,st=duel(style,6,1)
    for i=1,6 do
        W.tick()
        if npc.fire then return st.nextSwing-W.now end
    end
    error("no swing")
end
assert(duel("aggressive",6,5).sprint and not duel("balanced",6,5).sprint)
assert(duel("balanced",6,9).sprint and not duel("defensive",6,9).sprint)
assert(duel("aggressive",6,1).forwards and not duel("defensive",6,1).forwards)
assert(period("aggressive")<period("defensive"))
for _,style in ipairs({"defensive","aggressive"}) do
    local npc,st=duel(style,9,1)
    assert(st.nextSwing-W.now==(style=="aggressive" and 600 or 800))
    W.tick(st.nextSwing-W.now)
    assert(npc.fire)
    W.tick(st.activeUntil-W.now)
    assert(not npc.fire and st.saw=="rest")
    assert(st.nextSwing-W.now==(style=="aggressive" and 1600 or 2000))
end

-- The player backs away on an open roof. Active slots must survive the
-- retreat and every nearby waiter must eventually get a turn.
for _,count in ipairs({1,3,5,6,9,11,12,15}) do
    reset(9)
    for i=1,count do spawn(0,"balanced","Legacy",(i-(count+1)/2)*1.1) end
    local seen,after={},0
    local expected=math.min(count,count>=12 and 5 or count>=6 and 4 or 2)
    for tick=0,150 do
        localPlayer.x=9+math.min(4,math.max(0,tick-18)*0.65)
        W.tick()
        local slots=C.slots[localPlayer]
        assert(slots and #slots==expected,"lost attack slots with "..count.." at tick "..tick)
        local sectors={}
        for _,npc in ipairs(W.peds) do
            local st=C.engaged[npc]
            assert(st.target==localPlayer and not npc.jump)
            if st.action=="waiting" then
                assert(st.sector and not sectors[st.sector] and not npc.fire)
                sectors[st.sector]=true
            end
            if npc.fire then
                assert(st.slot)
                seen[npc]=true
                if tick>30 then after=after+1 end
            end
            move(npc)
        end
    end
    for _,npc in ipairs(W.peds) do assert(seen[npc],"starved attacker in group of "..count) end
    assert(after>0)
    print(("Legacy melee: %d NPC, %d slots, all rotated, %d attack commands after pursuit"):format(count,expected,after))
end

-- Brief range jitter must neither grant a hit at a distance nor restart the
-- full opening delay. A real dodge still cancels the saw immediately.
reset(2.2)
p=spawn(6,"aggressive")
W.tick()
local due=C.engaged[p].nextSwing
localPlayer.x=2.45
W.tick()
assert(not p.fire)
localPlayer.x=2.2
W.tick()
assert(W.now==due and p.fire)

-- A push across the return line leaves room to finish one real swing
-- inside the guard's hard limit. Displacement outside it forces a return.
for _,w in ipairs({6,9}) do
    reset(6.2)
    p=spawn(w,"aggressive","GUARD")
    p.x=4.8
    W.tick()
    p.x=5.1
    local hit=false
    for _=1,10 do
        W.tick()
        if p.fire then hit=true; assert(not p.forwards) end
    end
    assert(hit and C.engaged[p].action=="return")
    p.x=6.01
    W.tick()
    assert(not p.fire and p.forwards and C.engaged[p].action=="return")
end

-- Recovery expires even while the post prevents pursuit.
reset(6.1)
p=spawn(9,"aggressive","GUARD")
p.x=4.9
W.tick()
localPlayer.x=10
W.tick()
assert(C.engaged[p].saw=="rest")
W.tick(2200)
assert(not C.engaged[p].saw and C.engaged[p].action=="hold")
print("Swing continuity, guard boundaries and saw recovery passed.")

-- Combinations missed by the single-attacker and straight-line replays.
local failures={}
local function check(name,run)
    reset(0)
    local ok,err=pcall(run)
    if not ok then failures[#failures+1]=name.." "..err end
end

check("crossing the post",function()
    local guard=spawn(6,"defensive","GUARD")
    guard.x,localPlayer.x=4.85,-4.5
    for _=1,25 do
        W.tick()
        if guard.fire then return end
        move(guard)
    end
    error("visible target inside the post was ignored")
end)

check("moving along the post",function()
    for _,weapon in ipairs({0,5,6,9}) do
        reset(4.8)
        local guard=spawn(weapon,"balanced","GUARD")
        guard.x,localPlayer.y=4.8,3
        local hit=false
        for _=1,24 do
            W.tick()
            assert(not guard.jump)
            if guard.fire then
                assert(getDistanceBetweenPoints2D(guard.x,guard.y,4.8,3)<=C.MELEE_REACH)
                hit=true
            end
            move(guard)
            assert(guard.x^2+guard.y^2<25,"stepped through the return line")
        end
        assert(hit,"guard did not follow along the boundary")
    end
end)

check("contested swing after a long approach",function()
    local a,ai=spawn(6,"aggressive")
    local b,bi=spawn(6)
    ai.meleeLimit,bi.meleeLimit=1,1
    a.x,b.x=3,4
    for _=1,10 do W.tick() end
    a.x=2.2
    W.tick()
    local due=C.engaged[a].nextSwing
    a.x=2.45
    W.tick()
    assert(not a.fire and not b.fire)
    a.x=2.2
    W.tick()
    assert(W.now==due and a.fire,"queue cancelled a one-tick range correction")
end)

check("mixed styles",function()
    local saw=spawn(9,"aggressive")
    local club=spawn(6,"defensive")
    saw.x,club.x=1,1.1
    W.tick()
    assert(C.engaged[saw].nextSwing==W.now+600,"slower ally delayed the saw")
    assert(C.engaged[club].nextSwing>=W.now+800)
    W.tick(600)
    assert(saw.fire and not club.fire)
end)

check("short detection radius",function()
    localPlayer.x=500
    local victim=W.ped("enemy2",0,0,24)
    victim.z=2.5
    local group={}
    for i=1,3 do
        local npc,ai=spawn(6)
        npc.x,ai.attackRadius,ai.meleeLimit=i/2,3,1
        group[i]=npc
    end
    local attacked={}
    for _=1,80 do
        W.tick()
        for _,npc in ipairs(group) do
            assert(C.engaged[npc] and C.engaged[npc].target==victim,"waiting ring lost the target")
            if npc.fire then attacked[npc]=true end
            move(npc)
        end
    end
    for _,npc in ipairs(group) do assert(attacked[npc]) end
end)

check("knockdown and recovery",function()
    local saw,ai=spawn(9,"aggressive")
    local replacement,bi=spawn(6)
    ai.meleeLimit,bi.meleeLimit=1,1
    saw.x,replacement.x=1,1.5
    W.tick()
    W.tick(600)
    assert(saw.fire)
    saw.simpleTask="TASK_SIMPLE_FALL"
    W.tick()
    assert(not saw.fire and not saw.forwards and not C.engaged[saw].slot)
    assert(C.slots[localPlayer][1]==replacement)
    assert(W.emit("onClientPlayerDamage",localPlayer,saw,9,3,5))
    saw.simpleTask="TASK_SIMPLE_GET_UP"
    W.tick(2000)
    assert(not saw.fire and not C.engaged[saw].slot)
    replacement.hp,saw.simpleTask=0,nil
    W.tick()
    assert(C.engaged[saw].saw=="windup" and not saw.fire)
    W.tick(600)
    assert(saw.fire)
end)

assert(#failures==0,table.concat(failures,"\n"))
print("Guard pursuit, contested attacks, mixed styles, short detection and knockdown passed.")

-- A missed input is not a hit. Two confirmed swings promote the waiter.
local function queuePair()
    reset(0)
    local a,ai=spawn(0)
    local b,bi=spawn(0)
    a.x,b.x=1,1.2
    ai.meleeLimit,bi.meleeLimit=1,1
    repeat W.tick() until a.fire
    return a,b,C.engaged[a]
end
local a,b,st=queuePair()
local function hit(npc)
    return W.emit("onClientPlayerDamage",localPlayer,npc,0,3,4)
end
hit(a); hit(a)
assert(st.strikes==1)
repeat W.tick() until a.fire
W.tick()
assert(st.slot and st.strikes==1)
hit(a)
W.tick()
assert(not st.slot and C.engaged[b].slot)
a,b,st=queuePair()
W.tick(2800)
assert(st.slot and not st.strikes)
W.tick()
assert(not st.slot and C.engaged[b].slot)
reset(0)
local zombies={}
for i=1,12 do
    zombies[i]=spawn(0)
    zombies[i].x=i*0.1
end
W.tick()
assert(#C.slots[localPlayer]==5)
local npc=zombies[6]
local wait=C.engaged[npc]
assert(npc.backwards and not npc.fire and npc.rot==90)
local original=wait.waitRadius
local deadline=wait.shiftWait
assert(original>=2.5 and original<=4 and deadline-W.now>=1500 and deadline-W.now<=3500)
W.tick(deadline-W.now)
assert(wait.waitRadius~=original and wait.sector)
zombies[1].weapon=6
W.tick()
assert(#C.slots[localPlayer]==3,"mixed crowd must keep the armed limit")
localPlayer.hp=0
W.tick()
assert(not npc.left and not npc.right and not npc.backwards)
print("Confirmed contacts, timeout, unarmed spacing and mixed groups passed.")
