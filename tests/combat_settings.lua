dofile("tests/support/coop_server.lua")
utf8=utf8 or {len=string.len}
local m={name="Combat",start={},peds={{group="enemy1",behaviour="GUARD"}},objectives={{type="countdown",seconds=10}}}
local saved=assert(DyomCore.clean(m))
assert(saved.combatMode=="Enhanced" and saved.meleeLimit==0 and saved.peds[1].combatStyle=="balanced")
m.combatMode,m.meleeLimit,m.peds[1].combatStyle="Classic",1,"aggressive"
saved=assert(DyomCore.clean(m))
assert(saved.combatMode=="Classic" and saved.meleeLimit==1 and saved.peds[1].combatStyle=="aggressive")
saved.combatMode="Enhanced"
assert(DyomCore.clean(saved).peds[1].combatStyle=="aggressive")
m.combatMode,m.meleeLimit="test",1e6
saved=assert(DyomCore.clean(m))
assert(saved.combatMode=="Enhanced" and saved.meleeLimit==0)
m.peds[1].combatStyle="arbitrary"
assert(not DyomCore.clean(m))
print("Combat mission settings and actor overrides round-trip through server validation.")
