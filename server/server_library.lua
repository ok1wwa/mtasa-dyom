DyomLibrary = {}
local L = DyomLibrary
local main = "mission_library_v2.json"
local backup = main .. ".recovery"
local blocked

-- Preserve the existing byte limit without splitting a multibyte character.
function L.truncate(s,limit)
    while limit>0 and s:byte(limit+1) and s:byte(limit+1)>=128 and s:byte(limit+1)<192 do
        limit=limit-1
    end
    return s:sub(1,limit)
end

local function tagsOf(raw)
    if type(raw)~="table" then return end
    local tags,seen={},{}
    for i,tag in pairs(raw) do
        if type(i)~="number" or i%1~=0 or i<1 or i>3 or type(tag)~="string" or seen[tag] then return end
        local valid=false
        for _,name in ipairs(DyomOptions.genres) do if name==tag then valid=true; break end end
        if not valid then return end
        seen[tag]=true
        tags[i]=tag
    end
    if tags[3] and not tags[2] or tags[2] and not tags[1] then return end
    return tags
end

local function validReview(rating,body)
    if type(rating)~="number" or rating%1~=0 or rating<1 or rating>5 then return false end
    if type(body)~="string" or #body>1600 or body:find("[%z\1-\9\11-\12\14-\31\127]") then return false end
    local n=utf8.len(body)
    return n and n<=400
end

-- A parseable but damaged index must go through the same recovery path
-- as malformed JSON, before its fields reach the browser or a write.
local function validMetadata(row)
    if row.authorless~=nil and type(row.authorless)~="boolean" then return false end
    if row.tags~=nil and not tagsOf(row.tags) then return false end
    if row.published~=nil and type(row.published)~="boolean" then return false end
    if row.completed~=nil and type(row.completed)~="boolean" then return false end
    if row.created~=nil and type(row.created)~="number" then return false end
    if row.publishedAt~=nil and type(row.publishedAt)~="number" then return false end
    if row.reviews==nil then return true end
    if type(row.reviews)~="table" then return false end
    local count=0
    for i,v in pairs(row.reviews) do
        if type(i)~="number" or i%1~=0 or i<1 or i>#row.reviews or type(v)~="table"
            or type(v.author)~="string" or not validReview(v.rating,v.text) then return false end
        count=count+1
    end
    return count==#row.reviews
end

local function decode(raw)
    if type(raw)~="string" then return end
    local index=fromJSON(raw)
    if type(index)~="table" then return end
    for key,row in pairs(index) do
        if type(key)~="string" or type(row)~="table" then return end
        if not row.hiddenLegacy and (type(row.name)~="string" or type(row.author)~="string" or not validMetadata(row)) then return end
    end
    return index
end

function L.load(read)
    local exists=fileExists(main) or fileExists(main..".bak")
    local raw=read(main)
    local index=decode(raw)
    if not index then
        local copy=read(main..".bak") or false
        if not decode(copy) then copy=read(backup) end
        index=decode(copy)
        if index then
            if raw and not DyomPackages.write(main..".damaged",raw) then
                outputServerLog("[DYOM] Could not archive damaged index.")
            elseif DyomPackages.write(main,copy) then
                outputServerLog("[DYOM] Restored the mission library from backup.")
            end
        elseif not exists and not fileExists(backup) and not fileExists(backup..".bak") then
            index=decode(read("index.json"))
            if not index and not fileExists("index.json") then index={} end
        end
    elseif not fileExists(backup) then
        DyomPackages.write(backup,raw)
    end
    if not index and not blocked then
        outputServerLog("[DYOM] Invalid mission index. Writes blocked. Restore a backup or run dyomrebuild in the server console.")
    end
    blocked=not index
    return index or {},blocked
end

function L.save(index)
    if blocked then return false end
    local raw=toJSON(index,false,"spaces")
    if not decode(raw) or not DyomPackages.write(main,raw) then return false end
    if not DyomPackages.write(backup,raw) then outputServerLog("[DYOM] Could not update mission library backup.") end
    return true
end

function L.rebuild(read,scan)
    local _,damaged=L.load(read)
    if not damaged then return scan() end
    if type(pathListDir("missions"))~="table" then return {},0,0,"Missions directory unavailable." end
    for _,path in ipairs({main,main..".bak",backup}) do
        if fileExists(path) then
            local raw=read(path)
            if not raw or not DyomPackages.write(path..".damaged",raw) then return {},0,0,"Could not archive "..path end
        end
    end
    blocked=false
    local index,count,skipped,err=scan(decode(read("index.json")) or {})
    blocked=err~=nil
    return index,count,skipped,err
end

-- Publication and reviews belong to the server's library entry, never to an
-- uploaded mission, a downloaded ZIP or a client's editable mission table.
function L.imported(m,author,file,folder)
    return {name=m.name,author=author~="" and author or "External",authorless=author=="",
        objectives=#m.objectives,file=file,folder=folder}
end

local function authorless(info)
    -- Older indexes used "External" as the display name for server imports.
    if info.authorless~=nil then return info.authorless end
    return info.author=="External" and not info.managed and (info.folder~=nil or info.file~=nil)
end

function L.owns(info,account)
    return account~=nil and info.author==account and not authorless(info)
end

function L.public(info)
    return info.published==true or info.published==nil and authorless(info)
end

function L.visible(info,account)
    return type(info)=="table" and not info.hiddenLegacy and not info.missing and (L.public(info) or L.owns(info,account))
end

function L.saved(m,folder,old)
    return {name=m.name,author=m.author,objectives=#m.objectives,folder=folder,managed=true,
        authorless=old and authorless(old),published=old and L.public(old) or false, tags=old and old.tags, reviews=old and old.reviews,
        created=old and old.created or getRealTime().timestamp, publishedAt=old and old.publishedAt, completed=old and old.completed}
end

-- The author has finished the mission once. Missions published before this was asked for count as finished.
function L.completed(info)
    return info.completed==true or info.publishedAt~=nil or L.public(info)
end

function L.describe(row,info)
    local votes=info.reviews or {}
    local sum=0
    for _,vote in ipairs(votes) do sum=sum+vote.rating end
    row.rating,row.votes=#votes>0 and sum/#votes or 0,#votes
    row.published,row.tags,row.created=L.public(info),info.tags or {},info.publishedAt or info.created or 0
    row.completed=L.completed(info)
end

local function review(info,author,rating,body)
    if not validReview(rating,body) then return false end
    local votes=info.reviews or {}
    for i,v in ipairs(votes) do
        if v.author==author then table.remove(votes,i); break end
    end
    table.insert(votes,1,{author=author,rating=rating,text=body:gsub("\r\n?","\n"):match("^%s*(.-)%s*$"),
        created=getRealTime().timestamp})
    info.reviews=votes
    return true
end

function L.install(api)
    local writes=setmetatable({},{__mode="k"})
    local function respond(p,key,status)
        triggerClientEvent(p,"dyom:libraryResult",resourceRoot,key,status)
    end
    local function lookup(p,key)
        if not api.valid(key) or api.occupied(p) then return end
        local account=api.account(p)
        if not account then return end
        local index=api.load()
        local info=index[key]
        if not L.visible(info,account) then return end
        return info,account,index
    end
    -- Only fetch the selected mission's description and one page of reviews.
    addEvent("dyom:missionDetails",true)
    DyomGame.on("dyom:missionDetails",resourceRoot,function(key,page)
        local p=client
        if not api.valid(key) then return end
        local info,account=lookup(p,key)
        if not info then return respond(p,key,"unavailable") end
        local reviews=info.reviews or {}
        local pages=math.max(1,math.ceil(#reviews/4))
        if type(page)~="number" or page%1~=0 or page<1 or page>pages then page=1 end
        local data={page=page,pages=pages,reviews={}}
        if page==1 then
            data.description=api.description(api.path(info,key))
            if not data.description then return respond(p,key,"unavailable") end
        end
        for i=4*page-3,4*page do
            if reviews[i] then table.insert(data.reviews,reviews[i]) end
        end
        for _,vote in ipairs(reviews) do if vote.author==account then data.mine=vote; break end end
        triggerClientEvent(p,"dyom:missionDetails",resourceRoot,key,data)
    end)
    local function change(name,apply)
        addEvent(name,true)
        DyomGame.on(name,resourceRoot,function(key,...)
            local p=client
            if not api.valid(key) then return end
            local now=getTickCount()
            if writes[p] and (now-writes[p])%4294967296<500 then return respond(p,key,"wait") end
            local info,account,index=lookup(p,key)
            if not info then return respond(p,key,"unavailable") end
            local wasPublic=L.public(info)
            local status,refused=apply(info,account,key,...)
            if not status then return respond(p,key,refused or "invalid") end
            writes[p]=now
            if not L.save(index) then return respond(p,key,"failed") end
            if status=="private" and wasPublic then api.withdraw(key,info,true) end
            api.send(p,index,"dyom:homeList")
            respond(p,key,status)
        end)
    end
    change("dyom:publish",function(info,author,key,publish,raw)
        if not L.owns(info,author) or type(publish)~="boolean" then return end
        local tags=tagsOf(raw)
        if not tags then return end
        if publish and not L.public(info) then
            -- the checklist of the publication page (gamemode/library.lua)
            if not tags[1] or not L.completed(info) then return nil,"checklist" end
            local text=api.description(api.path(info,key))
            if type(text)~="string" or not text:find("%S") then return nil,"checklist" end
            info.publishedAt=getRealTime().timestamp
        end
        info.tags,info.published=tags,publish
        return publish and "published" or "private"
    end)
    -- a run that reached the end, from the first objective and without skipping any: true when it was the author's first
    function L.finished(key,players)
        local index=api.valid(key) and api.load()
        local info=index and index[key]
        if type(info)~="table" or info.hiddenLegacy or info.missing or L.completed(info) then return false end
        for _,p in ipairs(players) do
            if isElement(p) and L.owns(info,api.account(p)) then
                info.completed=true
                return L.save(index),p
            end
        end
        return false
    end
    change("dyom:review",function(info,author,_,rating,body)
        if L.public(info) and review(info,author,rating,body) then return "reviewed" end
    end)
end
