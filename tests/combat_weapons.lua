-- Lua 5.1, from repo root. Timings include the actual 200 ms actor tick.
math.randomseed(97)
local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
localPlayer.x=1
local function reset(w,mode)
    W.peds={}
    local p,ai=W.ped("enemy1",0,0,w,mode)
    localPlayer.x,localPlayer.y,localPlayer.z=1,0,1
    return p,ai
end
local function untilFire(p)
    local start=W.now
    repeat W.tick() until p.fire or W.now-start>4000
    assert(p.fire,"never attacked with "..p.weapon)
    return W.now-start
end
for _,w in ipairs({0,1,2,3,4,5,6,7,8,10,11,12,13,14,15}) do
    for i=1,20 do
        local p=reset(w,i%2==0 and "ASSAULT" or "Legacy")
        W.tick()
        assert(not p.fire)
        local delay=untilFire(p)
        assert(delay>=400 and delay<=800)
        local period=C.profile(w).swing
        local dt=untilFire(p)
        assert(dt>=period[1] and dt<=period[2],"swing interval "..w.." "..dt)
        W.tick()
        assert(not p.fire)
    end
end

for i=1,20 do
    local p=reset(9)
    W.tick()
    local st=C.engaged[p]
    assert(st.saw=="windup" and not p.fire and not p.forwards)
    assert(W.emit("onClientPlayerDamage",localPlayer,p,9,3,5))
    if i%4==0 then
        localPlayer.x=5
        W.tick()
        assert(not p.fire and st.saw=="rest")
        assert(W.emit("onClientPlayerDamage",localPlayer,p,9,3,5))
    else
        local dt=untilFire(p)
        assert(dt>=600 and dt<=900,"windup "..dt)
        local start,rot=W.now,p.rot
        if i%2==1 then
            assert(not W.emit("onClientPlayerDamage",localPlayer,p,9,3,5))
            W.now=W.now+100
            assert(W.emit("onClientPlayerDamage",localPlayer,p,9,3,5))
            W.now=W.now-100
        end
        localPlayer.x=-1
        W.tick()
        assert(math.abs((p.rot-rot+180)%360-180)<=18 and p.walk and not p.sprint)
        repeat W.tick() until not p.fire
        assert(W.now-start>=500 and W.now-start<=800)
        local min=i%2==1 and 1000 or 1500
        assert(st.saw=="rest" and st.nextSwing-W.now>=min and st.nextSwing-W.now<=min+500)
        assert(W.emit("onClientPlayerDamage",localPlayer,p,9,3,5))
        W.tick(min-1)
        assert(not p.fire and st.saw=="rest")
    end
end
for _,w in ipairs({16,17,18,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,41,42}) do
    for i=1,20 do
        local p=reset(w,i%2==0 and "GUARD" or "Legacy")
        localPlayer.x=w==34 and 55 or 4
        W.tick()
        local st=C.engaged[p]
        assert(st and not p.fire and st.readyAt-W.now>=300 and st.readyAt-W.now<=800)
        st.kneels,st.coverWanted,st.rushUntil,st.rushCooldown=false,false,nil,math.huge
        local delay=untilFire(p)
        assert(delay>=300 and delay<=800,w.." waited "..delay)
        local start=W.now
        repeat W.tick() until not p.fire
        local elapsed=W.now-start
        local profile=C.profile(w)
        if profile.burst then
            assert(elapsed>=profile.burst[1] and elapsed<=profile.burst[2]+199)
            local pause=st.fire.untilT-W.now
            assert(pause>=profile.pause[1] and pause<=profile.pause[2])
        elseif not profile.automatic then assert(elapsed==200) end
    end
end

local p=reset(25,"ASSAULT")
localPlayer.x=23
W.tick()
assert(p.forwards and not p.fire)
localPlayer.x=20
W.tick()
assert(not p.forwards)
untilFire(p)
assert(not p.forwards and p.aim_weapon)
localPlayer.x=8
W.tick()
assert(not p.forwards)
p.ammo=0
localPlayer.x=1
W.tick()
assert(p.weapon==0 and not p.fire and C.slots[localPlayer][1]==p)
localPlayer.z=3.1
W.tick()
assert(not p.forwards and not p.fire)
p=reset(34,"ASSAULT")
localPlayer.x=56
W.tick()
assert(not p.forwards)
untilFire(p)
W.wall=function() return true end
W.tick()
assert(not p.aim_weapon and not p.fire)
W.wall=nil
local a,ai=reset(9)
ai.combatMode="Classic"
W.tick()
assert(a.fire and not C.slots[localPlayer])
W.tick()
assert(not a.fire)
local victim=W.ped("friend",2,0,4)
assert(not W.emit("onClientPedDamage",victim,localPlayer,9,3,5))
W.now=W.now+249
assert(W.emit("onClientPedDamage",victim,localPlayer,9,3,5))
W.now=W.now+1
assert(not W.emit("onClientPedDamage",victim,localPlayer,9,3,5))
print("20 trials per weapon, reaction, cadence, saw recovery, contact limit, shotgun, sniper and Classic passed.")

-- Damage filters must run before either manual health adjustment.
function setElementHealth(e,hp) e.hp=hp end
function getPedArmor() return 0 end
function setPedArmor() end
dofile("client/actor_flags.lua")
dofile("client/legacy_player.lua")
local saw=reset(9)
saw["dyom:damageScale"]=0.5
localPlayer.hp=100
W.tick()
W.emit("onClientPlayerDamage",localPlayer,saw,9,3,20)
assert(localPlayer.hp==100,"blocked windup cannot be reapplied by legacy scaling")
untilFire(saw)
W.emit("onClientPlayerDamage",localPlayer,saw,9,3,20)
W.emit("onClientPlayerDamage",localPlayer,saw,9,3,20)
assert(localPlayer.hp==90,"only the accepted hit reaches damageScale")
victim=W.ped("friend",1,0,4)
victim.hp,victim["dyom:guarded"]=100,true
W.emit("onClientPedDamage",victim,saw,9,3,20)
W.emit("onClientPedDamage",victim,saw,9,3,20)
assert(victim.hp==93,"guarded damage applied only once")
local cop={kind="ped",weapon=3,x=0,y=0,z=1}
local state={}
C.melee(cop,state,0,0,1,1,0,1,{interval=1700})
assert(cop.fire and state.nextSwing==W.now+1700)
print("Damage filters and independent police cadence passed.")
saw=reset(9)
W.tick()
local attack=C.engaged[saw]
localPlayer.x=-1
W.tick(attack.nextSwing-W.now)
assert(not saw.fire and attack.saw=="rest","sidestep during windup")
W.emit("onClientPlayerDamage",localPlayer,saw,9,3,20)
assert(localPlayer.hp==90)
print("A dodge before chainsaw activation leaves no damage.")

-- A guest must not relay a rejected hit even when wasEventCancelled() is false.
dofile("client/coop_combat.lua")
victim=W.ped("enemy1",0,0,31)
victim.remote=true
local packets=0
function triggerServerEvent(name) if name=="dyom:coopPedHit" then packets=packets+1 end end
W.emit("onClientPedDamage",victim,localPlayer,9,3,10)
W.emit("onClientPedDamage",victim,localPlayer,9,3,10)
assert(packets==1)
W.now=W.now+250
W.emit("onClientPedDamage",victim,localPlayer,9,3,10)
assert(packets==2)
print("Partner saw filter shares its verdict with the damage relay.")

-- Immunity and guarded health are both manual damage handlers. A previous
-- cancelled event must neither suppress the next hit nor revive an immune one.
victim.remote=false
victim["dyom:headshot"],victim["dyom:guarded"],victim.hp="immune",true,100
assert(W.emit("onClientPedDamage",victim,saw,31,9,20))
assert(victim.hp==100,"immune headshot leaked into guarded damage")
function wasEventCancelled() return true end
W.emit("onClientPedDamage",victim,saw,31,3,20)
assert(victim.hp==93,"a prior cancellation changed this hit")
print("Headshot immunity and guarded actor scaling remain independent.")

-- Kill Sweet and the two shooters across Grove Street. A weapon's preferred
-- distance must never prevent an opening shot from a clear position.
local ranges={[22]=30,[23]=30,[24]=30,[25]=22,[26]=16,[27]=25,
    [28]=35,[29]=35,[30]=45,[31]=45,[32]=35}
for w,range in pairs(ranges) do
    for _,mode in ipairs({"Legacy","ASSAULT"}) do
        for _,style in ipairs({"balanced","defensive","aggressive","supportive"}) do
            local gun,opts=reset(w,mode)
            opts.imported,opts.combatStyle=mode=="Legacy",style
            localPlayer.x=range+0.1
            W.tick()
            assert(gun.forwards and not gun.fire)
            localPlayer.x=range
            for i=1,5 do
                W.tick()
                assert(not gun.forwards,"charged inside range with "..w)
                if gun.fire then break end
            end
            assert(gun.aim_weapon and gun.fire,"no return fire with "..w)
        end
    end
end
local function afterShot(style,role,distance)
    local gun,opts=reset(27,role)
    localPlayer.x=distance
    opts.combatStyle=style
    W.tick()
    local state=C.engaged[gun]
    state.kneels=false
    untilFire(gun)
    W.tick()
    return gun,state
end
assert(afterShot("aggressive","ASSAULT",10).forwards)
assert(not afterShot("defensive","ASSAULT",10).forwards)
assert(not afterShot("balanced","GUARD",20).forwards)
local gun,state=afterShot("balanced","Legacy",20)
assert(gun.forwards and state.action=="advance" and not gun.fire)
W.emit("onClientPlayerWeaponFire",localPlayer,31,20,10,0,0,1,gun,20,0,1)
W.tick()
assert(not gun.forwards and state.action~="advance")
untilFire(gun)
assert(not gun.forwards)
localPlayer.x=2
for i=1,16 do W.tick(); assert(not gun.forwards) end

-- Check voluntary lateral movement and return to shooting between bursts.
local smg=reset(28,"Legacy")
localPlayer.x=14
W.tick()
state=C.engaged[smg]
state.kneels=false
local shifted,resumed=false,false
for i=1,50 do
    W.tick()
    if state.action=="sidestep" then
        assert(not smg.fire and state.fire.mode=="pause")
        shifted=true
    elseif smg.fire and shifted then resumed=true end
end
assert(shifted and resumed)
print("Enhanced firing ranges, spacing, incoming fire and lateral movement passed.")
local handgun=reset(22,"Legacy")
localPlayer.x=20
W.tick()
C.engaged[handgun].kneels=false
untilFire(handgun)
W.tick()
assert(handgun.aim_weapon and handgun.walk and handgun.forwards and not handgun.fire)
W.tick()
assert(handgun.fire and not handgun.forwards)
