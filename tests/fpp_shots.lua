-- Simulate GTA's actual failure: the native discharge stays level, even
-- though the camera points up/down. Exercise the DYOM combat handlers too.
root,resourceRoot,localPlayer,DyomView={},{},{kind="player"},{}
local events,sent,impacts,now={},{},{},100
local cancelled
function addEventHandler(name,_,fn,_,priority)
    local list=events[name] or {}
    events[name]=list
    table.insert(list,priority and priority:find("high") and 1 or #list+1,fn)
end
local function emit(name,element,...)
    source,cancelled=element,false
    for _,fn in ipairs(events[name]) do fn(...) end
    return cancelled
end
function cancelEvent() cancelled=true end
function wasEventCancelled() return cancelled end
function addEvent() end
function setTimer() end
function isElement(e) return type(e)=="table" end
function isPedDead() return false end
function getElementType(e) return e.kind end
function getElementDimension(e) return e.dim or 101 end
function getElementData(e,k) return e[k] or false end
function getElementsByType() return {} end
function isElementSyncer() return false end
function getWeaponProperty(weapon,skill,p)
    assert(weapon==31 and skill=="pro")
    if p=="weapon_range" then return 75 end
    assert(p=="damage")
    return 30
end
function getTickCount() return now end
function triggerServerEvent(...) sent[#sent+1]={...} end
function fxAddBulletImpact(...) impacts[#impacts+1]={...} end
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
dofile("client/fpp_shots.lua")
dofile("client/coop_combat.lua")
dofile("client/actor_flags.lua")
local v={px=0,py=0,pz=1,x=0,y=0,z=1.6,yaw=0,gun=31,centered=true}
DyomView.gunView=v
local function shoot(angle)
    v.pitch=math.rad(angle)
    local h=DyomView.resolveShot(31,0,50,1.3,nil)
    DyomView.correctedShot=h
    emit("onClientPlayerWeaponFire",localPlayer,31,50,10,0,50,1.3,nil,.2,.5,1.3)
    return h
end
for _,angle in ipairs({-45,30,65,-10}) do
    local h=shoot(angle)
    assert(math.abs(h.z-1.6-10*math.tan(math.rad(angle)))<1e-5)
    assert(h.y==10 and math.abs(h.x)<1e-5)
end
assert(#impacts==4 and #sent==0)
target={kind="ped",["dyom:group"]="enemy"}
cover=true
assert(shoot(-20).y==1 and #sent==0)
cover=false
shoot(20)
assert(#sent==1 and sent[1][1]=="dyom:coopPedHit" and sent[1][3]==target and sent[1][5]==9)
assert(emit("onClientPedDamage",target,localPlayer,31,3,22) and #sent==1)
-- Next frame, native damage to the correct actor is relayed only once.
DyomView.correctedShot=nil
assert(not emit("onClientPedDamage",target,localPlayer,31,3,22))
assert(#sent==2 and sent[2][6]==22)
assert(not shoot(20) and #sent==2)
-- A level bullet would hit the wrong actor. Avoid even instant headshot credit.
local wrong={kind="ped",["dyom:group"]="enemy",["dyom:headshot"]="instant"}
assert(emit("onClientPedDamage",wrong,localPlayer,31,9,30))
assert(#sent==2)
shoot(20)
assert(#sent==3 and sent[3][3]==target)
target={kind="vehicle",hp=1000}
shoot(-30)
assert(#sent==4 and sent[4][1]=="dyom:fppVehicleHit" and sent[4][3]==target)
assert(emit("onClientVehicleDamage",target,localPlayer,31,30))
DyomView.correctedShot=nil
assert(not emit("onClientVehicleDamage",target,localPlayer,31,30))
assert(not shoot(-30) and #sent==4)
assert(not shoot(0))
v.reloading=true
assert(not shoot(30))
DyomView.gunView=nil
assert(not shoot(-30) and #sent==4)

-- Verify server-side membership, protection, range, weapon and repeat checks.
dofile("tests/support/session.lua")
dofile("server/server_coop_combat.lua")
client=localPlayer
local s={dim=101,vehs={}}
DyomCore={occupied=function() return s end,active=function() return true end}
function getElementAlpha() return 255 end
function getElementInterior() return 0 end
function isPedInVehicle() return false end
function getPedWeapon() return 31 end
function isVehicleBlown() return false end
function isVehicleDamageProof() return false end
function getElementHealth(e) return e.hp end
function setElementHealth(e,hp) e.hp=hp end
function getElementPosition(e) return e.x or 0,0,0 end
function getDistanceBetweenPoints3D(x,_,_,tx) return math.abs(tx-x) end
local function vehicle(weapon)
    emit("dyom:fppVehicleHit",resourceRoot,target,weapon or 31)
end
vehicle(30)
target.dim=102
vehicle()
target.dim,target.x=101,200
vehicle()
target.x,target["dyom:protection"]=5,{true}
vehicle()
assert(target.hp==1000)
target["dyom:protection"]=nil
vehicle()
assert(target.hp==1000)
s.vehs[1]=target
vehicle()
vehicle()
assert(target.hp==970)
print("FPP vertical shots, cover, native damage and vehicle validation passed.")
