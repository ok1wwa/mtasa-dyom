-- Exercise the real DYOM 8.1 translator with decoded records. No .dat required.
dofile("tests/support/coop_server.lua")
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
assert(#p==5 and info.damageScale==0.3)
assert(p[1].group=="enemy1" and p[1].behaviour=="GUARD" and p[1].attackRadius==60)
assert(p[1].weapon==34 and p[1].headshot=="immune")
assert(p[2].group=="enemy2" and p[2].behaviour=="PATROL" and p[2].attackRadius==45)
assert(p[2].weapon==9 and p[2].routeFirst and p[2].routeSight and p[2].patrolLoop)
assert(p[3].behaviour=="ALLY_HOLD" and p[4].behaviour=="ALLY_FOLLOW")
assert(p[5].group=="neutral")
for _,row in ipairs(p) do assert(row.combatStyle=="balanced") end
assert(decoded.actors[2].combatStyle==nil and decoded.actors[2].anim==-2)
print("Legacy groups, roles, patrol, weapons, headshots, damage and balanced defaults passed.")
