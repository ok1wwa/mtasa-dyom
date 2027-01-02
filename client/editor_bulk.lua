-- One form for several selected actors, vehicles or pick-ups: what is left on "Keep" or empty stays as it is in each of them.
DyomBulkEdit = {}
local B,D = DyomBulkEdit,DyomOptions

local keys = {
    peds={"group","behaviour","weapon","ammo","health","accuracy","shoot","shootPreset","headshot","combatStyle","meleeDifficulty","meleeDamage","fightStyle",
        "attackRadius","alertSeconds","model","randomSkin","bar","dropWeapon","mustSurvive"},
    vehicles={"hp","bar","locked","proof","bullets","explosions","tyres","paintPrimary","paintSecondary"},
    pickups={"ammo","amount","respawn","scale"},
}
function B.supports(group) return keys[group] ~= nil end

local function specs(group)
    local found = {}
    for _,field in ipairs(D[group]) do found[field.key] = field end
    return found
end

local function caption(field,value)
    if field.key == "weapon" then return value == 0 and "Unarmed" or getWeaponNameFromID(value) or tostring(value) end
    if type(value) == "boolean" then return value and "Yes" or "No" end
    if field.optionLabel then return field.optionLabel(value) end
    if field.key == "group" then return D.groupLabels[value] or tostring(value) end
    if field.key == "behaviour" then return D.behaviourLabels[value] or tostring(value) end
    return (tostring(value):gsub("^%l",string.upper))
end

-- the value all the rows share, or nil
local function shared(field,rows)
    local function of(row) local value = row[field.key]; if value == nil then value = field.default end; return value end
    local first = of(rows[1])
    for _,row in ipairs(rows) do if of(row) ~= first then return end end
    return first
end

-- fields for dyomOpenInspector; choices[key] = the real values behind a list
function B.fields(group,rows)
    local list,choices,found = {},{},specs(group)
    for _,key in ipairs(keys[group]) do
        local field = found[key]
        if field then
            local now = shared(field,rows)
            local text = now ~= nil and caption(field,now) or "mixed"
            local values = field.key == "weapon" and D.weaponIds(field.min) or field.values
                or type(field.default) == "boolean" and {true,false}
            if values then
                local ids,labels = {"keep"},{keep="Keep ("..text..")"}
                for i,value in ipairs(values) do ids[i+1],labels[tostring(i)] = tostring(i),caption(field,value) end
                choices[key] = values
                list[#list+1] = {key="bulk_"..key,label=field.label,default="keep",values=ids,optionLabel=function(id) return labels[id] end}
            else
                list[#list+1] = {key="bulk_"..key,label=("%s, now %s"):format(field.label,text),default="",length=10}
            end
        end
    end
    return list,choices
end

-- what the author filled in -> the real changes, or nil and the reason
function B.read(group,values,choices)
    local changes,found = {},specs(group)
    for _,key in ipairs(keys[group]) do
        local field,value = found[key],values["bulk_"..key]
        if field and choices[key] then
            if value and value ~= "keep" then changes[key] = choices[key][tonumber(value)] end
        elseif field and value and value:gsub("%s","") ~= "" then
            local number = D.read(field,(value:gsub("%s",""):gsub(",",".")))
            if number == nil then
                return nil,field.min and ("%s: enter a number from %g to %g, or leave it empty."):format(field.label,field.min,field.max) or "Check "..field.label.."."
            end
            changes[key] = number
        end
    end
    return changes
end

-- the changes for one row: what depends on a changed value follows it
function B.forRow(group,row,changes)
    local own = {}
    for key,value in pairs(changes) do own[key] = value end
    if group == "peds" then
        if own.group and own.behaviour == nil and not D.validActorBehaviour(own.group,row.behaviour) then own.behaviour = "Legacy" end
        if own.weapon and own.weapon ~= row.weapon then
            if row.dual and not D.dualStats[own.weapon] then own.dual = false end
        end
        if own.shoot and not own.shootPreset then own.shootPreset = "manual" end
    end
    return own
end

function B.apply(group,row,own)
    if own.weapon and own.weapon ~= row.weapon then row.customWeapon = nil end
    if own.model and own.model ~= row.model then row.customModel = nil; if group == "peds" then row.special = "None" end end
    for key,value in pairs(own) do row[key] = value end
end
