-- Only server-issued file tokens and GTA bases cross the network. Allocated
-- IDs belong to one client, for one editor session or one run.
DyomMissionModels = {}
local M,A=DyomMissionModels,DyomMissionAssets
local key,catalog,run,loading,lastScan
local slots,requests,assigned={},{},setmetatable({},{__mode="k"})
local slotKey=DyomOptions.modelKey

local function free(slot)
    if slot.id then engineRestoreModel(slot.id) end
    if isElement(slot.dff) then destroyElement(slot.dff) end
    if isElement(slot.txd) then destroyElement(slot.txd) end
    if slot.id then engineFreeModel(slot.id) end
end

-- destroyElement defers native deletion. Keep each ID and both resources
-- alive through a full client frame (including when F7 closes the editor).
-- A new load always gets a different ID while the previous one is retiring.
local retiring={}
local function retire(slot)
    retiring[slot.id]=slot
    slot.frames=2
end

addEventHandler("onClientPreRender",root,function()
    if not next(retiring) then return end
    local ready={}
    for id,slot in pairs(retiring) do
        slot.frames=slot.frames-1
        if slot.frames<=0 then ready[id]=slot end
    end
    if not next(ready) then return end
    -- A portrait, placement or workshop preview may outlive its catalogue.
    -- Detach remaining users, then give native deletion another full frame.
    for _,kind in ipairs({"player","ped","vehicle"}) do
        for _,e in ipairs(getElementsByType(kind)) do
            local slot=retiring[getElementModel(e)]
            if slot then
                setElementModel(e,slot.base)
                slot.frames,ready[slot.id]=2,nil
            end
        end
    end
    for id,slot in pairs(ready) do
        retiring[id]=nil
        free(slot)
    end
end)

local function restore(e)
    local slot=assigned[e]
    assigned[e]=nil
    if slot and isElement(e) and getElementModel(e)==slot.id then setElementModel(e,slot.base) end
end

function M.release()
    requests={}
    for e in pairs(assigned) do restore(e) end
    for _,slot in pairs(slots) do retire(slot) end
    slots={}
end

local function install(dir,base,txd,dff)
    local slot={base=base}
    slot.id=engineRequestModel(dir=="actors" and "ped" or "vehicle",base)
    if not slot.id then return end
    slot.txd=engineLoadTXD(txd)
    if slot.txd and engineImportTXD(slot.txd,slot.id) then
        slot.dff=engineLoadDFF(dff)
        if slot.dff and engineReplaceModel(slot.dff,slot.id) then return slot end
    end
    free(slot)
end

-- Only browser previews are temporary. A placement or an editor/run load
-- promotes the same request to a shared slot, even while it is downloading.
function M.load(dir,row,base,done,preview)
    if not row or row.error or not base then done(nil); return end
    local k=slotKey(dir,row.id,base)
    if slots[k] then
        if not preview then slots[k].keep=true end
        done(slots[k].id)
        return
    end
    local request=requests[k]
    if request then
        if not preview then request.keep=true end
        table.insert(request,done)
        return
    end
    request={done,keep=not preview}
    requests[k]=request
    local function finish(slot)
        if requests[k]~=request then return end
        requests[k],slots[k],request.slot=nil,slot,slot
        for _,fn in ipairs(request) do fn(slot and slot.id) end
    end
    A.fetch(row.txd,function(txd)
        if requests[k]~=request then return end
        if not txd then return finish() end
        A.fetch(row.dff,function(dff)
            if requests[k]~=request then return end
            finish(dff and install(dir,base,txd,dff))
        end)
    end)
    if preview then
        return function(keep)
            if keep or request.keep then return end
            if requests[k]==request then requests[k]=nil end
            local slot=request.slot
            if slot and slots[k]==slot and not slot.keep then
                slots[k]=nil
                retire(slot)
            end
        end
    end
end

function M.id(dir,base,name)
    local slot=name and slots[slotKey(dir,name,base)]
    return slot and slot.id or base
end

function M.base(e)
    return assigned[e] and assigned[e].base or getElementModel(e)
end

-- Keep the editor catalogue across a test run, but never share its model
-- allocations with a running mission (even if names happen to match).
function M.setMission(id)
    if key~=id then
        if isTimer(M.deferred) then killTimer(M.deferred); M.deferred=nil end
        if not run then M.release() end
        key,catalog,lastScan=id,nil,nil
    end
    if id then M.scan(false) end
end

function M.scan(refresh)
    if not key then return false end
    local now=getTickCount()
    if not refresh and catalog and lastScan and (now-lastScan)%4294967296<5000 then return true end
    if lastScan and (now-lastScan)%4294967296<900 then
        if refresh and not isTimer(M.deferred) then
            M.deferred=setTimer(function()
                M.deferred=nil
                if not run then M.scan(true) end
            end,950,1)
        end
        return true
    end
    lastScan=now
    triggerServerEvent("dyom:scanVisuals",resourceRoot,key,refresh)
    return true
end

function M.rows(dir)
    if not key then return {},"Save this mission in a folder first." end
    if not catalog then return {},"Reading mission files..." end
    return catalog[dir]
end

-- Looking up arbitrary file names with engineGetModelIDFromName logs
-- errors in MTA. Instead index known GTA vehicle names once.
local vehicleBases={}
if engineGetModelNameFromID then
    for base=400,611 do
        local name=engineGetModelNameFromID(base)
        if name then vehicleBases[name:lower()]=base end
    end
end

addEvent("dyom:visualCatalog",true)
addEventHandler("dyom:visualCatalog",resourceRoot,function(id,rows,reason)
    if key~=id or run then return end
    if rows then
        -- Keep live previews intact on a no-op refresh. Changed files have
        -- new tokens even when their names stayed the same.
        local changed=not catalog
        for _,dir in ipairs({"actors","vehicles"}) do
            local old=catalog and catalog[dir] or {}
            if #old~=#rows[dir] then changed=true end
            for i,row in ipairs(rows[dir]) do
                local previous=old[i]
                if not previous or previous.id~=row.id or previous.dff~=row.dff or previous.txd~=row.txd
                    or previous.error~=row.error then changed=true end
            end
        end
        if changed then M.release() end
        catalog=rows
        for _,row in ipairs(rows.vehicles) do
            if not row.model then row.model=vehicleBases[row.id] end
        end
    end
    triggerEvent("dyom:visualsChanged",resourceRoot,reason)
end)

function M.prepareEditor(m,changed)
    if run or not catalog then return end
    local wanted={}
    local function add(dir,row)
        if not row or not row.customModel then return end
        local base=row.model or row.skin
        local k=slotKey(dir,row.customModel,base)
        if slots[k] then slots[k].keep=true; return end
        if wanted[k] then return end
        for _,item in ipairs(catalog[dir]) do
            if item.id==row.customModel and not item.error then
                wanted[k]={dir,item,base}
                break
            end
        end
    end
    add("actors",m.player)
    for _,row in ipairs(m.peds or {}) do add("actors",row) end
    for _,row in ipairs(m.vehicles or {}) do add("vehicles",row) end
    local count=0
    for _ in pairs(wanted) do count=count+1 end
    if count==0 then return changed() end
    for _,item in pairs(wanted) do
        M.load(item[1],item[2],item[3],function()
            count=count-1
            if count==0 then changed() end
        end)
    end
end

local function apply(e)
    if not run or not run.ready or not isElement(e) then return end
    local kind=getElementType(e)
    if kind~="player" and kind~="ped" and kind~="vehicle" then return end
    local tag=getElementData(e,"dyom:missionModel",false)
    if type(tag)~="table" or tag[1]~=run.dim or type(tag[2])~="string" then return restore(e) end
    local dir=kind=="vehicle" and "vehicles" or "actors"
    local k=slotKey(dir,tag[2],tag[3])
    local slot=slots[k]
    if assigned[e] and assigned[e]~=slot then restore(e) end
    if not slot or run.failed[k] or getElementModel(e)~=slot.base then return end
    if setElementModel(e,slot.id) then
        assigned[e]=slot
    else
        run.failed[k]=true
        outputChatBox("[DYOM] Could not apply model "..tag[2]..".",255,190,110)
        triggerServerEvent("dyom:modelFailed",resourceRoot,run.id,k)
    end
end

addEventHandler("onClientElementStreamIn",root,function() if run then apply(source) end end)
addEventHandler("onClientElementDataChange",root,function(field)
    if field=="dyom:missionModel" then apply(source) end
end)
addEventHandler("onClientPlayerSpawn",root,function() apply(source) end)

local function finishRun()
    run,loading=nil,nil
    M.release()
end
for _,event in ipairs({"dyom:started","dyom:ended"}) do
    addEvent(event,true)
    addEventHandler(event,resourceRoot,finishRun,true,"high")
end
addEventHandler("onClientResourceStop",resourceRoot,finishRun)

local function loadModels(state,visuals)
    local jobs={}
    for id,row in pairs(visuals.actors or {}) do jobs[#jobs+1]={"actors",row,7} end
    for id,row in pairs(visuals.vehicles or {}) do
        for base in pairs(row.bases) do jobs[#jobs+1]={"vehicles",row,tonumber(base)} end
    end
    local function step(i)
        if run~=state then return end
        local job=jobs[i]
        if job then
            state.label="Loading "..job[2].name
            local function complete(model)
                if not model then state.failed[slotKey(job[1],job[2].id,job[3])]=true end
                setTimer(step,50,1,i+1)
            end
            if state.missing[job[2].txd] or state.missing[job[2].dff] then return complete() end
            M.load(job[1],job[2],job[3],complete)
            return
        end
        state.label="Waiting for players..."
        state.loaded=true
        triggerServerEvent("dyom:runAssetsReady",resourceRoot,state.id,state.failed,state.ticket)
    end
    step(1)
end

addEvent("dyom:runAssets",true)
addEventHandler("dyom:runAssets",resourceRoot,function(dim,files,visuals,id,ticket)
    local state={dim=dim,id=id,ticket=ticket,failed={},disabled={},missing={},total=0,bytes=0,progress=0,counts={},done={}}
    run,loading=state,state
    for _,file in ipairs(files) do
        state.total=state.total+file.size
        state.counts[file.dir]=(state.counts[file.dir] or 0)+1
    end
    local function nextFile(i)
        if run~=state then return end
        local file=files[i]
        if not file then return loadModels(state,visuals) end
        state.label=file.name
        A.fetch(file.token,function(path)
            if run~=state then return end
            if not path then
                state.missing[file.token]=true
                outputChatBox("[DYOM] File unavailable: "..file.name,255,190,110)
            end
            state.done[file.dir]=(state.done[file.dir] or 0)+1
            state.bytes,state.progress=state.bytes+file.size,0
            if i%12==0 then setTimer(nextFile,50,1,i+1) else nextFile(i+1) end
        end,function(bytes) state.progress=bytes end)
    end
    nextFile(1)
end)
addEvent("dyom:assetsWaiting",true)
addEventHandler("dyom:assetsWaiting",resourceRoot,function(id,names)
    if loading and loading.id==id then loading.waiting=table.concat(names,", ") end
end)

local function fallback(id,keys)
    if not run or run.id~=id then return end
    for k in pairs(keys) do
        if not run.disabled[k] then
            run.disabled[k]=true
            local slot=slots[k]
            if slot then
                slots[k]=nil
                for e,used in pairs(assigned) do if used==slot then restore(e) end end
                retire(slot)
            end
            local base,name=k:match("^[^:]+:(%d+):(.+)$")
            outputChatBox(("[DYOM] All players will see %s as GTA model %s."):format(name,base),255,190,110)
        end
    end
end
addEvent("dyom:modelFallbacks",true)
addEventHandler("dyom:modelFallbacks",resourceRoot,fallback)
addEvent("dyom:assetsReady",true)
addEventHandler("dyom:assetsReady",resourceRoot,function(id,keys)
    if not loading or loading.id~=id or not loading.loaded then return end
    fallback(id,keys)
    loading,run.ready=nil,true
    -- A returning player can already have streamed-in mission entities.
    if next(slots) then
        for _,kind in ipairs({"player","ped","vehicle"}) do
            for _,e in ipairs(getElementsByType(kind,root,true)) do apply(e) end
        end
    end
end)

addEventHandler("onClientRender",root,function()
    local state=loading
    if not state then return end
    local w,h=guiGetScreenSize()
    local x,y=(w-420)/2,(h-242)/2
    local bytes=state.bytes+state.progress
    dxDrawRectangle(x,y,420,242,tocolor(17,24,39,245),true)
    local function line(t,text,scale)
        dxDrawText(text,x+20,y+t,x+400,y+t+24,tocolor(232,239,255),scale or 1,"default-bold","left","center",true,false,true)
    end
    line(12,"Loading mission assets",1.3)
    for i,dir in ipairs({"audio","images","actors","vehicles"}) do
        local label=({"Audio","Images","Actor files","Vehicle files"})[i]
        line(32+21*i,label.."    "..(state.done[dir] or 0).." / "..(state.counts[dir] or 0))
    end
    dxDrawRectangle(x+20,y+151,380,6,tocolor(65,78,101),true)
    dxDrawRectangle(x+20,y+151,380*bytes/math.max(1,state.total),6,tocolor(118,184,255),true)
    line(165,("%.1f / %.1f MiB    %s"):format(bytes/1048576,state.total/1048576,state.label or ""))
    line(196,state.waiting and "Waiting for: "..state.waiting or " ")
end)
