-- GTA can fire horizontally in MODE_FIXED even though getPedTargetEnd
-- follows the camera. Resolve the visible line and the barrel obstruction
-- for the same discharge. Never generate another weapon fire event.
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
    local cp=math.cos(v.pitch)
    local dx,dy,dz=math.sin(v.yaw)*cp,math.cos(v.yaw)*cp,math.sin(v.pitch)
    if not v.centered and v.sightWeapon then
        -- Low memory fallback draws the original GTA crosshair.
        local x,y,z=getPedTargetEnd(localPlayer)
        if not x then return end
        local len=math.sqrt((x-v.x)^2+(y-v.y)^2+(z-v.z)^2)
        if len<1 then return end
        dx,dy,dz=(x-v.x)/len,(y-v.y)/len,(z-v.z)/len
    end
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
    hit.mx,hit.my,hit.mz=mx,my,mz
    return hit
end

-- Damage events can precede onClientPlayerWeaponFire. Reuse the same
-- trace in both callbacks and leave a matching native hit alone.
local function current(weapon)
    local v=V.gunView
    if not v or v.gun~=weapon or v.reloading or math.abs(v.pitch)<0.01 then return end
    if not v.trace then v.trace=shotRay(v,weapon) end
    return v.trace
end

local function checkDamage(attacker,weapon)
    if attacker~=localPlayer then return end
    -- A late callback for an impact already relayed in this frame must
    -- not also apply native damage.
    if V.correctedShot and V.correctedShot.element==source and V.gunView and V.gunView.gun==weapon then
        return cancelEvent()
    end
    local hit=current(weapon)
    if not hit then return end
    if source==hit.element then hit.native=true
    else cancelEvent() end
end
addEventHandler("onClientPedDamage",resourceRoot,checkDamage,true,"high+10")
addEventHandler("onClientVehicleDamage",resourceRoot,checkDamage,true,"high+10")

function V.resolveShot(weapon,x,y,z,element)
    local hit=current(weapon)
    if not hit then return end
    V.gunView.trace=nil
    if hit.native then return end
    -- The reported point can also be a predicted collision without a
    -- damage callback. Do not lose that hit on a mission actor.
    local ped=isElement(hit.element) and getElementType(hit.element)=="ped"
    if not ped and (element or nil)==hit.element and (x-hit.x)^2+(y-hit.y)^2+(z-hit.z)^2<0.05^2 then return end
    if hit.nx and not ped then
        fxAddBulletImpact(hit.x,hit.y,hit.z,hit.nx,hit.ny,hit.nz,1,1,0.7)
    end
    return hit
end
