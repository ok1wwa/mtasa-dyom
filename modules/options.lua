-- Shared field definitions for the inspector and server-side validation.
DyomOptions = {}
local D = DyomOptions
D.genres = {"action","adventure","comedy","crime","drama","horror","thriller","mystery",
    "sci-fi","fantasy","war","western","stealth","apocalyptic"}
D.defaultCJ = "0,vest,vest;2,jeansdenim,jeans;3,sneakerbincblk,sneaker"
D.picturePositions = {"center","top","bottom","left","right","top left","top right","bottom left","bottom right","fullscreen"}
local function n(key, label, default, min, max, float)
    return {key=key,label=label,default=default,min=min,max=max,float=float}
end
local function f(key, label, default, min, max)
    return n(key,label,default,min,max,true)
end
local function t(key, label, default, length)
    return {key=key,label=label,default=default or "",length=length or 64}
end
D.maxPath = 1800 -- characters per route ("x,y,z;x,y,z"), room for DYOM's 64-point routes
D.assetChunkBytes = 1024 * 1024
D.visualLimits = {files=128,fileBytes=12*1024*1024,imageBytes=4*1024*1024,totalBytes=64*1024*1024}

-- Native GTA pickup models corresponding to the weapon IDs.
local weaponModels = {
    331,333,334,335,336,337,338,339,341,321,322,323,324,325,326,342,343,344,
    false,false,false,346,347,348,349,350,351,352,353,355,356,372,357,358,
    359,360,361,362,363,364,365,366,367,368,369,371,
}

function D.weaponModel(id)
    return weaponModels[id]
end

-- Dynamic IDs are local to a client. The base distinguishes manual variants.
function D.modelKey(dir,id,base)
    return dir..":"..tostring(base)..":"..id
end

function D.assetName(name)
    if type(name) ~= "string" or #name > 120 or name:find('[%c/\\:<>|?*"]')
        or not name:match("^[^%.%s]") or name:find("[%.%s]$") then return nil end
    return name:lower()
end

function D.weaponVariant(name)
    local id=D.assetName(name)
    if not id then return end
    local weapon=tonumber(id:match("^([1-9]%d?)_.+$") or id:match("^[1-9]%d?$"))
    if weapon and D.weaponModel(weapon) then return id,weapon end
end

-- GIF87a and GIF89a store the logical canvas size in little-endian order.
function D.gifSize(data)
    if type(data)~="string" or #data<14 or not data:match("^GIF8[79]a") then return end
    local x,X,y,Y=data:byte(7,10)
    local w,h=x+256*X,y+256*Y
    if w>0 and h>0 and w<=8192 and h<=8192 and w*h<=16777216 then return w,h end
end

function D.imageId(source)
    local id = type(source)=="string" and D.assetName(source:match("^image:(.+)$"))
    if id and (id:match("%.gif$") or id:match("%.png$") or id:match("%.jpe?g$")) then return id end
end

D.audioLimits = {files=128,fileBytes=12*1024*1024,totalBytes=64*1024*1024}
D.endingText = {default="",length=180,multiline=true}
D.description = {key="description",label="Description",default="",length=2000,multiline=true}
local function b(key, label, default)
    return {key=key,label=label,default=default or false}
end
local function c(key, label, default, values)
    return {key=key,label=label,default=default,values=values}
end
local function fields(...)
    local result = {}
    for _, list in ipairs({...}) do
        for _, field in ipairs(list) do result[#result+1] = field end
    end
    return result
end

local function stage(survive)
    local list = {
        n("spawn","Spawn at objective (0 = start)",0,0,100),
        n("hide","Hide after objective (0 = never)",0,0,100),
        b("arrow","Show marker"),
        f("arrowSize","Arrow size",1,0.2,5),
        c("arrowColor","Arrow colour","default",{"default","red","green","blue","yellow","orange","purple","white","cyan","pink"}),
    }
    if survive then list[#list+1] = n("survive","Protect through objective (0 = off)",0,0,100) end
    return list
end

 D.arrowColors = {
    red={255,50,50}, green={70,230,90}, blue={60,130,255}, yellow={255,220,60},
    orange={255,145,35}, purple={180,90,255}, white={255,255,255},
    cyan={60,220,255}, pink={255,110,190}
}

local anim = {t("block","Animation block"),t("anim","Animation name")}
D.statSkills = {69,70,71,72,73,74,75,76,77,78,79}
D.statDriving = {160,223,229,230}
function D.snowEnabled(mode,legacy,legacySnow)
    if legacy then return legacySnow==true end
    return mode=="enabled"
end

D.weatherNames = {"Extra sunny LS","Sunny LS","Extra sunny / smog LS","Sunny / smog LS","Cloudy LS",
    "Sunny SF","Extra sunny SF","Cloudy SF","Rainy SF","Foggy SF","Sunny LV","Extra sunny LV","Cloudy LV",
    "Extra sunny countryside","Sunny countryside","Cloudy countryside","Rainy countryside",
    "Extra sunny desert","Sunny desert","Sandstorm","Underwater","Extra colours 1","Extra colours 2"}
local weatherChoices = {-1}
for i=1,#D.weatherNames do weatherChoices[#weatherChoices+1] = i-1 end
D.skillPresets = {manual=false,rookie=0,trained=500,expert=1000}
D.groups = {"enemy1","enemy2","enemy3","friend","neutral"}
D.groupLabels = {enemy1="Enemy1",enemy2="Enemy2",enemy3="Enemy3",friend="Friend",neutral="Neutral",all="All",
    enemy="Enemy1",follow="Friend"}
D.behaviourLabels = {Legacy="Legacy",GUARD="Guard",ASSAULT="Assault",PATROL="Patrol",
    ALLY_HOLD="Ally Hold",ALLY_FOLLOW="Ally Follow"}
function D.enemy(group)
    if group == "enemy" then return "enemy1" end
    if group == "enemy1" or group == "enemy2" or group == "enemy3" then return group end
end
function D.enemyMatch(group, filter)
    local enemy = D.enemy(group)
    return enemy and (filter == "all" or filter == enemy)
end
-- Group changes can be delayed by movement. Only consider reachable
-- steps, stopping at a future objective or an indefinite patrol.
function D.queuedEnemy(steps,first,filter,stage)
    for i=first,#steps do
        local step=steps[i]
        if (step.objective or 0)>stage then break end
        if step.kind=="group" and D.enemyMatch(step.group,filter) then return true end
        if step.kind=="move" and step.loop and step.timeout==0 and #(D.waypoints(step.path) or {})>1 then break end
    end
    return false
end

function D.hostile(group, other, fightRivals)
    local enemy, rival = D.enemy(group),D.enemy(other)
    if enemy then return other == "friend" or other == "follow" or (fightRivals ~= false and rival and enemy ~= rival) end
    return (group == "friend" or group == "follow") and rival ~= nil
end
D.combatModes={"Enhanced","Classic"}
D.meleeLimits={0,1,2,3,4,5,6}
D.meleeLabels={[0]="Auto (2-5)"}
function D.meleeLabel(value) return D.meleeLabels[value] or tostring(value) end
D.holdRadius = 6
-- Cone of vision: true when the point (tx,ty) lies inside the cone in front of an actor at (ax,ay) facing rotation rz.
-- MTA heading: rotation 0 faces +Y and increases counter-clockwise, so the facing vector is (-sin, cos).
function D.inCone(ax,ay,rz,tx,ty,angle)
    local dx,dy = tx-ax,ty-ay
    local length = math.sqrt(dx*dx+dy*dy)
    if length < 0.3 then return true end
    local r = math.rad(rz or 0)
    local dot = (dx*-math.sin(r)+dy*math.cos(r))/length
    return dot >= math.cos(math.rad((tonumber(angle) or 90)/2))
end
function D.validActorBehaviour(group, behaviour)
    if not behaviour or behaviour == "Legacy" then return true end
    if D.enemy(group) then return behaviour == "GUARD" or behaviour == "ASSAULT" or behaviour == "PATROL" end
    return (group == "friend" or group == "follow") and (behaviour == "ALLY_HOLD" or behaviour == "ALLY_FOLLOW")
end
local function preset(key,label)
    return c(key,label,"manual",{"manual","rookie","trained","expert"})
end
-- Melee difficulty of an actor. Hard: it stays on its target and strikes without pause, with the special moves of the
-- chosen fighting style, blocks more, and now and then shoves the victim, who stumbles backwards for two seconds.
D.fightingStyles = {default=4,boxing=5,["kung fu"]=6,["knee head"]=7,["grab kick"]=15,elbows=16}
local meleeDifficulty = c("meleeDifficulty","Melee difficulty","regular",{"regular","hard"})
meleeDifficulty.optionLabel = function(value) return value=="hard" and "Hard" or "Regular" end
local fightStyle = c("fightStyle","Fighting style (Hard)","default",
    {"default","boxing","kung fu","knee head","grab kick","elbows"})
fightStyle.enabledBy,fightStyle.enabledValue = "meleeDifficulty","hard"
local fightStyleLabels = {default="Default",boxing="Boxing",["kung fu"]="Kung fu",["knee head"]="Knee and head",
    ["grab kick"]="Grab and kick",elbows="Elbows"}
fightStyle.optionLabel = function(value) return fightStyleLabels[value] or value end
-- of the damage its difficulty usually does; for both difficulties
local meleeDamage = n("meleeDamage","Melee damage (%)",100,0,1000)
local position = {f("x","Position X",0,-8000,8000),f("y","Position Y",0,-8000,8000),
    f("z","Position Z",0,-8000,8000),f("rot","Rotation (degrees)",0,0,360)}
D.dualStats = {[22]=69,[26]=73,[28]=75,[32]=75}
D.walks = {[0]=true}
for i=54,70 do D.walks[i]=true end
for i=118,138 do D.walks[i]=true end

D.player = {
    n("minute","Starting minute",0,0,59), n("fat","CJ fat",0,0,1000),
    n("muscle","CJ muscle",0,0,1000),n("stamina","Stamina",500,0,1000),
    n("drive","Driving skill",500,0,1000),n("shoot","Weapon skill",500,0,1000),
    preset("drivePreset","Driving skill"),preset("shootPreset","Weapon skill"),
    n("walk","Walking style",0,0,138),
    t("clothes","Clothing category",D.defaultCJ,1000),
}
D.equipment = {n("armour","Armour",0,0,100),t("weapons","Weapons: ID,ammo; ID,ammo","",300)}

function D.healthLimit(ped)
    return 100+math.max(0,(getPedStat(ped,24)-569)/4.31)
end

function D.equipmentWeapons(value)
    if value == "" then return {} end
    local result,seen = {},{}
    for entry in (value .. ";"):gmatch("(.-);") do
        local id,ammo = entry:match("^%s*(%d+)%s*,%s*(%d+)%s*$")
        id,ammo = tonumber(id),tonumber(ammo)
        if not id or not ammo or ammo<1 or ammo>99999 or seen[id]
            or not ((id>=1 and id<=18) or (id>=22 and id<=46)) then return nil end
        seen[id]=true
        result[#result+1]={id,ammo}
    end
    return result
end

-- The first entry is always unarmed. Older missions start with the primary weapon.
function D.availableEquipment(player)
    local choices,seen = {0},{[0]=true}
    local function add(id,ammo)
        id,ammo=tonumber(id),tonumber(ammo)
        if id and id%1==0 and ammo and ammo>0 and not seen[id]
            and ((id>=1 and id<=18) or (id>=22 and id<=46)) then
            choices[#choices+1],seen[id]=id,true
        end
    end
    add(player.weapon,player.ammo)
    for _,entry in ipairs(D.equipmentWeapons(player.weapons or "") or {}) do add(entry[1],entry[2]) end
    return choices,seen
end

function D.equippedVariant(player,weapon)
    if weapon==player.weapon then return player.customWeapon end
    return player.equipmentVariants and player.equipmentVariants[tostring(weapon)]
end

function D.initialEquipped(player)
    local _,seen = D.availableEquipment(player)
    local selected = tonumber(player.equippedWeapon)
    if selected and selected%1==0 and seen[selected] then return selected end
    local primary = tonumber(player.weapon)
    return primary and seen[primary] and primary or 0
end

function D.cycleEquipment(player,direction)
    local choices = D.availableEquipment(player)
    local current = D.initialEquipped(player)
    for i,id in ipairs(choices) do
        if id==current then return choices[((i-1+direction)%#choices)+1] end
    end
    return current
end

-- an actor that keeps its route or animation first breaks off when a player comes this close (or shoots at it)
D.routeBreakRadius = 9
D.attackRadius = {key="attackRadius",label="Attack radius (m)",default=10,min=1,max=100,float=true,slider=true}
local function followDistance(mode, value)
    return {key="followDistance",label="Follow distance (1-50 m)",default=2,min=1,max=50,float=true,slider=true,
        enabledBy=mode,enabledValue=value}
end
D.followDistance = followDistance("driveMode","follow player")
local patrolSpeeds = {"walk","run","sprint","crouch"}
D.maxActorActions = 12
-- every step can wait for an objective: it starts once that objective has begun (0 = right after the step before)
local stepObjective = n("objective","Start at objective (0 = right away)",0,0,100)
D.actorActionFields = {
    animation=fields(anim,{f("seconds","Duration (seconds)",4,0.2,300),b("loop","Loop animation"),stepObjective}),
    move={c("speed","Movement speed","walk",patrolSpeeds),
        n("timeout","Timeout (seconds, 0 = off)",30,0,300),
        b("loop","Loop route"),stepObjective},
    -- a single jump (DYOM's "jump" actor animation); "forward" leaps ahead, otherwise straight up
    exitVehicle={stepObjective,f("seconds","Delay (seconds)",0,0,3600)},
    jump={b("forward","Jump forward",true),stepObjective},
    -- the actor joins another group (a neutral turns hostile, an enemy gives up) once its objective has begun
    -- and the delay after that has passed; the next step follows right after
    group={c("group","New group","enemy1",D.groups),stepObjective,
        f("seconds","Delay after that (seconds)",0,0,3600)},
}
-- The interior a walk of the player was laid out in (-1 = the one of the mission start, like older missions).
local routeInterior = {key="pathInterior",label="Route interior",default=-1,min=-1,max=255,hidden=true}
-- The player's sequence (Player tab): every step is tied to an objective and plays once that objective
-- has begun; steps tied to the same objective follow one another.
D.playerActionKinds = {animation=true,move=true,jump=true}
do
    local at = n("objective","Play at objective",1,1,100)
    D.playerActionFields = {
        animation=fields(anim,{f("seconds","Duration (seconds)",4,0.2,300),b("loop","Loop animation"),at}),
        move={c("speed","Movement speed","walk",patrolSpeeds),n("timeout","Timeout (seconds, 0 = off)",30,0,300),at,routeInterior},
        jump={b("forward","Jump forward",true),at},
    }
end
D.actorActionFields.group[1].optionLabel = function(group) return D.groupLabels[group] or group end
-- Story characters (MTA skin IDs). Picking one sets the actor's skin and name and shows the name caption.
D.specialActors = {
    {"Truth",1},{"Maccer",2},{"Tenpenny",265},{"Pulaski",266},{"Hernandez",267},{"Dwayne",268},
    {"Big Smoke",269},{"Sweet",270},{"Ryder",271},{"Rose",290},{"Paul",291},{"Cesar",292},
    {"OG Loc",293},{"Wu Zi Mu",294},{"Mike Toreno",295},{"Jizzy B",296},{"Madd Dogg",297},
    {"Catalina",298},{"Claude",299},{"Emmet",302},{"Andre",303},{"Kendl",304},{"Jethro",305},
    {"Zero",306},{"T-Bone Mendez",307},{"Johnny Sindacco",308},
}
D.specialSkin, D.specialNames = {}, {"None"}
for _, s in ipairs(D.specialActors) do D.specialSkin[s[1]] = s[2]; D.specialNames[#D.specialNames+1] = s[1] end

-- Gluing: an element is attached to a vehicle at an offset and rotation (for example a body in a Picador trunk).
local glueOffsets = {f("glueX","Glue: offset X (m)",0,-10,10),f("glueY","Glue: offset Y (m)",0,-10,10),
    f("glueZ","Glue: offset Z (m)",0,-10,10),f("glueRx","Glue: rotation X",0,0,360),
    f("glueRy","Glue: rotation Y",0,0,360),f("glueRz","Glue: rotation Z",0,0,360)}

D.peds = fields(stage(true),position,{
    b("mustSurvive","Must survive",false),
    t("name","Actor name","Actor"), b("bar","Show actor's name and health"),
    c("special","Special character (sets skin, name, caption)","None",D.specialNames),
    n("model","Skin ID",0,0,312),t("clothes","CJ clothing category",D.defaultCJ,1000),
    n("health","Health",100,1,200),
    n("weapon","Weapon",0,0,46),n("ammo","Ammo",500,0,9999),
    b("dropWeapon","Drop weapon on death",false),
    n("dropPickup","Drop pick-up on death",0,0,20),
    b("randomSkin","Random skin each run",false),
    b("randomWeapon","Random weapon each run",false),
    n("accuracy","Accuracy (%)",30,0,100),
    -- like the original DYOM, a headshot kills at once unless the actor is set otherwise
    c("headshot","Headshot (instant kill / normal / immune)","instant",{"instant","normal","immune"}),
    c("group","Group","neutral",D.groups),
    c("driveMode","Driver AI (when driving a vehicle)","off",{"off","follow player","attack player"}),
    D.followDistance,
    c("behaviour","Behaviour","Legacy",{"Legacy","GUARD","ASSAULT","PATROL","ALLY_HOLD","ALLY_FOLLOW"}),
    b("followVehicle","Follow into vehicle",true),
    D.attackRadius,
    b("showAttackRadius","Show attack radius in editor",true),
    c("sightMode","Sight mode (enemies)","radius",{"radius","cone"}),
    n("coneAngle","Cone of vision width (degrees)",90,10,360),
    n("alertSeconds","Alert time after losing sight (seconds)",10,1,120),
    c("combatStyle","Combat style","balanced",{"balanced","aggressive","defensive","supportive"}),
    meleeDifficulty,meleeDamage,fightStyle,
    b("fightRivals","Fight rival enemy groups",true),
    t("patrolPath","Patrol waypoints","",D.maxPath),
    b("patrolLoop","Loop patrol",true),
    c("patrolSpeed","Patrol speed","walk",patrolSpeeds),
    b("routeFirst","Keep route / animation until a player is close or shoots",false),
    b("routeSight","...or until it sees a player in its attack radius",false),
    -- the action sequence (or the actor's animation) waits for this objective; 0 = as soon as the actor appears
    n("actionStart","Start sequence / animation at objective (0 = when it appears)",0,0,100),
    n("shoot","Weapon skill",300,0,1000),preset("shootPreset","Weapon skill preset"),
    n("follow","Follow radius (m)",5,3,100),
    b("vehicleFire","Shoot from vehicle",true),
    b("dual","Akimbo (22, 26, 28, 32)"),
    n("vehicle","Put in a vehicle (ID, 0 = none)",0,0,50),
    n("seat","Seat",0,0,8),
    b("leaveAfterRoute","Leave car after route finishes"),
    n("glue","Glue to vehicle (ID, 0 = none)",0,0,50),
    -- flavour text: a dialogue box over the actor's head for players close by, apart from the objectives
    t("flavourText","Dialogue box text (empty = none)","",160),
    f("flavourRadius","Shown within (m)",8,2,40),
    n("flavourUntil","Gone after objective (0 = never)",0,0,100),
},glueOffsets,anim)

local vehicleRouteSettings = {b("routeLoop","Loop route"),n("routeSpeed","Route speed (km/h)",30,5,200),
    {key="routePoints",label="Route points",default="",length=6000,hidden=true}}
local vehiclePath = t("drivePath","Route waypoints","",D.maxPath)
-- The sequence of a vehicle: more routes after its own one, and stops (server/server_vehicle_sequence.lua)
D.vehicleActionFields = {
    drive={n("objective","Start at objective (0 = after the step before)",0,0,100),
        f("seconds","Wait before driving (seconds)",0,0,3600),b("routeLoop","Loop until the next step"),
        n("routeScale","Playback speed (%)",100,25,200),
        {key="routeSpeed",label="Route speed (km/h)",default=30,min=5,max=200,hidden=true},
        {key="routePoints",label="Route points",default="",length=6000,hidden=true},
        {key="routeRec",label="Recorded route",default="",length=90000,hidden=true},
        {key="drivePath",label="Route waypoints",default="",length=D.maxPath,hidden=true}},
    stop={n("objective","Start at objective (0 = after the step before)",0,0,100),f("seconds","Stand for (seconds)",5,0,3600)},
}
D.vehiclePaint = {Black={16,16,16},White={242,242,242},Silver={170,175,181},Grey={92,96,102},
    Red={180,33,40},Orange={217,104,31},Yellow={234,192,42},Green={42,117,63},Blue={36,81,161},
    Navy={30,39,73},Purple={113,62,136},Pink={204,102,144},Brown={109,69,46},Beige={199,177,142}}
local paintChoices = {"Default","Black","White","Silver","Grey","Red","Orange","Yellow","Green","Blue","Navy",
    "Purple","Pink","Brown","Beige"}
function D.applyVehiclePaint(vehicle,data)
    local primary,secondary = D.vehiclePaint[data.paintPrimary],D.vehiclePaint[data.paintSecondary]
    if not primary and not secondary then return end
    local colors = {getVehicleColor(vehicle,true)}
    for i=1,3 do
        if primary then colors[i] = primary[i] end
        if secondary then colors[i+3] = secondary[i] end
    end
    setVehicleColor(vehicle,unpack(colors))
end
function D.isAircraft(vehicle)
    local kind = getVehicleType(vehicle)
    return kind=="Helicopter" or kind=="Plane"
end
function D.canDriveRoute(vehicle)
    local kind = getVehicleType(vehicle)
    return kind=="Automobile" or kind=="Bike" or kind=="Monster Truck" or kind=="Quad" or kind=="BMX"
        or D.isAircraft(vehicle)
end

-- Trains and trams (GTA's railway vehicles): placed on a track only, moved along it in the editor (client/trains.lua),
-- carriages attach behind a vehicle on the same track. trainTrack / trainPosition are where the editor put it on
-- the track (track number, metres along it), so the mission puts it back exactly there.
D.TRAINS = {[449]="tram",[537]="locomotive",[538]="locomotive",[569]="carriage",[570]="carriage",[590]="carriage"}
function D.isTrain(model) return D.TRAINS[tonumber(model)] ~= nil end
local trainMode = c("trainMode","Train","still",{"still","drive","ride"})
local trainModeLabels = {still="Stand still (player can drive)",drive="Drive along the track",ride="Recorded ride"}
trainMode.optionLabel = function(value) return trainModeLabels[value] or value end
local trainDirection = c("trainDirection","Direction","forward",{"forward","backward"})
local trainFields = {trainMode,n("trainSpeed","Speed (km/h)",60,5,200),trainDirection,
    n("trainAttach","Attach behind vehicle ID (0 = none)",0,0,50),b("trainRideLoop","Repeat the recorded ride",false),
    {key="railPosition",label="Position along track",default=-1,min=-1,max=100000,float=true,hidden=true},
    {key="railTrack",label="Railway",default=-1,min=-1,max=255,hidden=true},
    {key="trainRide",label="Recorded ride",default="",length=70000,hidden=true}}

-- trailer model -> models that can tow it
D.trailerTows = {}
for _,pair in ipairs({{{435,450,584,591},{403,514,515}},{{606,607,608},{485}},{{610},{531}},{{611},{552}}}) do
    local tows = {}
    for _,model in ipairs(pair[2]) do tows[model] = true end
    for _,model in ipairs(pair[1]) do D.trailerTows[model] = tows end
end

D.vehicles = fields(stage(true),position,{
    t("name","Vehicle name","Vehicle"),n("model","Vehicle model ID",411,400,611),
    n("trailerAttach","Attach to",0,0,50),
    b("bar","Show vehicle health"),
    c("hp","Starting integrity (%)",100,{20,50,100,200}),
    {key="openDoors",label="Open doors",default="",length=20,hidden=true},
    b("locked","Locked"),b("proof","Invulnerable"),b("bullets","Bulletproof"),
    b("explosions","Explosion-proof"),b("tyres","Tires invulnerable"),
    n("paintjob","Paintjob (-1 = default)",-1,-1,3),
    n("rims","Rim upgrade ID (0 = default)",0,0,1193),
    c("paintPrimary","Primary colour","Default",paintChoices),
    c("paintSecondary","Secondary colour","Default",paintChoices),
},trainFields,vehicleRouteSettings,{vehiclePath})

function D.weaponIds(first)
    local list = {}
    for id = first or 0,46 do
        if (id < 19 or id > 21) and (id == 0 or getWeaponNameFromID(id)) then list[#list+1] = id end
    end
    return list
end

D.pickups = fields(stage(false),position,{
    t("name","Pick-up name","Pick-up"),
    f("scale","Scale (0.1 - 5)",1,0.1,5),
    c("kind","Pick-up type","object",{"object","weapon","health","armour","bribe","jetpack"}),
    n("model","Object model ID",1274,321,19999),n("weapon","Weapon ID",28,1,46),
    n("ammo","Ammo",100,1,9999),n("amount","Health / armour amount",50,1,100),
    n("respawn","Respawn seconds (0 = never)",0,0,2147483), -- converted to signed 32-bit milliseconds on the server
})

D.types = {
    {"checkpoint","Checkpoint"},{"cutscene","Cutscene"},{"message","Timeout"},{"collectSet","Collect pick-ups"},{"kill","Kill"},
    {"enter","Enter vehicle"},{"destroy","Destroy vehicle"},{"deliver","Deliver vehicle"},
    {"warp","Place player in vehicle"},{"damage","Damage vehicle"},{"photo","Photograph vehicle"},
    {"stalkVehicle","Follow vehicle discreetly"},{"photoDeadActor","Photograph dead actor"},{"stalkActor","Follow actor discreetly"},{"approach","Approach"},{"board","Enter vehicle"},
    {"countdown","Countdown"},{"teleport","Teleport player"},{"animation","Player animation"},
    {"stripWeapons","Remove weapons"},{"dialogue","Dialogue"},{"playerDialogue","Dialogue"},
    {"actorTask","Sequence"},{"actorAnimation","Animation"},{"modifyVehicle","Modify vehicle"},{"vehicleRoute","Drive route"},
    {"changeEnvironment","Change time / weather"},{"parallel","Parallel objectives"},{"keyInput","Key input"},
    {"missionItemCollect","Collect mission item"},{"missionItemDeliver","Deliver mission item"},
    {"glue","Glue player to vehicle"},{"gunner","Mounted gunner"},{"retryPoint","Set respawn"},{"missionTimer","Mission timer"},{"money","Add or remove money"},{"picture","Show picture"},{"phoneCall","Phone call"},{"pager","Pager"},{"playerRoute","Player route"},
    {"pov","Point of view"},{"povOff","End point of view"},{"race","Race"},
}
D.names = {collect="Placed pick-up",wait="Timeout"}
for _, row in ipairs(D.types) do D.names[row[1]] = row[2] end

D.vehicleTargets = {enter=true,destroy=true,deliver=true,warp=true,damage=true,photo=true,stalkVehicle=true,modifyVehicle=true,vehicleRoute=true,glue=true,gunner=true}
D.actorTargets = {kill=true,photoDeadActor=true,stalkActor=true,approach=true,board=true,dialogue=true,actorTask=true,actorAnimation=true}
D.itemObjectives = {missionItemCollect=true,missionItemDeliver=true}
D.positions = {checkpoint=true,collect=true,deliver=true,teleport=true,missionItemCollect=true,missionItemDeliver=true,pov=true}
D.parallelTasks = {
    Checkpoint={action="checkpoint"},
    ["Use object"]={group="objects",action="use"},
    ["Destroy object"]={group="objects",action="destroy"},
    ["Approach actor"]={group="peds",action="reach"},
    ["Defeat actor"]={group="peds",action="destroy"},
    ["Enter vehicle"]={group="vehicles",action="enter"},
}
local taskChoices = {"Use object","Destroy object","Approach actor","Defeat actor","Enter vehicle","Checkpoint"}
local targetCar = {n("target","Vehicle ID",1,1,50)}
local targetActor = {n("target","Actor ID",1,1,100)}
local passengers = {n("seat","Seat",0,0,8)}
local warpPlayer = c("warpPlayer","Player",0,{0,1,2,3,4,"separate"})
warpPlayer.optionLabel = function(value)
    if value == 0 then return "Team (host first)" end
    if value == "separate" then return "Separate vehicles" end
    return value == 1 and "1 (host / solo)" or tostring(value)
end
local guestVehicles = {}
for slot=2,4 do
    guestVehicles[#guestVehicles+1] = n("warpVehicle"..slot,"Vehicle ID for player "..slot,0,0,50)
end
guestVehicles[1].section = "Separate vehicles only (player 1 uses the main vehicle)"
local stay = {b("stay","Warn and block exit"),b("driveby","Allow drive-by")}
local size = {n("size","Radius (m)",3,1,20)}
local seconds = {n("seconds","Duration (seconds)",5,1,300)}
-- dialogue, cutscene and animation lengths take fractions (2.35 s), so a line can end exactly with its audio
local timed = {f("seconds","Duration (seconds)",5,0.1,300)}
local pickupIds = {t("pickups","Pick-up numbers (e.g. 1,2)","",120)}
local interior = {n("interior","Interior ID",-1,-1,255)}
local tail = {n("minimum","Minimum distance (m)",7,1,100),n("maximum","Maximum distance (m)",35,2,150),
    n("route","Move forward (m, 0 = stationary)",0,0,350)}
-- Sound that starts with an objective and stops when the objective ends (mp3 / ogg link, Drive / Dropbox or YouTube).
local audio = {t("sound","Sound link or mission file","",400),n("soundVolume","Sound volume %",50,0,100),
    b("soundLoop","Loop sound",false)}
local base = {t("text","Objective text","",100),n("timeLimit","Time limit (seconds, 0 = off)",0,0,3600),
    audio[1],audio[2],audio[3]}
local markerColours = {c("markerColor","Marker colour","default",
    {"default","red","green","blue","yellow","orange","purple","white","cyan","pink"})}
local objectivesWithMarkers = {photoDeadActor=true,checkpoint=true,collect=true,collectSet=true,approach=true,kill=true,
    enter=true,deliver=true,destroy=true,damage=true,photo=true,stalkVehicle=true,stalkActor=true,missionItemCollect=true,missionItemDeliver=true}
local retryName = t("retryName","Respawn name","",40)

-- Cutscenes: camera modes and frames. A frame is a camera position plus the point it looks at.
D.cutsceneSkipMs = 1000
D.cutsceneModes = {"static","linear","follow actor","actor first person","actor third person",
    "follow player","player first person","player third person"}
D.cameraActorModes = {["follow actor"]=true,["actor first person"]=true,["actor third person"]=true}
D.cameraFrameModes = {static=true,linear=true,["follow actor"]=true,["follow player"]=true}
local subtitleKey = t("subtitleKey","Translation key","",64)
-- Slow motion during a shot: the speed of the game (the shot's own length stays as set)
D.slowRates = {off=1,gentle=0.6,slow=0.35,["very slow"]=0.2}
local slowMotion = c("slowMotion","Slow motion","off",{"off","gentle","slow","very slow"})
local slowLabels = {off="Off",gentle="Gentle (60 %)",slow="Slow (35 %)",["very slow"]="Very slow (20 %)"}
slowMotion.optionLabel = function(value) return slowLabels[value] or value end
local cutsceneSubtitle = {t("text","Text","",160),subtitleKey}
local cutsceneOptions = {
    c("mode","Camera mode","static",D.cutsceneModes),
    n("target","Actor ID",1,1,100),
    f("seconds","Duration (seconds)",4,0.1,120),
    f("fov","Field of view",70,20,120),
    {key="endFov",label="End FOV (0 = match start)",default=0,min=20,max=120,float=true,allowZero=true},
    b("smooth","Ease in & Ease out",true),
    b("bars","Cinematic bars",true),
    b("fade","Fade in at start",false),
    f("shake","Shake strength (0–10)",0,0,10),
    f("shakeSeconds","Shake seconds (0 = full shot)",0,0,120),
    slowMotion,
    b("showCameraCone","Show view cone in editor",true),
}
D.maxCameraMoves = 8
local linearOnly = {linear=true}
D.cameraFieldModes = {target=D.cameraActorModes, smooth=linearOnly, endFov=linearOnly,
    cameraMoves=linearOnly, cameraPoint=linearOnly}
local cutsceneFrames = {
    t("cameraPath","Intermediate camera frames","",1600),
    n("cameraInterior","Camera interior",-1,-1,255),n("endCameraInterior","End camera interior",-1,-1,255),
    f("cx","Start camera X",0,-8100,8100),f("cy","Start camera Y",0,-8100,8100),f("cz","Start camera Z",0,-8100,8100),
    f("lx","Start look X",0,-8100,8100),f("ly","Start look Y",0,-8100,8100),f("lz","Start look Z",0,-8100,8100),
    f("ex","End camera X",0,-8100,8100),f("ey","End camera Y",0,-8100,8100),f("ez","End camera Z",0,-8100,8100),
    f("elx","End look X",0,-8100,8100),f("ely","End look Y",0,-8100,8100),f("elz","End look Z",0,-8100,8100),
}

-- "Copy previous shot": a cutscene goes on from the last frame of the one before it, with its field of view and
-- the rest of its camera settings. Subtitles, sound and duration stay. Returns the changes, or nil and the reason.
function D.copyPreviousShot(objectives,index,mode)
    local from
    for i=index-1,1,-1 do
        if objectives[i].type=="cutscene" then from=objectives[i]; break end
    end
    if not from then return nil,"There is no cutscene before this objective." end
    local changes={smooth=from.smooth,bars=from.bars,shake=from.shake,shakeSeconds=from.shakeSeconds,
        slowMotion=from.slowMotion or "off",fade=false}
    local linear=from.mode=="linear"
    changes.fov=linear and D.cameraEndFov(from) or from.fov or 70
    changes.endFov=0
    if not D.cameraFrameModes[from.mode] then
        -- first and third person shots have no frame of their own: the same view of the same subject goes on
        changes.mode,changes.target=from.mode,from.target
        return changes
    end
    if not D.framed(from,linear) then return nil,"The cutscene before this one has no camera position yet." end
    local keys={"cx","cy","cz","lx","ly","lz"}
    local source=linear and {"ex","ey","ez","elx","ely","elz"} or keys
    local interior=linear and from.endCameraInterior or from.cameraInterior
    for i,key in ipairs(keys) do changes[key]=from[source[i]] end
    changes.cameraInterior=interior
    if from.mode=="follow actor" or from.mode=="follow player" then
        changes.mode,changes.target=from.mode,from.target
    elseif not D.cameraFrameModes[mode or "static"] then changes.mode="static" end
    return changes
end

-- True when the actor# in o.target is used by the objective (kill, tail, board, actor camera modes).
function D.refsActor(o)
    return D.actorTargets[o.type] or (o.type == "cutscene" and D.cameraActorModes[o.mode]) or false
end

-- Detach and dismount release the current attachment regardless of its ID.
function D.refsVehicle(o)
    if o.type=="glue" then return o.glueAction~="detach" end
    if o.type=="gunner" then return o.gunnerAction~="dismount" and o.gunnerAnchor~="ground" end
    return D.vehicleTargets[o.type] or false
end

-- True when the start (or end) camera frame has been set: position and look point must differ.
function D.framed(o, ending)
    local x,y,z,lx,ly,lz = o.cx,o.cy,o.cz,o.lx,o.ly,o.lz
    if ending then x,y,z,lx,ly,lz = o.ex,o.ey,o.ez,o.elx,o.ely,o.elz end
    if not (x and y and z and lx and ly and lz) then return false end
    local dx,dy,dz = lx-x,ly-y,lz-z
    return dx*dx+dy*dy+dz*dz > 0.0001
end
-- Only intermediate points are packed. Older missions keep both endpoint fields.
-- Each point stores camera XYZ, look XYZ, horizontal FOV and interior.
function D.cameraPoints(path)
    local points = {}
    if path == nil or path == "" then return points end
    if type(path) ~= "string" or #path > 1600 then return nil end
    for part in (path..";"):gmatch("(.-);") do
        if #points >= D.maxCameraMoves-1 then return nil end
        local point = {}
        for token in (part..","):gmatch("(.-),") do
            local value = tonumber(token)
            if not value or not (math.abs(value) <= 8100) or #point >= 8 then return nil end
            point[#point+1] = value
        end
        if #point ~= 8 or point[7]<20 or point[7]>120
            or point[8]%1~=0 or point[8]<-1 or point[8]>255 then return nil end
        local dx,dy,dz = point[4]-point[1],point[5]-point[2],point[6]-point[3]
        if dx*dx+dy*dy+dz*dz <= 0.0001 then return nil end
        points[#points+1] = point
    end
    return points
end

function D.cameraEndFov(o)
    return (o.endFov or 0)>0 and o.endFov or o.fov or 70
end

local coords = {n("x","Position X",0,-8000,8000),n("y","Position Y",0,-8000,8000),n("z","Position Z",0,-8000,8000)}
-- Use MTA key names for single presses, and plain A-Z for letter sequences.
local keys={"space","enter","arrow_u","arrow_d","arrow_l","arrow_r","lshift","lctrl","lalt","mouse1","mouse2","mouse3"}
for key in ("abcdefghijklmnopqrstuvwxyz0123456789"):gmatch(".") do keys[#keys+1]=key end
local inputKey=c("inputKey","Key","e",keys)
local keyNames={arrow_u="Up",arrow_d="Down",arrow_l="Left",arrow_r="Right",lshift="Left Shift",
    lalt="Left Alt",lctrl="Left Ctrl",mouse1="LMB",mouse2="RMB",mouse3="MMB"}
function D.keyLabel(key) return keyNames[key] or key:upper() end
inputKey.optionLabel=D.keyLabel
local extra = {
    keyInput={c("inputMode","Input mode","Press key",{"Press key","Type letters"}),inputKey,
        t("inputLetters","Letters (A-Z, 1-16)","DYOM",16),b("showLetters","Show letters on HUD",true)},
    checkpoint=fields(size,interior,{c("marker","Marker","cylinder",{"cylinder","corona","checkpoint","invisible"}),
        b("blip","Show on minimap",true),
        b("inVehicle","Require driver in a vehicle"), b("saveRetryPoint","Set respawn on completion"),retryName},pickupIds),
    collect=fields({n("model","Object model ID",1274,300,19999),n("weapon","Weapon (0 = object)",0,0,46),
        n("ammo","Ammo",500,1,9999)},interior),
    parallel={c("taskA","Task A","Use object",taskChoices),n("refA","Target ID A",1,1,100),
        c("taskB","Task B","Use object",taskChoices),n("refB","Target ID B",2,1,100),
        n("size","Interaction radius (m)",3,1,20)},
    missionItemCollect=fields(size,interior,{n("itemId","Mission item ID",1,1,100),
        t("itemName","Item name","Keycard",40),n("itemModel","Object model ID",1581,300,19999)}),
    missionItemDeliver=fields(size,interior,{n("itemId","Mission item ID",1,1,100),
        b("consumeItem","Remove item from inventory",true)}),
    retryPoint={retryName},
    collectSet=fields(pickupIds,{n("needed","Pick-ups needed (0 = all listed)",0,0,100),b("counter","Show counter on screen",true)}),
    kill={n("target","Actor ID (0 = enemy group)",0,0,100),t("actors","Or actor list (e.g. 1,3)","",120),
        c("enemyGroup","Enemy group","all",{"all","enemy1","enemy2","enemy3"})},
    dialogue=fields(targetActor,timed),
    playerDialogue=timed,
    playerRoute=fields({c("speed","Movement","walk",{"walk","run","sprint","crouch"}),
        b("lockPlayer","Lock player controls while walking",true),n("timeout","Timeout (seconds, 0 = none)",60,0,300),
        b("waitForRoute","Finish the route before a following cutscene",false),routeInterior,
        t("path","Route waypoints","",450)}),
    pager=fields({c("pagerSkin","Pager skin","Beeper 220",{"Beeper 220","Blue","Sumo Wordman"})},timed),
    phoneCall=fields({t("caller","Caller name","",30)},timed,{b("phoneLock","Lock player during call",false)}),
    approach=fields(targetActor,{{key="radius",label="Radius (m)",default=3,min=1,max=20,float=true,slider=true}}),
    actorTask=fields(targetActor,{c("task","Task","move",{"move","patrol","hold","clear","drive follow player","drive attack player"}),
        followDistance("task","drive follow player"),
        b("patrolLoop","Loop patrol",true),c("patrolSpeed","Patrol speed","run",patrolSpeeds),
        t("path","Waypoints X,Y,Z separated by ;","",D.maxPath)}),
    vehicleRoute=fields(targetCar,{c("routeAction","Action","drive",{"drive","stop"}),
        b("waitForRoute","Wait for route completion",false)},vehicleRouteSettings,{vehiclePath}),
    changeEnvironment={c("weather","Weather",-1,weatherChoices),n("hour","Hour (-1 = unchanged)",-1,-1,23),
        n("minute","Minute",0,0,59)},
    modifyVehicle=fields(targetCar,{n("integrity","Integrity % (-1 = unchanged)",-1,-1,200),
        n("newPaintjob","Paintjob (-1 = unchanged)",-1,-1,3),
        c("lockState","Locks","unchanged",{"unchanged","locked","unlocked"}),
        c("engine","Engine","unchanged",{"unchanged","on","off"})}),
    enter=fields(targetCar,stay),
    destroy=targetCar,
    deliver=fields(targetCar,size,interior,stay),
    warp=fields({warpPlayer},targetCar,passengers,stay,guestVehicles),
    damage=fields(targetCar,{n("threshold","Integrity at or below (%)",50,1,199)}),
    photoDeadActor=fields(targetActor,{n("maximum","Camera range (m)",35,3,100)}),
    photo=fields(targetCar,{n("maximum","Camera range (m)",35,3,100)}),
    stalkVehicle=fields(targetCar,tail,seconds),
    stalkActor=fields(targetActor,tail,seconds),
    board=fields(targetActor,{n("vehicle","Vehicle ID",1,1,50)},passengers,
        {c("entrySpeed","Approach","walk",{"instant","walk","run","sprint"}),
         b("waitForBoarding","Wait for actor to enter",true)}),
    countdown=seconds, message=timed, wait=timed,
    missionTimer={c("timerAction","Action","add",{"add","remove","set","stopwatch","off"}),n("timerSeconds","Seconds (add / remove / set)",30,1,3600)},
    -- money is added to / subtracted from the mission payout; real money is only ever paid at the end of a rewarded mission
    money={c("moneyAction","Action","give",{"give","take"}),n("moneyAmount","Amount ($)",500,1,1000000)},
    picture={t("image","Picture link or mission image (PNG / JPG / GIF)","",400),
        c("picturePos","Position","center",D.picturePositions),n("pictureSize","Width (% of screen)",40,5,100),
        n("seconds","Seconds on screen",5,1,120),b("pictureWait","Wait until it ends (off: next objective starts at once)",true),
        b("pictureFade","Fade in and out",true)},
    gunner=fields(targetCar,{c("gunnerAction","Action","mount",{"mount","dismount"}),
        c("gunnerAnchor","Mount on","vehicle",{"vehicle","ground"}),
        f("gunnerGX","Ground position X",0,-8100,8100),f("gunnerGY","Ground position Y",0,-8100,8100),
        f("gunnerGZ","Ground position Z",0,-100,1000),
        f("gunnerX","Position X on vehicle (m)",0,-10,10),f("gunnerY","Position Y on vehicle (m)",-0.3,-10,10),
        f("gunnerZ","Position Z on vehicle (m)",1,-10,10),
        f("gunnerRz","Facing (degrees, 0 = vehicle front / north on the ground)",0,0,360),
        n("gunnerWeapon","Weapon (0 = keep current)",30,0,46),n("gunnerAmmo","Ammo",500,1,9999)}),
    glue=fields(targetCar,{c("glueAction","Action","attach",{"attach","detach"}),b("glueLock","Lock player controls",true)},
        glueOffsets,anim),
    teleport=fields(interior,{n("rot","Facing (degrees)",0,0,360),n("skin","Player skin",-1,-1,312),
        n("teleportWeapon","Give weapon (0 = none)",0,0,46),n("teleportAmmo","Ammo",100,1,9999),
        n("teleportHealth","Set health (0 = unchanged)",0,0,200)}),
    animation=fields(anim,timed,{b("animationLoop","Loop animation",true),b("waitForAnimation","Wait for animation")}),
    -- Point of view: the camera stays at the placed spot for the rest of the mission (until another point of view
    -- or an "End point of view"). "fixed camera" turns to follow the player; "2D side view" films from the side and
    -- the player only moves left / right (the line across the view from the spot to where the player stands).
    pov=fields(interior,{c("povMode","View","fixed camera",{"fixed camera","2D side view"}),
        f("povHeight","Camera height above the spot (m)",4,0,60),
        b("aimAssist","Aim assist toward the nearest enemy",true),n("aimRange","Aim assist range (m)",60,10,200)}),
    -- Race (like Cesar's and Wu Zi Mu's): checkpoints in order, rival actors drive them in their cars.
    -- The course is the race's own recording (a car or a train ride); the checkpoints are laid along it.
    race={t("rivals","Rival actor IDs, each at the wheel (e.g. 1,2,3)","",120),
        n("laps","Laps",1,1,9),n("racePlace","Finish in place or better",1,1,9),
        n("raceCountdown","Countdown (seconds, 0 = none)",3,0,10),n("raceSpacing","Checkpoint every (m)",60,20,400),
        n("size","Checkpoint radius (m)",8,3,30),b("inVehicle","Checkpoints count in a vehicle only",true),
        {key="routeRec",label="Recorded course",default="",length=90000,hidden=true}},
    actorAnimation=fields(targetActor,anim,timed,{b("animationLoop","Loop animation",true)}),
}
for _,suffix in ipairs({"A","B"}) do
    for _,axis in ipairs({"x","y","z","interior"}) do
        local label="Checkpoint "..suffix.." "..axis:upper()
        local key=axis..suffix
        extra.parallel[#extra.parallel+1]=axis=="interior" and n(key,label,-1,-1,255) or f(key,label,0,-8000,8000)
    end
end

function D.parallelPoint(o,suffix,startInterior)
    local interior=o["interior"..suffix]
    return {x=o["x"..suffix],y=o["y"..suffix],z=o["z"..suffix],size=o.size,
        interior=interior==-1 and (startInterior or 0) or interior}
end

function D.teleportSkinLabel(player)
    if player.skin == -1 then return "Unchanged" end
    return player.customModel or ("%s (%d)"):format(DyomSkinNames[player.skin] or "Skin",player.skin)
end

function D.objective(kind)
    if kind == "cutscene" then return fields(cutsceneSubtitle,audio,cutsceneOptions,cutsceneFrames) end
    if kind == "changeEnvironment" or kind == "missionTimer" or kind == "money" then return fields({base[2]},extra[kind]) end
    if kind == "retryPoint" then return extra[kind] end
    if kind == "pov" then return fields({base[2]},coords,extra.pov) end
    if kind == "povOff" then return fields({base[2]}) end
    local translated = kind == "message" or kind == "dialogue" or kind == "playerDialogue" or kind == "phoneCall" or kind == "pager"
    return fields(base,translated and {subtitleKey} or {},D.positions[kind] and coords or {},extra[kind] or {},
        objectivesWithMarkers[kind] and markerColours or {})
end

-- Fields shown in the inspector. Cutscene frames are set with the free camera instead.
function D.inspector(kind)
    if kind == "cutscene" then return fields(cutsceneSubtitle,audio,cutsceneOptions) end
    if kind == "actorTask" or kind == "vehicleRoute" or kind == "playerRoute" then
        local options = D.objective(kind)
        options[#options] = nil
        return options
    end
    return D.objective(kind)
end

function D.read(field, value)
    if value == nil then return field.default end
    if field.allowZero and tonumber(value)==0 then return 0 end
    if field.key=="inputLetters" then
        if type(value)=="string" and #value<=16 and value:match("^[a-zA-Z]+$") then return value:upper() end
        return nil
    end
    if field.key=="cameraPath" and not D.cameraPoints(value) then return nil end
    if field.trunk and field.values then
        local id=D.weaponVariant(value)
        if id then return id end
    end
    if field.values then
        for _, option in ipairs(field.values) do if value == option then return value end end
    elseif type(field.default) == "boolean" then
        if type(value) == "boolean" then return value end
    elseif field.min then
        if field.key=="followDistance" and type(value)=="string" then value=value:gsub(",",".") end
        local number = tonumber(value)
        local position = field.key == "x" or field.key == "y" or field.key == "z" or field.key == "rot"
        if number and number == number and number >= field.min and number <= field.max
            and (position or field.float or number % 1 == 0) then return number end
    elseif type(value) == "string" then
        if field.multiline then
            value = value:gsub("\r\n","\n"):gsub("\r","\n")
            if field == D.endingText then
                local _, breaks = value:gsub("~n~","\n"):gsub("\n","")
                if breaks > 2 then return nil end
            end
            local length = utf8.len(value)
            if length and length <= field.length and not value:find("[%z\1-\9\11-\31\127]") then
                return value
            end
        elseif #value <= field.length and not value:find("%c") then
            return value
        end
    end
    return nil
end

-- Converted DYOM missions may hold up to 200 actors and 100 vehicles (server.lua cleanMission): their actor and
-- vehicle ID fields get that range. Only for legacy missions; the editor keeps its own limits.
local legacyFields = setmetatable({}, {__mode = "k"})
function D.legacyFields(list)
    if type(list) ~= "table" then return list end
    if legacyFields[list] then return legacyFields[list] end
    local out = {}
    for i, field in ipairs(list) do
        local copy = field
        local label = type(field.label) == "string" and field.label or ""
        local wider
        if field.max == 100 and label:find("^Actor ID") then wider = 200
        elseif field.max == 50 and (label:find("^Vehicle ID") or field.key == "vehicle" or field.key == "glue") then wider = 100
        -- placed objects plus the objects of DYOM's object objectives (DyomObjects.MAX_LEGACY_OBJECTS)
        elseif field.max == 100 and label:find("^Object ID") then wider = 200
        -- DYOM checkpoints and delivery points can be much bigger than the editor's 20 m
        elseif field.key == "size" and field.max == 20 then wider = 60 end
        if wider then
            copy = {}
            for k, v in pairs(field) do copy[k] = v end
            copy.max = wider
        end
        out[i] = copy
    end
    legacyFields[list] = out
    return out
end

function D.apply(list, input, output)
    for _, field in ipairs(list) do
        local value = D.read(field, input[field.key])
        if value == nil then return false, "Invalid " .. field.label .. "." end
        output[field.key] = value
    end
    return true
end

function D.ids(value, limit)
    local ids, seen = {}, {}
    if value == "" then return ids end
    for part in (value .. ","):gmatch("(.-),") do
        local id = tonumber(part:match("^%s*(%d+)%s*$"))
        if not id or id < 1 or id > limit or seen[id] then return nil end
        ids[#ids+1], seen[id] = id, true
    end
    return ids
end

function D.clothing(value)
    local list, seen = {}, {}
    if value == "" then return list end
    for part in (value .. ";"):gmatch("(.-);") do
        local kind, texture, model = part:match("^%s*(%d+)%s*,%s*([%w_]+)%s*,%s*([%w_]+)%s*$")
        kind = tonumber(kind)
        if not kind or kind > 17 or seen[kind] then return nil end
        list[#list+1], seen[kind] = {kind,texture,model}, true
    end
    return list
end

-- First entry into the checkpoint cylinder. Clip the segment against the
-- horizontal circle and the height interval, including sloped approaches.
-- Gaps over one second or jumps over 90 m/s only test the new position.
function D.markerEntry(last,sample,cx,cy,radius,low,high)
    local x,y,z,now = unpack(sample)
    local inside = z >= low and z <= high and (x-cx)^2+(y-cy)^2 <= radius^2
    local dt = last and now-last[4]
    if not dt or dt <= 0 or dt > 1000 then return inside and now or nil end
    local dx,dy,dz = x-last[1],y-last[2],z-last[3]
    local length2 = dx*dx+dy*dy
    if length2+dz*dz > (90*dt/1000)^2 then return inside and now or nil end
    local first,final = 0,1
    if dz ~= 0 then
        local a,b = (low-last[3])/dz,(high-last[3])/dz
        first,final = math.max(0,math.min(a,b)),math.min(1,math.max(a,b))
        if first > final then return end
    elseif z < low or z > high then return end
    local ox,oy = last[1]-cx,last[2]-cy
    local c = ox*ox+oy*oy-radius*radius
    if length2 > 0 then
        local dot = ox*dx+oy*dy
        local discriminant = dot*dot-length2*c
        if discriminant < 0 then return end
        local root = math.sqrt(discriminant)
        first = math.max(first,(-dot-root)/length2)
        final = math.min(final,(-dot+root)/length2)
        if first > final then return end
    elseif c > 0 then return end
    return last[4]+dt*first
end

function D.crossedMarker(...)
    return D.markerEntry(...) ~= nil
end

function D.inStage(row, index)
    return row and row.spawn <= index and (row.hide == 0 or index <= row.hide)
end

-- Mission music link: only http(s) links; Google Drive and Dropbox share links are turned into direct download links.
-- Returns the usable link ("" when empty) or nil, reason when the text is not a link.
-- YouTube links: returns the 11 character video id and the start offset in seconds, or nil when it is not a video link.
function D.youtubeId(text)
    text = tostring(text or "")
    local id = text:match("^https?://[%w%.]*youtube%.com/watch%?[^#]*v=([%w_%-]+)")
        or text:match("^https?://[%w%.]*youtube%.com/shorts/([%w_%-]+)")
        or text:match("^https?://[%w%.]*youtube%.com/embed/([%w_%-]+)")
        or text:match("^https?://[%w%.]*youtube%.com/live/([%w_%-]+)")
        or text:match("^https?://youtu%.be/([%w_%-]+)")
    if not id or #id ~= 11 then return nil end
    local start = tonumber(text:match("[?&]t=(%d+)")) or tonumber(text:match("[?&]start=(%d+)")) or 0
    return id,math.min(start,86400)
end

-- Picture links: direct PNG, JPG or GIF links, Google Drive and Dropbox share links (converted to direct downloads)
function D.pictureUrl(text)
    text = tostring(text or ""):gsub("^%s+",""):gsub("%s+$","")
    local id = D.imageId(text)
    if id then return "image:"..id end
    if text == "" or D.audioFileId(text) then return nil,"Enter a picture link." end
    if D.youtubeId(text) then return nil,"That is a YouTube link, not a picture." end
    local url,err = D.musicUrl(text)
    if not url then return nil,(err:gsub("audio","picture")) end
    return url
end

function D.audioFileId(source)
    if type(source) ~= "string" then return nil end
    local name = source:match("^audio:(.+)$")
    if not name or #name > 150 or name:find('[%c/\\:<>|?*"]') or name:sub(1,1) == "." then return nil end
    local ext = name:lower():match("%.([a-z0-9]+)$")
    if ext == "mp3" or ext == "ogg" or ext == "wav" then return name:lower() end
end

function D.subtitleKey(key)
    return type(key) == "string" and #key <= 64 and key:match("^[%w_][%w_.%-]*$") and key or nil
end

function D.musicUrl(text)
    text = tostring(text or ""):gsub("^%s+",""):gsub("%s+$","")
    if text == "" then return "" end
    local id = D.audioFileId(text)
    if id then return "audio:" .. id end
    if #text > 400 then return nil,"The audio link is too long." end
    if not text:find("^https?://[%w%-%.]+") or text:find("[%c%s\"'<>]") then return nil,"The audio link must be a web address (http or https)." end
    local video,start = D.youtubeId(text)
    if video then return "https://www.youtube.com/watch?v="..video..(start > 0 and "&t="..start or "") end
    if text:find("^https?://[%w%.]*youtube%.com") or text:find("^https?://youtu%.be") then
        return nil,"That YouTube link is not a single video (playlists and channels are not supported)."
    end
    local id = text:match("^https?://drive%.google%.com/file/d/([%w_%-]+)")
        or text:match("^https?://drive%.google%.com/open%?.*id=([%w_%-]+)")
        or text:match("^https?://drive%.google%.com/uc%?.*id=([%w_%-]+)")
        or text:match("^https?://docs%.google%.com/uc%?.*id=([%w_%-]+)")
    if id then return "https://drive.google.com/uc?export=download&id="..id end
    if text:find("^https?://www%.dropbox%.com/") then
        local base,query = text:match("^([^?]+)%?(.*)$")
        local params = {}
        for param in (query or ""):gmatch("[^&]+") do
            if not param:match("^dl=") and not param:match("^raw=") then params[#params+1] = param end
        end
        params[#params+1] = "dl=1"
        return (base or text).."?"..table.concat(params,"&")
    end
    return text
end

-- share of the normal damage that mission actors deal to players (MTA peds hit much harder than in single player)
D.actorDamage = 0.5

function D.waypoints(path)
    local result = {}
    for point in (path .. ";"):gmatch("(.-);") do
        local x,y,z = point:match("^%s*([%d%.%-]+)%s*,%s*([%d%.%-]+)%s*,%s*([%d%.%-]+)%s*$")
        x,y,z = tonumber(x),tonumber(y),tonumber(z)
        if not x or not y or not z or math.max(math.abs(x),math.abs(y),math.abs(z)) > 8000 then return nil end
        result[#result+1] = {x,y,z}
    end
    return result
end

-- Has a walker reached this route point? Shared by actor routes, action steps and the player route so they all
-- agree. Besides "close enough", a point counts as reached when the walker ran past it (it is behind, close by:
-- no circling round it) or when it is out of reach above / below (placed in the air or under the ground).
-- rot = the walker's heading in degrees (optional).
function D.waypointReached(x,y,z,point,speed,rot)
    local dx,dy = point[1]-x,point[2]-y
    local flat = math.sqrt(dx*dx+dy*dy)
    local dz = math.abs(z-(point[3] or z))
    local radius = (speed == "sprint" and 2.0) or (speed == "run" and 1.6) or 1.2
    if flat <= radius and dz <= 4 then return true end
    if flat <= 3 and dz > 4 then return true end
    if rot and flat <= 3.5 and flat > 0.01 then
        local toward = -math.deg(math.atan2(dx,dy))
        local diff = math.abs(((toward-rot+180)%360)-180)
        if diff > 110 then return true end
    end
    return false
end

-- Short legs can fit entirely inside the normal running radius. Check both
-- neighbours so the turn and the exit from a narrow doorway stay distinct.
function D.tightActorPoint(path,index,loop,interior)
    if interior > 0 then return true end
    local point = path[index]
    for side=-1,1,2 do
        local other = path[index+side]
        if not other and loop and #path>1 then other = path[side<0 and #path or 1] end
        if other then
            local dx,dy = point[1]-other[1],point[2]-other[2]
            if dx*dx+dy*dy <= 2.5*2.5 then return true end
        end
    end
    return false
end

function D.actorPointReached(x,y,z,point,speed,tight)
    if not tight then return D.waypointReached(x,y,z,point,speed) end
    local dx,dy = point[1]-x,point[2]-y
    return dx*dx+dy*dy <= 0.55*0.55 and math.abs(z-(point[3] or z)) <= 1.75
end

-- Progress watch for one walker: returns true when it has not got closer to the point for `ms` (stuck at a
-- wall, a fence, a point it can never reach) so the caller can give that point up instead of trying forever.
function D.waypointStuck(watch,point,flat,now,ms)
    local paused = watch.seen and now-watch.seen > 1500   -- not walking for a while (fight, cutscene): start over
    watch.seen = now
    if watch.point ~= point or paused then
        watch.point,watch.best,watch.at = point,flat,now
        return false
    end
    if flat < watch.best-0.5 then
        watch.best,watch.at = flat,now
        return false
    end
    return now-watch.at > (ms or 5000)
end

function D.readActorActions(actions,kinds)
    kinds = kinds or D.actorActionFields
    if actions == nil then return {} end
    if type(actions)~="table" or #actions>D.maxActorActions then return nil,"Invalid action queue size." end
    local result = {}
    for index,step in ipairs(actions) do
        local choices = type(step)=="table" and kinds[step.kind]
        if not choices then return nil,("Step %d has an unknown action."):format(index) end
        local row = {kind=step.kind}
        local ok,reason = D.apply(choices,step,row)
        if not ok then return nil,("Step %d. %s"):format(index,reason) end
        if step.kind=="move" then
            local path = step.path
            local points = type(path)=="string" and #path<=D.maxPath and D.waypoints(path)
            if not points or #points==0 then return nil,("Place waypoints for step %d."):format(index) end
            row.path = path
        elseif step.kind=="animation" and (row.block=="" or row.anim=="") then
            return nil,("Choose an animation for step %d."):format(index)
        end
        result[index] = row
    end
    return result
end

function D.vehicleHealth(percent)
    return 250 + percent * 7.5
end

-- Bring distant trailers into streaming range before GTA aligns the hitches.
-- Frozen editor copies can also follow a moving preview with a measured offset.
function D.placeTrailer(truck,trailer,model,length,height)
    local x,y,z = getElementPosition(truck)
    local _,_,heading = getElementRotation(truck)
    local rad = math.rad(heading)
    length = length or (model <= 591 and 9 or 4)
    setElementRotation(trailer,0,0,heading)
    setElementPosition(trailer,x+math.sin(rad)*length,y-math.cos(rad)*length,z+(height or 0))
end

-- A truck or rail vehicle can be reused after the previous trailer disappears.
function D.checkTrailer(vehicles, index, row)
    local train = D.isTrain(row.model)
    local key = train and "trainAttach" or "trailerAttach"
    local id = row[key] or 0
    if train and (row.trailerAttach or 0)>0 then
        return false, ("Train #%d cannot be attached as a road trailer."):format(index)
    end
    if id == 0 then return true end
    local front = vehicles[id]
    if train then
        if not front or not D.isTrain(front.model) or index==id then
            return false, ("Choose another rail vehicle in front of train #%d."):format(index)
        end
        local seen = {[index]=true}
        local nextId = id
        while vehicles[nextId] and D.isTrain(vehicles[nextId].model) do
            if seen[nextId] then return false, "Train attachments cannot form a loop." end
            seen[nextId] = true
            nextId = vehicles[nextId].trainAttach
        end
    else
        local compatible = D.trailerTows[row.model]
        if not front or id == index or not compatible or not compatible[front.model] then
            return false, ("Choose a compatible towing vehicle for trailer #%d."):format(index)
        end
    end
    local first = math.max(row.spawn or 0, front.spawn or 0)
    local function last(v) return (v.hide or 0)>0 and v.hide or math.huge end
    local finish = math.min(last(row), last(front))
    if first > finish or (row.interior or 0) ~= (front.interior or 0) then
        return false, ("Vehicles #%d and #%d must appear together in the same interior."):format(index,id)
    end
    for other,v in ipairs(vehicles) do
        if other ~= index and v[key] == id and D.isTrain(v.model)==train and (v.spawn or 0) <= finish and last(v) >= first then
            return false, ("Vehicle #%d cannot tow vehicles #%d and #%d at once."):format(id,index,other)
        end
    end
    return true
end

-- Can enough expired pick-ups be missing to block this objective?
-- A previous collection of K out of N allows at most N-K omissions in
-- its set. Search for a single choice of omissions satisfying *all* sets,
-- since overlapping objectives may guarantee more than any set alone.
local function canMissPickups(collections,expired,needed)
    if needed>#expired then return false end
    local limits,budget={},0
    for _,id in ipairs(expired) do limits[id]={} end
    for _,previous in ipairs(collections) do
        local limit={left=#previous.ids-previous.needed}
        local overlap=0
        for _,id in ipairs(previous.ids) do
            if limits[id] then overlap=overlap+1 end
        end
        if limit.left+#expired-overlap<needed then return false end
        if limit.left<overlap then
            budget=budget+limit.left
            for _,id in ipairs(previous.ids) do
                local list=limits[id]
                if list then list[#list+1]=limit end
            end
        end
    end
    -- Each omission spends one unit in every set containing that ID.
    -- If even the cheapest choices exceed the total, skip the search.
    table.sort(expired,function(a,b) return #limits[a]<#limits[b] end)
    for i=1,needed do budget=budget-#limits[expired[i]] end
    if budget<0 then return false end
    -- At most 20 editor pick-ups. Legacy collections require all IDs.
    local function choose(first,count)
        for i=first,#expired-count+1 do
            local list=limits[expired[i]]
            local allowed=true
            for _,limit in ipairs(list) do
                if limit.left==0 then allowed=false; break end
            end
            if allowed then
                if count==1 then return true end
                for _,limit in ipairs(list) do limit.left=limit.left-1 end
                if choose(i+1,count-1) then return true end
                for _,limit in ipairs(list) do limit.left=limit.left+1 end
                if #list==0 then return false end
            end
        end
        return false
    end
    return choose(1,needed)
end

-- Only the leading engine or tram plays a ride. Attached vehicles follow it.
function D.checkTrainRide(row,changes)
    changes=changes or {}
    local kind=D.TRAINS[tonumber(changes.model or row.model)]
    if not kind or kind=="carriage" or (changes.trainAttach or row.trainAttach or 0)>0
        or (changes.trainMode or row.trainMode)~="ride" then return true end
    if not DyomTrainRide.decode(changes.trainRide or row.trainRide or "") then
        return false,"Record a train ride first or choose a different Train mode."
    end
    return true
end

function D.checkMission(m)
    local function stageOkay(row)
        local count = #m.objectives
        local survival = row.survive or 0
        return row.spawn <= count and row.hide <= count and survival <= count and (row.actionStart or 0) <= count
            and (row.hide == 0 or row.hide >= math.max(row.spawn,survival))
            and (survival == 0 or survival >= row.spawn)
    end
    for _, rows in ipairs({m.peds,m.vehicles,m.pickups}) do
        for i, row in ipairs(rows) do
            if not stageOkay(row) then return false, ("Invalid spawn/hide/protect stage on %s #%d."):format(row.name,i) end
        end
    end
    local function seatExists(vehicle, seat)
        local cap = getVehicleMaxPassengers(vehicle.model)
        return cap ~= false and seat <= cap
    end
    for index, vehicle in ipairs(m.vehicles) do
        local valid, reason = D.checkTrailer(m.vehicles,index,vehicle)
        if not valid then return false,reason end
        valid,reason=D.checkTrainRide(vehicle)
        if not valid then return false,("Vehicle ID %d: %s"):format(index,reason) end
        for step,action in ipairs(vehicle.actions or {}) do
            local stage=action.objective or 0
            if stage>#m.objectives or (vehicle.hide or 0)>0 and stage>vehicle.hide then
                return false,("Vehicle ID %d sequence step %d starts on an unavailable objective."):format(index,step)
            end
        end
        if vehicle.drivePath and vehicle.drivePath~="" then
            local path = D.waypoints(vehicle.drivePath)
            if not D.canDriveRoute(vehicle.model) or not path or #path < (vehicle.routeLoop and 2 or 1) then
                return false,("Vehicle ID %d needs a supported road vehicle and valid waypoints."):format(index)
            end
        end
    end
    local occupied, carriers = {}, {}
    for index, ped in ipairs(m.peds) do
        for step,action in ipairs(ped.actions or {}) do
            local stage=action.objective or 0
            if stage>#m.objectives or ((ped.hide or 0)>0 and math.max(ped.actionStart or 0,stage)>ped.hide) then
                return false,("Actor #%d step %d starts on an unavailable objective."):format(index,step)
            end
        end
        local id = ped.dropPickup or 0
        if id > 0 then
            local pickup = m.pickups[id]
            if not pickup then return false,("Actor ID %d refers to missing pick-up #%d."):format(index,id) end
            if carriers[id] then return false,("Pick-up #%d already belongs to actor #%d."):format(id,carriers[id]) end
            local last = math.min(ped.hide > 0 and ped.hide or #m.objectives, pickup.hide > 0 and pickup.hide or #m.objectives)
            if ped.mustSurvive or ped.spawn > last or (ped.survive or 0) > 0 and ped.survive >= last then
                return false,("Actor ID %d cannot drop pick-up #%d during its active stages."):format(index,id)
            end
            carriers[id] = index
        end
        if not D.validActorBehaviour(ped.group,ped.behaviour) then
            return false,("Actor ID %d has a behaviour that does not match its group."):format(index)
        end
        if ped.behaviour == "PATROL" then
            local path = D.waypoints(ped.patrolPath or "")
            if not path or #path < 2 then return false,("Actor ID %d needs at least two patrol waypoints."):format(index) end
        end
        if (ped.glue or 0) > 0 then
            if ped.vehicle > 0 then return false,("Actor ID %d cannot be glued and in a vehicle seat."):format(index) end
            if not D.inStage(m.vehicles[ped.glue],ped.spawn) then
                return false,("Actor ID %d is glued to a vehicle that is not there when the actor appears."):format(index)
            end
        end
        if ped.vehicle > 0 then
            local vehicle = m.vehicles[ped.vehicle]
            local key = ped.vehicle .. ":" .. ped.seat
            if not D.inStage(vehicle,ped.spawn) or not seatExists(vehicle,ped.seat) then
                return false,"An actor's starting vehicle or seat is unavailable."
            end
            for _, other in ipairs(occupied[key] or {}) do
                if (ped.hide == 0 or other.spawn <= ped.hide) and (other.hide == 0 or ped.spawn <= other.hide) then
                    return false,"Two actors share the same starting seat."
                end
            end
            occupied[key] = occupied[key] or {}
            occupied[key][#occupied[key]+1] = ped
        end
    end
    local missionItems,collections,locks = {},{},{}
    for id,car in ipairs(m.vehicles) do locks[id]=car.locked end
    for i, o in ipairs(m.objectives) do
        local function invalid(reason) return false, ("Objective #%d. %s"):format(i,reason) end
        if o.type == "missionItemCollect" then
            if missionItems[o.itemId] ~= nil then return invalid("Mission item IDs must be unique.") end
            if not o.itemName:find("%S") then return invalid("Enter a mission item name.") end
            missionItems[o.itemId] = true
        elseif o.type == "missionItemDeliver" then
            if not missionItems[o.itemId] then return invalid("Place its collection objective before delivery.") end
            if o.consumeItem then missionItems[o.itemId] = false end
        elseif o.type == "parallel" then
            if o.taskA == o.taskB then
                if o.taskA=="Checkpoint" then
                    local a,b=D.parallelPoint(o,"A",m.start.int),D.parallelPoint(o,"B",m.start.int)
                    if a.x==b.x and a.y==b.y and a.z==b.z and a.interior==b.interior then
                        return invalid("Choose two different checkpoints.")
                    end
                elseif o.refA == o.refB then return invalid("Choose two different tasks.") end
            end
            for _, suffix in ipairs({"A","B"}) do
                local spec = D.parallelTasks[o["task"..suffix]]
                local id = o["ref"..suffix]
                if spec.group and spec.group ~= "objects" then
                    local row = m[spec.group][id]
                    if not D.inStage(row,i) then return invalid("Task "..suffix.." target is unavailable at this stage.") end
                    if spec.action == "destroy" and (row.mustSurvive or row.survive >= i) then
                        return invalid("Task "..suffix.." actor must survive this stage.")
                    end
                    if spec.action == "enter" and locks[id] then return invalid("Task "..suffix.." vehicle is locked.") end
                end
            end
        end
        local car = m.vehicles[D.vehicleTargets[o.type] and o.target or o.vehicle]
        local groundGunner = o.type == "gunner" and o.gunnerAnchor == "ground"
        if groundGunner and o.gunnerAction == "mount" and o.gunnerGX == 0 and o.gunnerGY == 0 and o.gunnerGZ == 0 then
            return invalid("Set the ground position of the mounted gunner (Place visually button).")
        end
        if D.refsVehicle(o) or o.type == "board" then
            if not D.inStage(car,i) then return invalid("Vehicle is unavailable on this stage.") end
            if o.seat and not (m.legacy and o.type=="warp") and not seatExists(car,o.seat) then return invalid("Vehicle has no such seat.") end
            if o.type=="modifyVehicle" and (o.lockState=="locked" or o.lockState=="unlocked") then
                locks[o.target]=o.lockState=="locked"
            end
            if o.type == "enter" and locks[o.target] then return invalid("Vehicle is locked.") end
            if (o.type == "destroy" or o.type == "damage") and car.proof then return invalid("Vehicle is invulnerable.") end
            if o.type == "destroy" and car.survive >= i then return invalid("The vehicle must survive this stage.") end
            if o.stay and (o.type == "enter" or o.type == "warp") and car.hide == i then
                return invalid("A vehicle that must be kept cannot disappear at this stage.")
            end
            if o.type == "warp" and o.warpPlayer == "separate" then
                local used = {[o.target]=true}
                for slot=2,4 do
                    local id = o["warpVehicle"..slot] or 0
                    if id > 0 then
                        if used[id] then return invalid("Choose a different vehicle for each player.") end
                        used[id] = true
                        local vehicle = m.vehicles[id]
                        if not D.inStage(vehicle,i) or not seatExists(vehicle,o.seat) or (o.stay and vehicle.hide == i) then
                            return invalid(("Vehicle or seat unavailable for player %d."):format(slot))
                        end
                    end
                end
            end
        end
        if o.type == "kill" then
            local targets = D.ids(o.actors,math.max(100,#m.peds))
            if not targets then return invalid("Use actor numbers separated by commas.") end
            if #targets == 0 then
                if o.target > 0 then
                    targets[1] = o.target
                else
                    for j, ped in ipairs(m.peds) do
                        if D.inStage(ped,i) and (D.enemyMatch(ped.group,o.enemyGroup)
                            or ((ped.actionStart or 0)<=i and D.queuedEnemy(ped.actions or {},1,o.enemyGroup,i))) then
                            targets[#targets+1] = j
                        end
                    end
                end
            end
            if #targets == 0 then return invalid("No enemies on this stage.") end
            for _, id in ipairs(targets) do
                local ped = m.peds[id]
                if not D.inStage(ped,i) or ped.mustSurvive or ped.survive >= i then
                    return invalid("An actor is unavailable or must survive.")
                end
            end
        elseif D.actorTargets[o.type] and not D.inStage(m.peds[o.target],i) then
            return invalid("Actor is unavailable on this stage.")
        elseif o.type == "photoDeadActor" then
            local actor = m.peds[o.target]
            if actor.mustSurvive or (actor.survive or 0) >= i then
                return invalid("Cannot photograph a dead actor who must survive this stage.")
            end
        end
        if o.type == "actorTask" and (o.task == "move" or o.task == "patrol") then
            local path = D.waypoints(o.path)
            if not path or #path < (o.task == "patrol" and 2 or 1) then return invalid("Enter valid waypoints for this task.") end
        end
        if o.type == "playerRoute" then
            local path = D.waypoints(o.path)
            if not path or #path < 1 then return invalid("Place the route waypoints (Place waypoints button).") end
        end
        if o.type == "lowrider" then
            local problem = DyomLowrider.problem(o,car)
            if problem then return invalid(problem) end
        end
        if o.type == "race" then
            if not DyomRaceCourse then return invalid("The race module is unavailable.") end
            local points,_,courseError = DyomRaceCourse.points(o)
            if not points then return invalid(courseError or "Record the race course (Record course button).") end
            local rivals = D.ids(o.rivals or "",math.max(100,#m.peds))
            if not rivals then return invalid("Use rival actor numbers separated by commas.") end
            for _,id in ipairs(rivals) do
                local ped = m.peds[id]
                local car = ped and m.vehicles[ped.vehicle or 0]
                if not car or (ped.seat or 0) ~= 0 then
                    return invalid(("Rival actor %d must sit at the wheel of a vehicle."):format(id))
                end
                if D.TRAINS[car.model] == "carriage" then
                    return invalid(("Rival actor %d must drive an engine or tram, not a carriage."):format(id))
                elseif D.isTrain(car.model) then
                    if car.trainMode == "still" then return invalid(("Rival actor %d's train must drive or have a recorded ride."):format(id)) end
                elseif (car.routeRec or "") == "" then
                    return invalid(("Record a route for rival actor %d's car (vehicle %d)."):format(id,ped.vehicle))
                end
            end
        end
        if o.type == "vehicleRoute" and o.routeAction == "drive" then
            local path = D.waypoints(o.drivePath)
            if not D.canDriveRoute(car.model) or not path or #path < (o.routeLoop and 2 or 1) then
                return invalid("Select a supported road vehicle and place waypoints (two for a loop).")
            end
        end
        if o.type == "changeEnvironment" and o.weather==-1 and o.hour==-1 then
            return invalid("Select a weather or set the hour.")
        end
        if o.type == "cutscene" then
            if D.cameraActorModes[o.mode] and not D.inStage(m.peds[o.target],i) then
                return invalid("Actor is unavailable on this stage.")
            end
            if D.cameraFrameModes[o.mode] and not D.framed(o,false) then
                return invalid("Set the camera frame (Camera button) for this cutscene.")
            end
            if o.mode == "linear" and not D.framed(o,true) then
                return invalid("Set the end frame for the linear camera.")
            end
        end
        if o.pickups then
            local ids = D.ids(o.pickups,math.max(20,#m.pickups))
            if not ids or (#ids == 0 and o.type == "collectSet") then return invalid("Enter pick-up numbers separated by commas.") end
            local eligible,expired={},{}
            local needed=o.type=="collectSet" and (o.needed or 0)>0 and math.min(o.needed,#ids) or #ids
            for _, id in ipairs(ids) do
                local pickup,carrier = m.pickups[id],m.peds[carriers[id]]
                if not pickup then return invalid("A pick-up does not exist.") end
                -- A future spawn (or protected carrier) cannot count as a
                -- choice now, even when it will be available later.
                if carrier and (carrier.spawn > i or (carrier.survive or 0) >= i) then
                    if needed==#ids then return invalid(("Actor #%d cannot drop pick-up #%d yet."):format(carriers[id],id)) end
                elseif pickup.spawn<=i then
                    eligible[#eligible+1]=id
                    if not D.inStage(pickup,i) then expired[#expired+1]=id end
                end
            end
            if #eligible<needed then return invalid("Too few pick-ups can appear by this stage.") end
            if canMissPickups(collections,expired,#eligible-needed+1) then
                return invalid("A required pick-up may disappear before this stage.")
            end
            if #eligible>0 then collections[#collections+1]={ids=eligible,needed=needed} end
        end
        if o.minimum and o.maximum <= o.minimum then return invalid("Maximum distance must exceed minimum distance.") end
        if (o.type == "animation" or o.type == "actorAnimation") and (o.block == "" or o.anim == "") then
            return invalid("Select an animation block and name.")
        end
    end
    return true
end


-- Places and skins of co-op players 2 to 4 that the author sets apart from player 1: for the start of the mission
-- (M.player.coopPlayers) and for every Teleport player objective (its coopPlayers). Both are one short text, so
-- missions without them stay the same:
--   "2:x:y:z:facing:interior:skin:mission skin|3:..." - an empty place or skin means "as usual"
-- (mission skin names cannot contain ":" or "|", see D.assetName)
do
    DyomCoopPlayers = {FIRST = 2, LAST = 4}
    local C = DyomCoopPlayers

    local function number(text, low, high, whole)
        local value = tonumber(text)
        if not value or value ~= value or value < low or value > high or whole and value % 1 ~= 0 then return nil end
        return value
    end

    local function parse(text)
        local players = {}
        if text == "" then return players end
        for part in (text .. "|"):gmatch("(.-)|") do
            local fields = {}
            for field in (part .. ":"):gmatch("(.-):") do fields[#fields + 1] = field end
            local id = number(fields[1], C.FIRST, C.LAST, true)
            if #fields ~= 8 or not id or players[id] then return nil end
            local row = {}
            if fields[2] ~= "" then
                row.x, row.y, row.z = number(fields[2], -8000, 8000), number(fields[3], -8000, 8000), number(fields[4], -8000, 8000)
                row.rot, row.interior = number(fields[5], 0, 360), number(fields[6], 0, 255, true)
                if not (row.x and row.y and row.z and row.rot and row.interior) then return nil end
            end
            if fields[8] ~= "" then
                row.customModel, row.skin = D.assetName(fields[8]), 7
                if not row.customModel then return nil end
            elseif fields[7] ~= "" then
                row.skin = number(fields[7], 0, 400, true)
                if not row.skin then return nil end
            end
            players[id] = row
        end
        return players
    end

    -- {[2]={x=,y=,z=,rot=,interior=,skin=,customModel=}, ...}; nil when the text is damaged. x is nil without a place of
    -- its own, skin is nil without a skin of its own. The result is shared: use C.copy before changing it.
    local known, count = {}, 0
    function C.read(text)
        if text == nil or text == false then text = "" end
        if type(text) ~= "string" then return nil end
        if known[text] == nil then
            if count > 200 then known, count = {}, 0 end
            known[text], count = parse(text) or false, count + 1
        end
        return known[text] or nil
    end

    function C.copy(players)
        local copy = {}
        for id, row in pairs(players or {}) do
            copy[id] = {}
            for key, value in pairs(row) do copy[id][key] = value end
        end
        return copy
    end

    function C.write(players)
        local parts = {}
        for id = C.FIRST, C.LAST do
            local row = players[id]
            if row and (row.x or row.skin) then
                local place = row.x and ("%.2f:%.2f:%.2f:%.1f:%d"):format(row.x, row.y, row.z, row.rot or 0, row.interior or 0) or "::::"
                parts[#parts + 1] = ("%d:%s:%s:%s"):format(id, place, row.skin and not row.customModel and ("%d"):format(row.skin) or "", row.customModel or "")
            end
        end
        return table.concat(parts, "|")
    end

    -- the format a lobby pick has: a skin id, or {customModel=} for a skin from the mission's folder
    function C.pick(row)
        if not row or not row.skin then return nil end
        return row.customModel and {customModel = row.customModel} or row.skin
    end

    -- for the list of objectives and the menus: "2, 4" for the players with something of their own
    function C.summary(text)
        local ids = {}
        local players = C.read(text) or {}
        for id = C.FIRST, C.LAST do if players[id] then ids[#ids + 1] = tostring(id) end end
        return table.concat(ids, ", ")
    end

    -- the server's check when a mission is saved or played: valid(skin) says whether GTA has it
    function C.clean(text, valid)
        local players = C.read(text)
        if not players then return nil end
        players = C.copy(players)
        for _, row in pairs(players) do
            if row.skin and not row.customModel and not valid(row.skin) then row.skin = nil end
        end
        return C.write(players)
    end

    local field = {key = "coopPlayers", label = "Co-op players 2-4", default = "", length = 900, hidden = true}
    D.player[#D.player + 1] = field
    local original = D.objective
    function D.objective(kind)
        local fields = original(kind)
        if kind == "teleport" then fields[#fields + 1] = field end
        return fields
    end
end
