local R = DyomReplay
local maxSlots,maxSize = 30,64*1024*1024
local headerSize = 128
local damaged,candidates = {},{}
local function path(slot)
    return ("@dyom-replay-%02d.dyr"):format(slot)
end

-- JSON object keys lose their numeric type. Store track metadata separately
-- from its ordered frames, and encode the packed binary pose fields.
local function convert(clip,writing)
    local result = {}
    for key,value in pairs(clip) do result[key]=value end
    result.tracks={}
    for id,track in ipairs(clip.tracks) do
        local frames={}
        local source=writing and track or track.frames
        if type(source)~="table" then return end
        for index,frame in ipairs(source) do
            local copy={}
            for key,value in pairs(frame) do
                if key=="pose" or key=="offsets" then
                    if type(value)=="string" then
                        if writing then value=assert(encodeString("base64",value))
                        else value=assert(decodeString("base64",value)) end
                    end
                elseif key=="look" and type(value)=="table" then
                    local outfit={}
                    for slot,item in pairs(value) do
                        local name=writing and tostring(slot) or (tonumber(slot) or slot)
                        outfit[name]=item
                    end
                    value=outfit
                end
                copy[writing and tostring(key) or (tonumber(key) or key)]=value
            end
            frames[index]=copy
        end
        if writing then
            result.tracks[id]={kind=track.kind,localPlayer=track.localPlayer,frames=frames}
        else
            frames.kind,frames.localPlayer=track.kind,track.localPlayer
            result.tracks[id]=frames
        end
    end
    return result
end

local function header(file)
    local value=fileRead(file,headerSize)
    if type(value)~="string" then return end
    local stamp,duration,digest,title=value:match("^DYR1 (%d+) (%d+) (%x+)%s*(.-)%s*$")
    if digest and #digest==64 and tonumber(stamp)<=2147483647 and tonumber(duration)<2147483648 then
        return tonumber(stamp),tonumber(duration),digest,title~="" and title or nil
    end
end

function R.savedClips()
    local entries={}
    for slot=1,maxSlots do
        local file=fileExists(path(slot)) and fileOpen(path(slot),true)
        if file then
            local stamp,duration,_,title=header(file)
            fileClose(file)
            entries[#entries+1]={slot=slot,stamp=stamp or 0,duration=duration,missionName=title,
                damaged=not duration or damaged[slot]~=nil}
        end
    end
    table.sort(entries,function(a,b)
        if a.stamp==b.stamp then return a.slot>b.slot end
        return a.stamp>b.stamp
    end)
    return entries
end

function R.saveClip(clip)
    if clip.count==0 then return end
    local slot=1
    while slot<=maxSlots and fileExists(path(slot)) do slot=slot+1 end
    if slot>maxSlots then return nil,"Library full. Delete a replay to make room." end
    local packed,record=pcall(convert,clip,true)
    local data=packed and record and toJSON(record,true)
    if not data then return nil,"Could not encode replay." end
    if #data>maxSize then return nil,"Replay is too large to save." end
    local stamp=getRealTime().timestamp
    local line=("DYR1 %d %d %s"):format(stamp,clip.duration,hash("sha256",data))
    -- Mission titles are capped at 32 bytes by the server. Use the existing
    -- header padding so listing 30 recordings never decodes their frame data.
    local title=clip.missionName
    if type(title)=="string" and #line+1+#title<=headerSize then
        line=line.." "..title:gsub("%c"," ")
    end
    local file=fileCreate(path(slot))
    if not file then return nil,"Could not create replay file." end
    -- Publish the header only after the payload is written. Earlier replays
    -- are never overwritten if MTA stops midway through a write.
    local ok=fileWrite(file,string.rep(" ",headerSize),data)==headerSize+#data
    if ok then
        fileSetPos(file,0)
        ok=fileWrite(file,line..string.rep(" ",headerSize-#line))==headerSize and fileFlush(file)
    end
    fileClose(file)
    if not ok then
        fileDelete(path(slot))
        return nil,"Could not write replay file."
    end
    damaged[slot],candidates[slot]=nil,nil
    return slot
end

-- Only mark files known to be corrupt. An unavailable file, a short read or
-- a newer format must never become a bulk deletion candidate.
local function verify(slot,load)
    local file=fileOpen(path(slot),true)
    if not file then return end
    local size=fileGetSize(file)
    local head=size and size>0 and fileRead(file,math.min(size,headerSize))
    local length=size and size-headerSize
    local data=length and length>0 and length<=maxSize and fileRead(file,length)
    fileClose(file)
    if size==0 then return nil,"empty" end
    if not head or #head~=math.min(size,headerSize) then return end
    if not head:match("^DYR1 ") and not head:match("^%s+$") then return end
    if length<=0 then return nil,hash("sha256",head) end
    if not data or #data~=length then return end
    local digest=head:match("^DYR1 %d+ %d+ (%x+)")
    local actual=hash("sha256",data)
    if actual~=digest then return nil,head..actual end
    if not load then return true end
    local clip=fromJSON(data)
    if type(clip)~="table" or clip.version~=1 or type(clip.tracks)~="table"
        or type(clip.duration)~="number" or clip.duration<0 then return end
    local ok,result=pcall(convert,clip,false)
    if ok then return result end
end

function R.loadClip(slot)
    local clip,fingerprint=verify(slot,true)
    damaged[slot]=fingerprint
    return clip
end

function R.deleteClip(slot)
    if not fileDelete(path(slot)) then return false end
    damaged[slot],candidates[slot]=nil,nil
    return true
end

-- One slot per timer tick. Recheck each fingerprint on confirmation so a
-- replay saved in a reused slot cannot be removed by a previous scan.
function R.scanClips(confirm,done)
    if R.scanning then return false end
    R.scanning=true
    if not confirm then candidates={} end
    local slot,count=0,0
    local function step()
        slot=slot+1
        local fingerprint
        if fileExists(path(slot)) then
            local _,bad=verify(slot,false)
            fingerprint=bad
        end
        if confirm then
            if fingerprint and candidates[slot]==fingerprint and R.deleteClip(slot) then
                count=count+1
                fingerprint=nil
            end
        elseif fingerprint then candidates[slot]=fingerprint; count=count+1 end
        damaged[slot]=fingerprint
        if slot<maxSlots then return setTimer(step,100,1) end
        R.scanning=false
        done(count)
    end
    step()
    return true
end
