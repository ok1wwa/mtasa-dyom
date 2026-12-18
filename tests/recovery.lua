local files,values={},{}
local tick=100
function getTickCount() return tick end
function fileCreate(p) files[p]=""; return p end
function fileExists(p) return files[p]~=nil end
function fileOpen(p) return p end
function fileGetSize(p) return #files[p] end
function fileRead(p) return files[p] end
function fileWrite(p,data) files[p]=data; return #data end
function fileDelete(p) files[p]=nil; return true end
function fileFlush() return true end
function fileClose() end
function hash(_,data) return ("%064x"):format(#data) end
function toJSON(t) values[#values+1]=t; return tostring(#values) end
function fromJSON(s) return values[tonumber(s)] end
function outputServerLog() end
DyomPackages={write=function(path,data) files[path]=data; return true end}
dofile("client/editor_drafts.lua")
local D=DyomDrafts
D.baseline("a")
assert(D.confirm("a","load") and not D.confirm("b","close"))
tick=8500
assert(not D.confirm("b","close") and not D.confirm("b","new") and D.confirm("b","new"))
for i=1,7 do
    local data=toJSON({name="M"..i,peds={},vehicles={},pickups={},objectives={},player={}})
    assert(D.write(data) and D.write(data))
end
dofile("client/editor_drafts.lua")
local rows=DyomDrafts.list()
assert(#rows==5 and rows[1].mission.name=="M7" and rows[5].mission.name=="M3")
local first=D.request(rows[1].mission)
local second=D.request(rows[2].mission)
local pending=D.pending
D.acknowledge(first)
assert(D.pending==pending and D.saved~=pending)
D.acknowledge(second)
assert(D.saved==pending and not D.pending)
rows=D.list()
function fileFlush() return false end
assert(not D.write("bad") and #D.list()==5)
files["@dyom-draft-"..rows[1].slot..".dat"]="broken"
assert(D.list()[1].mission.name==rows[2].mission.name)
dofile("server/server_data.lua")
dofile("server/server_library.lua")
local L=DyomLibrary
assert(L.truncate("zażółć",3)=="za" and L.truncate("zażółć",4)=="zaż")
local key="mission_library_v2.json"
local read=function(path) return files[path] end
assert(L.save({a={name="Łódź",author="me",managed=true}}))
files[key]="torn"
assert(L.load(read).a.managed and files[key..".damaged"]=="torn")
files[key],files[key..".recovery"]="broken","broken"
local _,blocked=L.load(read)
assert(blocked and not L.save({}) and files[key]=="broken")
print("Draft rotation, confirmation, damaged files, UTF-8 limits and index recovery passed.")
function pathListDir() return {"my_folder"} end
local rebuilt=L.rebuild(read,function(seed)
    seed.my_folder={name="M",author="me",folder="my_folder"}
    assert(L.save(seed))
    return seed,1,0
end)
assert(rebuilt.my_folder and L.load(read).my_folder.author=="me")
