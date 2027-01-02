-- Run from the repository root. Enemy AI: crouch toggling, cover trips, targets out of reach, Legacy
-- headshots and route breaking, TAB weapon pick-ups.
root,resourceRoot,localPlayer = {},{},{kind="player",x=0,y=0,z=0}
local now = 0
function getTickCount() return now end
local timers = {}
function setTimer(fn,ms,times,...) timers[#timers+1] = {fn=fn,at=now+ms,args={...}}; return timers[#timers] end
local function runTimers()
    local list = timers; timers = {}
    for _,t in ipairs(list) do if t.at <= now then t.fn(table.unpack(t.args)) else timers[#timers+1] = t end end
end
local handlers = {}
function addEventHandler(event,_,fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event],fn) end
function addEvent() end
function isElement(e) return type(e) == "table" end
function isElementSyncer() return true end
function isPedDead() return false end
function getElementType(e) return e.kind end
function getElementPosition(e) return e.x,e.y,e.z end
function setElementRotation(e,_,_,r) e.rot = r end
function setPedControlState(p,c,v) assert(type(v) == "boolean",c); p.controls = p.controls or {}; p.controls[c] = v; if c == "crouch" and v then p.presses = (p.presses or 0)+1 end end
function isPedDucked(p) return p.ducked end
function getPedWeapon(p) return p.weapon or 0 end
function getPedWeaponSlot() return 0 end
function setPedWeaponSlot() end
function getPedTotalAmmo() return 100 end
function setPedAimTarget() end
function isLineOfSightClear() return true end
function processLineOfSight() return false end
function getPedOccupiedVehicle() return nil end
function isPedInVehicle() return false end
function getGroundPosition(x,y,z) return 0 end
function getElementsByType() return {} end
function getElementDimension() return 0 end
function getElementInterior() return 0 end

dofile("client/combat_tactics.lua")
local C = DyomCombat

-- 1. crouch: the button is down for two frames; aim stays off until GTA ducked plus a settle; no re-press meanwhile
local function frames(n) for _ = 1, n do for _,fn in ipairs(handlers.onClientPreRender) do fn() end end end
local ped = {kind="ped",x=0,y=0,z=1}
assert(C.crouch(ped,true) == true and ped.presses == 1 and ped.controls.crouch,"pressed")
frames(1); assert(ped.controls.crouch,"still down after one frame")
frames(1); assert(not ped.controls.crouch,"released after two frames")
now = now+200
assert(C.crouch(ped,true) == true and ped.presses == 1,"GTA still ducking: no second press, aim stays off")
now = now+300; ped.ducked = true
assert(C.crouch(ped,true) == true,"settling")
now = now+400
assert(C.crouch(ped,true) == false and ped.presses == 1,"down: aim allowed again")
now = now+1000
assert(C.crouch(ped,false) == true and ped.presses == 2,"stands up when asked")
frames(2); now = now+300; ped.ducked = false
C.crouch(ped,false)
now = now+400
assert(C.crouch(ped,false) == false,"up")

-- 1a. a ped GTA keeps standing back up stops trying (no twitching)
local twitcher = {kind="ped",x=0,y=0,z=1}
for round = 1, 2 do
    now = now+2000
    C.crouch(twitcher,true); frames(2)
    now = now+300; twitcher.ducked = true; C.crouch(twitcher,true)
    now = now+500; twitcher.ducked = false   -- GTA stood it up by itself
    C.crouch(twitcher,true)
end
local presses = twitcher.presses
now = now+2000
assert(C.crouch(twitcher,true) == false and twitcher.presses == presses,"gave up crouching for a while")
now = now+C.DUCK_GIVE_UP_MS
C.crouch(twitcher,true)
assert(twitcher.presses == presses+1,"tries again later")

-- 1b. a fighter that kneels in the open lets go of aim until it is down, then aims and fires from the crouch
local kneeler = {kind="ped",x=0,y=0,z=1,weapon=31}
local kst = {kneels=true,noCoverUntil=1e12}
local enemy = {kind="player",x=15,y=0,z=1}
C.gunfight(kneeler,kst,enemy,{range=35,accuracy=80,noCover=true})
assert(kneeler.presses == 1 and kneeler.controls.crouch,"kneels")
assert(not kneeler.controls.aim_weapon and not kneeler.controls.fire,"no aim while ducking (it would abort the duck)")
frames(2); now = now+300
C.gunfight(kneeler,kst,enemy,{range=35,accuracy=80,noCover=true})
assert(not kneeler.controls.aim_weapon,"still ducking")
kneeler.ducked = true; now = now+100
C.gunfight(kneeler,kst,enemy,{range=35,accuracy=80,noCover=true})
now = now+400
local aimed
for _ = 1, 30 do
    C.gunfight(kneeler,kst,enemy,{range=35,accuracy=80,noCover=true})
    aimed = aimed or kneeler.controls.aim_weapon
    now = now+200
end
assert(kneeler.presses == 1 and aimed,"aims from the crouch, stays down")

-- 2. targets out of reach (up on a roof) are not rushed
assert(C.reachable(1,2.5) and not C.reachable(1,6) and C.reachable(5,1.5) and not C.reachable(10,1))
local fighter = {kind="ped",x=0,y=0,z=1}
local roof = {kind="player",x=4,y=0,z=7}
assert(C.melee(fighter,{},0,0,1,4,0,7) == false and not fighter.controls.forwards,"no running at a player on a roof")
local street = {kind="player",x=8,y=0,z=1}
C.melee(fighter,{},0,0,1,8,0,1)
assert(fighter.controls.forwards,"runs at a player it can reach")
local gunman = {kind="ped",x=0,y=0,z=1,weapon=31}
assert(C.gunfight(gunman,{},roof,{approach=true,range=35,accuracy=50}) ~= "approach","no approach to a roof")
assert(C.gunfight(gunman,{},street,{approach=true,range=35,accuracy=50}) == "approach","approaches on the street")

-- 3. to cover quickly: sprint from afar, run, only the last step at a walk, straight at the spot at the end;
--    cover it never gets closer to is given up after 3 seconds (no running around the spot)
local st = {cover={12,0,0},coverWanted=true,nextCover=1e12}
local soldier = {kind="ped",x=0,y=0,z=1,weapon=31}
local result = C.gunfight(soldier,st,street,{range=35,accuracy=50,hold=true})
assert(result == "toCover" and soldier.controls.forwards and soldier.controls.sprint and not soldier.controls.walk,
    "sprints to cover from afar (a guard too)")
soldier.x = 8.5
now = now+500; C.gunfight(soldier,st,street,{range=35,accuracy=50,hold=true})
assert(soldier.controls.forwards and not soldier.controls.sprint and not soldier.controls.walk,"runs the middle stretch")
soldier.x = 10.5
now = now+500; C.gunfight(soldier,st,street,{range=35,accuracy=50})
assert(not soldier.controls.walk and not st.detour,"still runs at 1.5 m, straight at the spot")
soldier.x = 11
now = now+500; C.gunfight(soldier,st,street,{range=35,accuracy=50})
assert(soldier.controls.walk,"only the last step at a walk")
now = now+3500
result = C.gunfight(soldier,st,street,{range=35,accuracy=50})
assert(result == "fire" and st.cover == nil and st.noCoverUntil,"gives up a spot it cannot reach and fights")

-- once in cover it stays put: a small drift does not send it back and forth to the spot
local settledState = {cover={3,0,0},coverWanted=true,nextCover=1e12}
local crouched = {kind="ped",x=2.7,y=0,z=1,weapon=31}
assert(C.gunfight(crouched,settledState,street,{range=35,accuracy=50}) ~= "toCover","in its spot")
crouched.x = 1.8
assert(C.gunfight(crouched,settledState,street,{range=35,accuracy=50}) ~= "toCover","a 1.2 m drift: stays")
crouched.x = 1.0
assert(C.gunfight(crouched,settledState,street,{range=35,accuracy=50}) == "toCover","pushed 2 m away: goes back")

-- 4. Legacy DYOM: headshots kill at once unless the actor has the headshot (immunity) bit;
--    actors on routes / animations break off when they see the player in their attack radius
dofile("modules/options.lua")
local D = DyomOptions
local headshot
for _,field in ipairs(D.peds) do if field.key == "headshot" then headshot = field end end
assert(headshot.default == "instant","editor actors: instant headshots by default")
local source = io.open("server/server_legacy.lua"):read("*a")
assert(source:find('row.headshot = bit(props,4) and "immune" or "instant"',1,true),"Legacy headshot bit")
assert(source:find("row.routeFirst,row.routeSight = true,true",1,true),"Legacy route actors see the player")

-- 5. weapon pick-ups: a hint near one, TAB takes it
local sent
function triggerServerEvent(name,_,element) sent = {name,element} end
function guiGetScreenSize() return 1920,1080 end
function isMTAWindowActive() return false end
function isCursorShowing() return false end
function getDistanceBetweenPoints3D(a,b,c,d,e,f) return math.sqrt((a-d)^2+(b-e)^2+(c-f)^2) end
function getWeaponNameFromID() return "M4" end
local drawn,labelX,labelY,visible
function getScreenFromWorldPosition(x,y,z)
    assert(y == 0 and z > 0,"hint anchored above weapon")
    if visible then return x*350,420 end
    return false
end
function dxDrawText(text,left,top,right,bottom)
    drawn,labelX,labelY = text,(left+right)/2,(top+bottom)/2
end
local lights = {}
function tocolor(...) return {...} end
function dxCreateTexture(path)
    assert(path == "client/ui/trunk-light.png")
    return "light"
end
function dxDrawMaterialLine3D(x,y,z,x2,y2,z2,texture,width,color,stage)
    assert(texture == "light" and stage == "prefx")
    assert(color[1] == 255 and color[2] == 215 and color[3] == 95)
    lights[x] = color[4]
end
local function render(ms)
    now = now + ms
    lights = {}
    for _,fn in ipairs(handlers.onClientRender) do fn() end
end
dofile("client/weapon_pickup.lua")
local pickup = {kind="pickup",x=1,y=0,z=0}
local tab = handlers.onClientKey[#handlers.onClientKey]
local cancelled = false
function cancelEvent() cancelled = true end
tab("tab",true); assert(not cancelled and not sent,"TAB does nothing away from weapons")
for _,fn in ipairs(handlers["dyom:weaponNear"]) do fn(pickup,31) end
local other = {kind="colshape",x=2,y=0,z=0}
for _,fn in ipairs(handlers["dyom:weaponNear"]) do fn(other,31) end
render(0)
assert(not drawn,"no hint for off-screen weapon")
visible = true
render(75)
assert(labelX == 350 and labelY < 420,"hint centered above weapon marker")
assert(lights[1] == 210 and not lights[2],"only the TAB target glows")
localPlayer.x = 2
render(15)
assert(labelX == 700,"hint follows new TAB target")
assert(lights[1] == 105 and lights[2] == 42,"lights fade when the target changes")
localPlayer.x = 0
render(75)
assert(drawn and drawn:find("TAB",1,true) and drawn:find("M4",1,true),"hint on screen")
tab("tab",false)
assert(not cancelled and not sent)
tab("tab",true)
assert(cancelled,"TAB must suppress the scoreboard binding")
assert(sent and sent[1] == "dyom:takeWeapon" and sent[2] == pickup,"TAB takes the weapon")
render(75)
assert(not lights[1] and lights[2] == 210,"TAB removes the collected light")
for _,fn in ipairs(handlers["dyom:ended"]) do fn() end
render(75)
assert(not next(lights),"mission end clears the lights")
-- an actor glued to a boat sees and shoots past its own boat (it stands inside the boat's collision)
do
    local boat = {kind="vehicle"}
    local gunner = {kind="ped",x=0,y=0,z=2,carrier=boat}
    local target = {kind="player",x=20,y=0,z=1}
    local saved = {isLineOfSightClear,processLineOfSight,getElementAttachedTo}
    getElementAttachedTo = function(e) return e.carrier end
    isLineOfSightClear = function(...) return select(14,...) == boat end    -- blocked unless the boat is left out
    assert(C.lineOfFire(gunner,target,0,0,2.7,20,0,1.7),"sees past its own boat")
    assert(C.clearPath(gunner,0,0,2.7,20,0,1.7))
    local calls = 0
    processLineOfSight = function(x,...)
        calls = calls + 1
        if select(15,x,...) ~= boat then return true,0,0,2,boat end
        if calls == 1 then return true,0.1,0,2.6,gunner end              -- its own body first
        return false
    end
    assert(C.safeShot(gunner,target,0,0,2.7,20,0,1.7) and calls == 2,"a shot past its own body and boat is safe")
    local walker = {kind="ped",x=0,y=0,z=1}
    isLineOfSightClear = function(...) return select(14,...) == walker end
    assert(C.lineOfFire(walker,target,0,0,1.7,20,0,1.7),"an actor on foot still leaves itself out")
    isLineOfSightClear,processLineOfSight,getElementAttachedTo = saved[1],saved[2],saved[3]
end

print("Enemy AI: crouching, unreachable targets, cover trips, Legacy headshots / sight and TAB pick-ups passed.")
