-- Five private rolling snapshots. Write and verify a spare slot before
-- retiring the oldest readable draft, even if the previous write was torn.
DyomDrafts={}
local D=DyomDrafts
local function path(i) return "@dyom-draft-"..i..".dat" end
local function read(i)
    local f=fileExists(path(i)) and fileOpen(path(i),true)
    if not f then return end
    local size=fileGetSize(f)
    local raw=size and size>0 and fileRead(f,size)
    fileClose(f)
    if not raw then return end
    local seq,digest,data=raw:match("^(%d+) (%x+)\n(.+)$")
    if not seq or hash("sha256",data)~=digest then return end
    local m=fromJSON(data)
    if type(m)~="table" or type(m.name)~="string" then return end
    for _,field in ipairs({"player","peds","vehicles","pickups","objectives"}) do
        if type(m[field])~="table" then return end
    end
    return {slot=i,seq=tonumber(seq),mission=m,data=data}
end
function D.list()
    local rows={}
    for i=1,6 do
        local row=read(i)
        if row then rows[#rows+1]=row end
    end
    table.sort(rows,function(a,b) return a.seq>b.seq end)
    return rows
end
function D.write(data)
    if type(data)~="string" then return false end
    if data==D.last then return true end
    local rows,used=D.list(),{}
    if rows[1] and rows[1].data==data then D.last=data; return true end
    for i=1,math.min(5,#rows) do used[rows[i].slot]=true end
    local slot=1
    while used[slot] do slot=slot+1 end
    local seq=rows[1] and rows[1].seq+1 or 1
    local raw=seq.." "..hash("sha256",data).."\n"..data
    local f=fileCreate(path(slot))
    if not f then return false end
    local ok=fileWrite(f,raw)==#raw and fileFlush(f)
    fileClose(f)
    local check=ok and read(slot)
    if not check or check.data~=data then return false end
    if rows[5] then fileDelete(path(rows[5].slot)) end
    D.last=data
    return true
end

function D.baseline(data)
    D.saved,D.pending,D.warning,D.last=data,nil,nil,nil
end
function D.confirm(data,action)
    if data and D.saved==data then return true end
    local now=getTickCount()
    local w=D.warning
    if w and w.action==action and w.data==data and (now-w.at)%4294967296<8000 then
        D.warning=nil
        return true
    end
    D.warning={data=data,action=action,at=now}
    return false
end

-- Match acknowledgements to the exact snapshot sent, including Save copy.
function D.request(mission)
    D.saveId=(D.saveId or 0)+1
    D.pending=toJSON(mission,true)
    D.write(D.pending)
    return D.saveId
end

function D.acknowledge(request)
    if request and request==D.saveId and D.pending then D.baseline(D.pending) end
end
