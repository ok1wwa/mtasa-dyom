-- Cross-check the actor loop where two features share the same state.
math.randomseed(971)
local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
local errors={}
local function check(name,fn)
    W.emit("dyom:ended",resourceRoot)
    W.peds,W.blocker,W.wall={},nil,nil
    localPlayer.x,localPlayer.y,localPlayer.hp=0,0,100
    local ok,err=pcall(fn)
    if not ok then errors[#errors+1]=name.." "..err end
end

check("mixed melee group",function()
    local club=W.ped("enemy1",0.5,0,5)
    local saw=W.ped("enemy1",1,0,9)
    W.tick()
    local st=C.engaged[saw]
    assert(st.saw=="windup")
    assert(st.nextSwing-W.now>=600 and st.nextSwing-W.now<=900,"slot offset lengthened saw windup")
    assert(C.engaged[club].nextSwing>st.nextSwing)
end)

check("lost contact during active phase",function()
    local saw=W.ped("enemy1",1,0,9)
    W.tick()
    local st=C.engaged[saw]
    W.tick(st.nextSwing-W.now)
    assert(saw.fire)
    W.wall=function() return true end
    W.tick()
    local deadline=st.cooldown
    assert(not saw.fire and deadline>W.now)
    W.wall=nil
    W.tick()
    assert(st.saw=="rest" and not saw.fire,"a fresh detection interrupted recovery")
    W.tick(deadline-W.now)
    assert(st.saw=="windup" and not saw.fire and st.nextSwing>=W.now+600)
end)

check("opening strikes land on separate ticks",function()
    for _,weapon in ipairs({0,4,5}) do
        for trial=1,100 do
            W.emit("dyom:ended",resourceRoot)
            W.peds={}
            for i=1,6 do W.ped("enemy1",i/4,0,weapon) end
            W.tick()
            local times={}
            for _,p in ipairs(C.slots[localPlayer]) do
                local tick=math.ceil((C.engaged[p].nextSwing-W.now)/200)
                assert(not times[tick],"two opening strikes share tick "..tick)
                times[tick]=true
            end
        end
    end
end)

check("crouch and guard",function()
    local p,ai=W.ped("enemy1",1,0,0,"GUARD")
    ai.combatStyle="defensive"
    W.tick()
    assert(p.aim_weapon and p.jump and not p.fire)
    W.tick()
    assert(not p.aim_weapon,"guard is a single attempt")
end)

check("contact lost behind own cover",function()
    local p=W.ped("enemy1",10,0,31,"GUARD")
    W.tick()
    local st=C.engaged[p]
    st.cover={10,0,0,peek={10,2,0}}
    C.claims[p]=st.cover
    st.expose={out=false,untilT=W.now+400}
    st.nextCover=W.now+5000
    W.wall=function() return true end
    localPlayer.x=-20
    W.tick()
    assert(not p.aim_weapon and not p.fire and st.lastPosition[1]==0)
    W.tick()
    assert(p.forwards and C.claims[p] and not p.fire,"cannot reach peek spot behind a wall")
    W.tick(3000)
    assert(not C.claims[p] and not p.fire,"memory must expire even behind own wall")
end)

check("scripted task interrupts a hidden actor",function()
    local p=W.ped("enemy1",10,0,31,"GUARD")
    W.tick()
    local st=C.engaged[p]
    st.cover={10,0,0,peek={10,2,0}}
    C.claims[p]=st.cover
    W.wall=function() return true end
    W.tick()
    assert(C.claims[p])
    p["dyom:actionStep"]={kind="animation"}
    W.tick()
    assert(not C.claims[p] and not st.cover,"hidden actor kept a stale reservation")
end)

check("rapid fire across two gunners",function()
    localPlayer.x=20
    local gun,ai=W.ped("enemy1",0,0,27,"Legacy")
    ai.imported=true
    local second=W.ped("enemy1",0,3,27,"Legacy")
    W.tick()
    local st=C.engaged[gun]
    st.kneels=false
    for i=1,5 do W.tick(); if gun.fire then break end end
    assert(gun.fire)
    W.emit("onClientPlayerWeaponFire",localPlayer,31,20,10,0,3,1,second)
    W.now=W.now+100
    function getPedTarget() return gun end
    W.emit("onClientPlayerWeaponFire",localPlayer,31,19,10,0,0,1,false)
    getPedTarget=nil
    W.tick(100)
    assert(st.underFire==W.now+1100 and not gun.forwards,"second aimed shot was ignored")
    assert(C.engaged[second].underFire==W.now+1000)
    local fired,advanced=false,false
    for i=1,12 do
        W.tick()
        if W.now<st.underFire then
            assert(not gun.forwards)
            fired=fired or gun.fire
        elseif st.action=="advance" then advanced=true end
    end
    assert(fired and advanced,"missed return fire or failed to resume")
end)

check("gunshot radii",function()
    W.wall=function() return true end
    for weapon,radius in pairs({[23]=6,[31]=30,[34]=45}) do
        W.peds={}
        local near=W.ped("enemy1",radius,0,31,"ASSAULT")
        local far=W.ped("enemy1",radius+0.1,0,31,"ASSAULT")
        W.tick(500)
        W.emit("onClientPlayerWeaponFire",localPlayer,weapon)
        W.tick()
        assert(near.forwards and not far.forwards and not near.fire)
    end
end)

check("post boundary includes peek",function()
    local p=W.ped("enemy1",0,0,31,"GUARD")
    -- All ring candidates are walls and peeking would leave a 2 m post.
    W.wall=function(x,y,z,a,b,c) return a==10 and b==0 and x*x+y*y<=4.001 end
    local spot=C.findCover(p,0,0,1,10,0,1,{0,0},2)
    assert(not spot,"peek outside guard radius")
end)

check("a group receives only a witnessed location",function()
    local scout=W.ped("enemy1",3,0,31,"GUARD")
    local patrol=W.ped("enemy1",10,0,31,"PATROL")
    W.wall=function(x) return x>5 end
    W.tick()
    assert(C.engaged[scout] and not C.engaged[patrol])
    assert(patrol.forwards and not patrol.fire,"the alert had no reported position")
    scout.hp=0
    localPlayer.x=20
    patrol["dyom:target"]=localPlayer
    W.tick()
    assert(patrol.forwards and patrol.rot==90,"unobserved movement leaked through assignment")
    W.tick(3000)
    assert(not patrol.forwards)
end)

check("sniper holds during search",function()
    local p=W.ped("enemy1",55,0,34,"ASSAULT")
    W.tick()
    W.wall=function() return true end
    W.tick()
    assert(not p.forwards and not p.fire and not p.aim_weapon)
end)

check("common player and NPC score",function()
    localPlayer.x=5
    local a=W.ped("enemy1",0,0,31)
    local b=W.ped("enemy1",0,0,31)
    local rival=W.ped("enemy2",6,0,24)
    W.tick()
    assert(C.engaged[a].target==localPlayer and C.engaged[b].target==rival)
end)

check("assigned visible player wins inside cone",function()
    local p,ai=W.ped("enemy1",0,-3,31)
    ai.sightMode,ai.coneAngle="cone",90
    local guest={kind="player",x=0,y=10,z=1}
    W.emit("dyom:started",resourceRoot,localPlayer,{guest})
    p["dyom:target"]=guest
    W.tick()
    assert(C.engaged[p].target==guest)
    W.wall=function(_,_,_,_,y) return y>5 end
    W.tick()
    assert(C.engaged[p].target==localPlayer and not p.fire)
end)

check("no morale in imported and Legacy modes",function()
    local p,ai=W.ped("enemy1",1,0,31,"ASSAULT")
    local loss=W.ped("enemy1",2,0,31)
    p.hp,loss.hp=29,0
    ai.imported,ai.combatStyle=true,"defensive"
    W.emit("onClientPedWasted",loss)
    W.tick()
    assert(not C.engaged[p].retreat)
    ai.imported,ai.behaviour=false,"Legacy"
    W.tick()
    assert(not C.engaged[p].retreat)
end)

check("drive-by rifles for co-op partners and their passengers",function()
    local partner={kind="player",x=2,y=1,z=1}
    local p=W.ped("enemy1",3,0,30)
    p.remote=true
    local tracked={}
    local vehicleBefore=getPedOccupiedVehicle
    function getPedOccupiedVehicle(e) if e==p then return {} end end
    DyomWeaponVariants={trackRifle=function(e) tracked[e]=true end}
    W.emit("dyom:started",resourceRoot,localPlayer,{partner})
    W.tick()
    getPedOccupiedVehicle,DyomWeaponVariants=vehicleBefore,nil
    assert(tracked[partner] and tracked[p])
end)

check("gunner in a car",function()
    local p=W.ped("enemy1",3,0,31)
    local car={kind="vehicle"}
    p["dyom:vehicleFire"]=true
    function getPedOccupiedVehicle(e) if e==p then return car end end
    function isPedInVehicle(e) return e==p end
    function getVehicleOccupant() end
    function setPedDoingGangDriveby(e,v) e.driveby=v end
    function getElementMatrix() end
    function getElementVelocity() return 0,0,0 end
    W.tick()
    assert(p.aim_weapon)
    W.wall=function() return true end
    W.tick()
    assert(not p.aim_weapon and not p.vehicle_fire and not p.driveby,"still tracking through wall")
end)

for _,mode in ipairs({"Classic","Enhanced"}) do
    check(mode.." task recovery",function()
        local p,ai=W.ped("enemy1",3,0,24,"PATROL")
        ai.combatMode=mode
        p["dyom:task"]={mode="move",path={{3,0,1},{3,8,1}}}
        local ally,options=W.ped("friend",16,0,31,"ALLY_FOLLOW")
        options.combatMode=mode
        W.tick()
        local state,escort=C.engaged[p],C.engaged[ally]
        assert(state and escort)
        p.hp=0
        W.tick(3200)
        assert(escort.action=="follow" and ally.forwards)
        p.hp,ally.hp=100,0
        W.tick()
        localPlayer.hp=0
        W.tick(3200)
        assert(state.action=="move" and state.waypoint==2 and p.forwards)
    end)
end
assert(#errors==0,table.concat(errors,"\n"))
print("Combat timing, recovery, cover boundaries, visibility and task resumption passed.")
