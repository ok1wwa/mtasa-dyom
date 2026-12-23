local _,_,timers=dofile("tests/support/coop_server.lua")
utf8=utf8 or {len=string.len}
local m={name="Combat",start={},peds={{group="enemy1",behaviour="GUARD"}},objectives={{type="countdown",seconds=10}}}
local saved=assert(DyomCore.clean(m))
assert(saved.combatMode=="Enhanced" and saved.meleeLimit==0 and saved.peds[1].combatStyle=="balanced")
assert(saved.peds[1].followDistance==2)
m.peds[1].driveMode,m.peds[1].followDistance="follow player",8.25
m.objectives[2]={type="actorTask",target=1,task="drive follow player",followDistance=16}
saved=assert(DyomCore.clean(m))
saved=assert(DyomCore.clean(saved))
assert(saved.peds[1].followDistance==8.25 and saved.objectives[2].followDistance==16)
m.peds[1].followDistance=0
assert(not DyomCore.clean(m))
m.peds[1].followDistance,m.objectives[2].followDistance=1,51
assert(not DyomCore.clean(m))
m.objectives[2].followDistance=nil
assert(DyomCore.clean(m).objectives[2].followDistance==2)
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

-- The server's fallback for displaced guards must agree with the client's
-- permission to cover the player beyond the editor position.
local host,ped={},{}
local data={x=0,y=0,group="friend",behaviour="ALLY_HOLD",combatStyle="supportive"}
local mission={peds={ped},m={peds={data}},groupNow={},actorActions={},alerted={}}
DyomCore.running[host]=mission
function isElementAttached() return false end
function getElementPosition() return 20,0,1 end
local snaps=0
function setElementPosition() snaps=snaps+1 end
function setElementVelocity() end
timers[150]()
assert(snaps==0,"supportive hold ally teleported away from player")
mission.m.combatMode="Classic"
timers[150]()
assert(snaps==1)
mission.m.combatMode,data.combatStyle="Enhanced","balanced"
timers[150]()
assert(snaps==2)
print("Server post enforcement honours Enhanced support and Classic hold.")
