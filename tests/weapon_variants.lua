dofile("tests/support/coop_server.lua")
utf8=utf8 or {len=string.len}
function getSlotFromWeapon() return 2 end
local m={name="Variants",start={},player={weapon=24,customWeapon="24_Red"},peds={{weapon=24,customWeapon="24_Blue"}},objectives={{type="countdown",seconds=10}}}
local clean=assert(DyomCore.clean(m))
assert(clean.player.customWeapon=="24_red" and clean.peds[1].customWeapon=="24_blue")
m.player.customWeapon="25_Red"
assert(not DyomCore.clean(m))
m.player.customWeapon=nil
m.peds[1].customWeapon="../24_blue"
assert(not DyomCore.clean(m))
print("Variant persistence, ID matching and invalid paths passed.")
