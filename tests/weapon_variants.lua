dofile("tests/support/coop_server.lua")
utf8=utf8 or {len=string.len}
function getSlotFromWeapon(id) return id==30 and 5 or 2 end
local m={name="Variants",start={},player={weapon=24,customWeapon="24_Red"},peds={{weapon=24,customWeapon="24_Blue"}},objectives={{type="countdown",seconds=10}}}
local clean=assert(DyomCore.clean(m))
assert(clean.player.customWeapon=="24_red" and clean.peds[1].customWeapon=="24_blue")
m.player.customWeapon="25_Red"
assert(not DyomCore.clean(m))
m.player.customWeapon=nil
m.peds[1].customWeapon="../24_blue"
assert(not DyomCore.clean(m))
print("Variant persistence, ID matching and invalid paths passed.")

m.peds={}
m.player.weapons="30,123"
m.player.equipmentVariants={["30"]="30_Green"}
m.pickups={{kind="weapon",weapon=24,customWeapon="24_Blue"}}
clean=assert(DyomCore.clean(m))
assert(DyomOptions.equippedVariant(clean.player,30)=="30_green" and clean.pickups[1].customWeapon=="24_blue")
m.pickups[1].customWeapon="30_blue"
assert(not DyomCore.clean(m))
m.pickups[1].kind="health"
assert(not assert(DyomCore.clean(m)).pickups[1].customWeapon)
m.player.equipmentVariants["30"]="24_blue"
assert(not DyomCore.clean(m))
local player={dim=12}
DyomTrunk.setVariants(player,{12,"30_green","24_red"})
DyomTrunk.replaceVariant(player,2,"24_blue")
assert(DyomTrunk.variants[player][2]=="30_green" and DyomTrunk.variants[player][3]=="24_blue")
DyomTrunk.replaceVariant(player,2)
assert(#DyomTrunk.variants[player]==2 and DyomTrunk.variants[player][2]=="30_green")
print("Additional equipment and pick-up variants passed.")
