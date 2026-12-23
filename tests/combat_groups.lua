-- Complete actor ticks, including both selection and control application.
math.randomseed(97)
local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
local function reset(x)
    W.emit("dyom:ended",resourceRoot)
    W.peds,W.wall,W.blocker={},nil,nil
    localPlayer.x,localPlayer.y,localPlayer.hp=x or 500,0,100
end
local function target(p) return C.engaged[p] and C.engaged[p].target end
local function ticks(n) for _=1,n do W.tick() end end

-- Two teams fight without a player. Every group gets an independent victim queue.
for _,mode in ipairs({"Enhanced","Classic"}) do
    reset()
    for i=1,10 do
        for _,group in ipairs({"enemy1","enemy2"}) do
            local _,ai=W.ped(group,i,group=="enemy1" and 0 or 1,4,"ASSAULT")
            ai.combatMode=mode
        end
    end
    local bystander=W.ped("neutral",0,0,9)
    ticks(8)
    for i=1,20 do
        local p=W.peds[i]
        assert(target(p) and target(p)["dyom:group"]~=p["dyom:group"] and target(p)~=bystander)
    end
    assert(not target(bystander) and not bystander.fire)
    if mode=="Classic" then assert(not next(C.slots)) end
end
reset()
local a=W.ped("enemy1",0,0,31)
local b=W.ped("enemy2",10,0,31)
local c=W.ped("enemy3",11,0,31)
local neutral=W.ped("neutral",1,0,0)
W.tick()
assert(target(a)==b and target(b)==c and target(c)==b and not target(neutral))
c.x=5
W.tick(1800)
assert(target(a)==b,"minimum 2 seconds")
c.x=7.1
W.tick()
assert(target(a)==b,"needs 30% advantage")
c.x=7
W.tick()
assert(target(a)==c and not a.fire,"switch resets gun command")
c.hp=0
W.tick()
assert(target(a)==b and not a.fire,"dead target released")
a["dyom:ai"].fightRivals=false
W.tick()
assert(not target(a))
reset(9)
a=W.ped("enemy1",0,0,24)
a["dyom:target"]=localPlayer
b=W.ped("friend",12,0,31)
W.tick()
assert(target(a)==localPlayer)
W.emit("onClientPedDamage",a,b,31,3,10)
W.tick()
assert(target(a)==b,"NPC that shot us counts as twice as close")
reset()
a=W.ped("friend",0,0,31)
b=W.ped("friend",0,0,31)
local first=W.ped("enemy1",5,0,24)
local second=W.ped("enemy1",6,0,24)
W.tick()
assert(target(a)==first and target(b)==second,"spread visible targets")
reset(0)
local guest={kind="player",x=12,y=0,z=1}
W.emit("dyom:started",resourceRoot,localPlayer,{guest})
for i=1,5 do
    local p=W.ped("enemy1",i<=3 and i/2 or 12+i/3,0,9,"ASSAULT")
    p["dyom:target"]=i<=3 and localPlayer or guest
end
W.tick()
assert(#C.slots[localPlayer]==1 and #C.slots[guest]==1)
assert(C.slots[localPlayer][1]==W.peds[1] and C.engaged[W.peds[2]].action=="waiting")
W.peds[1].hp=0
W.tick()
assert(C.slots[localPlayer][1]==W.peds[2])
W.peds[2].x=8
W.tick()
assert(C.slots[localPlayer][1]==W.peds[3])
W.peds[3]["dyom:target"]=guest
W.tick()
assert(C.slots[localPlayer][1]==W.peds[2] and #C.slots[guest]==1)
reset(0)
for i=1,5 do W.ped("enemy1",i/3,0,5) end
W.tick()
assert(#C.slots[localPlayer]==2)
assert(C.engaged[W.peds[2]].nextSwing>C.engaged[W.peds[1]].nextSwing)
W.ped("enemy1",2,0,5)
W.tick()
assert(#C.slots[localPlayer]==3)
for _,p in ipairs(W.peds) do p["dyom:ai"].meleeLimit=1 end
W.tick()
assert(#C.slots[localPlayer]==1)
localPlayer.hp=0
W.tick()
assert(not next(C.slots))
for _,p in ipairs(W.peds) do assert(not p.fire and not p.aim_weapon) end

-- Lost line of sight cannot reveal the server-selected player's current location.
reset(12)
local p,ai=W.ped("enemy1",0,0,31,"PATROL")
ai.path={{0,0,1},{0,10,1}}
W.tick()
local st=C.engaged[p]
p["dyom:target"]=localPlayer
W.wall=function() return true end
localPlayer.x=-15
W.tick()
assert(not p.fire and not p.aim_weapon and st.lastPosition[1]==12 and st.action=="search")
W.tick(3000)
assert(st.action=="patrol" and st.waypoint==2 and p.forwards)
W.emit("onClientPlayerWeaponFire",localPlayer,31)
localPlayer.x=-20
W.tick()
assert(st.lastPosition[1]==-15 and st.action=="search")
reset(10)
p,ai=W.ped("enemy1",0,0,31,"ASSAULT")
ai.combatStyle="aggressive"
W.tick()
st=C.engaged[p]
W.wall=function() return true end
W.tick(5000)
assert(st.action=="search")
W.tick(1000)
assert(not st.action and not p.forwards)
reset(8)
p,ai=W.ped("enemy1",0,0,24,"GUARD")
p.x=5.1
W.tick()
assert(C.engaged[p].action=="return" and p.forwards and not p.fire)
p.x=1
localPlayer.hp=0
W.tick()
assert(not p.fire and not p.aim_weapon)
reset(20)
p=W.ped("enemy1",0,0,24)
p.ammo=0
W.tick()
assert(not p.forwards and not C.slots[localPlayer],"empty Legacy weapon stays near its post")
p.x=8.5
W.tick()
assert(p.forwards and C.engaged[p].action=="return")
reset(0)
p,ai=W.ped("friend",20,0,24,"ALLY_HOLD")
ai.combatStyle="supportive"
b=W.ped("enemy1",32,0,24)
W.tick()
assert(C.engaged[p].action=="regroup" and p.forwards)
b.hp=0
W.tick()
assert(not p.fire)
reset(0)
p,ai=W.ped("enemy1",5,0,24,"ASSAULT")
ai.combatStyle="defensive"
p.hp=25
b=W.ped("enemy1",3,0,24)
b.hp=0
W.emit("onClientPedWasted",b)
W.tick()
st=C.engaged[p]
assert(st.retreat)
localPlayer.hp=0
W.tick(5900)
assert(st.action=="retreat")
W.tick(200)
assert(not st.retreat and not st.action)

-- A friendly obstruction must break the shot and eventually trigger a tested side step.
reset(6)
p=W.ped("enemy1",0,0,31,"ASSAULT")
W.blocker={kind="ped"}
local probe,coverValid,findCover=C.probe,C.coverValid,C.findCover
C.probe=function() return false end
W.tick()
st=C.engaged[p]
st.rushUntil,st.rushCooldown=nil,math.huge
for i=1,8 do W.tick(); assert(not p.fire) end
assert(st.action=="sidestep" and p.forwards)
W.blocker=nil
st.step=nil
st.cover,st.coverWanted,st.nextCover={0,0,0},true,0
C.claims[p]=st.cover
local calls=0
C.coverValid=function() return false end
C.findCover=function() calls=calls+1; return {3,0,0} end
W.tick()
assert(calls==1 and st.cover[1]==3 and C.claims[p][1]==3 and not C.takeBudget())
localPlayer.hp=0
W.tick()
assert(not C.claims[p])
C.probe,C.coverValid,C.findCover=probe,coverValid,findCover
print("Combat factions, target memory, slots, assignments, task recovery, morale and cover passed.")

-- A mover shortens a teammate's existing pause only once. An empty clip
-- next door defers the next burst, with a bound even if GTA never reloads.
reset(6)
local shooter=W.ped("enemy1",0,0,31,"GUARD")
local partner=W.ped("enemy1",2,0,31,"GUARD")
W.tick()
local gun=C.engaged[shooter]
gun.fire={mode="pause",startT=W.now,untilT=W.now+2000,afterBurst=true}
C.engaged[partner].actionLast="toCover"
W.tick()
assert(gun.fire.shortened and gun.fire.untilT-W.now<1100)
partner.clip=0
gun.fire.untilT=W.now
W.tick()
assert(gun.fire.waited and gun.fire.mode=="pause")
ticks(2)
assert(gun.fire.mode=="burst")

-- Do not keep a stale attack or a cover reservation during a scripted action.
C.claims[shooter]={1,1}
shooter["dyom:actionStep"]={kind="animation"}
W.tick()
assert(not shooter.fire and not shooter.aim_weapon and not C.claims[shooter] and not target(shooter))
print("Covering fire, reload delay and interruption by an action passed.")
