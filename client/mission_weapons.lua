-- Held variants use independent object IDs. Hide the original textures only
-- on the selected ped, leaving other characters and ground pickups untouched.
DyomWeaponVariants={}
local W,D=DyomWeaponVariants,DyomOptions
local targets,shader={},nil
local hide=[[
technique Hide {
    pass P0 {
        ZWriteEnable = FALSE;
        AlphaBlendEnable = TRUE;
        SrcBlend = ZERO;
        DestBlend = ONE;
    }
}
]]

local function detach(ped,t)
    if isElement(t.object) then destroyElement(t.object) end
    if isElement(t.left) then destroyElement(t.left) end
    t.object,t.left=nil,nil
    if isElement(ped) and isElement(shader) then
        for _,name in ipairs(t.hidden or {}) do engineRemoveShaderFromWorldTexture(shader,name,ped) end
    end
    t.hidden=nil
end

function W.bind(ped,slot,failed)
    local old=targets[ped]
    if old and not old.variants and old.slot==slot then return end
    if old then detach(ped,old) end
    targets[ped]=slot and {slot=slot,failed=failed} or nil
end

function W.bindInventory(ped,variants)
    local old=targets[ped]
    if old then detach(ped,old) end
    targets[ped]=next(variants) and {variants=variants} or nil
end

function W.clear(slot)
    for ped,t in pairs(targets) do
        if slot and t.variants then
            for weapon,item in pairs(t.variants) do
                if item.slot==slot then t.variants[weapon]=nil end
            end
            if t.slot==slot then detach(ped,t); t.slot=nil end
            if not next(t.variants) then targets[ped]=nil end
        elseif not slot or slot==t.slot then W.bind(ped,nil) end
    end
    if not slot and isElement(shader) then destroyElement(shader); shader=nil end
end

function W.prepare(slot)
    if not isElement(shader) then shader=dxCreateShader(hide,1000,0,false,"ped") end
    slot.textures=engineGetModelTextureNames(slot.base)
    return isElement(shader) and slot.textures and #slot.textures>0
end

local function createVisual(ped,slot)
    local obj=createObject(slot.id,getElementPosition(ped))
    if not obj then return end
    setElementCollisionsEnabled(obj,false)
    setElementDoubleSided(obj,true)
    setElementAlpha(obj,0)
    return obj
end

local function position(ped,obj,matrix)
    local dim,int,alpha=getElementDimension(ped),getElementInterior(ped),getElementAlpha(ped)
    if getElementDimension(obj)~=dim then setElementDimension(obj,dim) end
    if getElementInterior(obj)~=int then setElementInterior(obj,int) end
    if getElementAlpha(obj)~=alpha then setElementAlpha(obj,alpha) end
    return setElementMatrix(obj,matrix)
end

local function attach(ped,t)
    t.object,t.hidden=createVisual(ped,t.slot),{}
    if not t.object then return false end
    for _,name in ipairs(t.slot.textures) do
        if not engineApplyShaderToWorldTexture(shader,name,ped) then return false end
        t.hidden[#t.hidden+1]=name
    end
    return true
end

local function update(ped,t)
    local weapon=getPedWeapon(ped)
    if t.variants then
        local item=t.variants[weapon]
        local slot=item and item.slot
        if slot~=t.slot then
            detach(ped,t)
            t.slot,t.failed=slot,item and item.failed
        end
        if not slot then return true end
    end
    local matrix=D.weaponModel(weapon)==t.slot.base and getElementBoneMatrix(ped,24)
    if not matrix then
        if t.object then detach(ped,t) end
        return true
    end
    if not isElement(t.object) and not attach(ped,t) then return false end
    if not position(ped,t.object,matrix) then return false end

    local stat=D.dualStats[weapon]
    local left=stat and getPedStat(ped,stat)>=1000 and getElementBoneMatrix(ped,34)
    if left then
        if not isElement(t.left) then t.left=createVisual(ped,t.slot) end
        -- The left hand's local Y and Z axes are reversed.
        for axis=2,3 do
            for i=1,3 do left[axis][i]=-left[axis][i] end
        end
        return t.left and position(ped,t.left,left)
    elseif isElement(t.left) then
        destroyElement(t.left)
        t.left=nil
    end
    return true
end

addEventHandler("onClientPedsProcessed",root,function()
    for ped,t in pairs(targets) do
        if not isElement(ped) or not isElementStreamedIn(ped) or isPedDead(ped)
            or ped==localPlayer and dyomGunnerActive then
            if t.object then detach(ped,t) end
        elseif not update(ped,t) then
            if t.failed then t.failed() end
            if t.variants then
                t.variants[getPedWeapon(ped)]=nil
                detach(ped,t)
                t.slot=nil
            else W.bind(ped,nil) end
        end
    end
end)

addEventHandler("onClientElementDestroy",root,function()
    if targets[source] then W.bind(source,nil) end
end)

-- The player menu indexes by GUI row (zero-based), the actor form by Lua
-- array position. Keep the variant separate from the numeric gameplay ID.
function W.menu(control,base,variant,offset)
    local values,names,selected={},{},nil
    guiComboBoxClear(control)
    local function add(label,id,name)
        local index=guiComboBoxAddItem(control,label)
        values[index+offset],names[index]=id,name
        if id==base and name==variant then selected=index end
    end
    local rows=DyomMissionModels.rows("weapons")
    add("Unarmed",0)
    for id=1,46 do
        local label=D.weaponModel(id) and getWeaponNameFromID(id)
        if label then
            add(label,id)
            for _,row in ipairs(rows) do
                if row.weapon==id and not row.error then add(label.." / "..row.name,id,row.id) end
            end
        end
    end
    -- Opening a mission can precede its catalogue. Never discard a saved
    -- selection while waiting for the server or fixing a missing file.
    if variant and not selected then add(variant.." (unavailable)",base,variant) end
    guiComboBoxSetSelected(control,selected or 0)
    return values,names
end
