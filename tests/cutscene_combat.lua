-- Exercise real actor controls. GTA can turn fire into a weapon bash when
-- another ped stands less than a metre in front of the shooter.
math.randomseed(98)
local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
local function scene(mode,weapon)
    W.emit("dyom:ended",resourceRoot)
    W.peds,W.blocker,W.wall={},nil,nil
    dyomCutsceneActive=true
    localPlayer.x=500
    local a,ai=W.ped("enemy1",0,0,weapon)
    local b,bi=W.ped("enemy2",0.85,0,31,"GUARD")
    ai.combatMode,bi.combatMode=mode,mode
    ai.imported=true
    return a,b
end

for _,mode in ipairs({"Classic","Enhanced"}) do
    -- Use guns that can fire in even the shortest random Classic burst.
    local weapons=mode=="Classic" and {22,27,29,30,38} or {22,25,29,30,34,38}
    for _,weapon in ipairs(weapons) do
        local a,b=scene(mode,weapon)
        b.z=1.55 -- 3D range already exceeds a metre
        W.tick()
        for _,p in ipairs({a,b}) do
            assert(p.aim_weapon and p.backwards and p.walk and not p.fire and not p.forwards)
        end
        assert(a.rot==270 and b.rot==90 and a.weapon==weapon and b.weapon==31)
        -- Each takes one small step. Both must resume their own firing cadence.
        a.x,b.x=-0.26,1.11
        local firedA,firedB=false,false
        for i=1,12 do
            W.tick()
            assert(not a.backwards and not b.backwards)
            firedA=firedA or (a.fire and a.aim_weapon)
            firedB=firedB or (b.fire and b.aim_weapon)
            if firedA and firedB then break end
        end
        assert(firedA and firedB and not next(C.slots))
        assert(C.engaged[a].target==b and C.engaged[b].target==a)
    end
end

local a,b=scene("Enhanced",24)
local ground=getGroundPosition
function getGroundPosition(x,y,z) return x < -0.1 and -10 or ground(x,y,z) end
W.tick()
assert(a.left and not a.backwards and not a.fire,"sidestep at a drop")
getGroundPosition=ground
W.wall=function() return true end
W.tick()
assert(not a.left and not a.aim_weapon and not a.fire,"lost sight")

a,b=scene("Enhanced",24)
W.tick()
W.tick(1400)
assert(not a.backwards and not b.backwards,"a pinned actor cannot retreat indefinitely")
a.glued=true
b=W.ped("enemy2",0.2,0,31)
W.tick(2000)
assert(C.engaged[a].target==b and not a.backwards,"attached actor stays in place")

a,b=scene("Enhanced",24)
W.tick()
dyomCutsceneActive=false
W.tick()
assert(not a.backwards and not b.backwards,"cutscene over")
dyomCutsceneActive=true
b.hp,localPlayer.x=0,0.8
W.tick()
assert(C.engaged[a].target==localPlayer and not a.backwards)
for _,weapon in ipairs({0,5,24}) do
    a,b=scene("Enhanced",weapon)
    if weapon==24 then a.ammo=0 end
    W.tick()
    assert(C.slots[b][1]==a and not a.backwards,"melee and empty guns still use their queue")
end
print("Cutscene firearm spacing, resumed fire, ledges, lost sight and normal combat passed.")
