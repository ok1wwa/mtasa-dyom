-- Held variants use independent object IDs. Hide the original textures only
-- on the selected ped, leaving other characters and ground pickups untouched.
DyomWeaponVariants={}
local W,D=DyomWeaponVariants,DyomOptions
local targets,stock,shader={},{},nil
-- The recorder needs the selected inventory entry even before the next
-- bone update. Hand props are transient, never independent replay tracks.
local handProps=setmetatable({},{__mode="k"})
function W.isHandProp(e)
    return handProps[e]
end

function W.heldSlot(ped,weapon)
    local target=targets[ped]
    local item=target and target.variants and target.variants[weapon]
    return item and item.slot
end

local hide=[[
technique Hide {
    pass P0 {
        ZWriteEnable = FALSE;
        AlphaTestEnable = TRUE;
        AlphaFunc = NEVER;
        ColorWriteEnable = 0;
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
    if not slot then
        for ped,t in pairs(stock) do detach(ped,t); stock[ped]=nil end
    end
    for ped,t in pairs(targets) do
        if slot and t.variants then
            for weapon,item in pairs(t.variants) do
                if item.slot==slot then t.variants[weapon]=nil end
            end
            if t.slot==slot then detach(ped,t); t.slot=nil end
            if not next(t.variants) then targets[ped]=nil end
        elseif (slot and slot==t.slot) or (not slot and not (t.slot and t.slot.replay)) then
            W.bind(ped,nil)
        end
    end
    if not next(targets) and not next(stock) and isElement(shader) then destroyElement(shader); shader=nil end
end

function W.prepare(slot)
    if not isElement(shader) then shader=dxCreateShader(hide,1000,0,false,"ped") end
    slot.textures=engineGetModelTextureNames(slot.base)
    return isElement(shader) and slot.textures and #slot.textures>0
end

local function createVisual(ped,slot)
    local obj=createObject(slot.id,getElementPosition(ped))
    if not obj then return end
    handProps[obj]=true
    setElementCollisionsEnabled(obj,false)
    setElementFrozen(obj,true)
    setElementAlpha(obj,0)
    return obj
end

-- Animated bones can carry scale and shear. Only copy a rigid transform
-- to the independent object. A collapsed bone should show the native model.
local function normalize(v)
    local length=math.sqrt(v[1]^2+v[2]^2+v[3]^2)
    if not (length>1e-6 and length<math.huge) then return false end
    for i=1,3 do v[i]=v[i]/length end
    v[4]=0
    return true
end

local function handMatrix(ped,bone)
    local m=getElementBoneMatrix(ped,bone)
    if not m then return end
    local x,y,z,p=m[1],m[2],m[3],m[4]
    for i=1,3 do if not (math.abs(p[i])<math.huge) then return end end
    if not normalize(x) then return end
    local dot=x[1]*y[1]+x[2]*y[2]+x[3]*y[3]
    for i=1,3 do y[i]=y[i]-dot*x[i] end
    if not normalize(y) then return end
    z[1],z[2],z[3]=x[2]*y[3]-x[3]*y[2],x[3]*y[1]-x[1]*y[3],x[1]*y[2]-x[2]*y[1]
    z[4],p[4]=0,1
    return m
end

local function position(ped,obj,matrix)
    local dim,int,alpha=getElementDimension(ped),getElementInterior(ped),getElementAlpha(ped)
    if ped==localPlayer and dyomGunnerActive and getPedWeapon(ped)==30 then alpha=255 end
    if getElementDimension(obj)~=dim then setElementDimension(obj,dim) end
    if getElementInterior(obj)~=int then setElementInterior(obj,int) end
    if getElementAlpha(obj)~=alpha then setElementAlpha(obj,alpha) end
    return setElementMatrix(obj,matrix)
end

local function attach(ped,t)
    if (not isElement(shader) or not t.slot.textures) and not W.prepare(t.slot) then return false end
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
    local matrix=D.weaponModel(weapon)==t.slot.base and handMatrix(ped,24)
    if not matrix then
        if t.object then detach(ped,t) end
        return true
    end
    if not isElement(t.object) and not attach(ped,t) then return false end
    if not position(ped,t.object,matrix) then return false end

    local stat=D.dualStats[weapon]
    local left=stat and getPedStat(ped,stat)>=1000 and handMatrix(ped,34)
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

-- GTA can omit the native rifle while leaning out of a window. Use the same
-- bone and per-ped texture mask as mission variants, without replacing model 355.
local rifle={base=355,id=355}
local function showRifle(ped)
    if not isElementStreamedIn(ped) or isPedDead(ped) or getPedWeapon(ped)~=30 then return false end
    if not (ped==localPlayer and dyomGunnerActive or isPedDoingGangDriveby(ped)) then return false end
    local t=targets[ped]
    return not t or t.variants and not t.variants[30]
end

function W.trackRifle(ped)
    if not stock[ped] and showRifle(ped) and (isElement(shader) and rifle.textures or W.prepare(rifle)) then
        stock[ped]={slot=rifle}
    end
end

addEventHandler("onClientPedsProcessed",root,function()
    if localPlayer then W.trackRifle(localPlayer) end
    for ped,t in pairs(stock) do
        if not isElement(ped) or not showRifle(ped) or not update(ped,t) then
            detach(ped,t)
            stock[ped]=nil
        end
    end
    for ped,t in pairs(targets) do
        if not isElement(ped) or not isElementStreamedIn(ped) or isPedDead(ped)
            or ped==localPlayer and dyomGunnerActive and getPedWeapon(ped)~=30 then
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
    handProps[source]=nil
    if stock[source] then detach(source,stock[source]); stock[source]=nil end
    if targets[source] then W.bind(source,nil) end
end)

-- The player menu indexes by GUI row (zero-based), the actor form by Lua
-- array position. Keep the variant separate from the numeric gameplay ID.
function W.menu(control,base,variant,offset,min)
    variant=variant or nil
    local values,names,selected={},{},nil
    guiComboBoxClear(control)
    local function add(label,id,name)
        local index=guiComboBoxAddItem(control,label)
        values[index+offset],names[index]=id,name
        if id==base and name==variant then selected=index end
    end
    local rows=DyomMissionModels.rows("weapons")
    if not min or min==0 then add("Unarmed",0) end
    for id=1,46 do
        local label=D.weaponModel(id) and getWeaponNameFromID(id)
        if label then
            add(label,id)
            for _,row in ipairs(rows) do
                if row.weapon==id and not row.error then add(label.." / "..(row.name or row.id),id,row.id) end
            end
        end
    end
    -- Opening a mission can precede its catalogue. Never discard a saved
    -- selection while waiting for the server or fixing a missing file.
    if variant and not selected then add(variant.." (unavailable)",base,variant) end
    guiComboBoxSetSelected(control,selected or 0)
    return values,names
end
