-- Shared configuration and vehicle geometry for mission trunks.
DyomTrunk = {}
local T, D = DyomTrunk, DyomOptions
T.dataKey = "dyom:trunk"
T.openRadius, T.leaveRadius = 1.45, 2.25
T.maxSpeed = 0.025 -- MTA velocity units (about 4.5 km/h).
T.slotCount = 6
T.openDuration = 650
T.walkAwayDistance = 0.04
T.syncAwayDistance = 0.18
-- The server sees a co-op player's and a parked vehicle's position up to a sync step late.
T.serverSlack = 0.9

T.weaponModel = D.weaponModel

function T.weaponUsesAmmo(slot)
    return slot >= 2 and slot <= 9
end

-- Rear clearances are measured from the vehicle origin. Keep front-boot,
-- pickup-bed and other vehicles without a conventional rear lid out of this list.
local profiles = {}
local function profile(models, rear, height, width)
    local spec = {rear=rear,height=height,width=width,door=1}
    for _, model in ipairs(models) do profiles[model] = spec end
end

profile({401,410,436,439,491,517,518,545,549,580,600},2.45,0.65,0.53)
profile({405,420,426,438,445,466,467,492,507,516,529,540,546,547,550,551,560,566,585,596,597,598,604,605},2.65,0.68,0.55)
profile({409},4.25,0.74,0.58)
profile({412,534,535,536,567,575,576},2.85,0.66,0.60)
profile({404,458,479,561},2.65,0.82,0.60)
profile({400,489,505,579},2.55,1.02,0.64)
profile({477,533,555,558,559,562,565,587,589,602,603},2.42,0.58,0.52)

function T.profile(model)
    return profiles[model]
end

function T.world(matrix, x, y, z)
    local r, f, u, p = matrix[1], matrix[2], matrix[3], matrix[4]
    return p[1]+r[1]*x+f[1]*y+u[1]*z,
           p[2]+r[2]*x+f[2]*y+u[2]*z,
           p[3]+r[3]*x+f[3]*y+u[3]*z
end

function T.point(matrix, spec)
    return T.world(matrix,0,-spec.rear-0.65,0)
end

function T.isBehind(matrix, spec, x, y, slack)
    local f,p = matrix[2],matrix[4]
    return (x-p[1])*f[1]+(y-p[2])*f[2] <= -spec.rear+0.25+(slack or 0)
end

function T.playerMoved(x, y, start, distance)
    local dx,dy = x-start[1],y-start[2]
    -- Measure on the ground so the opening and reaching animations do not trip it.
    return dx*dx+dy*dy >= distance*distance
end

function T.vehicleMoved(matrix, origin)
    local p = matrix[4]
    return getDistanceBetweenPoints3D(p[1],p[2],p[3],origin[1],origin[2],origin[3]) > 0.50
end

function T.vehicleAvailable(vehicle, matrix, spec)
    if not matrix then return false end
    if isVehicleBlown(vehicle) then return false,"Vehicle destroyed" end
    if matrix[3][3] < 0.6 then return false,"Vehicle overturned" end
    if getVehicleDoorState(vehicle,spec.door) == 4 then return false,"Trunk lid missing" end
    local x,y,z = getElementVelocity(vehicle)
    if x*x+y*y+z*z > T.maxSpeed*T.maxSpeed then return false,"Vehicle moving" end
    return true
end

local itemChoices = {"empty","health","armour"}
for id=1,46 do
    if T.weaponModel(id) and getWeaponNameFromID(id) then
        itemChoices[#itemChoices+1] = id
    end
end

function T.choices(current)
    local values={}
    for _,value in ipairs(itemChoices) do values[#values+1]=value end
    local missing=D.weaponVariant(current)
    for _,row in ipairs(DyomMissionModels and DyomMissionModels.rows("weapons") or {}) do
        if row.weapon and not row.error then
            values[#values+1]=row.id
            if row.id==current then missing=nil end
        end
    end
    if missing then values[#values+1]=current end
    return values
end

function T.base(item)
    local _,base=D.weaponVariant(item)
    return base or item
end

function T.equippedItem(player,weapon,tag)
    if type(tag)=="table" and tag[1]==getElementDimension(player) then
        for i=2,#tag do
            if T.base(tag[i])==weapon then return tag[i] end
        end
    end
    return weapon
end

-- Stock ammo tops up a matching variant. A different variant changes its appearance.
function T.replacement(player,previous,item,tag)
    if previous==0 then return end
    local current=T.equippedItem(player,previous,tag)
    if previous~=T.base(item) or (type(item)=="string" and current~=item) then return current end
end

function T.itemName(item)
    if D.weaponVariant(item) then return (item:gsub("_"," ")) end
    return ({empty="Empty",health="Health",armour="Armour"})[item]
        or getWeaponNameFromID(item)
end

T.fields = {
    {key="trunkEnabled",label="Enable",default=false,trunk=true},
    {key="trunkLocked",label="Locked from the beginning",default=false,trunk=true},
    {key="trunkMarker",label="Show marker",default=true,trunk=true},
    {key="trunkHideEmpty",label="Hide marker when empty",default=false,trunk=true},
    {key="trunkRefill",label="Refill delay (seconds, 0 = never)",default=0,min=0,max=3600,trunk=true},
}
T.settingCount = #T.fields
for i=1,T.slotCount do
    T.fields[#T.fields+1] = {key="trunkItem"..i,label="Slot "..i,default="empty",
        values=itemChoices,optionLabel=T.itemName,trunk=true,slot=i}
    T.fields[#T.fields+1] = {key="trunkAmount"..i,label="Slot "..i.." ammo",
        default=50,min=1,max=9999,trunk=true,slot=i}
end
for _,field in ipairs(T.fields) do D.vehicles[#D.vehicles+1] = field end

function T.validate(row)
    if not row.trunkEnabled then return true end
    if not T.profile(row.model) then return false,"Choose a vehicle with trunk support, such as 405, 458 or 489." end
    for i=1,T.slotCount do
        local item, amount = row["trunkItem"..i],row["trunkAmount"..i]
        if (item == "health" or item == "armour") and amount > 100 then
            return false,("Slot %d health or armour must be between 1 and 100."):format(i)
        end
    end
    return true
end
