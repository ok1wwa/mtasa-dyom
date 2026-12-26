-- Five private rolling snapshots. Write and verify a spare slot before
-- retiring the oldest readable draft, even if the previous write was torn.
DyomDrafts={}
local D=DyomDrafts
local function path(i) return "@dyom-draft-"..i..".dat" end
local scratch="@dyom-draft-pending.dat"
local function read(i,filename)
    filename=filename or path(i)
    if not fileExists(filename) then return end
    local f=fileOpen(filename,true)
    if not f then return nil,"unreadable" end
    local size=fileGetSize(f)
    local raw=size and size>0 and fileRead(f,size)
    if fileClose(f)==false then return nil,"unreadable" end
    if size==0 then return end
    if type(raw)~="string" or #raw~=size then return nil,"unreadable" end
    local seq,digest,data=raw:match("^(%d+) (%x+)\n(.+)$")
    seq=tonumber(seq)
    if not seq or seq+1==seq or hash("sha256",data)~=digest then return end
    local m=fromJSON(data)
    if type(m)~="table" or type(m.name)~="string" then return end
    for _,field in ipairs({"player","peds","vehicles","pickups","objectives"}) do
        if type(m[field])~="table" then return end
    end
    return {slot=i,seq=seq,mission=m,data=data}
end

local function scan()
    local rows,unreadable={},false
    for i=1,6 do
        local row,err=read(i)
        if row then rows[#rows+1]=row elseif err then unreadable=true end
    end
    table.sort(rows,function(a,b)
        if a.seq==b.seq then return a.slot>b.slot end
        return a.seq>b.seq
    end)
    -- A crash or failed cleanup after a successful write can leave six files.
    rows[6]=nil
    return rows,unreadable
end

function D.list()
    local rows=scan()
    return rows
end
function D.write(data)
    if type(data)~="string" then return false end
    -- A cached snapshot may have been deleted, damaged or superseded.
    -- Only deduplicate against the newest verified file on disk.
    local rows,unreadable=scan()
    if unreadable then return false end
    if rows[1] and rows[1].data==data then return true end
    local used={}
    for _,row in ipairs(rows) do used[row.slot]=true end
    local slot=1
    while used[slot] do slot=slot+1 end
    local seq=rows[1] and rows[1].seq+1 or 1
    local raw=("%.0f "):format(seq)..hash("sha256",data).."\n"..data
    -- A failed flush can leave a complete, decodable file. Only a verified
    -- temporary file may become one of the slots scanned during recovery.
    if fileExists(scratch) and not fileDelete(scratch) then return false end
    local f=fileCreate(scratch)
    if not f then return false end
    local ok=fileWrite(f,raw)==#raw and fileFlush(f)
    if fileClose(f)==false then ok=false end
    local check=ok and read(slot,scratch)
    local target=path(slot)
    if not check or check.seq~=seq or check.data~=data
        or (fileExists(target) and not fileDelete(target)) or not fileRename(scratch,target) then
        fileDelete(scratch)
        return false
    end
    if rows[5] then fileDelete(path(rows[5].slot)) end
    return true
end

function D.baseline(data)
    D.saved,D.pending,D.warning=data,nil,nil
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
    if not request or request~=D.saveId or not D.pending then return false end
    D.baseline(D.pending)
    return true
end
