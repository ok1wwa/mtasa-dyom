-- Run from the repository root with Lua 5.1: the mission's hour replaces a tools-panel hour.
local src=assert(io.open("gamemode/tools.lua")):read("*a")
local fn=assert(src:match("(%-%- The mission's own weather.-\nend)\n"))
local world={hour=5,minute=0,weather=1}
T={state={world=true,hour=3,minute=10,weather=9}}
local applied
function T.applyWorld() applied={hour=T.state.hour,weather=T.state.weather} end
assert(loadstring("local world=...\n"..fn.."\nreturn T.environment"))(world)(4,21,30)
assert(T.state.hour==nil and T.state.minute==nil and T.state.weather==nil and applied.hour==nil)
assert(world.hour==21 and world.minute==30 and world.weather==4)
print("Tools environment passed.")
