-------------------------------------------------------------------------------
-- DYOM Legacy player (experimental)
--
-- Plays original DYOM 8.1 .dat missions from the "legacy" folder. It is a separate entity:
-- it only reads and plays, there is no editor for it. The .dat is parsed here natively and
-- turned into a mission table for the normal mission runtime (so co-op, retry, HUD, combat AI
-- and cutscenes all work), with a few legacy-only rules:
--   * stage semantics follow the DYOM 8.1 script (objective numbers are 0-based, an entity is
--     present while spawnwith <= current objective < hidewith);
--   * vehicle routes are not driven by an actor: DYOM's route points are turned into a carrec recording
--     (carrec_build.lua, the same robotic playback as routes drawn in the editor); models the recorder does not
--     support and drivers chasing the player use the simpler robotic movement (client/legacy_robot.lua);
--   * every DYOM 8.1 feature and its MTA DYOM counterpart is listed in LEGACY_DYOM81.md;
--   * actors sit in the nearest car, route drivers follow DYOM's speed styles, actors with
--     "leave car" step out when the route ends.
-- Everything here is untested in-game. Tweak the LEGACY table below to experiment.
-------------------------------------------------------------------------------

local LEGACY = {
    CACHE_MINUTES = 30,   -- a converted mission nobody used for this long leaves the memory cache
    -- Enemy balance for DYOM missions (DYOM authors often use 250-500 health, which MTA peds take literally):
    HEALTH_EXTRA = 0.25,   -- health above 100 counts this much (250 -> 138, 500 -> 150)
    HEALTH_MAX = 150,      -- highest actor health
    ENEMY_ACCURACY = 0.6,  -- fraction of original accuracy for both enemy gangs and kill targets
    ACTOR_ACCURACY = 0.8,  -- friends and neutral actors
    ENEMY_DAMAGE = 0.25,    -- damage legacy actors deal to players (1 = full)
    SPAWN_SHIFT = 1,   -- DYOM objective j (0-based) = MTA objective j+1. Try 0 if actors show up one objective late.
    HIDE_SHIFT = 0,    -- extra shift for hide numbers
    Z_PED = 1.0,       -- DYOM stores ground level, MTA places the centre
    Z_CAR = 1.0,
    ROUTE_MAX_POINTS = 256, -- DYOM3's pizza chase alone has 95
    PATH_MAX_CHARS = 1800, -- must match D.maxPath
    FOLDER = "legacy",
}

DyomLegacy = {}
local D = DyomOptions

-------------------------------------------------------------------------------
-- Binary reading
-------------------------------------------------------------------------------
local function newReader(data)
    local r = {data=data,pos=1,size=#data}
    local byte = string.byte
    function r:need(n,label)
        if self.pos+n-1 > self.size then error(("EOF reading %s at %d"):format(label or "?",self.pos-1)) end
    end
    local function i32at(d,p)
        local a,b,c,e = byte(d,p,p+3)
        local v = a+b*256+c*65536+e*16777216
        if v >= 2147483648 then v = v-4294967296 end
        return v
    end
    local function f32at(d,p)
        local a,b,c,e = byte(d,p,p+3)
        local sign = e >= 128 and -1 or 1
        local exp = (e%128)*2+math.floor(c/128)
        local mant = (c%128)*65536+b*256+a
        if exp == 0 then return sign*mant*2^-149 end
        if exp == 255 then return mant == 0 and sign*math.huge or 0/0 end
        return sign*(1+mant/8388608)*2^(exp-127)
    end
    r.i32at,r.f32at = i32at,f32at
    function r:int(label) self:need(4,label); local v = i32at(self.data,self.pos); self.pos = self.pos+4; return v end
    function r:float(label) self:need(4,label); local v = f32at(self.data,self.pos); self.pos = self.pos+4; return v end
    function r:ints(count,label)
        self:need(count*4,label)
        local out = {}
        for i=1,count do out[i] = i32at(self.data,self.pos); self.pos = self.pos+4 end
        return out
    end
    function r:floats(count,label)
        self:need(count*4,label)
        local out = {}
        for i=1,count do out[i] = f32at(self.data,self.pos); self.pos = self.pos+4 end
        return out
    end
    function r:dual(count,label)
        self:need(count*4,label)
        local ints,floats = {},{}
        for i=1,count do
            ints[i],floats[i] = i32at(self.data,self.pos),f32at(self.data,self.pos)
            self.pos = self.pos+4
        end
        return ints,floats
    end
    function r:cstring(label)
        local stop = self.data:find("\0",self.pos,true)
        if not stop then error("Unterminated string " .. label) end
        local raw = self.data:sub(self.pos,stop-1)
        self.pos = stop+1
        -- Some missions store every text with a line break at the end (and maybe inside): drop the trailing ones
        -- and turn the others into GTA's own new line, ~n~. A raw line break is not allowed in single-line texts.
        raw = raw:gsub("[\r\n]+$",""):gsub("\r\n","~n~"):gsub("[\r\n]","~n~")
        -- Windows-1252 / Latin-1 to UTF-8 so accented characters survive
        return (raw:gsub("[\128-\255]",function(ch)
            local code = byte(ch)
            if code < 160 then return "?" end
            return utfChar and utfChar(code) or "?"
        end))
    end
    return r
end

local function finite(v) return v == v and v ~= math.huge and v ~= -math.huge end

-- Parses a DYOM 8.1 .dat (versions 1-6, same layout as the converter tool).
function DyomLegacy.parse(data)
    local r = newReader(data)
    local rawVersion = r:int("version")
    local version = math.abs(rawVersion)
    if version < 1 or version > 6 then error("Unsupported DYOM version " .. rawVersion) end
    local name,author = r:cstring("name"),r:cstring("author")
    local intro1 = version >= 3 and r:cstring("intro1") or ""
    local intro2 = version >= 3 and r:cstring("intro2") or ""
    local intro3 = version >= 3 and r:cstring("intro3") or ""
    local audio = version >= 6 and r:cstring("audio") or ""
    local objSlots = version >= 5 and 100 or (version == 4 and 50 or 20)
    local carSlots = version >= 5 and 50 or 20
    local puSlots = version >= 5 and 50 or 20

    local function validHeader(p)
        local cSz = version >= 4 and 20 or 16
        local sSz = version >= 3 and 24 or 20
        local pSz = version >= 4 and 36 or 32
        if p+cSz+sSz+pSz-1 > r.size then return false end
        local i32,f32 = r.i32at,r.f32at
        local oc,ac,cc,pc = i32(data,p),i32(data,p+4),i32(data,p+8),i32(data,p+12)
        if oc < 0 or oc > objSlots or ac < 0 or ac > 100 or cc < 0 or cc > carSlots or pc < 0 or pc > puSlots then return false end
        if version >= 4 then local obc = i32(data,p+16); if obc < 0 or obc > 100 then return false end end
        local s = p+cSz
        local tl,tod,w,mn,mx = i32(data,s),i32(data,s+4),i32(data,s+8),i32(data,s+12),i32(data,s+16)
        if tl < 0 or tl > 36000000 or tod < 0 or tod > 23 or w < 0 or w > 22 or mn < 0 or mn > 6 or mx < 0 or mx > 6 then return false end
        if version >= 3 then local pr = i32(data,s+20); if pr < 0 or pr > 255 then return false end end
        local q = s+sSz
        local px,py,pz,pa = f32(data,q),f32(data,q+4),f32(data,q+8),f32(data,q+12)
        if not (finite(px) and finite(py) and finite(pz) and finite(pa)) then return false end
        if math.abs(px) > 4000 or math.abs(py) > 4000 or pz < -200 or pz > 2000 or pa < -360 or pa > 720 then return false end
        if math.abs(px)+math.abs(py)+math.abs(pz) <= 1 then return false end
        local pi,pm,pw,pam = i32(data,q+16),i32(data,q+20),i32(data,q+24),i32(data,q+28)
        if pi < 0 or pi > 20 or pm < 0 or pm > 1032 or pw < 0 or pw > 48 or pam < 0 or pam > 99999 then return false end
        if version >= 4 then local ph = i32(data,q+32); if ph < 0 or ph > 10000 then return false end end
        return true
    end
    if not validHeader(r.pos) then
        for d=1,256 do
            if validHeader(r.pos+d) then r.pos = r.pos+d; break end
        end
    end

    local objCount,actorCount,carCount,pickupCount = r:int(),r:int(),r:int(),r:int()
    local objectCount = version >= 4 and r:int() or 0
    if objCount<0 or objCount>objSlots or actorCount<0 or actorCount>100 or carCount<0 or carCount>carSlots
        or pickupCount<0 or pickupCount>puSlots or objectCount<0 or objectCount>100 then
        error("Invalid entity counts in DYOM header")
    end
    local timeLimit,timeOfDay,weather,minWanted,maxWanted = r:int(),r:int(),r:int(),r:int(),r:int()
    local properties = version >= 3 and r:int() or 0
    local player = {x=r:float(),y=r:float(),z=r:float(),a=r:float(),interior=r:int(),model=r:int(),weapon=r:int(),ammo=r:int()}
    if not (finite(player.x) and finite(player.y) and finite(player.z) and finite(player.a)) then
        error("Invalid player position in DYOM header")
    end
    player.health = version >= 4 and r:int() or 100

    local oX,oY,oZ,oA = r:floats(objSlots),r:floats(objSlots),r:floats(objSlots),r:floats(objSlots)
    local oInt,oType = r:ints(objSlots),r:ints(objSlots)
    local oMod,oModF = r:dual(objSlots)
    local oData = r:ints(objSlots)
    local oAm,oAmF = r:dual(objSlots)
    local oCol,oColF = r:dual(objSlots)
    local oProp,oHp = r:ints(objSlots),r:ints(objSlots)
    local oAcc,oAccF = r:dual(objSlots)
    local oTL,oAnim,oDist,oDistF = {},{},{},{}
    for i=1,objSlots do oTL[i],oAnim[i],oDist[i],oDistF[i] = 0,-1,0,0 end
    if version >= 3 then oTL,oAnim = r:ints(objSlots),r:ints(objSlots) end
    if version >= 5 then oDist,oDistF = r:dual(objSlots) end
    local oText = {}
    for i=1,objSlots do oText[i] = r:cstring("text") end

    local objectives = {}
    for i=1,math.max(0,math.min(objSlots,objCount)) do
        objectives[i] = {x=oX[i],y=oY[i],z=oZ[i],a=oA[i],interior=oInt[i],type=oType[i],model=oMod[i],modelFloat=oModF[i],
            data=oData[i],ammo=oAm[i],ammoFloat=oAmF[i],markerColor=oCol[i],markerColorFloat=oColF[i],props=oProp[i],
            health=oHp[i],accuracy=oAcc[i],accuracyFloat=oAccF[i],timeLimit=oTL[i],anim=oAnim[i],distInt=oDist[i],
            distFloat=oDistF[i],text=oText[i] or ""}
    end

    if actorCount > 0 then
        local function ok(p)
            if p+403 > r.size then return false end
            local m0,g0 = r.i32at(data,p),r.i32at(data,p+400)
            return m0 >= 0 and m0 <= 1050 and (g0 == 4 or g0 == 24 or g0 == 25 or g0 == 26)
        end
        if not ok(r.pos) then
            for d=1,128 do if ok(r.pos+d) then r.pos = r.pos+d; break end end
        end
    end
    local aMod,aGang = r:ints(100),r:ints(100)
    local aX,aY,aZ,aA = r:floats(100),r:floats(100),r:floats(100),r:floats(100)
    local aInt,aWep,aAm,aProp,aHp,aAcc = r:ints(100),r:ints(100),r:ints(100),r:ints(100),r:ints(100),r:ints(100)
    local aSp,aHd,aMl = r:ints(100),r:ints(100),r:ints(100)
    local aAnim,aDist = {},{}
    for i=1,100 do aAnim[i],aDist[i] = -1,0 end
    if version >= 3 then aAnim = r:ints(100) end
    if version >= 5 then aDist = r:dual(100) end
    local actors = {}
    for i=1,math.max(0,math.min(100,actorCount)) do
        actors[i] = {model=aMod[i],gang=aGang[i],x=aX[i],y=aY[i],z=aZ[i],a=aA[i],interior=aInt[i],weapon=aWep[i],ammo=aAm[i],
            props=aProp[i],health=aHp[i],accuracy=aAcc[i],spawnWith=aSp[i],hideWith=aHd[i] == -1 and 1000 or aHd[i],
            mustLive=aMl[i],anim=aAnim[i],distInt=aDist[i]}
    end

    local cMod,cC1,cC2 = r:ints(carSlots),r:ints(carSlots),r:ints(carSlots)
    local cX,cY,cZ,cA = r:floats(carSlots),r:floats(carSlots),r:floats(carSlots),r:floats(carSlots)
    local cInt,cHp,cProp = r:ints(carSlots),r:ints(carSlots),r:ints(carSlots)
    local cSp,cHd,cMl = r:ints(carSlots),r:ints(carSlots),r:ints(carSlots)
    local cars = {}
    for i=1,math.max(0,math.min(carSlots,carCount)) do
        cars[i] = {model=cMod[i],color1=cC1[i],color2=cC2[i],x=cX[i],y=cY[i],z=cZ[i],a=cA[i],interior=cInt[i],health=cHp[i],
            props=cProp[i],spawnWith=cSp[i],hideWith=cHd[i] == -1 and 1000 or cHd[i],mustLive=cMl[i]}
    end

    local pMod,pAm,pMode = r:ints(puSlots),r:ints(puSlots),r:ints(puSlots)
    local pX,pY,pZ = r:floats(puSlots),r:floats(puSlots),r:floats(puSlots)
    local pSp,pHd = r:ints(puSlots),r:ints(puSlots)
    local pickups = {}
    for i=1,math.max(0,math.min(puSlots,pickupCount)) do
        pickups[i] = {model=pMod[i],ammo=pAm[i],mode=pMode[i],x=pX[i],y=pY[i],z=pZ[i],spawnWith=pSp[i],
            hideWith=pHd[i] == -1 and 1000 or pHd[i]}
    end

    local objects = {}
    if version >= 4 then
        local obMod = r:ints(100)
        local obX,obY,obZ = r:floats(100),r:floats(100),r:floats(100)
        local obRX,obRY,obRZ = r:floats(100),r:floats(100),r:floats(100)
        local obInt,obSp,obHd = r:ints(100),r:ints(100),r:ints(100)
        for i=1,math.max(0,math.min(100,objectCount)) do
            objects[i] = {model=obMod[i],x=obX[i],y=obY[i],z=obZ[i],rx=obRX[i],ry=obRY[i],rz=obRZ[i],
                interior=math.abs(obInt[i])%1000,rawInterior=obInt[i],spawnWith=obSp[i],hideWith=obHd[i] == -1 and 1000 or obHd[i]}
        end
    end

    -- route points: shared table of 400, indexed from 0 like in the script
    local points = {}
    if version >= 5 and r.pos+400*16-1 <= r.size then
        local link,px,py,pz = r:ints(400),r:floats(400),r:floats(400),r:floats(400)
        for i=1,400 do
            if link[i] ~= 0 or px[i] ~= 0 or py[i] ~= 0 or pz[i] ~= 0 then
                points[i-1] = {link=link[i],x=px[i],y=py[i],z=pz[i]}
            end
        end
    end

    return {version=version,name=name,author=author,intro={intro1,intro2,intro3},audio=audio,timeLimit=timeLimit,
        timeOfDay=timeOfDay,weather=weather,minWanted=minWanted,maxWanted=maxWanted,properties=properties,
        player=player,objectives=objectives,actors=actors,cars=cars,pickups=pickups,objects=objects,points=points}
end

-------------------------------------------------------------------------------
-- Translation to the mission format
-------------------------------------------------------------------------------
-- every DYOM 8.1 objective type (1-22) has an MTA equivalent now; this table stays for future gaps
local MTA_SKIPPED = {}
-- player "animations" that are really movement along a route
-- (scr.txt anim_req: -2 walk, -3 run, -9 sprint, -10 crouched walk; all follow a route)
local PLAYER_WALK = {[-2]=1,[-3]=2,[-9]=3,[-10]=4}
-- special actions mapped to ordinary animations: -12 aim forward, -7 dies on the spot (actors only)
local PLAYER_POSE = {[-12]={block="SHOP",anim="SHP_Gun_Aim",loop=true}}
-- player car actions: -4 enter car, -6 sit in car (both put the player in the nearest car), -5 leave car
local PLAYER_SEAT = {[-4]=true,[-5]=true,[-6]=true}
local ACTOR_POSE = {[-12]={block="SHOP",anim="SHP_Gun_Aim",loop=true},[-7]={block="CRACK",anim="crckdeth2",loop=true}}
local function headingTo(fromX,fromY,toX,toY) return (-math.deg(math.atan2(toX-fromX,toY-fromY)))%360 end
local MTA_COLORS = {[0]="default","red","green","blue","yellow","white"}
local HP_STEPS = {20,50,100,200}
local WALK_SPEED = {[-2]="walk",[-3]="run",[-9]="sprint",[-10]="crouch"}
local CUTSCENE_MODES = {[0]="static","linear","linear","follow actor","actor first person","actor third person",
    "follow player","player first person","player third person"}
local DRIVER_STYLES = {{lo=-1500,hi=-500,add=1000,kmh=72},{lo=-2500,hi=-1500,add=2000,kmh=108},{lo=-3500,hi=-2500,add=3000,kmh=144}}
-- trains, trailers and RC toys cannot follow a route; boats can (client/legacy_robot.lua drives them on the water)
local NON_ROUTE = {}
for _,model in ipairs({449,537,538,569,570,590,435,450,591,606,607,608,610,611,
    441,464,465,501,564,594}) do NON_ROUTE[model] = true end
-- DYOM special actors 1000-1032 (scr.txt generic_actor_load, load_special_actor names) -> MTA skin IDs
-- (MTA wiki "All Skins Page": the cutscene characters have their own IDs in MTA)
local SPECIAL_SKIN = {[1000]=303,[1001]=310,[1002]=5,[1003]=298,[1004]=292,[1005]=299,[1006]=268,[1007]=302,
    [1008]=272,[1009]=309,[1010]=305,[1011]=296,[1012]=267,[1013]=304,[1014]=2,[1015]=297,[1016]=293,[1017]=291,
    [1018]=266,[1019]=290,[1020]=300,[1021]=301,[1022]=308,[1023]=269,[1024]=311,[1025]=42,[1026]=270,[1027]=307,
    [1028]=265,[1029]=295,[1030]=1,[1031]=294,[1032]=306}
-- 289 is DYOM's "random actor": DYOM picks one of its regular peds or special actors each time
local RANDOM_ACTOR = 289
-- IDs San Andreas and MTA have no ped model for
local NO_SKIN = {[74]=true,[149]=true,[208]=true}
local function randomSkin()
    -- DYOM's own pick (scr.txt): 0, 7, 9-41, 43-64, 66-73, 75-85, 87-118, 120-148, 150-207, 209-264, 274-288, specials
    local r = math.random(0,298)
    if r > 0 then r = r+6 end
    if r > 7 then r = r+1 end
    if r > 41 then r = r+1 end
    if r > 64 then r = r+1 end
    if r > 73 then r = r+1 end
    if r > 85 then r = r+1 end
    if r > 207 then r = r+1 end
    if r > 118 then r = r+1 end
    if r > 148 then r = r+1 end
    if r > 264 then r = r+9 end
    if r > 288 then r = r+711 end
    return SPECIAL_SKIN[r] or (r <= 312 and not NO_SKIN[r] and r) or 0
end

-- Weapons --------------------------------------------------------------------------------------------------------
-- DYOM stores actor / player / target weapons as San Andreas weapon type IDs, which are the same in MTA (0-46).
-- DYOM adds 47 = jetpack and 48 = unarmed; 19-21 are unused slots ($DYOM_Weapon_model in scr.txt).
local function weaponId(raw)
    raw = tonumber(raw) or 0
    if raw < 0 or raw > 46 or (raw >= 19 and raw <= 21) then return 0 end
    return raw
end
-- Weapon pick-ups store the weapon's MODEL ID (create_weapon_pickup $DYOM_Weapon_model[...]). Model -> weapon ID.
local WEAPON_BY_MODEL = {[331]=1,[333]=2,[334]=3,[335]=4,[336]=5,[337]=6,[338]=7,[339]=8,[341]=9,[321]=10,[322]=11,
    [323]=12,[324]=13,[325]=14,[326]=15,[342]=16,[343]=17,[344]=18,[346]=22,[347]=23,[348]=24,[349]=25,[350]=26,[351]=27,
    [352]=28,[353]=29,[355]=30,[356]=31,[372]=32,[357]=33,[358]=34,[359]=35,[360]=36,[361]=37,[362]=38,[363]=39,[364]=40,
    [365]=41,[366]=42,[367]=43,[368]=44,[369]=45,[371]=46}
-- Pick-up models from the script's own object list (negative IDs, scr.txt "DEFINE OBJECT" -1 to -15)
local SCRIPT_PICKUP = {[-1]=1550,[-2]=1238,[-3]=1275,[-4]=2976,[-5]=1210,[-6]=2894,[-8]=1240,[-9]=1242,[-10]=1247,
    [-11]=1581,[-12]=371,[-13]=1239,[-14]=1253,[-15]=1212}
-- pick-up behaviour (create_pickup type): 3 = once, 15 = respawns, 2 = respawns quickly
local PICKUP_RESPAWN = {[3]=0,[15]=30,[2]=10}

-- What a DYOM pick-up model gives: weapon (with ammo), health, armour, bribe, jetpack or a plain object.
local function pickupKind(model,ammo)
    model = tonumber(model) or 0
    if model < 0 then model = SCRIPT_PICKUP[model] end
    if not model or model <= 0 then return nil end
    if model == 370 then return {kind="jetpack",model=370} end
    local weapon = WEAPON_BY_MODEL[model]
    if weapon then
        ammo = tonumber(ammo) or 0
        return {kind="weapon",model=model,weapon=weapon,ammo=math.max(1,math.min(9999,ammo > 0 and ammo or 100))}
    end
    if model == 1240 then return {kind="health",model=1240,amount=100} end
    if model == 1242 then return {kind="armour",model=1242,amount=100} end
    if model == 1247 then return {kind="bribe",model=1247} end
    if model < 321 or model > 19999 then return nil end
    return {kind="object",model=model}
end

-- property bits are numbered from 0 (SCM 08B4 "test ... bit N")
local function bit(value,n) return math.floor((tonumber(value) or 0)/2^n)%2 == 1 end

local objectTable,animTable
local function loadTables()
    if objectTable then return end
    objectTable,animTable = {},{}
    local i = 0
    for entry in DyomLegacyData.objects:gmatch("[^,]+") do
        local id,name = entry:match("^(%d*):(.*)$")
        objectTable[-(17+i)] = {id=tonumber(id),name=name}
        i = i+1
    end
    i = 0
    for entry in (DyomLegacyData.anims..","):gmatch("([^,]*),") do
        local block,anim,loop = entry:match("^([^:]*):([^:]*):?(.*)$")
        if block then animTable[i] = {block=block,anim=anim,loop=loop ~= "0"} end
        i = i+1
    end
end

local function mtaAnim(id)
    id = tonumber(id)
    if not id or id < 0 then return nil end
    return animTable[id]
end

-- DYOM 8.1 effect "objects" (scr.txt EFFECT_GETNAME / OBJECT_APPEAR): -16 fire, -15 explosion,
-- -388 to -454 particle effects, -455 and below explosions of type (-455 - model).
-- They become the editor's Effect objects (objects.lua), which every co-op player sees.
local EFFECT_NAMES,effectCount = {},0
for name in ("blood_heli camflash coke_puff explosion_crate explosion_door exhale gunflash gunsmoke puke riot_smoke shootlight tank_fire tree_hit_fir tree_hit_palm water_hydrant water_splash water_splash_big water_splsh_sml water_swim wallbust boat_prop carwashspray cement cloudfast coke_trail cigarette_smoke extinguisher flame fire fire_med fire_large flamethrower fire_bike fire_car insects heli_dust jetpack jetthrust nitro molotov_flame overheat_car prt_boatsplash prt_gunshell prt_sand prt_sand2 prt_smoke_huge prt_spark prt_spark_2 prt_splash prt_watersplash prt_wheeldirt petrolcan spraycan smoke30lit smoke30m smoke50lit smoke_flare teargas teargasAD vent vent2 water_ripples water_speed waterfall_end water_fnt_tme water_fountain WS_factorysmoke"):gmatch("%S+") do EFFECT_NAMES[-388-effectCount] = name; effectCount = effectCount+1 end
local EXPLOSION_BY_TYPE = {[0]="grenade","molotov","rocket","rocket_weak","car","car_quick","boat","heli","mine",
    "object","tank_grenade","small","tiny"}
local function legacyEffect(model)
    local n = tonumber(model)
    if not n then return nil end
    if n == -16 then return {kind="burning_fire",explosionType="grenade",fireSize=1.0,repeatSeconds=25},"fire" end
    if n == -15 then return {kind="explosion",explosionType="boat",fireSize=1.8,repeatSeconds=0},"explosion" end
    if EFFECT_NAMES[n] then return {kind=EFFECT_NAMES[n],explosionType="grenade",fireSize=1.8,repeatSeconds=0},EFFECT_NAMES[n] end
    if n <= -455 then
        local kind = EXPLOSION_BY_TYPE[-455-n] or "grenade"
        return {kind="explosion",explosionType=kind,fireSize=1.8,repeatSeconds=0},"explosion " .. kind
    end
end

local function mtaObject(model)
    local n = tonumber(model)
    if not n then return nil,"invalid model ID" end
    if n > 0 then
        if n < 321 or n > 19999 then return nil,nil,"model " .. n .. " is not an object" end
        return n,"MTA_" .. n
    end
    -- -1 to -15 are the script's own objects (money bag, briefcase, health, money...); -16 is the cigar glow effect
    if SCRIPT_PICKUP[n] then return SCRIPT_PICKUP[n],"script object " .. n end
    if n == -16 or n <= -388 then return nil,nil,"effect (" .. n .. ") is not a physical object" end
    local entry = objectTable[n]
    if not entry then return nil,nil,"unrecognised DYOM object (" .. n .. ")" end
    if not entry.id then return nil,nil,entry.name .. " has no MTA model" end
    return entry.id,entry.name
end

local function snapHealth(raw)
    raw = tonumber(raw) or 0
    if raw <= 0 then return 100 end
    if raw <= 35 then return 20 end
    local best,dist = HP_STEPS[1],math.abs(raw-HP_STEPS[1])
    for i=2,#HP_STEPS do
        local d = math.abs(raw-HP_STEPS[i])
        if d <= dist then best,dist = HP_STEPS[i],d end
    end
    return best
end

-- actors keep their real health (MTA allows 1-200; DYOM's default 100)
local function actorHealth(raw)
    raw = tonumber(raw) or 0
    if raw <= 0 then return 100 end
    if raw > 100 then raw = 100+(raw-100)*LEGACY.HEALTH_EXTRA end
    return math.max(1,math.min(LEGACY.HEALTH_MAX,math.floor(raw+0.5)))
end
-- DYOM cars use GTA health (1000 = undamaged); MTA uses integrity steps in %
local function carIntegrity(raw)
    raw = tonumber(raw) or 0
    if raw <= 0 then return 100 end
    return snapHealth(raw/10)
end
-- car property bits: 1 bulletproof, 2 explosion proof, 3 tyre proof, 4 damage proof, 5 locked, 10 health bar
local function carTraits(props,row)
    row.bullets,row.explosions,row.tyres,row.proof = bit(props,1),bit(props,2),bit(props,3),bit(props,4)
    row.locked,row.bar = bit(props,5),bit(props,10)
    return row
end

local function validCar(model)
    model = tonumber(model) or 0
    if model >= 400 and model <= 611 then return model end
    return 411
end

local function round(v,places)
    local m = 10^(places or 3)
    return math.floor((v or 0)*m+0.5)/m
end

-- GTA San Andreas car colour table (carcols.dat "col", indices 0-126). DYOM stores car colours as
-- these indices; MTA sets vehicle colours as RGB, so they become the editor's hex colour fields.
local SA_PALETTE = {}
for rgb in ("0,0,0;245,245,245;42,119,161;132,4,16;38,55,57;134,68,110;215,142,16;76,117,183;189,190,198;94,112,114;70,89,122;101,106,121;93,126,141;88,89,90;214,218,214;156,161,163;51,95,63;115,14,26;123,10,42;159,157,148;59,78,120;115,46,62;105,30,59;150,145,140;81,84,89;63,62,69;165,169,167;99,92,90;61,74,104;151,149,146;66,31,33;95,39,43;132,148,171;118,123,124;100,100,100;90,87,82;37,37,39;45,58,53;147,163,150;109,122,136;34,25,24;111,103,95;124,28,42;95,10,21;25,56,38;93,27,32;157,152,114;122,117,96;152,149,134;173,176,176;132,137,136;48,79,69;77,98,104;22,34,72;39,47,75;125,98,86;158,164,171;156,141,113;109,24,34;78,104,129;156,156,152;145,115,71;102,28,38;148,157,159;164,167,165;142,140,70;52,26,30;106,122,140;170,173,142;171,152,143;133,31,46;111,130,151;88,88,83;154,167,144;96,26,35;32,32,44;164,160,150;170,157,132;120,34,43;14,49,109;114,42,63;123,113,94;116,29,40;30,46,50;77,50,47;124,27,68;46,91,32;57,90,131;109,40,55;167,162,143;175,177,177;54,65,85;109,108,110;15,106,137;32,75,107;43,62,87;155,159,157;108,132,149;77,93,96;174,155,127;64,108,143;31,37,59;171,146,118;19,69,115;150,129,108;100,104,106;16,80,130;161,153,131;56,86,148;82,86,97;127,105,86;140,146,154;89,110,135;71,53,50;68,98,79;115,10,39;34,52,87;100,13,27;163,173,198;105,88,83;155,139,128;98,11,28;91,93,94;98,68,40;115,24,39;27,55,109;236,106,174"):gmatch("[^;]+") do
    local r,g,b = rgb:match("(%d+),(%d+),(%d+)")
    SA_PALETTE[#SA_PALETTE+1] = ("#%02X%02X%02X"):format(tonumber(r),tonumber(g),tonumber(b))
end
local function paletteHex(index)
    index = tonumber(index)
    return index and index >= 0 and SA_PALETTE[index+1] or ""
end
local function carColors(row, c1, c2)
    row.paintPrimaryHex,row.paintSecondaryHex = paletteHex(c1),paletteHex(c2)
    return row
end

local function hex(text)
    return (tostring(text):gsub(".",function(ch) return ("%02x"):format(ch:byte()) end))
end

local function pedRow(o)
    local row = {spawn=0,hide=0,survive=0,arrow=false,arrowSize=1.0,arrowColor="default",x=0,y=0,z=3,rot=0,interior=0,
        mustSurvive=false,name="Actor",bar=false,model=0,health=100,weapon=0,ammo=500,dropWeapon=true,accuracy=50,
        group="neutral",behaviour="Legacy",combatStyle="balanced",followVehicle=true,attackRadius=45.0,showAttackRadius=true,fightRivals=true,
        patrolPath="",patrolLoop=true,patrolSpeed="walk",shoot=500,shootPreset="manual",follow=20,vehicleFire=true,dual=false,
        vehicle=0,seat=0,block="",anim="",actions={},routeFirst=false,routeSight=false}
    for k,v in pairs(o) do row[k] = v end
    local enemy = row.group == "enemy1" or row.group == "enemy2"
    local scale = enemy and LEGACY.ENEMY_ACCURACY or LEGACY.ACTOR_ACCURACY
    row.accuracy = round(math.max(0,math.min(100,row.accuracy)) * scale,0)
    return row
end
local function vehRow(o)
    local row = {spawn=0,hide=0,survive=0,arrow=false,arrowSize=1.0,arrowColor="default",x=0,y=0,z=3,rot=0,interior=0,
        name="Vehicle",model=411,bar=false,hp=100,locked=false,proof=false,bullets=false,explosions=false,tyres=false,
        paintjob=-1,rims=0,paintPrimary="Default",paintSecondary="Default",paintPrimaryHex="",paintSecondaryHex="",
        headlightHex="",routeLoop=false,routeScale=100,routeSpeed=30,routeRec="",drivePath=""}
    for k,v in pairs(o) do row[k] = v end
    return row
end
local function pickupRow(o)
    local row = {spawn=0,hide=0,arrow=false,arrowSize=1.0,arrowColor="default",x=0,y=0,z=3,rot=0,interior=0,name="Pick-up",
        kind="object",model=1274,weapon=28,ammo=100,amount=50,respawn=0}
    for k,v in pairs(o) do row[k] = v end
    return row
end

local function followChain(points,head)
    local pts,seen,loop,truncated = {},{},false,false
    local i = head
    while points[i] and not seen[i] do
        if #pts >= LEGACY.ROUTE_MAX_POINTS then truncated = true; break end
        seen[i] = true
        local p = points[i]
        pts[#pts+1] = {x=p.x,y=p.y,z=p.z}
        if p.link > 0 then i = p.link else loop = p.link == -2; break end
    end
    return pts,loop,truncated
end

local function enc(p) return ("%.2f,%.2f,%.2f"):format(p.x,p.y,p.z) end
local function routePath(pts)
    local use = {}
    for k,p in ipairs(pts) do
        local prev = use[#use]
        if not prev or math.sqrt((p.x-prev.x)^2+(p.y-prev.y)^2) > 0.2 then use[#use+1] = p end
    end
    if #use == 0 then use = {pts[1]} end
    local function join(list) local out = {}; for i,p in ipairs(list) do out[i] = enc(p) end; return table.concat(out,";") end
    while #join(use) > LEGACY.PATH_MAX_CHARS and #use > 2 do
        local thinned = {}
        for k,p in ipairs(use) do if k == 1 or k == #use or k%2 == 1 then thinned[#thinned+1] = p end end
        use = thinned
    end
    return join(use),#use
end

-- DYOM 8.1 moving objects (scr.txt PROX_MOVE / PERM_MOVE). The object's interior value is
-- M*1000000 + P*1000 + interior:
--   M = 1: a gate, door or lift that opens while the player is near. Point P holds the open position,
--          the point it links to the open rotation, and the next one the time (x) and trigger distance (y).
--   M = 2, 3, 4: moves all the time at 0.1, 1 or 5 m/s through pairs of points from P on
--          (position, then rotation); the chain ends with -1 (stop) or -2 (start again).
-- DYOM moves 20 steps per "second", one step per 30 ms wait (about 33 ms in game).
local STEP_MS = 33
local PERM_SPEED = {[2]=0.1,[3]=1.0,[4]=5.0}
local function movingObject(points,ob,index,skip)
    local raw = math.abs(tonumber(ob.rawInterior) or 0)
    local mode = math.floor(raw/1000000)
    local first = math.floor(raw/1000)%1000
    if mode == 1 then
        local open = points[first]
        local angles = open and open.link > 0 and points[open.link]
        local timing = angles and angles.link > 0 and points[angles.link]
        if not timing then
            skip(("Object %d: the opening points of the moving object were not found"):format(index))
            return
        end
        return "proximity",{
            closed={ob.x,ob.y,ob.z,ob.rx,ob.ry,ob.rz},
            open={open.x,open.y,open.z,angles.x,angles.y,angles.z},
            ms=math.max(100,math.floor(timing.x*20*STEP_MS+0.5)),
            distance=math.max(0.5,timing.y)}
    elseif PERM_SPEED[mode] then
        local legs,loop = {},false
        local i,seen = first,{}
        while points[i] and not seen[i] and #legs < 14 do
            seen[i] = true
            local position = points[i]
            local rotation = position.link > 0 and points[position.link]
            if not rotation then break end
            legs[#legs+1] = ("%.2f:%.2f:%.2f:%.1f:%.1f:%.1f"):format(position.x,position.y,position.z,
                rotation.x%360,rotation.y%360,rotation.z%360)
            seen[position.link] = true
            if rotation.link > 0 then i = rotation.link else loop = rotation.link == -2; break end
        end
        if #legs == 0 then
            skip(("Object %d: the route of the moving object was not found"):format(index))
            return
        end
        -- speed!mode!face!yawOffset!spin!pause!zOffset!points (objects.lua route movement)
        return "route",("%.2f!%s!0!0.0!0.0!0.0!0.00!%s"):format(math.max(0.2,PERM_SPEED[mode]),
            loop and "loop" or "once",table.concat(legs,"/"))
    end
end

local function driverInfo(distance)
    for _,style in ipairs(DRIVER_STYLES) do
        if distance < style.hi and distance > style.lo then return distance+style.add,style.kmh end
    end
end

-- DYOM puts "sit in car / enter car" actors into the nearest car (< 999 m) that exists at that objective,
-- also counting the car of the objective that is current when the actor spawns.
-- passenger seats of a model (MTA counts the driver apart); 3 when the server function is not there (tests)
local function maxPassengers(model)
    local n = getVehicleMaxPassengers and getVehicleMaxPassengers(model)
    return tonumber(n) or 3
end

local function findActorCar(m,a,objVehicle)
    local cur = a.spawnWith
    local best,min = nil,999
    for i,c in ipairs(m.cars) do
        if c.interior == a.interior and c.spawnWith <= cur and c.hideWith > cur then
            local d = math.sqrt((a.x-c.x)^2+(a.y-c.y)^2+(a.z-c.z)^2)
            if d < min then min,best = d,{index=i,model=c.model,x=c.x,y=c.y,z=c.z} end
        end
    end
    for i,o in ipairs(m.objectives) do
        if o.interior == a.interior and objVehicle[i] and (i-1 == cur or objVehicle.previous[cur+1] == i) then
            local d = math.sqrt((a.x-o.x)^2+(a.y-o.y)^2+(a.z-o.z)^2)
            if d < min then min,best = d,{index=objVehicle[i],model=o.model,x=o.x,y=o.y,z=o.z} end
        end
    end
    return best
end

function DyomLegacy.translate(m,fileKey)
    loadTables()
    local skipped = {}
    local function skip(text) skipped[#skipped+1] = text end
    local function toSkin(raw,label)
        local n = tonumber(raw) or 0
        if n == RANDOM_ACTOR then return randomSkin() end
        if NO_SKIN[n] then
            skip(label .. ": model " .. n .. " is not a ped model, replaced with skin 0")
            return 0
        end
        if n >= 0 and n <= 312 then return n end
        if SPECIAL_SKIN[n] then return SPECIAL_SKIN[n] end
        skip(label .. ": special actor model " .. n .. " has no MTA skin, replaced with skin 0")
        return 0
    end
    -- DYOM gangs: 24 enemy, 26 second enemy gang, 25 friend, 4 neutral
    local function group(g) return g == 24 and "enemy1" or g == 26 and "enemy2" or g == 25 and "friend" or "neutral" end
    -- actor property bits: 1 hold, 2 aware, 3 follow, 4 headshot, 6 health bar (DYOM_actorpropbit_*)
    -- Headshots kill at once in DYOM; the headshot bit makes the actor immune to that.
    local function actorTraits(props,gang,row)
        local friend,enemy = gang == 25,gang == 24 or gang == 26
        if bit(props,1) and (friend or enemy) then row.behaviour = friend and "ALLY_HOLD" or "GUARD" end
        if bit(props,3) and friend then row.behaviour = "ALLY_FOLLOW" end
        if bit(props,2) then row.attackRadius = 60 end
        row.headshot = bit(props,4) and "immune" or "instant"
        if bit(props,6) then row.bar = true end
    end

    -- objective numbering: skipped objective types are removed
    -- (the header's wanted limits are applied when the mission starts, see stageBuilt: no extra objective, so a
    -- 100-objective DYOM mission stays at 100 and DYOM objective numbers equal MTA objective numbers)
    local oldToNew,kept = {},0
    for i,o in ipairs(m.objectives) do
        if MTA_SKIPPED[o.type] then skip(("Objective %d: %s (type %d) is not implemented"):format(i,MTA_SKIPPED[o.type],o.type))
        elseif o.type == 22 and not (mtaAnim(o.anim) or PLAYER_WALK[o.anim] or PLAYER_POSE[o.anim] or PLAYER_SEAT[o.anim] or o.anim == -11) then
            skip(("Objective %d: player action %d has no equivalent, skipped"):format(i,o.anim))
        elseif type(o.type) ~= "number" or o.type < 1 or o.type > 22 or o.type % 1 ~= 0 then
            -- not a DYOM 1-8.1 objective (an empty slot, a newer type): it gets no objective, so it must not take a
            -- number either (every later spawn / hide stage pointed one objective too far: "Invalid spawn/hide stage")
            skip(("Objective %d: unknown objective type %s, skipped"):format(i,tostring(o.type)))
        else kept = kept+1; oldToNew[i] = kept end
    end
    -- DYOM current objective j (0-based) is MTA objective j+1.
    -- Spawn: appears when objective j starts -> first kept objective with 1-based number >= j+1.
    local function mapSpawn(s)
        s = tonumber(s) or 0
        if s <= 0 then return 0 end
        local n = s+LEGACY.SPAWN_SHIFT
        if n <= 0 then return 0 end
        for k=n,#m.objectives do if oldToNew[k] then return oldToNew[k] end end
        return kept
    end
    -- Hide: gone when objective h starts -> last kept objective with 1-based number <= h is the last one it is present.
    -- returns nil when the entity would never exist.
    local function mapHide(h)
        h = tonumber(h) or 0
        if h >= 1000 then return 0 end
        h = h+LEGACY.HIDE_SHIFT
        -- DYOM authors use 999 and similar for "never": anything past the last objective never hides
        if h >= #m.objectives then return 0 end
        for k=math.min(h,#m.objectives),1,-1 do if oldToNew[k] then return oldToNew[k] end end
        return nil
    end
    local function stageOf(row,sp,hd)
        if hd == nil then return false end
        local spawn = mapSpawn(sp)
        if hd ~= 0 and spawn > hd then return false end
        row.spawn,row.hide = spawn,hd
        return true
    end

    -- entities that are never visible keep their slot (objectives refer to them by number): they exist only during
    -- the last objective, in an interior nobody uses
    local function hideForever(row)
        row.spawn,row.hide,row.survive,row.interior = kept,kept,0,250
        if row.vehicle then row.vehicle,row.seat = 0,0 end
    end

    -- DYOM_mission_car survives successive markers, weather and timers. Keep the
    -- association in the converted mission, never in a global or a player slot.
    local objVehicle = {previous={}}
    local info = {leave={},chase={},routes={},drivers={},enter={},prox={},placed=#m.cars,
        previous={},markerCars={},noBlip={},seatActions={}}
    do
        local vi,active = #m.cars,nil
        local clears = {[3]=true,[5]=true,[6]=true,[7]=true,[19]=true,[22]=true}
        for i,o in ipairs(m.objectives) do
            local stage = oldToNew[i]
            if stage then
                objVehicle.previous[i] = active
                info.previous[stage] = objVehicle[active]
                if o.type==1 or o.type==2 or o.type==4 then info.noBlip[stage]=o.markerColor==-1 end
                if o.type == 1 or o.type == 9 then
                    vi = vi+1
                    objVehicle[i] = vi
                    active = (o.type == 9 or not bit(o.props,8)) and i or nil
                elseif clears[o.type] then
                    active = nil
                elseif o.type == 2 or o.type == 4 then
                    info.markerCars[stage] = objVehicle[active]
                end
            end
        end
    end
    -- Hidden actors keep their indices for references, but cannot occupy
    -- a seat or own a route. mapHide can be nil for those actors.
    local function visibleActor(a)
        return stageOf({},a.spawnWith,mapHide(a.hideWith))
    end
    local carRoutes,actorCar,seatUse = {},{},{}
    -- Keep every driver's instructions, including successive users of one
    -- car. The vehicle index alone cannot distinguish their routes.
    local function rememberRoute(veh,actor,pts,loop,kmh)
        local path,count = routePath(pts)
        local route={path=path,loop=loop and count>1,kmh=kmh,actor=actor,points=pts}
        info.drivers[actor]={vehicle=veh,route=route}
        carRoutes[veh]=carRoutes[veh] or route
    end
    for i,a in ipairs(m.actors) do
        local an = a.anim
        if (an == -4 or an == -6) and visibleActor(a) then
            local found = findActorCar(m,a,objVehicle)
            if not found then skip(("Actor %d: sits in a car but none was found within 999 m"):format(i-1))
            else
                local d = a.distInt
                local seat = (d > 0 and d <= 8) and d or 0
                local sp,hd = mapSpawn(a.spawnWith),mapHide(a.hideWith)
                local function clashes(at)
                    for _,other in ipairs(seatUse[found.index .. ":" .. at] or {}) do
                        if (hd == 0 or other.sp <= hd) and (other.hd == 0 or sp <= other.hd) then return true end
                    end
                    return false
                end
                -- a passenger whose seat is taken, or that the model does not have (seat 3 of a two-door car),
                -- takes another free passenger seat (DYOM's own put_actor would leave it out of the car)
                local seats = maxPassengers(found.model)
                if seat > 0 and (seat > seats or clashes(seat)) then
                    local wanted = seat
                    seat = nil
                    for other = 1,seats do if not clashes(other) then seat = other; break end end
                    if seat then skip(("Actor %d: seat %d of car %d is not free, it takes seat %d"):format(i-1,wanted,found.index,seat)) end
                end
                local key = found.index .. ":" .. tostring(seat)
                if not seat or clashes(seat) then skip(("Actor %d: no free seat in car %d"):format(i-1,found.index))
                else
                    seatUse[key] = seatUse[key] or {}
                    seatUse[key][#seatUse[key]+1] = {sp=sp,hd=hd or 0}
                    actorCar[i] = {veh=found.index,seat=seat}
                    if seat == 0 and d < 0 then
                        local head,kmh = driverInfo(d)
                        if d == -4 or d == -5 then
                            if NON_ROUTE[found.model] then skip(("Actor %d: vehicle model %d cannot chase"):format(i-1,found.model))
                            else
                                local chase={mode=d == -4 and "attack" or "follow",actor=i,model=found.model}
                                info.drivers[i]={vehicle=found.index,chase=chase}
                                info.chase[found.index]=info.chase[found.index] or chase
                            end
                        elseif head then
                            if NON_ROUTE[found.model] then skip(("Actor %d: vehicle model %d cannot follow a route"):format(i-1,found.model))
                            else
                                local pts,loop,truncated = followChain(m.points,head)
                                if #pts == 0 then skip(("Actor %d: driver route point %d does not exist"):format(i-1,head))
                                else
                                    if truncated then skip(("Actor %d: driver route cut at %d points"):format(i-1,LEGACY.ROUTE_MAX_POINTS)) end
                                    rememberRoute(found.index,i,pts,loop,kmh)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- "leave car" actors (-5) drive their car's route too (distInt is a driver route, as for -6) and step out
    -- where it ends (routeEnded); ignoring it left them sitting where they spawned: the DYOM3 pizza boy who
    -- rides off with the player in pursuit just stood still. Only the seated driver can start a route.
    for i,a in ipairs(m.actors) do
        local head,kmh
        if a.anim == -5 and a.distInt < 0 and visibleActor(a) then head,kmh = driverInfo(a.distInt) end
        local found = head and findActorCar(m,a,objVehicle)
        if found then
            if NON_ROUTE[found.model] then skip(("Actor %d: vehicle model %d cannot follow a route"):format(i-1,found.model))
            else
                local pts,loop,truncated = followChain(m.points,head)
                if #pts == 0 then skip(("Actor %d: driver route point %d does not exist"):format(i-1,head))
                else
                    if truncated then skip(("Actor %d: driver route cut at %d points"):format(i-1,LEGACY.ROUTE_MAX_POINTS)) end
                    rememberRoute(found.index,i,pts,loop,kmh)
                end
            end
        end
    end

    local peds = {}
    local pedSource = {}
    local pendingEnter = {}
    for i,a in ipairs(m.actors) do
        local an = a.anim
        local anim = mtaAnim(an)
        local veh,seat = 0,0
        local enterCar
        if (an == -4 or an == -6) and actorCar[i] then
            veh,seat = actorCar[i].veh,actorCar[i].seat
            if an == -4 then
                -- Enter Car starts on foot for every gang. Sit in Car keeps its spawn seat.
                enterCar = {veh=veh,seat=seat}
                veh,seat = 0,0
            end
        elseif an < -1 and not WALK_SPEED[an] and not ACTOR_POSE[an] and an ~= -11 and an ~= -5 and an ~= -4 and an ~= -6 and an ~= -8 then
            skip(("Actor %d: special animation %d is not mapped"):format(i-1,an))
        end
        local pose = ACTOR_POSE[an]
        if pose then anim = pose end
        -- "hide": the actor starts at a random point of its route, facing the place it was put
        local hidePoint
        if an == -11 then
            local pts = followChain(m.points,a.distInt)
            if #pts == 0 then skip(("Actor %d: hiding route points not found"):format(i-1))
            else
                local p = pts[math.random(#pts)]
                hidePoint = {x=round(p.x),y=round(p.y),z=round(p.z+LEGACY.Z_PED),rot=round(headingTo(p.x,p.y,a.x,a.y))}
            end
        end
        local extra = {}
        local speed = WALK_SPEED[an]
        if speed then
            local pts,loop,truncated = followChain(m.points,a.distInt)
            if #pts == 0 then skip(("Actor %d: route points not found"):format(i-1))
            else
                loop = loop and #pts > 1
                local enemy = a.gang == 24 or a.gang == 26
                if enemy and #pts < 2 then table.insert(pts,1,{x=a.x,y=a.y,z=a.z}) end
                local path = routePath(pts)
                if truncated then skip(("Actor %d: route cut at %d points"):format(i-1,LEGACY.ROUTE_MAX_POINTS)) end
                if enemy then extra.behaviour,extra.patrolPath,extra.patrolLoop,extra.patrolSpeed = "PATROL",path,loop,speed
                else extra.actions = {{kind="move",speed=speed,timeout=0,loop=loop,path=path}} end
            end
        end
        local row = pedRow({survive=0,mustSurvive=a.mustLive ~= 0,x=round(a.x),y=round(a.y),
            z=round(a.z+LEGACY.Z_PED),rot=round(a.a),interior=a.interior,name="Actor " .. (i-1),model=toSkin(a.model,"Actor " .. (i-1)),
            health=actorHealth(a.health),weapon=weaponId(a.weapon),ammo=math.max(1,math.min(9999,a.ammo > 0 and a.ammo or 500)),
            accuracy=a.accuracy,group=group(a.gang),vehicle=veh,seat=seat,
            block=anim and anim.block or "",anim=anim and anim.anim or ""})
        actorTraits(a.props,a.gang,row)
        for k,v in pairs(extra) do row[k] = v end
        -- DYOM "drive follow / attack player": the same driver AI as the editor's "Driver AI" property (real
        -- driving with the car's own physics); aircraft keep the robotic movement (startMovement)
        local chase=info.drivers[i] and info.drivers[i].chase
        if chase and not D.isAircraft(tonumber(chase.model) or 0) then
            row.driveMode = chase.mode == "attack" and "attack player" or "follow player"
            chase.native = true
        end
        -- DYOM actors walk their route or play their animation first; they only break off when a player
        -- comes close or shoots at them
        -- (DYOM enemies also break off when they see the player within their attack radius: routeSight)
        if row.behaviour == "PATROL" or #(row.actions or {}) > 0 or row.block ~= "" then row.routeFirst,row.routeSight = true,true end
        -- -8 jump: DYOM makes the actor jump once when it appears (a one-step action, the actor behaves
        -- normally afterwards, so it does not hold its ground like a route / animation actor)
        if an == -8 then row.actions = {{kind="jump",forward=true}} end
        if hidePoint then row.x,row.y,row.z,row.rot = hidePoint.x,hidePoint.y,hidePoint.z,hidePoint.rot end
        if stageOf(row,a.spawnWith,mapHide(a.hideWith)) then
            -- Stage zero is built before objective vehicles exist. The first
            -- objective and its car occupants have to be constructed together.
            if row.spawn==0 and objVehicle[1] and (an==-4 or an==-5 or an==-6) then
                local found=findActorCar(m,a,objVehicle)
                if found and found.index==objVehicle[1] then row.spawn=1 end
            end
            if (an==-4 or an==-5 or an==-6) and info.previous[row.spawn] then
                info.seatActions[#peds+1]={anim=an,seat=(a.distInt>0 and a.distInt<=8) and a.distInt or 0}
            end
            peds[#peds+1] = row
            pedSource[#peds] = i
            if enterCar then pendingEnter[#peds] = enterCar end
        else
            skip(("Actor %d: never visible, skipped"):format(i-1))
            -- keep numbering stable for objectives that reference actors
            hideForever(row)
            peds[#peds+1] = row
            pedSource[#peds] = i
        end
    end

    local vehicles = {}
    for i,c in ipairs(m.cars) do
        local row = carColors(carTraits(c.props,vehRow({survive=0,x=round(c.x),y=round(c.y),z=round(c.z+LEGACY.Z_CAR),
            rot=round(c.a),interior=c.interior,name="Car " .. (i-1),model=validCar(c.model),hp=carIntegrity(c.health)})),c.color1,c.color2)
        if not stageOf(row,c.spawnWith,mapHide(c.hideWith)) then hideForever(row)
        elseif c.mustLive ~= 0 then row.survive = row.hide > 0 and row.hide or kept end
        vehicles[#vehicles+1] = row
    end
    -- San Andreas hitches a trailer that stands right behind a truck (the game's physics does it); MTA
    -- does not, so the truck drove off without it. Pair each trailer with the truck it was placed behind.
    info.tow = {}
    for i,c in ipairs(m.cars) do
        local tows = D.trailerTows[c.model]
        if tows and vehicles[i].interior ~= 250 then   -- 250: never shown (hideForever)
            local best,bestDist
            for j,t in ipairs(m.cars) do
                if j ~= i and tows[t.model] and vehicles[j].spawn == vehicles[i].spawn then
                    local rad = math.rad(t.a)
                    local fx,fy = -math.sin(rad),math.cos(rad)
                    local dx,dy = c.x-t.x,c.y-t.y
                    local d = math.sqrt(dx*dx+dy*dy)
                    local behind = dx*fx+dy*fy < 0
                    local turn = math.abs((c.a-t.a+180)%360-180)
                    if behind and d < 15 and turn < 60 and (not bestDist or d < bestDist) then best,bestDist = j,d end
                end
            end
            if best then info.tow[i] = best end
        end
    end

    local pickups = {}
    local pickupModel = {}   -- pick-up row -> DYOM model (for "collect all" objectives)
    for i,p in ipairs(m.pickups) do
        local what = pickupKind(p.model,p.ammo)
        if not what then skip(("Pick-up %d: model %d has no MTA equivalent"):format(i-1,p.model))
        else
            local row = pickupRow({x=round(p.x),y=round(p.y),z=round(p.z),name="Pickup " .. (i-1),respawn=PICKUP_RESPAWN[p.mode] or 0})
            for k,v in pairs(what) do row[k] = v end
            if stageOf(row,p.spawnWith,mapHide(p.hideWith)) then
                pickups[#pickups+1] = row
                pickupModel[#pickups] = p.model
            end
        end
    end

    local entries = {}
    for i,ob in ipairs(m.objects) do
        local id,name,reason = mtaObject(ob.model)
        local effect,effectName = legacyEffect(ob.model)
        if effect then
            local hd = mapHide(ob.hideWith)
            local sp = mapSpawn(ob.spawnWith)
            if hd == nil or (hd ~= 0 and sp > hd) then skip(("Object %d: never visible"):format(i-1))
            else
                -- an Effect object: invisible marker model, no collisions, the effect runs while it is active
                entries[#entries+1] = ("%d,%s,%s,%s,0,0,0,1,%d,%d,%d,16,100,1,default,%s,,,%s~%s~%s~%s"):format(
                    DyomObjects.EFFECT_MODEL,round(ob.x),round(ob.y),round(ob.z),ob.interior,sp,hd,hex("Effect " .. effectName),
                    effect.kind,effect.explosionType,effect.fireSize,effect.repeatSeconds)
            end
        elseif not id then skip(("Object %d: %s"):format(i-1,reason))
        else
            local hd = mapHide(ob.hideWith)
            local sp = mapSpawn(ob.spawnWith)
            if hd == nil or (hd ~= 0 and sp > hd) then skip(("Object %d: never visible"):format(i-1))
            else
                entries[#entries+1] = ("%d,%s,%s,%s,%s,%s,%s,1,%d,%d,%d,20,100,1,default,%s"):format(id,round(ob.x),round(ob.y),
                    round(ob.z),round(ob.rx),round(ob.ry),round(ob.rz),ob.interior,sp,hd,hex(name))
                -- moving objects: the interior field also holds the kind of movement (DYOM 8.1)
                local kind,move = movingObject(m.points,ob,i-1,skip)
                if kind == "proximity" then
                    info.prox[#entries] = move
                elseif kind == "route" then
                    entries[#entries] = entries[#entries] .. ",," .. move
                end
            end
        end
    end

    local objectives = {}
    local lastCam
    for i,o in ipairs(m.objectives) do
        local t = o.type
        local newNum = oldToNew[i]
        local cutsceneCam
        if newNum then
            local props = o.props
            local color = MTA_COLORS[o.markerColor] or "default"
            local limit = math.max(0,math.floor(o.timeLimit/1000+0.5))
            -- DYOM's "_" is a blank (a lone "_" = no text); it never shows (client/textcolors.lua DyomText.clean)
            local text = (o.text or ""):gsub("_"," ")
            if not text:find("%S") then text = "" end
            local flag8 = math.floor(props/256)%2 == 1
            local flag5 = math.floor(props/32)%2 == 1
            if t == 1 then
                vehicles[#vehicles+1] = carTraits(props,vehRow({spawn=newNum,x=round(o.x),y=round(o.y),z=round(o.z+LEGACY.Z_CAR),rot=round(o.a),
                    interior=o.interior,name="Obj " .. newNum .. " Car",model=validCar(o.model),hp=carIntegrity(o.health)}))
                carColors(vehicles[#vehicles],o.data,o.accuracy)   -- car objective colours: data / accuracy
                objectives[#objectives+1] = flag8 and {type="destroy",text=text,timeLimit=limit,target=#vehicles,markerColor=color}
                    or {type="enter",text=text,timeLimit=limit,target=#vehicles,stay=false,driveby=bit(props,9),markerColor=color}
                if not flag8 then vehicles[#vehicles].locked = false end   -- the player has to get in
            elseif t == 2 or t == 4 then
                objectives[#objectives+1] = {type="checkpoint",text=text,timeLimit=limit,x=round(o.x),y=round(o.y),z=round(o.z),
                    size=math.max(1,math.floor((o.a or 3)+0.5)),interior=o.interior,marker=o.model==5 and "invisible" or "cylinder",inVehicle=t == 4,pickups="",markerColor=color}
            elseif t == 3 then
                -- the pick-up gives what it shows: a weapon model with ammo gives that weapon
                local what = pickupKind(o.model,o.ammo) or {kind="object",model=1274}
                if bit(props,1) then
                    -- "pick all": this pick-up plus every mission pick-up with the same model that is there now
                    local row = pickupRow({spawn=newNum,hide=newNum,x=round(o.x),y=round(o.y),z=round(o.z),interior=o.interior,
                        name="Obj " .. newNum .. " pick-up"})
                    for k,v in pairs(what) do row[k] = v end
                    pickups[#pickups+1] = row
                    pickupModel[#pickups] = o.model
                    local ids = {}
                    for id,other in ipairs(pickups) do
                        if pickupModel[id] == o.model and other.spawn <= newNum and (other.hide == 0 or other.hide >= newNum) then
                            ids[#ids+1] = tostring(id)
                        end
                    end
                    objectives[#objectives+1] = {type="collectSet",text=text,timeLimit=limit,pickups=table.concat(ids,","),
                        needed=0,counter=bit(props,2),markerColor=color}
                else
                    objectives[#objectives+1] = {type="collect",text=text,timeLimit=limit,x=round(o.x),y=round(o.y),z=round(o.z),
                        model=what.model,weapon=what.kind == "weapon" and what.weapon or 0,
                        ammo=what.ammo or 500,interior=o.interior,markerColor=color}
                end
            elseif t == 5 then
                local anim = mtaAnim(o.anim)
                local target = pedRow({spawn=newNum,x=round(o.x),y=round(o.y),z=round(o.z+LEGACY.Z_PED),rot=round(o.a),interior=o.interior,
                    name="Target Obj " .. newNum,model=toSkin(o.model,"Objective " .. i),health=actorHealth(o.health),
                    weapon=weaponId(o.data),ammo=math.max(1,math.min(9999,o.ammo > 0 and o.ammo or 500)),group="enemy1",
                    accuracy=o.accuracy,block=anim and anim.block or "",anim=anim and anim.anim or ""})
                actorTraits(props,24,target)
                if WALK_SPEED[o.anim] and o.distInt > 0 then
                    local pts,loop = followChain(m.points,o.distInt)
                    if #pts > 0 then
                        if #pts < 2 then table.insert(pts,1,{x=o.x,y=o.y,z=o.z}) end
                        target.behaviour,target.patrolPath,target.patrolLoop,target.patrolSpeed = "PATROL",routePath(pts),loop and #pts > 1,WALK_SPEED[o.anim]
                        target.routeFirst,target.routeSight = true,true
                    end
                end
                -- a target that "sits in car" / "enters car" (DYOM2's Ballas bomber pilot): it gets its car, seat
                -- and the car's route or chase like any other actor (it used to stand on foot where the car was,
                -- in mid-air for a plane, with the car left without a pilot)
                local tid = #peds + 1
                if o.anim == -4 or o.anim == -6 then
                    local found = findActorCar(m,{x=o.x,y=o.y,z=o.z,interior=o.interior,spawnWith=i-1},objVehicle)
                    if not found then skip(("Objective %d: the target sits in a car but none was found within 999 m"):format(i))
                    else
                        local d = o.distInt
                        local seat = (d > 0 and d <= 8) and d or 0
                        -- the same seat rules as the actors: a seat an actor has at the same time is not free
                        local function clashes(at)
                            for _,other in ipairs(seatUse[found.index .. ":" .. at] or {}) do
                                if other.hd == 0 or newNum <= other.hd then return true end
                            end
                            return false
                        end
                        if clashes(seat) then
                            local wanted = seat
                            seat = nil
                            for other = 1,maxPassengers(found.model) do if not clashes(other) then seat = other; break end end
                            if seat then skip(("Objective %d: seat %d of car %d is taken, the target takes seat %d"):format(i,wanted,found.index,seat))
                            else skip(("Objective %d: no free seat in car %d, the target stays on foot"):format(i,found.index)) end
                        end
                        if seat then
                            seatUse[found.index .. ":" .. seat] = seatUse[found.index .. ":" .. seat] or {}
                            table.insert(seatUse[found.index .. ":" .. seat],{sp=newNum,hd=0})
                            if o.anim == -6 then target.vehicle,target.seat = found.index,seat
                            else pendingEnter[tid] = {veh=found.index,seat=seat} end
                        end
                        if seat == 0 and d < 0 then
                            local head,kmh = driverInfo(d)
                            if NON_ROUTE[found.model] then skip(("Objective %d: vehicle model %d cannot move"):format(i,found.model))
                            elseif d == -4 or d == -5 then
                                local chase = {mode=d == -4 and "attack" or "follow",actor=tid,model=found.model}
                                info.drivers[tid] = {vehicle=found.index,chase=chase}
                                info.chase[found.index] = info.chase[found.index] or chase
                            elseif head then
                                local pts,loop,truncated = followChain(m.points,head)
                                if #pts == 0 then skip(("Objective %d: the target's route point %d does not exist"):format(i,head))
                                else
                                    if truncated then skip(("Objective %d: route cut at %d points"):format(i,LEGACY.ROUTE_MAX_POINTS)) end
                                    rememberRoute(found.index,tid,pts,loop,kmh)
                                end
                            end
                        end
                    end
                end
                peds[#peds+1] = target
                objectives[#objectives+1] = {type="kill",text=text,timeLimit=limit,target=flag5 and 0 or #peds,actors="",enemyGroup="all",markerColor=color}
            elseif t == 6 then
                -- camera mode = property value without the flag bits 8 slow motion, 9 shake, 10 no fade, 11 no widescreen
                -- (DYOM's black fade between cutscenes is not used: it was distracting in MTA)
                local mode = props%256
                local cam = {x=round(o.x),y=round(o.y),z=round(o.a),lx=round(o.modelFloat),ly=round(o.markerColorFloat),lz=round(o.ammoFloat)}
                local row = {type="cutscene",text=text,mode=CUTSCENE_MODES[mode] or "static",target=1,
                    seconds=math.max(0.1,math.min(120,math.floor(o.data > 0 and o.data or 4000)/1000)),
                    fov=70.0,smooth=mode == 2,bars=not bit(props,11),fade=false,
                    shake=bit(props,9) and 3 or 0,shakeSeconds=0,cameraInterior=o.interior,endCameraInterior=o.interior,
                    cx=cam.x,cy=cam.y,cz=cam.z,lx=cam.lx,ly=cam.ly,lz=cam.lz,
                    ex=cam.x,ey=cam.y,ez=cam.z,elx=cam.lx,ely=cam.ly,elz=cam.lz}
                if mode == 1 or mode == 2 then
                    -- DYOM glides from the current camera to this one: start from the previous cutscene's camera
                    if lastCam then
                        row.cx,row.cy,row.cz,row.lx,row.ly,row.lz = lastCam.x,lastCam.y,lastCam.z,lastCam.lx,lastCam.ly,lastCam.lz
                    else row.mode = "static" end
                elseif mode >= 3 and mode <= 5 then
                    -- actor modes: the actor number is stored in the animation field (0-based)
                    local actorNumber = (tonumber(o.anim) or -1)+1
                    if actorNumber >= 1 and actorNumber <= #m.actors then row.target = actorNumber
                    else
                        skip(("Objective %d: cutscene actor %d does not exist, static camera used"):format(i,actorNumber-1))
                        row.mode = "static"
                    end
                end
                if D.cameraActorModes[row.mode] then
                    local actor = peds[row.target]
                    if not actor or actor.spawn > newNum or (actor.hide ~= 0 and actor.hide < newNum) then
                        skip(("Objective %d: cutscene actor is not there at this objective, static camera used"):format(i))
                        row.mode = "static"
                    end
                end
                -- follow modes ignore the look-at point, and DYOM stores it equal to the camera; MTA needs a direction
                for _,frame in ipairs({{"cx","cy","cz","lx","ly","lz"},{"ex","ey","ez","elx","ely","elz"}}) do
                    if row[frame[1]] == row[frame[4]] and row[frame[2]] == row[frame[5]] and row[frame[3]] == row[frame[6]] then
                        row[frame[5]] = row[frame[5]]+1
                    end
                end
                row.slowMotion = bit(props,8) and "slow" or "off"
                objectives[#objectives+1] = row
                cutsceneCam = cam
            elseif t == 7 then
                -- DYOM's teleport also sets the player's skin, gives a weapon (48 = a random one) and sets the health
                local weapon = o.data
                if weapon == 48 then
                    weapon = math.random(1,42)
                    if weapon > 18 then weapon = weapon+3 end
                end
                objectives[#objectives+1] = {type="teleport",text=text,timeLimit=limit,x=round(o.x),y=round(o.y),z=round(o.z+LEGACY.Z_PED),
                    interior=o.interior,rot=round(o.a),skin=toSkin(o.model,"Objective " .. newNum .. " player"),
                    teleportWeapon=weaponId(weapon),teleportAmmo=math.max(1,math.min(9999,o.ammo > 0 and o.ammo or 100)),
                    teleportHealth=math.max(0,math.min(200,o.health or 0))}
            elseif t == 8 then
                objectives[#objectives+1] = {type="countdown",text=text,timeLimit=limit,seconds=math.max(1,math.floor((o.data > 0 and o.data or 5000)/1000+0.5))}
            elseif t == 9 then
                vehicles[#vehicles+1] = carTraits(props,vehRow({spawn=newNum,x=round(o.x),y=round(o.y),z=round(o.z+LEGACY.Z_CAR),rot=round(o.a),
                    interior=o.interior,name="Telecar Obj " .. newNum,model=validCar(o.model),hp=carIntegrity(o.health)}))
                carColors(vehicles[#vehicles],o.data,o.accuracy)
                -- Telecar stores the seat in the ammo column. MTA uses 0 for
                -- the driver and 1..n for passengers, just like the DAT file.
                local seat = math.max(0,math.min(8,o.ammo or 0))
                local driveby = bit(props,9)
                objectives[#objectives+1] = {type="warp",text=text,timeLimit=limit,target=#vehicles,
                    seat=seat,stay=driveby,driveby=driveby}
                vehicles[#vehicles].locked = false
            elseif t == 10 then
                objectives[#objectives+1] = {type="wait",text=text,timeLimit=limit,seconds=math.max(0.1,math.min(300,math.floor(o.data > 0 and o.data or 5000)/1000))}
            elseif t == 11 then
                objectives[#objectives+1] = {type="changeEnvironment",timeLimit=limit,weather=o.data,hour=-1,minute=0}
            elseif t == 12 then
                objectives[#objectives+1] = {type="changeEnvironment",timeLimit=limit,weather=-1,hour=math.max(0,math.min(23,o.data)),minute=0}
            elseif t == 17 then
                objectives[#objectives+1] = {type="stripWeapons",text=text,timeLimit=limit}
            elseif t == 19 then
                local id,name,reason = mtaObject(o.model)
                if not id then
                    skip(("Objective %d (object): %s"):format(i,reason))
                    objectives[#objectives+1] = {type="wait",text=text,timeLimit=limit,seconds=1}
                else
                    local op = props%16
                    entries[#entries+1] = ("%d,%s,%s,%s,%s,%s,%s,1,%d,%d,0,%d,100,1,%s,%s"):format(id,round(o.x),round(o.y),round(o.z),
                        round(finite(o.ammoFloat) and o.ammoFloat or 0),round(finite(o.accuracyFloat) and o.accuracyFloat or 0),round(o.a),
                        o.interior,newNum,op == 1 and 21 or 20,color,hex(name))
                    local target = #entries
                    if op == 1 then objectives[#objectives+1] = {type="destroyObject",text=text,timeLimit=limit,target=target,markerColor=color}
                    elseif op == 2 then objectives[#objectives+1] = {type="photoObject",text=text,timeLimit=limit,target=target,maximum=35,markerColor=color}
                    elseif op == 3 then objectives[#objectives+1] = {type="shootObject",text=text,timeLimit=limit,target=target,hits=1,markerColor=color}
                    else objectives[#objectives+1] = {type="touchObject",text=text,timeLimit=limit,target=target,radius=2.0,markerColor=color} end
                end
            elseif t == 14 then
                -- DYOM: current level = data, minimum = ammo, maximum = model
                if o.model == 0 and o.data == 0 then
                    objectives[#objectives+1] = {type="disableWantedLevel",text=text,timeLimit=limit}
                elseif o.data > 0 then
                    objectives[#objectives+1] = {type="setWantedLevel",text=text,timeLimit=limit,
                        stars=math.min(6,o.data),lockWanted=o.ammo > 0}
                else
                    objectives[#objectives+1] = {type="clearWantedLevel",text=text,timeLimit=limit}
                end
            elseif t == 13 then
                -- peds / cars behaviour: 0 normal, 1 riot, 2 no cars, 3 no pedestrians, 4 neither
                local d = o.data
                objectives[#objectives+1] = {type="setTraffic",text="",timeLimit=limit,trafficEnabled=d ~= 4,
                    carDensity=(d == 2 or d == 4) and 0 or 1.0,pedDensity=(d == 3 or d == 4) and 0 or 0.5,
                    riot=d == 1 and "on" or "off"}
            elseif t == 15 then
                -- time limit: data > 0 sets the countdown (ms), -1 stops it, other negative values add time, 0 changes nothing
                local d = o.data
                local row = {type="missionTimer",timeLimit=0,timerAction="add",timerSeconds=30}
                if d > 0 then row.timerAction,row.timerSeconds = "set",math.max(1,math.min(3600,math.floor(d/1000+0.5)))
                elseif d == -1 then row.timerAction = "off"
                elseif d < -1 then row.timerSeconds = math.max(1,math.min(3600,math.floor(-d/1000+0.5)))
                else row = {type="wait",text=text,timeLimit=0,seconds=1} end
                objectives[#objectives+1] = row
            elseif t == 16 then
                objectives[#objectives+1] = {type="missionTimer",timeLimit=0,timerAction="stopwatch",timerSeconds=30}
            elseif t == 18 then
                -- DYOM phone texts already name the speaker ("~g~Sweet~w~: ..."), so the caller field stays empty
                objectives[#objectives+1] = {type="phoneCall",text=text,timeLimit=limit,caller="",phoneLock=false,
                    seconds=math.max(0.1,math.min(120,math.floor(o.data > 0 and o.data or 4000)/1000))}
            elseif t == 20 or t == 21 then
                -- added to / taken from the payout like every MTA money objective
                local amount = math.max(1,math.min(1000000,math.abs(o.data)))
                objectives[#objectives+1] = {type="money",timeLimit=0,moneyAction=t == 20 and "give" or "take",moneyAmount=amount}
            elseif t == 22 and PLAYER_WALK[o.anim] then
                local pts,loop = followChain(m.points,o.distInt)
                if #pts == 0 then
                    skip(("Objective %d: walk route (point %d) not found"):format(i,o.distInt))
                    objectives[#objectives+1] = {type="wait",text=text,timeLimit=limit,seconds=1}
                else
                    local path = routePath(pts)
                    objectives[#objectives+1] = {type="legacyWalk",text=text,timeLimit=limit,gait=PLAYER_WALK[o.anim],path=path}
                end
            elseif t == 22 and o.anim == -11 then
                -- player "hide": put the player at a random point of the route, facing the objective's position
                local pts = followChain(m.points,o.distInt)
                if #pts == 0 then
                    skip(("Objective %d: hiding route (point %d) not found"):format(i,o.distInt))
                    objectives[#objectives+1] = {type="wait",text=text,timeLimit=limit,seconds=1}
                else
                    local p = pts[math.random(#pts)]
                    objectives[#objectives+1] = {type="teleport",text=text,timeLimit=limit,x=round(p.x),y=round(p.y),
                        z=round(p.z+LEGACY.Z_PED),interior=o.interior,rot=round(headingTo(p.x,p.y,o.x,o.y))}
                end
            elseif t == 22 and PLAYER_SEAT[o.anim] then
                -- DYOM stores the seat in the distance field: 0 or less = driver (a driving behaviour set there
                -- is not used: the player drives himself), n > 0 = passenger seat n. Only the driver choice
                -- puts a player behind the wheel (see legacySeat).
                objectives[#objectives+1] = {type="legacySeat",text=text,timeLimit=limit,
                    seatAction=o.anim == -5 and 0 or (o.anim == -4 and 2 or 1),seat=o.distInt > 0 and math.min(8,o.distInt) or 0}
            elseif t == 22 and PLAYER_POSE[o.anim] then
                local pose = PLAYER_POSE[o.anim]
                objectives[#objectives+1] = {type="animation",text=text,timeLimit=limit,block=pose.block,anim=pose.anim,
                    seconds=math.max(0.1,math.min(300,math.floor(o.data > 0 and o.data or 5000)/1000)),animationLoop=pose.loop,waitForAnimation=false}
            elseif t == 22 then
                local anim = mtaAnim(o.anim)
                objectives[#objectives+1] = {type="animation",text=text,timeLimit=limit,block=anim.block,anim=anim.anim,
                    seconds=math.max(0.1,math.min(300,math.floor(o.data > 0 and o.data or 5000)/1000)),animationLoop=anim.loop,waitForAnimation=false}
            end
            lastCam = cutsceneCam   -- a glide only continues from a cutscene right before it
        end
    end

    -- Cars, bikes and boats are driven along their DYOM route points like the traffic: the car's own
    -- velocity and turn rate, wheels on the road, round turns, slower in bends (client/legacy_robot.lua,
    -- route.drive). Aircraft use the same deterministic recordings as the editor, raw points as fallback.
    local C = DyomCarrec
    local function prepareRoute(vehId,route)
        local v = vehicles[vehId]
        if v and not D.isAircraft(v.model) and #route.points > 0 then
            local points = {}
            for _,p in ipairs(route.points) do points[#points+1] = {p.x,p.y,p.z} end
            route.drive = points
        elseif v and C and C.encodeRoute and C.canRecordModel(v.model) and #route.points > 0 then
            local points = {}
            for _,p in ipairs(route.points) do points[#points+1] = {p.x,p.y,p.z} end
            local rec,reason = C.encodeRoute({x=v.x,y=v.y,z=v.z,rz=v.rot},points,{speed=route.kmh/3.6,loop=route.loop,tilt=true})
            if rec and #rec <= C.MAX_STRING_LEN then
                route.rec = rec
            else
                skip(("Car %d: route could not be recorded (%s), simple robotic movement used"):format(vehId,tostring(reason or "too long")))
            end
        end
        route.points = nil
    end
    for _,action in pairs(info.drivers) do
        if action.route then prepareRoute(action.vehicle,action.route) end
    end
    info.routes = carRoutes
    for i,p in ipairs(peds) do
        if p.vehicle ~= 0 then
            local v = vehicles[p.vehicle]
            if not v or not (v.spawn <= p.spawn and (v.hide == 0 or p.spawn <= v.hide)) then
                skip(("%s: vehicle %d is not available when it spawns, placed on foot"):format(p.name,p.vehicle))
                -- actors are numbered like their DYOM actor; an objective's target by its place in the list
                local source = pedSource[i] or i
                if info.routes[p.vehicle] and info.routes[p.vehicle].actor==source then info.routes[p.vehicle]=nil end
                if info.chase[p.vehicle] and info.chase[p.vehicle].actor==source then info.chase[p.vehicle]=nil end
                if info.drivers[source] then info.drivers[source]=nil end
                p.vehicle,p.seat = 0,0
            end
        end
    end
    for pi,e in pairs(pendingEnter) do
        local p,v = peds[pi],vehicles[e.veh]
        if v and v.spawn <= p.spawn and (v.hide == 0 or p.spawn <= v.hide) then info.enter[pi] = {veh=e.veh,seat=e.seat}
        else
            p.actions = {}
            local source = pedSource[pi] or pi
            if info.routes[e.veh] and info.routes[e.veh].actor==source then info.routes[e.veh]=nil end
            if info.chase[e.veh] and info.chase[e.veh].actor==source then info.chase[e.veh]=nil end
            skip(("%s: its car is not there when it spawns, stays on foot"):format(p.name))
        end
    end
    -- actors whose action is "leave car" step out of their car when its route ends
    for i,a in ipairs(m.actors) do
        if a.anim == -5 and visibleActor(a) then
            -- the "leave car" actor is the driver of the car found for it
            local found = findActorCar(m,a,objVehicle)
            if found then
                for pi,source in pairs(pedSource) do
                    if source == i then info.leave[pi] = found.index end
                end
            end
        end
    end
    -- a "leave car" actor starts in that car (and steps out): behind the wheel, or in a free passenger seat when
    -- another actor is in the driver's seat at the same time (DYOM3); with no free seat it starts on foot.
    local function overlaps(a,b)
        return (a.hide == 0 or b.spawn <= a.hide) and (b.hide == 0 or a.spawn <= b.hide)
    end
    for pi,veh in pairs(info.leave) do
        local p = peds[pi]
        local v = vehicles[veh]
        if p and p.vehicle == 0 and v and v.spawn <= p.spawn and (v.hide == 0 or p.spawn <= v.hide) then
            local seats = maxPassengers(v.model)
            local function taken(seat)
                for other,row in ipairs(peds) do
                    if other ~= pi and row.vehicle == veh and row.seat == seat and overlaps(row,p) then return true end
                end
                -- actors who run to this car to get in have their seat already
                for other,e in pairs(info.enter) do
                    if other ~= pi and e.veh == veh and e.seat == seat and peds[other] and overlaps(peds[other],p) then return true end
                end
                return false
            end
            -- DYOM: a "leave car" actor with distInt 1..8 sits in that passenger seat, otherwise it drives
            local d = m.actors[pedSource[pi]].distInt
            local wanted = (d > 0 and d <= 8) and d or 0
            local order = wanted <= seats and {wanted} or {}
            for seat = 1,seats do if seat ~= wanted then order[#order+1] = seat end end
            for _,seat in ipairs(order) do
                if not taken(seat) then
                    p.vehicle,p.seat = veh,seat
                    break
                end
            end
            if p.vehicle == 0 then skip(("%s: no suitable seat in car %d, it starts next to it"):format(p.name,veh)) end
        end
    end

    local description = {}
    for _,line in ipairs(m.intro) do if line ~= "" then description[#description+1] = line end end
    local mission = {
        name = (m.name ~= "" and m.name or fileKey):sub(1,32),
        author = m.author,
        description = table.concat(description," "),
        reward = 0,rewardApproved = false,riotMode = bit(m.properties,1),
        weather = math.max(0,math.min(22,m.weather)),hour = math.max(0,math.min(23,m.timeOfDay)),
        -- header time limit (ms) = whole-mission countdown; the "timed" property bit (2) = stopwatch
        timerMode = m.timeLimit > 0 and "countdown" or (bit(m.properties,2) and "stopwatch" or "off"),
        timerSeconds = math.max(5,math.min(86400,math.floor(m.timeLimit/1000+0.5))),
        start = {x=round(m.player.x),y=round(m.player.y),z=round(m.player.z+LEGACY.Z_PED),rot=round(m.player.a),int=m.player.interior},
        player = {skin=toSkin(m.player.model,"Player"),weapon=weaponId(m.player.weapon),
            ammo=math.max(0,math.min(99999,m.player.ammo > 0 and m.player.ammo or 100)),
            health=math.max(1,math.min(200,m.player.health > 0 and m.player.health or 100)),armour=0,weapons="",minute=0,fat=0,muscle=0,stamina=500,drive=500,shoot=500,
            drivePreset="manual",shootPreset="manual",walk=0,clothes="",
            mapObjects = #entries > 0 and ("mo1|" .. table.concat(entries,";")) or ""},
        peds = peds,vehicles = vehicles,pickups = pickups,objectives = objectives,
    }
    info.playerJetpack = m.player.weapon == 47
    info.damageScale = LEGACY.ENEMY_DAMAGE
    info.minWanted,info.maxWanted = math.max(0,math.min(6,m.minWanted)),math.max(0,math.min(6,m.maxWanted))
    return mission,skipped,info
end

-------------------------------------------------------------------------------
-- Library of .dat files
-------------------------------------------------------------------------------
-- Converted missions are kept in memory so the list and replays do not parse the .dat again; an entry nobody
-- has used for LEGACY.CACHE_MINUTES is dropped (a mission being played keeps its entry).
local cache = {}

-- is this converted mission being played right now (solo or co-op)?
function DyomLegacy.inUse(key)
    local entry = cache[key]
    for _,s in pairs(DyomCore.running or {}) do
        if s.m and (s.m.legacyKey==key or entry and s.m==entry.mission) then return true end
    end
    return false
end

-- forget the converted copy of a .dat (the file was deleted or replaced)
function DyomLegacy.forget(key)
    cache[key] = nil
end

setTimer(function()
    local now = getTickCount()
    for key,entry in pairs(cache) do
        if now-(entry.used or 0) > LEGACY.CACHE_MINUTES*60000 then
            if DyomLegacy.inUse(key) then entry.used = now else cache[key] = nil end
        end
    end
end,5*60000,0)

local function datFiles()
    local out = {}
    local list = pathListDir(LEGACY.FOLDER)
    if type(list) ~= "table" then return out end
    table.sort(list)
    for _,file in ipairs(list) do
        local stem = file:match("^(.+)%.[dD][aA][tT]$")
        if stem and stem:match("^[%w_%-]+$") and #stem <= 60 then out[#out+1] = {key=stem,path=LEGACY.FOLDER .. "/" .. file} end
    end
    return out
end

local function readBinary(path)
    local f = fileExists(path) and fileOpen(path,true)
    if not f then return nil end
    local size = fileGetSize(f)
    if not size or size < 4 then fileClose(f); return nil,"Empty or truncated mission." end
    if size > 2*1024*1024 then fileClose(f); return nil,"File is too large." end
    local data = fileRead(f,size)
    fileClose(f)
    if type(data)~="string" or #data~=size then return nil,"Incomplete mission read." end
    return data
end

-- A DYOM file can hold values outside the editor's ranges (a 35 m checkpoint, an actor with 0 accuracy, a speed of
-- 999, a text longer than the field): one such value used to reject the whole mission ("Objective #35. Invalid
-- Radius (m)."). Before the mission is checked, every value the check would refuse is brought into range: numbers
-- are clamped (and rounded where the field takes whole numbers), texts are cut to the field's length, an unknown
-- choice or a non-boolean switch gets the field's default. Each change is noted with the mission's other skipped
-- features (/dyomlegacycheck). Values the check accepts are never touched.
local SPECIAL = {inputLetters=true,cameraPath=true}
local function fitRow(row,list,where,note)
    if type(row) ~= "table" or type(list) ~= "table" then return end
    local D = DyomOptions
    for _,field in ipairs(list) do
        local value = row[field.key]
        if value ~= nil and not SPECIAL[field.key] and not field.trunk and D.read(field,value) == nil then
            local fixed
            if field.values then
                fixed = field.default
            elseif type(field.default) == "boolean" then
                fixed = value and true or false
            elseif field.min then
                local number = tonumber(value)
                if number and number == number then
                    fixed = math.max(field.min,math.min(field.max,number))
                    if not field.float and field.key ~= "x" and field.key ~= "y" and field.key ~= "z" and field.key ~= "rot" then
                        fixed = math.floor(fixed + 0.5)
                        if fixed > field.max then fixed = fixed - 1 end
                        if fixed < field.min then fixed = fixed + 1 end
                    end
                else
                    fixed = field.default
                end
            elseif type(value) == "string" and field.length then
                fixed = value:gsub("%c"," "):sub(1,field.length)
                -- do not cut a UTF-8 character in half
                while #fixed > 0 and fixed:byte(#fixed) >= 128 and D.read(field,fixed) == nil do fixed = fixed:sub(1,-2) end
            else
                fixed = field.default
            end
            if fixed ~= nil and D.read(field,fixed) ~= nil then
                row[field.key] = fixed
                note(("%s: %s %s changed to %s (outside the editor's range)"):format(where,field.label or field.key,
                    tostring(value),tostring(fixed)))
            end
        end
    end
end
function DyomLegacy.fitRanges(mission,note)
    local D = DyomOptions
    for i,o in ipairs(mission.objectives or {}) do
        if type(o) == "table" and D.names[o.type] then
            fitRow(o,D.legacyFields(D.objective(o.type)),"Objective " .. i,note)
            -- a weather change with a weather DYOM's list does not have: the first weather
            if o.type == "changeEnvironment" and o.weather == -1 and o.hour == -1 then
                o.weather = 0
                note(("Objective %d: unknown weather, weather 0 used"):format(i))
            end
            -- a car to destroy or damage that cannot be damaged: the mission could never be finished
            local car = (o.type == "destroy" or o.type == "damage") and mission.vehicles and mission.vehicles[o.target]
            if type(car) == "table" and car.proof then
                car.proof = false
                note(("Objective %d: the car to destroy was invulnerable, made vulnerable"):format(i))
            end
        end
    end
    for i,row in ipairs(mission.peds or {}) do fitRow(row,D.legacyFields(D.peds),"Actor " .. i,note) end
    for i,row in ipairs(mission.vehicles or {}) do fitRow(row,D.vehicles,"Vehicle " .. i,note) end
    for i,row in ipairs(mission.pickups or {}) do fitRow(row,D.pickups,"Pick-up " .. i,note) end
end

-- "3 feature(s) of this mission are not supported yet, 2 value(s) adjusted": the notes of fitRanges start with
-- "Adjusted: ", the others are features MTA DYOM does not have.
function DyomLegacy.summary(skipped)
    local adjusted = 0
    for _,line in ipairs(skipped or {}) do if line:find("^Adjusted: ") then adjusted = adjusted + 1 end end
    local missing = #(skipped or {}) - adjusted
    local parts = {}
    if missing > 0 then parts[#parts+1] = ("%d feature(s) of this mission are not supported yet"):format(missing) end
    if adjusted > 0 then parts[#parts+1] = ("%d value(s) were brought into range"):format(adjusted) end
    return #parts > 0 and table.concat(parts,", ") or nil
end

-- Validate downloaded bytes before replacing any local copy.
function DyomLegacy.convert(data,key)
    if type(data)~="string" or #data>2*1024*1024 then return nil,"Invalid mission size." end
    local ok,parsed = pcall(DyomLegacy.parse,data)
    if not ok then return nil,"Could not read " .. key .. ".dat: " .. tostring(parsed) end
    local ok2,raw,skipped,info = pcall(DyomLegacy.translate,parsed,key)
    if not ok2 then return nil,"Could not convert " .. key .. ".dat: " .. tostring(raw) end
    pcall(DyomLegacy.fitRanges,raw,function(text) skipped[#skipped+1] = "Adjusted: " .. text end)
    local valid,clean,err = pcall(DyomCore.clean,raw,true)
    if not valid then return nil,key .. ".dat: validation failed: " .. tostring(clean) end
    if not clean then return nil,key .. ".dat: " .. tostring(err) end
    clean.author = parsed.author
    clean.legacy = true
    clean.legacyInfo = info
    clean.legacyKey=key
    return clean,nil,{digest=hash("sha256",data),mission=clean,skipped=skipped,author=parsed.author,
        objectives=#clean.objectives,used=getTickCount()}
end

function DyomLegacy.remember(key,entry)
    cache[key]=entry
    for _,line in ipairs(entry.skipped) do outputServerLog(("[DYOM Legacy] %s: %s"):format(key,line)) end
end

-- returns mission, reason
function DyomLegacy.load(key)
    if type(key) ~= "string" or not key:match("^[%w_%-]+$") then return nil,"Mission not found." end
    local path = LEGACY.FOLDER .. "/" .. key .. ".dat"
    if not fileExists(path) then
        path = LEGACY.FOLDER .. "/" .. key .. ".DAT"
        if not fileExists(path) then
            path=nil
            for _,file in ipairs(datFiles()) do if file.key==key then path=file.path; break end end
            if not path then return nil,"Mission not found." end
        end
    end
    local data,reason = readBinary(path)
    if not data then return nil,reason or "Could not read the file." end
    local cached = cache[key]
    if cached and cached.digest == hash("sha256",data) then
        cached.used = getTickCount()
        return cached.mission,nil,cached
    end
    local clean,err,entry=DyomLegacy.convert(data,key)
    if not clean then return nil,err end
    DyomLegacy.remember(key,entry)
    return clean,nil,entry
end

-- A server can attach the Admin ACL to another group (e.g. Console).
-- Check the authenticated account both when listing and when archiving.
local function canManageLegacy(p)
    if DyomCore.canManageLibrary(p) then return true end
    local account=getPlayerAccount(p)
    if not account or isGuestAccount(account) then return false end
    local user="user."..getAccountName(account)
    for _,group in ipairs(aclGroupList() or {}) do
        if isObjectInACLGroup(user,group) then
            for _,acl in ipairs(aclGroupListACL(group) or {}) do
                if aclGetName(acl)=="Admin" then return true end
            end
        end
    end
    return false
end

-- for the tester: every .dat with what was adjusted or is not supported
function DyomLegacy.list()
    local out = {}
    for _,file in ipairs(datFiles()) do
        local mission,reason,entry = DyomLegacy.load(file.key)
        out[#out+1] = {key="legacy:" .. file.key,name=mission and mission.name or file.key,author=entry and entry.author,
            objectives=mission and #mission.objectives,notes=entry and entry.skipped,error=not mission and (reason or "Could not be loaded.") or nil}
    end
    return out
end

local function sendLegacyList(p)
    local manage = canManageLegacy(p)
    local out = {}
    for _,file in ipairs(datFiles()) do
        local mission,reason,entry = DyomLegacy.load(file.key)
        if mission then
            out[#out+1] = {key="legacy:" .. file.key,name=mission.name,author=entry.author,count=#mission.objectives,
                warnings=#entry.skipped}
        else
            out[#out+1] = {key="",name=file.key .. ".dat",author="",count=0,error=reason}
        end
        if manage then
            out[#out].filename=file.path:match("[^/]+$")
            out[#out].digest=entry and entry.digest or false
        end
    end
    triggerClientEvent(p,"dyom:legacyList",resourceRoot,out,manage==true)
end

-- Resolve the exact filename from the directory, never a path supplied by a client.
addEvent("dyom:legacyDelete",true)
DyomGame.on("dyom:legacyDelete",resourceRoot,function(filename,digest)
    local p=client
    local function result(code)
        triggerClientEvent(p,"dyom:legacyDeleteResult",resourceRoot,code)
    end
    if not canManageLegacy(p) then return result("denied") end
    if DyomCore.occupied(p) then return result("busy") end
    for _,file in ipairs(datFiles()) do
        if file.path:match("[^/]+$")==filename and pathIsFile(file.path) then
            if DyomLegacy.inUse(file.key) or DyomCore.legacyLobbyOpen(file.key) then return result("busy") end
            local _,_,entry=DyomLegacy.load(file.key)
            if (entry and entry.digest or false)~=digest then return result("changed") end
            local archive=file.path..".deleted"
            local n=0
            while fileExists(archive) do
                n=n+1
                archive=file.path.."."..n..".deleted"
            end
            if not fileRename(file.path,archive) then return result("failed") end
            DyomLegacy.forget(file.key)
            outputServerLog("[DYOM] "..getPlayerName(p).." archived "..file.path.." as "..archive)
            sendLegacyList(p)
            return result("deleted")
        end
    end
    result("changed")
end)

-- /dyomlegacycheck: loads every .dat in the legacy folder and prints the full result (errors and unsupported features)
DyomGame.command("dyomlegacycheck",function(p)
    local function say(text,r,g,b) outputChatBox(text,p,r or 255,g or 220,b or 120) end
    local files = datFiles()
    if #files == 0 then return say("[Legacy] No .dat files found in the legacy folder.") end
    for _,file in ipairs(files) do
        local mission,reason,entry = DyomLegacy.load(file.key)
        if mission then
            say(("[Legacy] %s.dat: OK - %d objectives, %d unsupported feature(s)"):format(file.key,#mission.objectives,#entry.skipped),120,255,120)
            for i,line in ipairs(entry.skipped) do
                if i > 8 then say(("   ... %d more in the server log"):format(#entry.skipped-8)); break end
                say("   "..line,200,200,200)
            end
        else
            say(("[Legacy] %s"):format(tostring(reason)),255,120,120)
        end
    end
end)

addEvent("dyom:legacyRequest",true)
DyomGame.on("dyom:legacyRequest",resourceRoot,function()
    if source ~= resourceRoot or not client then return end
    sendLegacyList(client)
end)

addEvent("dyom:legacyPlay",true)
DyomGame.on("dyom:legacyPlay",resourceRoot,function(key)
    if source ~= resourceRoot or not client or type(key) ~= "string" then return end
    if isPedInVehicle(client) then return outputChatBox("[Legacy] Exit your vehicle before starting a mission.",client,255,220,120) end
    local name = key:match("^legacy:([%w_%-]+)$")
    if not name then return end
    local mission,reason,entry = DyomLegacy.load(name)
    if not mission then return outputChatBox("[Legacy] " .. tostring(reason),client,255,220,120) end
    if entry and #entry.skipped > 0 then
        outputChatBox(("[Legacy] %s (see the server log)."):format(DyomLegacy.summary(entry.skipped)),client,255,220,120)
    end
    ;(DyomCore.startForLobby or DyomCore.start)(client,mission,false)
end)

-- Called by the runtime when a robotic route ends: actors with the "leave car" animation step out.
function DyomLegacy.routeEnded(s,vehicle)
    local info = s.legacyBindings or (s.m and s.m.legacyInfo)
    if not info then return end
    for pedId,vehId in pairs(info.leave) do
        local ped,car = s.peds[pedId],s.vehs[vehId]
        if car == vehicle and isElement(ped) and not isPedDead(ped) and getPedOccupiedVehicle(ped) == vehicle then
            DyomCore.exitActor(s,ped,vehicle)
        end
    end
end

-------------------------------------------------------------------------------
-- Legacy-only runtime: player walk routes, driver chase modes, actors entering cars
-------------------------------------------------------------------------------
-- "legacyWalk" is an objective type that only legacy missions use (it is not in D.types, so
-- the editor never offers it). The mission validator needs to know its fields.
if D then
    D.names.legacyWalk = "Walk route"
    local walkFields = {
        {key="text",label="Objective text",default="",length=100},
        {key="timeLimit",label="Time limit",default=0,min=0,max=3600},
        {key="gait",label="Gait (1 walk, 2 run, 3 sprint, 4 crouch)",default=1,min=1,max=4},
        {key="path",label="Waypoints",default="",length=1800},
    }
    D.names.legacySeat = "Sit in car"
    local seatFields = {
        {key="text",label="Objective text",default="",length=100},
        {key="timeLimit",label="Time limit",default=0,min=0,max=3600},
        {key="seatAction",label="Action (0 leave, 1 sit, 2 approach)",default=1,min=0,max=2},
        {key="seat",label="Seat (0 driver)",default=0,min=0,max=8},
    }
    local legacyFields = {legacyWalk=walkFields,legacySeat=seatFields}
    local originalObjective = D.objective
    D.objective = function(kind)
        if legacyFields[kind] then return legacyFields[kind] end
        return originalObjective(kind)
    end
    if D.inspector then
        local originalInspector = D.inspector
        D.inspector = function(kind)
            if legacyFields[kind] then return legacyFields[kind] end
            return originalInspector(kind)
        end
    end
end

DyomLegacy.objective = {}
local GAIT_SPEED = {1.6,4.5,7,1.2}
local GAIT_NAME = {"walk","run","sprint","crouch"}
local walkSerial = 0

DyomLegacy.objective.legacyWalk = function(s,o,p)
    local points = D and D.waypoints(o.path)
    if not points or #points == 0 or isPedInVehicle(p) then
        return DyomCore.after(s,150,function() DyomCore.advance(p) end,s.objTimers)
    end
    -- Imported walks immediately before a shot use the native filmed route.
    -- The cutscene owns the timer, so do not start a separate legacy walk.
    local nextObjective = s.m.objectives[s.idx+1]
    if nextObjective and nextObjective.type=="cutscene" then
        s.cinematicRoute = {points=points,speed=GAIT_NAME[o.gait],lock=true,objective=s.idx}
        return DyomCore.after(s,50,function() DyomCore.advance(p) end,s.objTimers)
    end
    -- A completion packet can arrive after a timeout or mission retry.
    walkSerial = walkSerial+1
    local id = walkSerial
    s.legacyWalkId = id
    local length,px,py = 0,getElementPosition(p)
    for _,point in ipairs(points) do
        length = length+math.sqrt((point[1]-px)^2+(point[2]-py)^2)
        px,py = point[1],point[2]
    end
    local timeout = math.floor(length/GAIT_SPEED[o.gait]*2500)+8000
    triggerClientEvent(p,"dyom:legacyWalk",resourceRoot,points,o.gait,id,timeout)
    -- co-op: the other players are hidden and carried along with the host, like the player route
    if DyomCore.attachRouteFollowers then DyomCore.attachRouteFollowers(s) end
    DyomCore.after(s,timeout+1000,function()
        if s.legacyWalkId == id then s.legacyWalkId = nil; DyomCore.advance(p) end
    end,s.objTimers)
end

-- An actor walking to a car already owns the assigned seat. The boarding
-- timer starts the route only if the actor can actually take the wheel.
function DyomLegacy.reservedSeats(s,car)
    local reserved = {}
    for _,entry in ipairs(s.legacyPending or {}) do
        if s.vehs[entry.veh] == car and isElement(entry.ped) and not isPedDead(entry.ped) then
            reserved[entry.seat] = true
        end
    end
    return reserved
end

-- A placed car is measured at its authored position, the active mission
-- vehicle at its live position. Ignore stale vehicles from earlier objectives.
local function nearestCar(s,x,y,z,interior,stage,actor)
    local info = s.m.legacyInfo or {}
    local active = info.previous and info.previous[stage]
    local o = s.m.objectives[stage]
    local target = actor and o and (o.type=="warp" or o.type=="enter" or o.type=="destroy") and o.target
    local best,range = nil,999
    for id,car in pairs(s.vehs) do
        local row = s.m.vehicles[id]
        local placed = not info.placed or id<=info.placed
        if (placed or id==active or id==target) and isElement(car) and not isVehicleBlown(car)
            and getElementDimension(car)==s.dim and getElementInterior(car)==interior then
            local vx,vy,vz = getElementPosition(car)
            if row and placed then vx,vy,vz = row.x,row.y,row.z-LEGACY.Z_CAR end
            local d = getDistanceBetweenPoints3D(x,y,z,vx,vy,vz)
            if d<range or (best and d==range and id<best) then best,range=id,d end
        end
    end
    return best
end

-- An earlier objective car may have moved since conversion. Rebind the
-- actor and its route for this run only (the parsed DAT is shared by hosts).
function DyomLegacy.actorSpec(s,row,id)
    local info = s.m.legacyInfo
    local action = info and info.seatActions and info.seatActions[id]
    if not action then return row end
    if not s.legacyBindings then
        local bindings = setmetatable({rebound={}}, {__index=info})
        for _,k in ipairs({"enter","leave","routes","chase"}) do
            bindings[k]={}
            for i,v in pairs(info[k]) do bindings[k][i]=v end
        end
        s.legacyBindings=bindings
    end
    local bindings=s.legacyBindings
    local old = info.enter[id] and info.enter[id].veh or info.leave[id] or row.vehicle
    local selected=nearestCar(s,row.x,row.y,row.z-LEGACY.Z_PED,row.interior,row.spawn,true)
    if old==selected then return row end
    local spec={}
    for k,v in pairs(row) do spec[k]=v end
    spec.vehicle,spec.seat=0,0
    bindings.enter[id],bindings.leave[id]=nil,nil
    for _,k in ipairs({"routes","chase"}) do
        local route=bindings[k][old]
        if route and route.actor==id then
            bindings[k][old]=nil
            if selected then bindings[k][selected]=route end
        end
    end
    if selected then
        if action.anim==-4 then
            bindings.enter[id]={veh=selected,seat=action.seat}
        else
            spec.vehicle,spec.seat=selected,action.seat
            if action.anim==-5 then bindings.leave[id]=selected end
        end
    end
    bindings.rebound[id]=spec
    return spec
end

local function freeSeat(s,car,requested)
    local reserved = DyomLegacy.reservedSeats(s,car)
    local capacity = getVehicleMaxPassengers(car) or 0
    local function available(seat)
        if seat > capacity or reserved[seat] then return false end
        local occupant = getVehicleOccupant(car,seat)
        return not occupant or occupant == s.player
    end
    if available(requested) then return requested end
    for i=1,capacity do if available(i) then return i end end
end

-- Shared by Telecar and the player actions. A temporary MTA refusal must
-- neither advance the mission nor eject the player onto the pavement.
function DyomLegacy.seatHost(s,car,requested)
    local host = s.player
    local seat = freeSeat(s,car,requested)
    if seat then
        if getPedOccupiedVehicle(host)~=car or getPedOccupiedVehicleSeat(host)~=seat then
            if isPedInVehicle(host) then removePedFromVehicle(host) end
            if not isPedInVehicle(host) then
                setElementInterior(host,getElementInterior(car))
                DyomCore.warpPlayer(s,host,car,seat)
            end
        end
        -- A seat reported during a manual entrance is only reserved until
        -- onVehicleEnter confirms it. A successful direct warp is immediate.
        if DyomCore.seatedIn(s,host,car,seat) then
            s.seatDeadline=nil
            return seat
        end
    end
    local now=getTickCount()
    s.seatDeadline=s.seatDeadline or now+2500
    if now>=s.seatDeadline then
        DyomCore.fail(s,seat and "Cannot enter the mission vehicle." or "No free seat in the mission vehicle.")
    end
end

-- A shot following a player action films the approach. A short shot may
-- finish first, in which case finish boarding before the next objective.
function DyomLegacy.startSeat(s,o,p,shot)
    local car,start,seat,approaching
    local function attempt(finish)
        if not DyomCore.active(s,p) then
            s.seatDeadline,start,approaching=nil,nil,nil
            return false
        end
        if o.seatAction==0 then
            if isPedInVehicle(p) then removePedFromVehicle(p) end
            if not isPedInVehicle(p) then return true end
            local now=getTickCount()
            s.seatDeadline=s.seatDeadline or now+2500
            if now>=s.seatDeadline then DyomCore.fail(s,"Cannot leave the mission vehicle.") end
            return false
        end
        if not car then
            local x,y,z=getElementPosition(p)
            local id=nearestCar(s,x,y,z,getElementInterior(p),shot and s.idx-1 or s.idx)
            car=id and s.vehs[id]
        end
        if not isElement(car) or isVehicleBlown(car) then
            DyomCore.fail(s,"No mission vehicle in this interior within 999 m.")
            return false
        end
        if o.seatAction==2 and not isPedInVehicle(p) and not finish then
            local now=getTickCount()
            start=start or now
            -- Another player may take a seat during the walk. Redirect the
            -- approach to the same door the final warp will actually use.
            local selected=freeSeat(s,car,o.seat)
            if selected~=seat then
                seat,approaching=selected,nil
                if seat then s.seatDeadline=nil end
            end
            if seat and now-start<11000 then
                if now-start<1000 then return false end
                if not approaching then
                    approaching=true
                    triggerClientEvent(p,"dyom:playerRoute",resourceRoot,{points={{getElementPosition(car)}},
                        boardCar=car,seat=seat,speed="run",lock=true,objective=s.idx,cutscene=shot and s.idx or nil})
                end
                if not DyomPedSync.atDoor(p,car,seat) then return false end
            end
        end
        return DyomLegacy.seatHost(s,car,o.seat)~=nil
    end
    if shot then
        if attempt(false) or s.failed then return end
        s.shotSeat=attempt
        DyomCore.monitor(s,shot,function()
            if s.shotSeat and attempt(s.shotEnding) then
                s.shotSeat=nil
                return s.shotEnding
            end
        end)
    elseif attempt(false) then
        DyomCore.after(s,150,function() if s.m.objectives[s.idx]==o then DyomCore.advance(p) end end,s.objTimers)
    elseif not s.failed then
        DyomCore.monitor(s,o,function() return attempt(false) end)
    end
end

DyomLegacy.objective.legacySeat = function(s,o,p)
    local following=s.m.objectives[s.idx+1]
    if following and following.type=="cutscene" then
        s.cinematicSeat=o
        DyomCore.after(s,50,function() DyomCore.advance(p) end,s.objTimers)
    else
        DyomLegacy.startSeat(s,o,p)
    end
end

addEvent("dyom:legacyWalkDone",true)
DyomGame.on("dyom:legacyWalkDone",resourceRoot,function(id)
    if source ~= resourceRoot or not client then return end
    local s = DyomCore.running[client]
    if not s or not s.legacy or s.failed or s.done or not id or s.legacyWalkId ~= id then return end
    local o = s.m.objectives[s.idx]
    if not o or o.type ~= "legacyWalk" then return end
    s.legacyWalkId = nil
    DyomCore.advance(client)
end)

-- Resolve the current (or still boarding) driver before starting a route.
local function driverMovement(s,vehId,driver)
    if not driver then return end
    local info = s.legacyBindings or s.m.legacyInfo
    for actor,action in pairs(info.drivers or {}) do
        if s.peds[actor]==driver then return action.route,action.chase end
    end
    -- Older mission tables may only have a vehicle-level command.
    local route,chase = info.routes[vehId],info.chase[vehId]
    if route and route.actor and s.peds[route.actor]~=driver then route=nil end
    if chase and chase.actor and s.peds[chase.actor]~=driver then chase=nil end
    return route,chase
end

local function startMovement(s,vehId,driver)
    local vehicle = s.vehs[vehId]
    if not isElement(vehicle) then return end
    local route,chase = driverMovement(s,vehId,driver)
    if route then
        if route.drive then
            DyomCore.setVehicleRoute(s,vehicle,{drivePoints=route.drive,routeLoop=route.loop,routeSpeed=route.kmh,drive=true})
        elseif route.rec then
            DyomCore.setVehicleRoute(s,vehicle,{routeRec=route.rec,routeLoop=route.loop,routeSpeed=route.kmh,groundRoute=true})
        else
            DyomCore.setVehicleRoute(s,vehicle,{drivePath=route.path,routeLoop=route.loop,routeSpeed=route.kmh})
        end
    elseif chase and chase.native then
        -- driven by the actor AI (driveMode on the driver, client/actors.lua). Driver and car go to the same
        -- player's game; DYOM drivers follow from any distance (they usually start far away).
        setVehicleEngineState(vehicle,true)
        local target = s.player
        if isElement(driver) and getElementType(driver) == "ped" then
            DyomData.set(driver,"dyom:chaseFar",true)
            if isElement(target) then setElementSyncer(driver,target,true) end
        end
        if isElement(target) then setElementSyncer(vehicle,target,true) end
    elseif chase then
        local air = D.isAircraft(getElementModel(vehicle)) or nil
        -- co-op: the driver chases the host, whose game steers the car
        local target = s.player
        local entry = {robot=true,chase=chase.mode,target=target,loop=true,points={},index=1,
            limit=chase.mode == "attack" and 25 or 18,air=air}
        s.vehicleRoutes[vehicle] = entry
        DyomCore.releaseAircraft(vehicle)
        setVehicleEngineState(vehicle,true)
        if isElement(target) then setElementSyncer(vehicle,target,true) end
        DyomCore.publishVehicleSegment(vehicle,entry)
    end
end

-- Hold the original driver until the last boarding attempt for this car
-- resolves. A replacement driver must not inherit a departed driver's route.
local function releaseDrivers(s)
    local waiting = DyomCore.updateBoarding(s)
    s.legacyMoving = s.legacyMoving or {}
    for id,driver in pairs(s.legacyMoving) do
        local car=s.vehs[id]
        if not isElement(car) or not isElement(driver) or isPedDead(driver) or getVehicleOccupant(car,0)~=driver then
            s.legacyMoving[id]=nil
            if isElement(car) and s.vehicleRoutes and s.vehicleRoutes[car] then
                DyomCore.stopVehicleRoute(s,car,true)
            end
        end
    end
    for id,driver in pairs(s.legacyWaiting or {}) do
        local car = s.vehs[id]
        if not waiting[car] then
            s.legacyWaiting[id] = nil
            if isElement(car) and not isVehicleBlown(car) and isElement(driver) and not isPedDead(driver)
                and getVehicleOccupant(car,0) == driver and s.legacyMoving[id] ~= driver then
                s.legacyMoving[id] = driver
                startMovement(s,id,driver)
            end
        end
    end
end

-- called by the runtime after a stage's entities exist
function DyomLegacy.stageBuilt(s,index)
    local info = s.legacyBindings or s.m.legacyInfo
    if not info then return end
    if index == 0 and DyomWanted and DyomWanted.legacyLimits then
        DyomWanted.legacyLimits(s.player,info.minWanted or 0,info.maxWanted or 6)
    end
    if index == 0 and info.playerJetpack and isElement(s.player) then
        setPedWearingJetpack(s.player,true)
        for _,guest in ipairs(s.members or {}) do if isElement(guest) then setPedWearingJetpack(guest,true) end end
    end
    for trailerId,truckId in pairs(info.tow or {}) do
        local trailer,truck = s.vehs[trailerId],s.vehs[truckId]
        local row = s.m.vehicles[trailerId]
        if row and row.spawn == index and isElement(trailer) and isElement(truck) and not getVehicleTowedByVehicle(truck) then
            attachTrailerToVehicle(truck,trailer)
        end
    end
    s.legacyPending = s.legacyPending or {}
    s.legacyWaiting = s.legacyWaiting or {}
    for pedId,e in pairs(info.enter) do
        local row = s.m.peds[pedId]
        if row and row.spawn == index and isElement(s.peds[pedId]) then
            -- DYOM gives an actor 10 s (plus a second's pause) to get in, then puts it in the car
            s.legacyPending[#s.legacyPending+1] = {ped=s.peds[pedId],veh=e.veh,seat=e.seat,deadline=getTickCount()+12000}
            if e.seat == 0 then s.legacyWaiting[e.veh] = s.peds[pedId] end
        end
    end
    -- A driver with a route starts it when the car or the driver appears. The driver can appear in a
    -- car that was already there (an actor who "sits in car" at a later objective).
    local starting = {}
    for vehId,row in ipairs(s.m.vehicles) do
        if row.spawn == index then starting[vehId] = true end
    end
    for pedId,row in ipairs(s.m.peds) do
        if row.spawn == index then
            local ped=s.peds[pedId]
            local car=isElement(ped) and getPedOccupiedVehicle(ped)
            local spec=info.rebound and info.rebound[pedId] or row
            if car and getVehicleOccupant(car,0)==ped then
                for id,v in pairs(s.vehs) do if v==car then starting[id]=true; break end end
            elseif isElement(ped) and not car and (spec.vehicle or 0)>0 then
                -- A spawn warp may fail even when the seat is free. Keep it
                -- reserved for a short retry before Telecar picks a seat.
                local target=s.vehs[spec.vehicle]
                if isElement(target) and not isVehicleBlown(target) and not getVehicleOccupant(target,spec.seat)
                    and spec.seat<=(getVehicleMaxPassengers(target) or 0) then
                    local now=getTickCount()
                    s.legacyPending[#s.legacyPending+1]={ped=ped,veh=spec.vehicle,seat=spec.seat,
                        deadline=now,retryUntil=now+1000}
                end
            end
        end
    end
    for vehId in pairs(starting) do
        if not s.legacyWaiting[vehId] then
            local vehicle = s.vehs[vehId]
            local driver = isElement(vehicle) and getVehicleOccupant(vehicle,0)
            if driver and getElementType(driver) == "ped" then
                s.legacyWaiting[vehId] = driver
            end
        end
    end
    releaseDrivers(s)
    -- a "leave car" actor whose car has no route to drive gets out right away
    for pedId,vehId in pairs(info.leave or {}) do
        local row = s.m.peds[pedId]
        local vehicle = s.vehs[vehId]
        local driver = s.legacyWaiting[vehId] or (isElement(vehicle) and getVehicleOccupant(vehicle,0))
        local route,chase = driverMovement(s,vehId,driver)
        if row and row.spawn == index and not route and not chase then
            local ped=s.peds[pedId]
            setTimer(function()
                if DyomCore.running[s.player] == s and not s.failed and not s.done and isElement(vehicle)
                    and isElement(ped) and not isPedDead(ped) and getPedOccupiedVehicle(ped)==vehicle then
                    DyomCore.exitActor(s,ped,vehicle)
                end
            end,1500,1)
        end
    end
end

setTimer(function()
    for _,s in pairs(DyomCore.running) do
        local list = not s.failed and not s.done and s.legacyPending
        if s.legacy and list and #list > 0 then
            local now = getTickCount()
            for i=#list,1,-1 do
                local entry = list[i]
                local vehicle = s.vehs[entry.veh]
                local valid = isElement(entry.ped) and not isPedDead(entry.ped)
                    and isElement(vehicle) and not isVehicleBlown(vehicle)
                local aboard = valid and getPedOccupiedVehicle(entry.ped) == vehicle
                local finish = not valid or aboard or now >= entry.deadline
                if not finish then
                    if not entry.approaching then
                        entry.approaching = true
                        DyomData.set(entry.ped,"dyom:board",{vehicle=vehicle,seat=entry.seat,speed="run"})
                    end
                    finish = DyomPedSync.atDoor(entry.ped,vehicle,entry.seat)
                        and (getVehicleOccupant(vehicle,entry.seat) or DyomPedSync.readyToBoard(entry.ped,vehicle,entry.seat))
                end
                if finish then
                    table.remove(list,i)
                    if isElement(entry.ped) then
                        DyomData.remove(entry.ped,"dyom:board")
                        if not valid or aboard then DyomPedSync.cancelBoard(entry.ped) end
                    end
                    if valid and not aboard then
                        if isPedInVehicle(entry.ped) then removePedFromVehicle(entry.ped) end
                        local seat = entry.seat
                        local boarded = not getVehicleOccupant(vehicle,seat) and DyomPedSync.boardActor(entry.ped,vehicle,seat)
                        if not boarded and seat > 0 then
                            -- A passenger may use a spare seat, but never another approaching actor's.
                            local reserved = DyomLegacy.reservedSeats(s,vehicle)
                            for other = 1,(getVehicleMaxPassengers(vehicle) or 0) do
                                if other ~= seat and not reserved[other] and not getVehicleOccupant(vehicle,other)
                                    and DyomPedSync.boardActor(entry.ped,vehicle,other) then
                                    boarded = true
                                    break
                                end
                            end
                        end
                        if not boarded then
                            DyomPedSync.cancelBoard(entry.ped)
                            entry.retryUntil=entry.retryUntil or now+1000
                            if now<entry.retryUntil and not getVehicleOccupant(vehicle,seat) then
                                entry.deadline=now
                                list[#list+1]=entry
                            end
                        elseif seat == 0 then
                            s.legacyWaiting = s.legacyWaiting or {}
                            s.legacyWaiting[entry.veh] = entry.ped
                        end
                    end
                end
            end
        end
        if s.legacy and list and (#list > 0 or next(s.legacyWaiting or {}) or next(s.boardingCars or {})) then
            releaseDrivers(s)
        end
    end
end,250,0)

-------------------------------------------------------------------------------
-- Legacy moving objects: gates, doors and lifts that open while a player is near
-------------------------------------------------------------------------------
local function lerp(a,b,t) return a+(b-a)*t end

local function proxProgress(state,now)
    if state.dir == 0 then return state.from end
    local t = state.from+state.dir*(now-state.start)/state.ms
    return math.max(0,math.min(1,t))
end

setTimer(function()
    if not DyomCore or not DyomCore.running or not DyomObjects or not DyomObjects.runEntry then return end
    local now = getTickCount()
    for host,s in pairs(DyomCore.running) do
        local info = s.legacy and s.m and s.m.legacyInfo
        if info and info.prox and next(info.prox) and not s.failed and not s.done then
            s.proxState = s.proxState or {}
            local players = DyomCore.activePlayers and DyomCore.activePlayers(s) or {host}
            for id,prox in pairs(info.prox) do
                local entry = DyomObjects.runEntry(host,id)
                local object = entry and entry.el
                if isElement(object) and not entry.broken then
                    local state = s.proxState[id]
                    if not state or state.object ~= object then
                        state = {object=object,from=0,dir=0,start=now,ms=prox.ms}
                        s.proxState[id] = state
                    end
                    -- open while any player of the mission stands within the trigger distance (on the ground plane)
                    local near = false
                    local cx,cy = prox.closed[1],prox.closed[2]
                    for _,player in ipairs(players) do
                        if isElement(player) and getElementDimension(player) == getElementDimension(object)
                            and getElementInterior(player) == getElementInterior(object) then
                            local px,py = getElementPosition(player)
                            if getDistanceBetweenPoints2D(px,py,cx,cy) < prox.distance then near = true; break end
                        end
                    end
                    local want = near and 1 or -1
                    local current = proxProgress(state,now)
                    local goal = want > 0 and 1 or 0
                    if state.dir ~= want and current ~= goal then
                        local c,o = prox.closed,prox.open
                        local remaining = math.max(50,math.floor(math.abs(goal-current)*prox.ms+0.5))
                        -- DYOM turns the angles linearly from the closed to the open values
                        stopObject(object)
                        setElementPosition(object,lerp(c[1],o[1],current),lerp(c[2],o[2],current),lerp(c[3],o[3],current))
                        setElementRotation(object,lerp(c[4],o[4],current),lerp(c[5],o[5],current),lerp(c[6],o[6],current))
                        moveObject(object,remaining,lerp(c[1],o[1],goal),lerp(c[2],o[2],goal),lerp(c[3],o[3],goal),
                            (o[4]-c[4])*(goal-current),(o[5]-c[5])*(goal-current),(o[6]-c[6])*(goal-current))
                        state.from,state.dir,state.start = current,want,now
                    elseif state.dir ~= 0 and proxProgress(state,now) == goal then
                        state.from,state.dir = goal,0
                    end
                end
            end
        elseif s.proxState and (s.failed or s.done) then
            s.proxState = nil
        end
    end
end,150,0)
