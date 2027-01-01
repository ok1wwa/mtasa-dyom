local files,values={},{}
local tick=100
function getTickCount() return tick end
function fileCreate(p) files[p]=""; return p end
function fileExists(p) return files[p]~=nil end
local locked,keep,failRename,failFlush,failClose
function fileOpen(p) if p~=locked then return p end end
function fileGetSize(p) return #files[p] end
function fileRead(p) return files[p] end
function fileWrite(p,data) files[p]=data; return #data end
function fileDelete(p)
    if p==keep then return false end
    files[p]=nil
    return true
end
function fileRename(old,new)
    if failRename or not files[old] or files[new] then return false end
    files[new],files[old]=files[old],nil
    return true
end
function fileFlush() return not failFlush end
function fileClose(p) return not (failClose and p=="@dyom-draft-pending.dat") end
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
D=DyomDrafts
local rows=D.list()
assert(#rows==5 and rows[1].mission.name=="M7" and rows[5].mission.name=="M3")
local first=D.request(rows[1].mission)
local second=D.request(rows[2].mission)
local pending=D.pending
assert(D.acknowledge(first)==false)
assert(D.pending==pending and D.saved~=pending)
assert(D.acknowledge(second)==true)
assert(D.saved==pending and not D.pending and D.acknowledge(second)==false)
local stale=D.request(rows[1].mission)
D.baseline("other mission")
assert(D.acknowledge(stale)==false and D.saved=="other mission")

local function path(row) return "@dyom-draft-"..row.slot..".dat" end
local function unchanged(before)
    local after=D.list()
    assert(#after==5)
    for i,old in ipairs(before) do
        assert(after[i].slot==old.slot and after[i].data==old.data and after[i].seq==old.seq)
    end
end
rows=D.list()
local fresh=toJSON(rows[3].mission)
assert(not D.write("bad"))
unchanged(rows)
failFlush=true
assert(not D.write(fresh),"A valid record with a failed flush is still a failed write")
unchanged(rows)
failFlush=false
failClose=true
assert(not D.write(fresh))
unchanged(rows)
failClose=false
failRename=true
assert(not D.write(fresh))
unchanged(rows)
failRename=false
locked=path(rows[1])
assert(not D.write(fresh))
locked=nil
unchanged(rows)
assert(D.write(fresh))
local good=D.list()
assert(good[1].data==fresh and #good==5)
assert(D.write(fresh))
unchanged(good)
-- Losing the last file must invalidate duplicate suppression.
files[path(good[1])]="broken"
assert(D.list()[1].data==good[2].data)
assert(D.write(fresh) and D.list()[1].data==fresh)
files[path(D.list()[1])]=nil
assert(D.write(fresh) and D.list()[1].data==fresh)
-- A failed cleanup may leave a sixth valid slot on disk. Reloading must
-- expose only five snapshots, and the next rotation reuses the spare.
rows=D.list()
keep=path(rows[5])
assert(D.write(rows[4].data))
assert(files[keep] and #D.list()==5 and D.list()[5].slot==rows[4].slot)
dofile("client/editor_drafts.lua")
D=DyomDrafts
local saved=D.list()
assert(#saved==5 and saved[1].data==rows[4].data)
keep=nil
assert(D.write(fresh))
local after=D.list()
assert(#after==5 and after[1].data==fresh and not files[path(saved[5])])
for i=2,5 do
    assert(after[i].data==saved[i-1].data and after[i].seq==saved[i-1].seq)
end
dofile("server/server_data.lua")
dofile("server/server_library.lua")
local L=DyomLibrary
assert(L.truncate("zażółć",3)=="za" and L.truncate("zażółć",4)=="zaż")
local key="mission_library_v2.json"
local read=function(path) return files[path] end
assert(L.save({a={name="Łódź",author="me",managed=true}}))
for _,bad in ipairs({{reviews="none"},{reviews={{author="me",rating=9,text=""}}},{tags=1},{publishedAt="yesterday"}}) do
    bad.name,bad.author="Łódź","me"
    local damaged=toJSON({a=bad})
    files[key]=damaged
    assert(L.load(read).a.managed and files[key..".damaged"]==damaged)
end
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
