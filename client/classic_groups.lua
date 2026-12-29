-- How the classic menu arranges a form: which fields share a page, and shorter names for them.
-- The actor and vehicle groups are the ones of the normal editor (editor_actor_panel.lua, editor_vehicle_panel.lua),
-- so an option is under the same name in both styles.
DyomClassicGroups = {}
local G = DyomClassicGroups
local D = DyomOptions

local POSITION = {"x","y","z","interior","rot","rx","ry","rz"}
local MARKER = {"arrow","arrowSize","arrowColor"}
-- actors and vehicles: a page of its own, so that General fits on the screen
local ABOVE = {arrow=true,arrowSize=true,arrowColor=true,bar=true}
local aboveGroup = {name="Marker and health bar",keys={"arrow","arrowSize","arrowColor","bar"}}

-- small headings inside a group, above the field named
local actorHeadings = {spawn="Stages",mustSurvive="Survival",dropWeapon="More",
    combatStyle="Weapon",meleeDifficulty="Melee",driveMode="Driving",vehicle="Seat",glue="Glue"}
local vehicleHeadings = {spawn="Stages",survive="Health",trunkItem1="Contents"}

local function isTrain(draft) return D.isTrain(draft.model) end

local function actor()
    local list = {}
    for i,group in ipairs(DyomActorPanel and DyomActorPanel.groups or {}) do
        local keys = {}
        for _,key in ipairs(group.keys) do
            if not ABOVE[key] then keys[#keys+1] = key end
            if key == "model" then keys[#keys+1] = "special" end
        end
        list[i] = {name=group.name,keys=keys,headings=actorHeadings}
        if group.name == "Patrol settings" then list[i].info = {"Waypoints: Actors > Patrol Waypoints."} end
    end
    list[#list+1] = aboveGroup
    list[#list+1] = {name="Position and rotation",keys=POSITION}
    return list
end

local function vehicle()
    local list = {}
    for i,group in ipairs(DyomVehiclePanel and DyomVehiclePanel.groups or {}) do
        local keys = {}
        for _,key in ipairs(group.keys) do if not ABOVE[key] then keys[#keys+1] = key end end
        list[i] = {name=group.name,keys=keys,headings=vehicleHeadings}
        if group.name == "Vehicle route" then
            list[i].disabled = isTrain
            list[i].route = true
        elseif group.name == "Train route" then
            list[i].disabled = function(draft) return not isTrain(draft) end
            -- a carriage only follows what it is attached to
            list[i].unavailable = function(key,draft) return key ~= "trainAttach" and D.TRAINS[tonumber(draft.model)] == "carriage" end
        end
    end
    list[#list+1] = {name="Colours and parts",keys={"paintPrimary","paintSecondary","paintjob","rims"}}
    list[#list+1] = aboveGroup
    list[#list+1] = {name="Position and rotation",keys=POSITION}
    return list
end

local pickup = {
    {name="General",keys={"name","kind","model","scale","spawn","hide","respawn"},headings={spawn="Stages"}},
    {name="Contents",keys={"weapon","ammo","amount"}},
    {name="Marker",keys=MARKER},
    {name="Position and rotation",keys=POSITION},
}
local object = {
    {name="General",keys={"name","model","scale","spawn","hide"},headings={spawn="Stages"}},
    {name="Behaviour and health",keys={"frozen","collisions","doublesided","breakable","hp","bar"},headings={breakable="Health"}},
    {name="Movement",prefix="mv_"},
    {name="Attach to vehicle",keys={"car","ax","ay","az","arx","ary","arz"}},
    {name="Marker",keys=MARKER},
    {name="Position and rotation",keys=POSITION},
}
local function placed(name,prefix)
    return {{name="General",keys={"name","spawn","hide"}},{name=name,prefix=prefix},{name="Position and rotation",keys=POSITION}}
end

-- Objectives and other forms: the options that make the objective come first, on the form's own page.
local common = {
    {name="Task A",keys={"taskA","refA","xA","yA","zA","interiorA"}},
    {name="Task B",keys={"taskB","refB","xB","yB","zB","interiorB"}},
    {name="Camera settings",keys={"fov","endFov","smooth","showCameraCone"}},
    {name="Effects",keys={"slowMotion","bars","fade","shake","shakeSeconds"}},
    {name="Rival",keys={"rival","rivalSkill","rivalGang","rivalCar"}},
    {name="Separate vehicles",keys={"warpVehicle2","warpVehicle3","warpVehicle4"}},
    {name="Place on the vehicle",keys={"gunnerAnchor","glueX","glueY","glueZ","glueRx","glueRy","glueRz","gunnerGX","gunnerGY","gunnerGZ",
        "gunnerX","gunnerY","gunnerZ","gunnerRz"}},
    {name="Route",keys={"routeLoop","routeSpeed","routeScale","driverSkin","driverHidden"}},
    {name="Skills",keys={"stamina","drivePreset","drive","shootPreset","shoot"}},
    {name="Look",keys={"walk","clothes","fat","muscle"}},
    {name="Respawn point",keys={"saveRetryPoint","retryName"}},
    {name="Position",keys=POSITION},
    {name="Sound",keys={"sound","soundVolume","soundLoop"}},
}
G.SMALL = 7     -- a form with this many options or fewer stays on one page

local function prefixOf(byKey)
    for key in pairs(byKey) do
        local prefix = key:match("^(snd_)") or key:match("^(fx_)") or key:match("^(cam_)")
        if prefix then return prefix end
    end
end

-- fields: the form's visible fields in order. Returns the keys that stay on the form's page, and the groups that are
-- used: {name=, keys=, headings=, info=, disabled=, unavailable=, route=}. Every field is in exactly one place.
function G.arrange(fields)
    local byKey,taken = {},{}
    for _,field in ipairs(fields) do byKey[field.key] = field end
    local root,groups = {},{}
    local layout,whole = common,false
    if byKey.behaviour and byKey.mustSurvive then layout,whole = actor(),true
    elseif byKey.locked and byKey.hp then layout,whole = vehicle(),true
    elseif byKey.kind and byKey.respawn then layout,whole = pickup,true
    elseif byKey.breakable then layout,whole = object,true
    else
        local prefix = prefixOf(byKey)
        if prefix then
            layout,whole = placed(({snd_="Sound",fx_="Effect",cam_="Camera"})[prefix],prefix),true
        end
    end
    if whole or #fields > G.SMALL then
        for _,group in ipairs(layout) do
            local keys = {}
            for _,key in ipairs(group.keys or {}) do
                if byKey[key] and not taken[key] then keys[#keys+1] = key end
            end
            if group.prefix then
                for _,field in ipairs(fields) do
                    if field.key:sub(1,#group.prefix) == group.prefix then keys[#keys+1] = field.key end
                end
            end
            -- one option is not worth a page of its own
            if #keys > (whole and 0 or 1) then
                for _,key in ipairs(keys) do taken[key] = true end
                local copy = {}
                for name,value in pairs(group) do copy[name] = value end
                copy.keys = keys
                groups[#groups+1] = copy
            end
        end
    end
    for _,field in ipairs(fields) do if not taken[field.key] then root[#root+1] = field.key end end
    if whole and #root > 0 then
        groups[#groups+1] = {name="Other options",keys=root}
        root = {}
    end
    return root,groups
end

local labels = {
    spawn="Spawn at objective",hide="Hide after objective",survive="Protect through objective",
    arrow="Show marker",arrowSize="Marker size",arrowColor="Marker colour",headshot="Headshot",special="Special character",
    driveMode="Driver AI",sightMode="Sight mode",coneAngle="Cone of vision (degrees)",alertSeconds="Alert time (seconds)",
    showAttackRadius="Show attack radius",routeFirst="Keep route until a player is close or shoots",
    routeSight="...or until it sees a player",actionStart="Start sequence at objective",glue="Glue to vehicle",
    dual="Akimbo",dropPickup="Drop pick-up",dropWeapon="Drop weapon",randomSkin="Random skin",randomWeapon="Random weapon",
    flavourText="Text",flavourRadius="Shown within (m)",flavourUntil="Gone after objective",
    trailerAttach="Attach to",trainAttach="Attach behind vehicle",trunkEnabled="Enable trunk",trunkRefill="Refill delay (seconds)",
    paintjob="Paintjob",rims="Rims",breakable="Breakable",hp="Health",bar="Show health",
    car="Attach to vehicle",respawn="Respawn (seconds)",
}
-- what 0 stands for
local zero = {spawn="mission start",hide="never",survive="off",actionStart="when it appears",vehicle="none",glue="none",
    flavourUntil="never",trainAttach="none",trunkRefill="never",car="none",respawn="never",rims="default"}

-- the field with its short name; everything else still comes from the original
function G.field(field,grouped)
    if not grouped then return field end
    local label = labels[field.key]
    if field.key == "bar" then label = field.label:find("name") and "Show name and health" or "Show health"
    elseif field.key == "hp" and field.values then label = "Starting integrity (%)"
    elseif field.key == "vehicle" then label = "Put in vehicle"
    elseif field.key:find("^fx_") or field.key:find("^cam_") then
        label = field.label:gsub("^%a+: ",""):gsub("^%l",string.upper)
    end
    return setmetatable({label=label,zero=zero[field.key]},{__index=field})
end
