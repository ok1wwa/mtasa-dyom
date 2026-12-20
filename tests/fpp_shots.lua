-- Simulate the trigger, server and a streamed teammate. A level GTA
-- discharge here would break the fence behind the ground target.
root,resourceRoot,localPlayer,DyomView={},{},{kind="player"},{}
local events,now={},1000
function addEventHandler(name,_,fn)
    events[name]=events[name] or {}
    table.insert(events[name],fn)
end
local function emit(name,element,...)
    local previous=source
    source=element
    for _,fn in ipairs(events[name] or {}) do fn(...) end
    source=previous
end
function addEvent() end
function setTimer() end
function isElement(e) return type(e)=="table" end
function getElementType(e) return e.kind end
function getElementDimension(e) return e.dim or 101 end
function getElementInterior() return 0 end
function getElementAlpha() return 255 end
function getElementData(e,k) return e[k] or false end
function getElementsByType() return {} end
function isElementSyncer() return false end
function isElementStreamedIn() return true end
function isElementFrozen() return false end
function getElementPosition(e) return e.x or 0,e.y or 0,e.z or 1 end
function getElementHealth(e) return e.hp end
function setElementHealth(e,hp) e.hp=hp end
function getElementSyncer() return false end
function isVehicleDamageProof() return false end
function isVehicleBlown() return false end
function isPedDead() return false end
function isPedInVehicle() return false end
function getTickCount() return now end
local held,enabled,clip,total,reloads=false,true,30,60,0
function isControlEnabled(k) return k~="fire" or enabled end
function toggleControl(k,value) assert(k=="fire"); enabled=value; return true end
function getBoundKeys(k) assert(k=="fire"); return {mouse1=true,b=true} end
function getKeyState(k) return k=="b" and held end
function isCursorShowing() return false end
function isMTAWindowActive() return false end
function getPedWeapon() return 31 end
function getPedAmmoInClip() return clip end
function getPedTotalAmmo() return total end
function isPedReloadingWeapon() return false end
function setWeaponAmmo(p,w,a,c)
    assert(p==client and w==31 and c>0 and c<=a)
    total,clip=a,c
    return true
end
function takeWeapon(p,w) assert(w==31); total,clip=0,0; return true end
function reloadPedWeapon() reloads=reloads+1; clip=math.min(total,30); return true end
function getWeaponProperty(weapon,skill,p)
    assert(weapon==31 and skill=="pro")
    if p=="weapon_range" then return 75 end
    assert(p=="damage")
    return 30
end
function getPedWeaponMuzzlePosition() return .2,.5,1.3 end
local target,cover
function processLineOfSight(x,y,z,tx,ty,tz,_,_,_,_,_,_,_,_,ignore)
    assert(ignore==localPlayer)
    if x==.2 and cover then return true,x,1,z,nil,0,-1,0 end
    if ty>=10 and y<10 then
        local k=(10-y)/(ty-y)
        return true,x+(tx-x)*k,10,z+(tz-z)*k,target,0,-1,0,1,1,9
    end
    return false
end

local sent,accepted,impacts,flashes,sounds=0,0,0,0,0
function fxAddBulletImpact() impacts=impacts+1 end
function fxAddGunshot() flashes=flashes+1 end
DyomReplay={gunSound=function() sounds=sounds+1 end}
function triggerServerEvent(name,el,...)
    assert(name=="dyom:fppFire" and el==resourceRoot and not enabled)
    sent=sent+1
    emit(name,el,...)
    return true
end
function triggerClientEvent(to,name,player,...)
    assert(name=="dyom:fppShot" and to==client and player==client)
    accepted=accepted+1
    emit(name,player,...)
end
dofile("modules/fpp.lua")
dofile("client/fpp_shots.lua")
dofile("client/coop_combat.lua")
dofile("tests/support/session.lua")
dofile("server/server_coop_combat.lua")
client=localPlayer
local s={dim=101,vehs={}}
DyomCore={occupied=function() return s end,active=function() return true end,audience=function() return client end}
local v={px=0,py=0,pz=1,x=0,y=0,z=1.6,lx=0,gun=31,sightWeapon=31}
local function step(angle,ms)
    now=now+(ms or 100)
    v.ly,v.lz=10*math.cos(math.rad(angle)),1.6+10*math.sin(math.rad(angle))
    v.trace=nil
    DyomView.updateFire(v)
    return v.trace
end
step(0)
assert(not enabled and sent==0)
held=true
for _,angle in ipairs({-45,30,65,-10,0}) do
    local h=assert(step(angle))
    assert(math.abs(h.z-1.6-10*math.tan(math.rad(angle)))<1e-5)
    assert(h.y==10 and math.abs(h.x)<1e-5 and v.lastShot.z==h.z)
    step(angle,10)
end
assert(impacts==5 and sent==5 and accepted==5 and flashes==5 and sounds==5 and total==55 and clip==25)
-- A native callback is never translated into a second shot.
emit("onClientPlayerWeaponFire",localPlayer,31,55,25,0,50,1.3,nil,.2,.5,1.3)
assert(sent==5 and impacts==5)
step(-15,10)
assert(sent==5 and impacts==5)
target={kind="ped",["dyom:group"]="enemy",hp=100,y=10,z=1.6+10*math.tan(math.rad(20))}
cover=true
local h=step(20)
assert(h.y==1 and h.covered and target.hp==100)
cover=false
step(20)
assert(target.hp==55)
target["dyom:headshot"]="immune"
step(20)
assert(target.hp==55)
target={kind="vehicle",hp=1000,y=10}
step(-15)
assert(target.hp==1000)
s.vehs[1]=target
target["dyom:protection"]={true}
step(-15)
target["dyom:protection"],target.dim=nil,102
step(-15)
assert(target.hp==1000)
target.dim=101
step(-15)
assert(target.hp==970)
local before=accepted
local function request(w,y) emit("dyom:fppFire",resourceRoot,w,0,y,1,target,3) end
request(31,10)
now=now+100
request(30,10)
request(31,200)
request(31,0/0)
s.done=true
request(31,10)
s.done=false
assert(accepted==before and target.hp==970)
held=false
emit("onClientKey",root,"b",true)
emit("onClientKey",root,"b",false)
step(0)
step(0)
assert(accepted==before+1)
clip,total=1,3
held=true
step(0,600)
assert(reloads==1 and total==2 and clip==2)
step(0,100)
assert(total==2)
v.reloading=true
step(0,800)
assert(total==2)
v.reloading=false
step(0)
step(0)
assert(total==0 and clip==0 and sounds==accepted and flashes==accepted)
step(0)
assert(sent==accepted)
v.gun=nil
step(0)
assert(enabled)
enabled=false
v.gun=31
step(0)
DyomView.releaseFire()
assert(not enabled)
emit("dyom:fppShot",{kind="player"},31,10,5,0,10,1)
assert(flashes==accepted+1 and sounds==flashes and sent==accepted)
print("Single FPP trigger, aim, cover, damage, co-op, cadence, ammo and control handoff passed.")
