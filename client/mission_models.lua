-- Only server-issued file tokens and GTA bases cross the network. Allocated
-- IDs belong to one client, for one editor session or one run.
DyomMissionModels = {}
local M,A=DyomMissionModels,DyomMissionAssets
local key,catalog,run,loading,lastScan
local slots,requests,assigned={},{},setmetatable({},{__mode="k"})
local function slotKey(dir,id,base)
    return dir..":"..tostring(base)..":"..id
end

local function free(slot)
    if slot.id then engineRestoreModel(slot.id) end
    if isElement(slot.dff) then destroyElement(slot.dff) end
    if isElement(slot.txd) then destroyElement(slot.txd) end
    if slot.id then engineFreeModel(slot.id) end
end

local function restore(e)
    local slot=assigned[e]
    assigned[e]=nil
    if slot and isElement(e) and getElementModel(e)==slot.id then setElementModel(e,slot.base) end
end

function M.release()
    requests={}
    for e in pairs(assigned) do restore(e) end
    for _,slot in pairs(slots) do free(slot) end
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

function M.load(dir,row,base,done)
    if not row or row.error or not base then return done(nil) end
    local k=slotKey(dir,row.id,base)
    if slots[k] then return done(slots[k].id) end
    if requests[k] then table.insert(requests[k],done); return end
    local callbacks={done}
    requests[k]=callbacks
    local function finish(slot)
        if requests[k]~=callbacks then return end
        requests[k],slots[k]=nil,slot
        for _,fn in ipairs(callbacks) do fn(slot and slot.id) end
    end
    A.fetch(row.txd,function(txd)
        if requests[k]~=callbacks then return end
        if not txd then return finish() end
        A.fetch(row.dff,function(dff)
            if requests[k]~=callbacks then return end
            finish(dff and install(dir,base,txd,dff))
        end)
    end)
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
        if not run then M.release() end
        key,catalog,lastScan=id,nil,nil
    end
    if id then M.scan(false) end
end

function M.scan(refresh)
    if not key then return false end
    local now=getTickCount()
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
            if not row.model and engineGetModelIDFromName then
                local base=engineGetModelIDFromName(row.id)
                if base and base>=400 and base<=611 then row.model=base end
            end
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
        if slots[k] or wanted[k] then return end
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
    if not run or not isElement(e) then return end
    local kind=getElementType(e)
    if kind~="player" and kind~="ped" and kind~="vehicle" then return end
    local tag=getElementData(e,"dyom:missionModel",false)
    if type(tag)~="table" or tag[1]~=run.dim or type(tag[2])~="string" then return restore(e) end
    local dir=kind=="vehicle" and "vehicles" or "actors"
    local slot=slots[slotKey(dir,tag[2],tag[3])]
    if not slot or getElementModel(e)==slot.id then return end
    if getElementModel(e)==slot.base and setElementModel(e,slot.id) then assigned[e]=slot end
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
            M.load(job[1],job[2],job[3],function(model)
                if not model then outputChatBox("[DYOM] Using GTA model for "..job[2].name,255,190,110) end
                setTimer(step,50,1,i+1)
            end)
            return
        end
        -- Also covers a guest joining a world that already exists.
        if #jobs>0 then
            for _,kind in ipairs({"player","ped","vehicle"}) do
                for _,e in ipairs(getElementsByType(kind,root,true)) do apply(e) end
            end
        end
        if state.wait then
            state.label="Waiting for players..."
            triggerServerEvent("dyom:runAssetsReady",resourceRoot,state.dim)
        else loading=nil end
    end
    step(1)
end

addEvent("dyom:runAssets",true)
addEventHandler("dyom:runAssets",resourceRoot,function(dim,files,visuals,wait)
    local state={dim=dim,wait=wait,total=0,bytes=0,progress=0,counts={},done={}}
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
            if not path then outputChatBox("[DYOM] File unavailable: "..file.name,255,190,110) end
            state.done[file.dir]=(state.done[file.dir] or 0)+1
            state.bytes,state.progress=state.bytes+file.size,0
            if i%12==0 then setTimer(nextFile,50,1,i+1) else nextFile(i+1) end
        end,function(bytes) state.progress=bytes end)
    end
    nextFile(1)
end)
addEvent("dyom:assetsWaiting",true)
addEventHandler("dyom:assetsWaiting",resourceRoot,function(dim,names)
    if loading and loading.dim==dim then loading.waiting=table.concat(names,", ") end
end)
addEvent("dyom:assetsReady",true)
addEventHandler("dyom:assetsReady",resourceRoot,function(dim)
    if loading and loading.dim==dim then loading=nil end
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
