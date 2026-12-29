-- Lua 5.1: melee difficulty "Hard". Quicker and harder blows, more blocking (enemies and friends), a shove that
-- sends the victim stumbling back for two seconds, and the server's checks. Regular actors stay as they were.
math.randomseed(4)
local W=dofile("tests/support/combat_world.lua")
local C=DyomCombat
local sent={}
function triggerServerEvent(name,_,...) sent[#sent+1]={name,...} end
function getPedControlState(e,key) return e[key]==true end
function isPedOnGround(e) return not e.air end
function getPedAnimation(e) if e.clip then return e.block or "ped",e.clip end return false end
function setPedAnimation(e,block,anim,ms,loop) e.block,e.clip=block,anim; e.loop=loop end
function getElementVelocity() return 0,0,0 end
function setElementVelocity(e,x,y) e.vx,e.vy=x,y end
function setElementHealth(e,hp) e.hp=hp end
function getPedFightingStyle(e) return e.style or 4 end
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

-- the same fight for a minute, regular and hard; the target steps about
local function minute(hard)
    reset()
    local p=fighter(hard,nil,-4)
    local blows,pause,longest,last=0,0,0,false
    for i=1,300 do
        localPlayer.x=1.2+math.sin(i/15)*0.6
        W.tick()
        if p.forwards then p.x=p.x+(p.sprint and 1.2 or p.walk and 0.3 or 0.8)*(p.x<localPlayer.x and 1 or -1) end
        if p.fire and not last then blows=blows+1 end
        local striking=p.fire or C.engaged[p] and C.engaged[p].action=="special" or C.engaged[p] and C.engaged[p].action=="shove"
        pause=striking and 0 or pause+1
        if i>20 then longest=math.max(longest,pause) end
        last=p.fire
        assert(not p.enter_exit,"peds cannot use enter_exit")
    end
    return blows,longest,count("dyom:meleeSpecial"),count("dyom:meleeShove")
end
local blows,pause,specials,shoves=minute(false)
assert(blows>20 and specials==0 and shoves==0,"regular: just blows")
local hardBlows,hardPause,hardSpecials,hardShoves=minute(true)
assert(hardBlows+hardSpecials*2>blows*1.5,("it strikes all the time: %d + %d specials / %d"):format(hardBlows,hardSpecials,blows))
assert(hardPause<=4,"never a pause of a second: "..hardPause)
assert(hardSpecials>=10,"special moves: "..hardSpecials)
assert(hardShoves>=3 and hardShoves<=8,"now and then a shove: "..hardShoves)
print(("Hard melee in a minute: %d blows (regular %d), %d special moves, %d shoves."):format(hardBlows,blows,hardSpecials,hardShoves))
-- five of them at once: nobody waits for a turn
do
    reset()
    localPlayer.x=0
    local pack={}
    for i=1,5 do pack[i]=fighter(true,"enemy1",math.cos(i)*1.2); pack[i].y=math.sin(i)*1.2 end
    local struck={}
    for _=1,10 do W.tick(); for i,p in ipairs(pack) do if p.fire then struck[i]=true end end end
    assert(#struck==5,"all of them attack")
end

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
local ready=blocked(true)
local busy=blocked(true,nil,function(p,attacker) W.emit("dyom:meleeSpecial",resourceRoot,p,attacker,5,1) end)
assert(ready>0.62 and ready<0.78 and busy>0.42 and busy<0.58,("%.2f %.2f"):format(ready,busy))
assert(blocked(true,"friend")>0.62,"friends block too")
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
    -- the percentage counts for regular and hard actors
    a["dyom:ai"].meleeDamage=50
    assert(H.playerScale(a)==0.9 and H.playerScale(b)==1)
    b.hp,later=90,{}
    W.emit("onClientPedDamage",b,a,0,3,10); b.hp=80
    later[1]()
    assert(b.hp==82,"half of a hard blow: 8 instead of 10")
    a["dyom:ai"].meleeHard,b.hp=nil,8
    assert(W.emit("onClientPedDamage",b,a,0,3,10) and b.hp==3,"a reduced blow does not kill")
end
-- a special move: its blows land one after another, only on somebody in reach
do
    reset()
    localPlayer.armour=0
    getPedArmor=function(e) return e.armour or 0 end
    setPedArmor=function(e,v) e.armour=v end
    local function special(setup)
        reset()
        localPlayer.hp=100
        local a=fighter(true); a.rot=270
        if setup then setup(a) end
        W.emit("dyom:meleeSpecial",resourceRoot,a,localPlayer,5,1)
        local seen={}
        for _=1,100 do
            W.now=W.now+20
            W.emit("onClientPreRender",root,20)
            if a.clip and seen[#seen]~=a.clip then seen[#seen+1]=a.clip end
        end
        assert(not a.clip and not localPlayer.clip,"everything stops afterwards")
        return 100-localPlayer.hp,table.concat(seen,",")
    end
    local lost,seen=special()
    assert(lost==22 and seen=="FightB_1,FightB_2,FightB_3",lost.." "..seen)
    assert(special(function(a) a["dyom:ai"].meleeDamage=200 end)==44)
    assert(special(function() localPlayer.aim_weapon,localPlayer.rot=true,90 end)==5.5,"the player's own guard helps")
    localPlayer.aim_weapon,localPlayer.rot=nil,nil
    assert(special(function(a) a.x=-3 end)==0,"out of reach")
    assert(special(function(a) a.rot=90 end)==0,"behind it")
    for style,list in pairs(H.COMBOS) do for _,combo in ipairs(list) do assert(#combo>0,style) end end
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
    actor["dyom:ai"].meleeHard=true
    local special=handlers["dyom:meleeSpecial"]
    special(actor,host,1); assert(#out==2 and out[2]=="dyom:meleeSpecial")
    special(actor,host,1); assert(#out==2,"one at a time")
end
print("The server checks shoves.")
