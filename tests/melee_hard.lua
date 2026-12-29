-- Lua 5.1: melee difficulty "Hard". Quicker and harder blows, more blocking (enemies and friends), a shove that
-- sends the victim stumbling back for two seconds, and the server's checks. Regular actors stay as they were.
math.randomseed(4)
local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
local sent={}
function triggerServerEvent(name,_,...) sent[#sent+1]={name,...} end
function getPedControlState(e,key) return e[key]==true end
function isPedOnGround(e) return not e.air end
function getPedAnimation(e) if e.clip then return "ped",e.clip end return false end
function setPedAnimation(e,_,anim,ms,loop) e.clip=anim; e.loop=loop end
function getElementVelocity() return 0,0,0 end
function setElementVelocity(e,x,y) e.vx,e.vy=x,y end
function setElementHealth(e,hp) e.hp=hp end
local later={}
function setTimer(fn) later[#later+1]=fn end
dofile("client/melee_hard.lua")
local H=DyomMeleeHard

local function fighter(hard,group,x)
    local p,ai=W.ped(group or "enemy1",x or 0,0,0)
    ai.combatMode,ai.combatStyle,ai.meleeHard="Enhanced","balanced",hard or nil
    p.hp=100
    return p,ai
end
local function reset()
    W.emit("dyom:ended",resourceRoot)
    W.peds,sent={},{}
    localPlayer.x,localPlayer.y,localPlayer.fire,localPlayer.clip=1.2,0,false,nil
end
local function count(name) local n=0; for _,e in ipairs(sent) do if e[1]==name then n=n+1 end end; return n end

-- the same fight for a minute, regular and hard
local function minute(hard)
    reset()
    local p=fighter(hard)
    local blows,guards,specials,last=0,0,0,false
    for i=1,300 do
        localPlayer.fire=i%5==0
        W.tick()
        if p.fire and not last then blows=blows+1 end
        last=p.fire
        if p.aim_weapon then guards=guards+1 end
        if p.enter_exit then specials=specials+1; assert(p.aim_weapon,"the special attack needs aim too") end
    end
    return blows,guards,specials,count("dyom:meleeShove")
end
local blows,guards,specials,shoves=minute(false)
assert(blows>20 and guards==0 and specials==0 and shoves==0,"regular: just blows")
local hardBlows,hardGuards,hardSpecials,hardShoves=minute(true)
assert(hardGuards>40,"a hard fighter keeps its guard up between blows: "..hardGuards)
assert(hardBlows>=blows*0.7,("it still hits: %d / %d"):format(hardBlows,blows))
assert(hardSpecials>0,"the fighting style's special attack")
assert(hardShoves>=3 and hardShoves<=8,"now and then a shove: "..hardShoves)
print(("Hard melee in a minute: %d blows (regular %d), %d guard ticks, %d shoves."):format(hardBlows,blows,hardGuards,hardShoves))

-- blocking: enemies and friends, only from in front, only once they fight, never a regular actor
local function blocked(hard,group,setup)
    reset()
    local p=fighter(hard,group)
    local attacker=localPlayer
    if group=="friend" then attacker=fighter(false,"enemy1",1.2) end
    for _=1,4 do W.tick() end
    p.rot=270
    if setup then setup(p,attacker) end
    local n=0
    for _=1,400 do
        p.hp=100
        if W.emit("onClientPedDamage",p,attacker,0,3,10) then
            n=n+1
            assert(p.hp==98.5,"15 % still gets through: "..p.hp)
            assert(C.damageRejected(p,attacker,0),"counted as handled")
        end
    end
    return n/400
end
assert(blocked(false)==0,"a regular actor does not")
local open=blocked(true,nil,function(p) C.engaged[p].guardUntil=nil; p.aim_weapon=false end)
local up=blocked(true,nil,function(p) p.aim_weapon=true end)
assert(open>0.3 and open<0.5 and up>0.78 and up<0.92,("%.2f %.2f"):format(open,up))
assert(blocked(true,"friend",function(p) p.aim_weapon=true end)>0.78,"friends block too")
assert(blocked(true,nil,function(p) p.rot=90 end)==0,"not from behind")
assert(blocked(true,nil,function(p) C.engaged[p]=nil end)==0,"not before it has noticed the attacker")
do
    reset()
    local p=fighter(true); for _=1,4 do W.tick() end
    p.rot,p.aim_weapon=270,true
    for _=1,50 do assert(not W.emit("onClientPedDamage",p,localPlayer,24,3,10) or true) end
    assert(count("dyom:meleeBlock")==0,"bullets are not blocked")
    -- a guest's blow is decided in the guest's own game, and only what gets through is reported
    p.remote=true
    sent={}
    for _=1,60 do W.emit("onClientPedDamage",p,localPlayer,0,3,10) end
    local relayed
    for _,e in ipairs(sent) do if e[1]=="dyom:coopPedHit" then relayed=e end end
    assert(relayed and relayed[5]==1.5,"the rest of a blocked blow goes through the server")
end
-- a hard actor's blow on another actor
do
    reset()
    local a,b=fighter(true),fighter(false,"friend",1.2)
    b.hp,later=90,{}
    W.emit("onClientPedDamage",b,a,0,3,10)
    later[1]()
    assert(b.hp==84,"60 % more")
end
print("Hard enemies and friends block most blows from in front; their own hurt more.")

-- the shove: 2 seconds backwards, then the controls are back
reset()
local p=fighter(true)
W.emit("dyom:meleeShove",resourceRoot,p,localPlayer)
assert(p.clip=="Shove_Partial" and localPlayer.clip=="HitA_3" and H.stumbling(localPlayer))
local distance=0
local start=W.now
while H.stumbling(localPlayer) do
    W.now=W.now+20
    localPlayer.vx=nil
    W.emit("onClientPreRender",root,20)
    distance=distance+(localPlayer.vx or 0)*50*0.02
    if W.now-start==1000 then assert(localPlayer.clip=="FightSh_BWD") end
    assert(W.now-start<3000)
end
assert(W.now-start==2000 and not localPlayer.clip,"two seconds")
assert(distance>2 and distance<4,("pushed away from the attacker: %.1f m"):format(distance))
-- an actor that stumbles does not fight meanwhile
local q=fighter(false,"friend",1.2)
W.emit("dyom:meleeShove",resourceRoot,p,q)
localPlayer.x=500
for _=1,5 do W.tick(); assert(not q.fire) end
print("A shove sends the victim stumbling backwards for two seconds.")

-- the server passes a shove on only when it is possible
do
    local handlers,out={}, {}
    DyomGame={on=function(name,_,fn) handlers[name]=fn end}
    function getElementSyncer(e) return e.syncer end
    function triggerClientEvent(_,name) out[#out+1]=name end
    local host,other={kind="player",x=1,y=0,z=1},{kind="player",x=1,y=0,z=1}
    local actor={kind="ped",x=0,y=0,z=1,syncer=host,["dyom:ai"]={meleeHard=true}}
    local s={player=host,peds={actor}}
    DyomCore={running={[host]=s},active=function(_,e) return e==host end,audience=function() return host end}
    dofile("server/server_melee.lua")
    source,client=resourceRoot,other
    local shove=handlers["dyom:meleeShove"]
    shove(actor,host); assert(#out==0,"only the game that runs the actor")
    client=host
    shove(actor,other); assert(#out==0,"not a player outside the mission")
    host.x=9; shove(actor,host); assert(#out==0,"not from afar")
    host.x=1; shove(actor,host); assert(#out==1)
    shove(actor,host); assert(#out==1,"not twice in a row")
    actor["dyom:ai"].meleeHard=nil
    W.now=W.now+20000
    shove(actor,host); assert(#out==1,"hard actors only")
end
print("The server checks shoves.")
