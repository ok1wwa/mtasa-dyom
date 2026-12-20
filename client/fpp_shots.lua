-- A fixed GTA camera can send a native bullet straight ahead regardless
-- of pitch. Own the trigger before a discharge, never correct a fired bullet.
local V=DyomView
local function trace(sx,sy,sz,ex,ey,ez)
    local hit,x,y,z,element,nx,ny,nz,_,_,piece=processLineOfSight(sx,sy,sz,ex,ey,ez,
        true,true,true,true,true,false,false,false,localPlayer)
    if hit then
        return {x=x,y=y,z=z,element=element,nx=nx,ny=ny,nz=nz,part=piece}
    end
end

local function shotRay(v,weapon)
    local range=tonumber(getWeaponProperty(weapon,"pro","weapon_range"))
    if not range or range<=0 or not getPedWeaponMuzzlePosition then return end
    local mx,my,mz=getPedWeaponMuzzlePosition(localPlayer)
    if not mx or (mx-v.x)^2+(my-v.y)^2+(mz-v.z)^2>4 then return end
    -- Use the actual matrix, including the blend after leaving a car.
    local dx,dy,dz=(v.lx-v.x)/10,(v.ly-v.y)/10,(v.lz-v.z)/10
    -- Intersect the eye ray with the weapon's range sphere at the
    -- muzzle. Even an empty-sky endpoint stays on the crosshair.
    local a,b,c=mx-v.x,my-v.y,mz-v.z
    local along=a*dx+b*dy+c*dz
    local depth=along+math.sqrt(math.max(0,range*range-a*a-b*b-c*c+along*along))
    local x,y,z=v.x+depth*dx,v.y+depth*dy,v.z+depth*dz
    local sight=trace(v.x,v.y,v.z,x,y,z)
    if sight then x,y,z=sight.x,sight.y,sight.z end
    local hit=trace(v.px,v.py,v.pz,mx,my,mz)
    if not hit then
        local a,b,c=x-mx,y-my,z-mz
        local length=math.sqrt(a*a+b*b+c*c)
        if a*dx+b*dy+c*dz<=0 then
            -- The muzzle is already beyond a thin obstacle.
            hit=sight
        elseif length>0.001 then
            local k=math.min(range,length+0.03)/length
            hit=trace(mx,my,mz,mx+a*k,my+b*k,mz+c*k)
            if not hit then hit=sight end
        end
    end
    hit=hit or {x=x,y=y,z=z}
    hit.covered=(hit.x-x)^2+(hit.y-y)^2+(hit.z-z)^2>0.15^2
    hit.mx,hit.my,hit.mz=mx,my,mz
    return hit
end

function V.shotRay(v)
    if not v.trace then v.trace=shotRay(v,v.gun) end
    return v.trace
end

local function effects(player,weapon,mx,my,mz,x,y,z)
    local dx,dy,dz=x-mx,y-my,z-mz
    local len=math.sqrt(dx*dx+dy*dy+dz*dz)
    if len>0.001 then fxAddGunshot(mx,my,mz,dx/len,dy/len,dz/len,true) end
    local sound=DyomReplay.gunSound(weapon,mx,my,mz)
    if sound then
        setElementDimension(sound,getElementDimension(player))
        setElementInterior(sound,getElementInterior(player))
        setSoundMaxDistance(sound,weapon==23 and 18 or 100)
    end
end

-- Accepted shots use a separate event with the same leading arguments as
-- onClientPlayerWeaponFire. Do not synthesise GTA events for other resources.
addEvent("dyom:fppShot",true)
addEventHandler("dyom:fppShot",root,function(weapon,_,_,x,y,z,element)
    if source==localPlayer then
        if isElement(element) and getElementType(element)=="ped" and isElementSyncer(element) then
            dyomProvokePed(element,source)
        end
        return -- already played locally at input time
    end
    if not isElementStreamedIn(source) or getElementDimension(source)~=getElementDimension(localPlayer)
        or getElementInterior(source)~=getElementInterior(localPlayer) then return end
    local mx,my,mz=getPedWeaponMuzzlePosition(source)
    if mx then effects(source,weapon,mx,my,mz,x,y,z) end
end)

local owned,pressed,last,delay
function V.releaseFire()
    if not owned then return end
    owned,pressed=nil,nil
    -- A cutscene/route may have locked all controls while we held fire.
    if isControlEnabled("aim_weapon") then toggleControl("fire",true) end
end

-- If the player switched from native fire with the key already held,
-- let the last GTA round finish its cycle before accepting a new one.
addEventHandler("onClientPlayerWeaponFire",localPlayer,function(weapon)
    if DyomFireInterval[weapon] then last,delay=getTickCount(),DyomFireInterval[weapon] end
end)

-- Preserve clicks shorter than one frame, including remapped fire keys.
addEventHandler("onClientKey",root,function(key,down)
    if not down or not owned or isCursorShowing() or isMTAWindowActive() then return end
    local keys=getBoundKeys("fire")
    if keys and keys[key] then pressed=true end
end)

local function held()
    for key in pairs(getBoundKeys("fire") or {}) do
        if getKeyState(key) then return true end
    end
end

function V.updateFire(v)
    local weapon=v.gun
    if not weapon then return V.releaseFire() end
    if isControlEnabled("fire") and isControlEnabled("aim_weapon") then
        if not toggleControl("fire",false) then return end
        owned=true
    end
    if not owned then return end
    local tap=pressed
    pressed=nil
    if v.reloading or not isControlEnabled("aim_weapon") or not (tap or held()) then return end
    local now=getTickCount()
    if last and (now-last)%4294967296<delay then return end
    local clip=getPedAmmoInClip(localPlayer)
    if not clip or clip<1 or getPedTotalAmmo(localPlayer)<1 then return end
    local h=V.shotRay(v)
    if not h then return end
    local target,part=h.element,h.part
    if not isElement(target) or getElementType(target)=="vehicle" then
        local rider,piece,x,y,z=dyomRiderHit(h.mx,h.my,h.mz,h.x,h.y,h.z,getElementsByType("ped",resourceRoot,true))
        if rider then target,part,h.x,h.y,h.z=rider,piece,x,y,z end
    end
    if not triggerServerEvent("dyom:fppFire",resourceRoot,weapon,h.x,h.y,h.z,target or false,part or 3) then return end
    last,delay=now,DyomFireInterval[weapon]
    if clip==1 and getPedTotalAmmo(localPlayer)>1 then delay=math.max(delay,750) end
    effects(localPlayer,weapon,h.mx,h.my,h.mz,h.x,h.y,h.z)
    if h.nx and (not isElement(target) or getElementType(target)~="ped") then
        fxAddBulletImpact(h.x,h.y,h.z,h.nx,h.ny,h.nz,1,1,0.7)
    end
    if v.sightWeapon==weapon then v.lastShot={x=h.x,y=h.y,z=h.z,time=now} end
end
