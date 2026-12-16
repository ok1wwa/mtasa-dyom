root,resourceRoot={},{}
local function noop() end
setTimer,addEventHandler,addEvent,addCommandHandler,outputServerLog=noop,noop,noop,noop,noop
function getTickCount() return 100 end
function hash(_,s) return s end
DyomCore={running={},clean=function(m) return m end}
dofile("modules/options.lua")
dofile("tests/support/session.lua")
dofile("server/server_legacy.lua")
local L=DyomLegacy
local bytes
for _,id in ipairs({1,2,3,5}) do
    local f=assert(io.open("legacy/DYOM"..id..".dat","rb"))
    bytes=f:read("*a")
    f:close()
    local m=L.parse(bytes)
    assert(#m.objectives>0 and m.player and m.name)
    assert(not pcall(L.parse,bytes:sub(1,100)))
end
local file="legacy/Example.DaT"
function pathListDir() return {"Example.DaT"} end
function fileExists(p) return p==file end
function fileOpen(p) return p end
function fileClose() end
function fileRead() return bytes end
function fileGetSize() return #bytes end
L.translate=function(m) return {name=m.name,objectives=m.objectives},{} end
local m=assert(L.load("Example"))
assert(L.load("Example")==m)
bytes=bytes:sub(1,4)..(bytes:sub(5,5)=="X" and "Y" or "X")..bytes:sub(6)
local changed=assert(L.load("Example"))
assert(changed~=m and m.name~=changed.name)
DyomCore.running[1]={m=m}
assert(L.inUse("Example"))
bytes=string.rep("x",#bytes)
assert(not L.load("Example"))
bytes=""
assert(not L.load("Example"))
print("Legacy fixtures, truncated files, mixed-case extensions and equal-size replacements passed.")
