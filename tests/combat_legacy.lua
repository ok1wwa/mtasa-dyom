-- Exercise the real DYOM 8.1 translator with decoded records. No .dat required.
local _,_,timers=dofile("tests/support/coop_server.lua")
dofile("legacy/legacy_data.lua")
dofile("vehicles/vehicle_colors.lua")
dofile("server/server_legacy.lua")
local function actor(gang,props,weapon,anim)
    return {gang=gang,anim=anim or 0,distInt=1,spawnWith=0,hideWith=99,props=props,mustLive=0,
        x=0,y=0,z=0,a=0,interior=0,model=7,health=100,weapon=weapon,ammo=100,accuracy=50}
end
local decoded={
    name="Combat",intro={},weather=0,timeOfDay=12,timeLimit=0,properties=0,minWanted=0,maxWanted=0,
    player=actor(4,0,0),objectives={},pickups={},objects={},cars={},
    actors={actor(24,2+4+16,34),actor(26,0,9,-2),actor(25,2,31),actor(25,8,4),actor(4,0,0)},
    points={{x=1,y=2,z=3,link=2},{x=2,y=3,z=4,link=-2}}
}
local m,_,info=DyomLegacy.translate(decoded,"Combat")
local p=m.peds
assert(#p==5 and info.damageScale==0.25)
assert(p[1].group=="enemy1" and p[1].behaviour=="GUARD" and p[1].attackRadius==60)
assert(p[1].weapon==34 and p[1].headshot=="immune")
assert(p[2].group=="enemy2" and p[2].behaviour=="PATROL" and p[2].attackRadius==45)
assert(p[2].weapon==9 and p[2].routeFirst and p[2].routeSight and p[2].patrolLoop)
assert(p[3].behaviour=="ALLY_HOLD" and p[4].behaviour=="ALLY_FOLLOW")
assert(p[5].group=="neutral")
for _,row in ipairs(p) do assert(row.combatStyle=="balanced") end
assert(decoded.actors[2].combatStyle==nil and decoded.actors[2].anim==-2)
print("Legacy groups, roles, patrol, weapons, headshots, damage and balanced defaults passed.")

-- Translate the rooftop crowd, then feed the imported actor options through
-- the live AI loop at a distance that previously stopped all nine attackers.
decoded.actors={}
for i=1,9 do
    local zombie=actor(24,0,0)
    zombie.y=i-5
    decoded.actors[i]=zombie
end
local mission,_,rooftopInfo=DyomLegacy.translate(decoded,"Rooftop")

-- Exercise the server constructor as well as the translator. Identical
-- Legacy behaviour in an editor mission must still use the editor scale.
utf8=utf8 or {len=string.len}
local function noop() end
DyomPedSync={initial=noop}
triggerClientEvent=noop
function setPedAnimation() return true end
function getElementType(e) return e.kind or "player" end
function getElementData(e,key) return e[key] end
function setElementData(e,key,v) e[key]=v end
function createPed() return {kind="ped"} end
mission.objectives={{type="countdown",timeLimit=0,seconds=10}}
local function spawn(imported)
    local clean=assert(DyomCore.clean(mission,imported))
    clean.legacy,clean.legacyInfo=imported,imported and rooftopInfo or nil
    -- The fixture has no CJ clothing catalogue.
    clean.player.skin=7
    for _,row in ipairs(clean.peds) do row.model=7 end
    local host={name=imported and "Legacy" or "Editor"}
    DyomCore.start(host,clean,false)
    local run=assert(DyomCore.running[host])
    assert(not run.failed)
    timers[1200]()
    return assert(run.peds[1])
end
local imported,editor=spawn(true),spawn(false)
assert(imported["dyom:damageScale"]==0.25 and editor["dyom:damageScale"]==0.5)

local W=dofile("tests/support/combat_world.lua")
localPlayer.x=11
for _,row in ipairs(mission.peds) do
    assert(row.behaviour=="Legacy" and row.combatStyle=="balanced" and row.weapon==0)
    local _,ai=W.ped(row.group,row.x,row.y,row.weapon,row.behaviour)
    ai.attackRadius,ai.combatStyle,ai.imported=row.attackRadius,row.combatStyle,true
end
W.tick()
assert(#W.peds==9)
for _,ped in ipairs(W.peds) do ped.x=7.5 end
W.tick()
assert(DyomCombat.slots[localPlayer] and #DyomCombat.slots[localPlayer]==4,"lost the Legacy crowd at 7.5 m")
for _,ped in ipairs(W.peds) do
    local state=DyomCombat.engaged[ped]
    assert(state.target==localPlayer and (state.action=="approach" or state.action=="waiting"))
end
print("Imported Legacy crowd keeps four active slots past the old pursuit boundary.")

-- Use the spawned actors' server-assigned element data in the player damage path.
function guiGetScreenSize() return 1920,1080 end
function dxCreateTexture() return {} end
function toggleControl() end
function setElementHealth(e,hp) e.hp=hp end
function getPedArmor(e) return e.armour end
function setPedArmor(e,n) e.armour=n end
dofile("client/hud.lua")
dofile("client/legacy_player.lua")
local function hit(ped,weapon)
    assert(W.emit("onClientPlayerDamage",localPlayer,ped,weapon,3,20))
end
localPlayer.hp,localPlayer.armour=100,4
hit(imported,31)
assert(localPlayer.hp==99 and localPlayer.armour==0)
hit(imported,0)
assert(localPlayer.hp==94)
hit(editor,31)
assert(localPlayer.hp==84)
localPlayer.armour=3
dyomCutsceneActive=true
hit(imported,31)
dyomCutsceneActive=false
function dyomFreeCamActive() return true end
hit(imported,25)
dyomFreeCamActive=nil
localPlayer["dyom:incapacitated"]=true
hit(imported,0)
localPlayer["dyom:incapacitated"]=nil
W.emit("dyom:banner",resourceRoot,"MISSION FAILED","",3000,localPlayer,1)
hit(imported,31)
assert(localPlayer.hp==84 and localPlayer.armour==3)
W.emit("dyom:started",resourceRoot,localPlayer,{})
hit(imported,31)
assert(localPlayer.hp==82 and localPlayer.armour==0)
print("Spawned Legacy and editor actors, armour, protected states and restart passed.")
