-- Deterministic MTA boundary for exercising the actual 200 ms actor loop.
local W = {now=10000, peds={}, handlers={}, commands={}, rays=0, events=0}
root,resourceRoot,localPlayer = {},{},{kind="player",x=500,y=0,z=1}
unpack = unpack or table.unpack
function addEvent() end
function addEventHandler(name,element,fn)
    W.handlers[name] = W.handlers[name] or {}
    table.insert(W.handlers[name],{element,fn})
end
function addCommandHandler(name,fn) W.commands[name]=fn end
function W.emit(name,e,...)
    source,W.cancelled=e,false
    for _,h in ipairs(W.handlers[name] or {}) do
        if h[1]==root or h[1]==e or (h[1]==resourceRoot and e.kind=="ped") then h[2](...) end
    end
    return W.cancelled
end
function cancelEvent() W.cancelled=true end
-- No previous event has completed during this dispatch.
function wasEventCancelled() return false end
function triggerServerEvent() W.events=W.events+1 end
function setTimer(fn,ms,times)
    if ms==200 and times==0 then W.ai=fn end
    if ms==500 then W.report=fn end
end
function getTickCount() return W.now end
function isElement(e) return type(e)=="table" and not e.destroyed end
function getElementData(e,k) return e[k] or false end
function getElementType(e) return e.kind end
function getElementPosition(e) return e.x,e.y,e.z end
function getElementRotation(e) return 0,0,e.rot or 0 end
function setElementRotation(e,_,_,angle) e.rot=angle end
function setPedRotation(e,angle) e.rot=angle end
function getElementDimension() return 1 end
function getElementInterior() return 0 end
function getElementsByType(t) return t=="ped" and W.peds or {} end
function isElementSyncer(e) return not e.remote end
function isElementStreamedIn(e) return not e.away end
function isElementAttached(e) return e.glued end
function isElementFrozen(e) return e.frozen end
function isPedDead(e) return (e.hp or 100)<=0 end
function getElementHealth(e) return e.hp or 100 end
function getPedWeapon(e) return e.weapon or 0 end
function getPedWeaponSlot(e) return e.weapon==0 and 0 or 1 end
function setPedWeaponSlot(e,slot) if slot==0 then e.weapon=0 end end
function getPedTotalAmmo(e) return e.ammo or 100 end
function getPedAmmoInClip(e) return e.clip or 20 end
function getPedSimplestTask(e) return e.simpleTask or false end
function isPedDucked(e) return e.ducked end
function getPedOccupiedVehicle() return false end
function isPedInVehicle() return false end
function setPedControlState(e,key,on) e[key]=on; if key=="crouch" and on then e.ducked=not e.ducked end end
function setPedAimTarget(e,x,y,z) e.aim={x,y,z} end
function getGroundPosition() return 0 end
function getDistanceBetweenPoints2D(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
function isLineOfSightClear(x,y,z,a,b,c)
    W.rays=W.rays+1
    return not W.wall or not W.wall(x,y,z,a,b,c)
end
function processLineOfSight() return W.blocker~=nil,0,0,0,W.blocker end
function W.ped(group,x,y,weapon,mode)
    local p={kind="ped",x=x,y=y,z=1,weapon=weapon,["dyom:group"]=group,
        ["dyom:ai"]={attackRadius=60,home={x,y,1},behaviour=mode or "Legacy"}}
    W.peds[#W.peds+1]=p
    return p,p["dyom:ai"]
end
function W.tick(ms)
    W.now=W.now+(ms or 200)
    W.budget()
    W.ai()
    W.emit("onClientPreRender",root,16)
    W.emit("onClientPreRender",root,16)
end
dofile("modules/options.lua")
dofile("client/combat_tactics.lua")
W.budget=W.ai
dofile("client/actors.lua")
return W
