-- Only server-issued file tokens and GTA bases cross the network. Allocated
-- IDs belong to one client, for one editor session or one run.
DyomMissionModels = {}
local M,A=DyomMissionModels,DyomMissionAssets
local key,catalog,run,loading,lastScan
local slots,requests,assigned={},{},setmetatable({},{__mode="k"})
local localVehicles={}
-- Reverse lookup for a live local model even if the element binding is absent.
local visualModels={}
local slotKey=DyomOptions.modelKey

local function free(slot)
    if slot.rhino then DyomRhino.unregister(slot.id) end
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
    visualModels[slot.id]=nil
    if slot.weapon then DyomWeaponVariants.clear(slot) end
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
    if slot and slot.rhino then DyomRhino.remove(e) end
    if slot and isElement(e) and getElementModel(e)==slot.id then setElementModel(e,slot.base) end
end

function M.release(refresh)
    requests={}
    for e,binding in pairs(localVehicles) do
        if binding.key then
            M.unbindVehicle(e,refresh)
        end
    end
    DyomWeaponVariants.clear()
    for e in pairs(assigned) do restore(e) end
    for _,slot in pairs(slots) do retire(slot) end
    slots={}
end

local function install(dir,base,txd,dff,variant)
    local slot={base=base,weapon=dir=="weapons"}
    if slot.weapon then
        if not DyomWeaponVariants.prepare(slot) then return end
        slot.id=engineRequestModel("object",1337)
        -- an object model keeps one part of the clump: without the muzzle flash that is the gun (dff_strip.lua)
        dff=DyomDff.weaponData(dff)
    else
        slot.id=engineRequestModel(dir=="actors" and "ped" or "vehicle",base)
    end
    if not slot.id then return end
    slot.txd=engineLoadTXD(txd)
    if slot.txd and engineImportTXD(slot.txd,slot.id) then
        if dir=="vehicles" and base==432 then
            slot.rhino=true
            DyomRhino.register(slot.id,variant)
            dff=DyomDff.rhinoData(dff)
        end
        slot.dff=engineLoadDFF(dff)
        if slot.dff and engineReplaceModel(slot.dff,slot.id) then return slot end
    end
    free(slot)
end

-- Carrec and replay vehicles have no server mission tag. Keep their bindings
-- separate from the run, including across MTA stream-out/stream-in.
local function applyLocal(e,binding)
    if not isElement(e) then return end
    local slot=binding.slot or slots[binding.key]
    if not slot or getElementModel(e)~=slot.base then return end
    if slot.rhino then DyomRhino.apply(e,slot.id)
    else setElementModel(e,slot.id) end
end

function M.unbindVehicle(e,keepBinding)
    local binding=localVehicles[e]
    if not binding then return end
    if not keepBinding then localVehicles[e]=nil end
    local slot=binding.slot or slots[binding.key]
    if not slot then return end
    if slot.rhino then DyomRhino.remove(e)
    elseif isElement(e) and getElementModel(e)==slot.id then setElementModel(e,slot.base) end
end

function M.carrecVehicle(e,row)
    if not row.customModel or not isElement(e) then return end
    local k=slotKey("vehicles",row.customModel,row.model)
    localVehicles[e]={key=k}
    if slots[k] then
        slots[k].keep=true
        applyLocal(e,localVehicles[e])
    elseif requests[k] then
        requests[k].keep=true
    elseif catalog then
        for _,item in ipairs(catalog.vehicles) do
            if item.id==row.customModel and not item.error then
                M.load("vehicles",item,row.model,function() end)
                break
            end
        end
    end
end

addEventHandler("onClientElementDestroy",root,function() localVehicles[source]=nil end)

-- A remote player can already have synced data when the local ped or
-- inventory binding is still pending. Resolve only this run's own tags.
local function taggedAppearance(e,weapon)
    if not run or not run.ready then return end
    local tag=getElementData(e,weapon and "dyom:weaponVariant" or "dyom:missionModel",false)
    if type(tag)~="table" or tag[1]~=run.dim then return end
    local k
    if weapon then
        for i=2,#tag do
            local name,id=DyomOptions.weaponVariant(tag[i])
            if id==weapon then k=slotKey("weapons",name,DyomOptions.weaponModel(id)) end
        end
    elseif type(tag[2])=="string" and tag[3]==7 then
        k=slotKey("actors",tag[2],7)
    end
    if k and not run.failed[k] and not run.disabled[k] then return slots[k] end
end

-- Store content-addressed asset tokens once per clip. Never serialize a
-- temporary skin ID, including when a remote player is streaming back in.
function M.captureModel(clip,e,weapon,kind)
    local slot
    if weapon then
        slot=DyomWeaponVariants.heldSlot(e,weapon) or taggedAppearance(e,weapon)
    else
        slot=assigned[e] or visualModels[getElementModel(e)]
        if not slot and (kind=="player" or kind=="ped") then slot=taggedAppearance(e) end
    end
    if not slot or not slot.visual then return end
    clip.models=clip.models or {}
    clip.models[slot.key]=slot.visual
    return slot.key,slot.base
end

-- Resolve only verified cache entries of the right kind. Older recordings
-- stored the vehicle subset under vehicleModels.
function M.replayModel(p,clip,dir,k,base)
    local rows=clip.models or clip.vehicleModels
    local row=type(rows)=="table" and rows[k]
    if type(row)~="table" or type(row.id)~="string" or type(base)~="number"
        or k~=slotKey(dir,row.id,base) then return end
    if dir=="vehicles" then
        if base<400 or base>611 or base%1~=0 then return end
    elseif dir=="actors" then
        if base~=7 then return end
    elseif dir=="weapons" then
        local _,weapon=DyomOptions.weaponVariant(row.id)
        if not weapon or DyomOptions.weaponModel(weapon)~=base then return end
    else return end
    p.modelSlots=p.modelSlots or {}
    if p.modelSlots[k]==nil then
        local txd=A.cached(row.txd,"txd")
        local dff=A.cached(row.dff,"dff")
        local slot=txd and dff and install(dir,base,txd,dff,row.id)
        if slot then
            slot.replay=true
        elseif outputDebugString then
            local reason=txd and dff and "model installation failed" or "missing or invalid cache entry"
            outputDebugString("[DYOM Replay] "..k.." - "..reason,2)
        end
        p.modelSlots[k]=slot or false
    end
    return p.modelSlots[k]
end

function M.replayTank(e,slot)
    localVehicles[e]={slot=slot}
    applyLocal(e,localVehicles[e])
end

function M.releaseReplay(p)
    for _,slot in pairs(p.modelSlots or {}) do
        if slot then retire(slot) end
    end
    p.modelSlots=nil
end

-- Only browser previews are temporary. A placement or an editor/run load
-- promotes the same request to a shared slot, even while it is downloading.
function M.load(dir,row,base,done,preview)
    if not row or row.error or not base then done(nil); return end
    local k=slotKey(dir,row.id,base)
    -- /dyomlegacy may overlay a draft with an unrelated same-named skin.
    if preview=="lobby" then k="lobby:"..k end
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
        if slot then
            slot.key,slot.visual=k,{id=row.id,txd=row.txd,dff=row.dff}
            visualModels[slot.id]=slot
        end
        if slot and dir=="vehicles" then
            for e,binding in pairs(localVehicles) do
                if binding.key==k then slot.keep=true; applyLocal(e,binding) end
            end
        end
        for _,fn in ipairs(request) do fn(slot and slot.id) end
    end
    A.fetch(row.txd,function(txd)
        if requests[k]~=request then return end
        if not txd then return finish() end
        A.fetch(row.dff,function(dff)
            if requests[k]~=request then return end
            finish(dff and install(dir,base,txd,dff,row.id))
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

local previews=setmetatable({},{__mode="k"})
-- A catalogue download can finish after a picker change or cancellation.
local function bindWeapon(element,id,bind)
    previews[element]=id
    local _,weapon=DyomOptions.weaponVariant(id)
    local base=weapon and DyomOptions.weaponModel(weapon)
    local k=base and slotKey("weapons",id,base)
    bind(element,k and slots[k])
    if not k or slots[k] or run or not catalog then return end
    for _,row in ipairs(catalog.weapons) do
        if row.id==id and not row.error then
            M.load("weapons",row,base,function(model)
                if run or previews[element]~=id or not isElement(element) then return end
                if model then bind(element,slots[k])
                else outputChatBox("[DYOM] Could not preview "..id..".",255,190,110) end
            end)
            return
        end
    end
end

function M.previewWeapon(ped,id)
    if run or not isElement(ped) then return end
    bindWeapon(ped,id,DyomWeaponVariants.bind)
end

-- Track ground models too so a shared fallback restores them before freeing the ID.
local function applyPickup(obj,slot)
    if slot and setElementModel(obj,slot.id) then assigned[obj]=slot end
end

function M.pickup(obj,id,base)
    if not isElement(obj) then return end
    restore(obj)
    if base and getElementModel(obj)~=base then setElementModel(obj,base) end
    bindWeapon(obj,id,applyPickup)
end

local function applyWeapon(ped)
    local tag=getElementData(ped,"dyom:weaponVariant",false)
    local state,variants=run,{}
    if type(tag)=="table" and tag[1]==state.dim then
        for i=2,#tag do
            local id,weapon=DyomOptions.weaponVariant(tag[i])
            local k=weapon and slotKey("weapons",id,DyomOptions.weaponModel(weapon))
            if k and not state.failed[k] and slots[k] then
                variants[weapon]={slot=slots[k],failed=function()
                    if state==run and not state.failed[k] then
                        state.failed[k]=true
                        triggerServerEvent("dyom:modelFailed",resourceRoot,state.id,k)
                    end
                end}
            end
        end
    end
    DyomWeaponVariants.bindInventory(ped,variants)
end

function M.base(e)
    local id=getElementModel(e)
    local slot=assigned[e] or visualModels[id]
    return slot and slot.base or id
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
        rows.weapons=rows.weapons or {}
        for _,dir in ipairs({"actors","vehicles","weapons"}) do
            local old=catalog and catalog[dir] or {}
            if #old~=#rows[dir] then changed=true end
            for i,row in ipairs(rows[dir]) do
                local previous=old[i]
                if not previous or previous.id~=row.id or previous.dff~=row.dff or previous.txd~=row.txd
                    or previous.error~=row.error then changed=true end
            end
        end
        if changed then M.release(true) end
        catalog=rows
        if DyomIfp then DyomIfp.catalog(rows.animations) end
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
    local weapons={}
    if m.player.customWeapon then weapons[m.player.customWeapon]=true end
    for _,id in pairs(m.player.equipmentVariants or {}) do weapons[id]=true end
    for _,pk in ipairs(m.pickups or {}) do
        if pk.customWeapon then weapons[pk.customWeapon]=true end
    end
    for _,ped in ipairs(m.peds or {}) do
        if ped.customWeapon then weapons[ped.customWeapon]=true end
    end
    for _,row in ipairs(catalog.weapons) do
        if weapons[row.id] and not row.error then add("weapons",row) end
    end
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
    if kind~="vehicle" then applyWeapon(e) end
    local tag=getElementData(e,"dyom:missionModel",false)
    if type(tag)~="table" or tag[1]~=run.dim or type(tag[2])~="string" then return restore(e) end
    local dir=kind=="vehicle" and "vehicles" or "actors"
    local k=slotKey(dir,tag[2],tag[3])
    local slot=slots[k]
    if assigned[e] and assigned[e]~=slot then restore(e) end
    if not slot or run.failed[k] or getElementModel(e)~=slot.base then return end
    local ok
    if slot.rhino then ok=DyomRhino.apply(e,slot.id)
    else ok=setElementModel(e,slot.id) end
    if ok then
        assigned[e]=slot
    else
        run.failed[k]=true
        outputChatBox("[DYOM] Could not apply model "..tag[2]..".",255,190,110)
        triggerServerEvent("dyom:modelFailed",resourceRoot,run.id,k)
    end
end

addEventHandler("onClientElementStreamIn",root,function()
    if localVehicles[source] then applyLocal(source,localVehicles[source])
    elseif run then apply(source) end
end)
addEventHandler("onClientElementDataChange",root,function(field)
    if field=="dyom:missionModel" or field=="dyom:weaponVariant" then apply(source) end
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
    if DyomIfp then DyomIfp.startRun(visuals.animations) end
    for id,row in pairs(visuals.actors or {}) do jobs[#jobs+1]={"actors",row,7} end
    for _,row in pairs(visuals.weapons or {}) do jobs[#jobs+1]={"weapons",row,row.model} end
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
    local x,y=(w-420)/2,(h-284)/2
    local bytes=state.bytes+state.progress
    dxDrawRectangle(x,y,420,284,tocolor(17,24,39,245),true)
    local function line(t,text,scale)
        dxDrawText(text,x+20,y+t,x+400,y+t+24,tocolor(232,239,255),scale or 1,"default-bold","left","center",true,false,true)
    end
    line(12,"Loading mission assets",1.3)
    for i,dir in ipairs({"audio","images","actors","vehicles","weapons","animations"}) do
        local label=({"Audio","Images","Actor files","Vehicle files","Weapon files","Animations"})[i]
        line(32+21*i,label.."    "..(state.done[dir] or 0).." / "..(state.counts[dir] or 0))
    end
    dxDrawRectangle(x+20,y+193,380,6,tocolor(65,78,101),true)
    dxDrawRectangle(x+20,y+193,380*bytes/math.max(1,state.total),6,tocolor(118,184,255),true)
    line(207,("%.1f / %.1f MiB    %s"):format(bytes/1048576,state.total/1048576,state.label or ""))
    line(238,state.waiting and "Waiting for: "..state.waiting or " ")
end)
