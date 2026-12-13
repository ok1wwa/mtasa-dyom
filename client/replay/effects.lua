local R = DyomReplay

-- Timed visual cues only. No live explosions, projectiles or damage events.
local function add(s,kind,x,y,z,time)
    local list=s.clip.effects
    if not x or #list>=12000 then return end
    local cue={t=time or (getTickCount()-s.start)%4294967296,kind=kind,x=x,y=y,z=z,
        interior=getElementInterior(localPlayer)}
    list[#list+1]=cue
    return cue
end

function R.shotFX(s,e,weapon,hx,hy,hz,t)
    if not s or not s.ids[e] or not weapon or weapon<22 or weapon>34 then return end
    local x,y,z=getPedWeaponMuzzlePosition(e)
    if not x or not hx then return end
    local dx,dy,dz=hx-x,hy-y,hz-z
    local length=math.sqrt(dx*dx+dy*dy+dz*dz)
    if length<0.001 then return end
    local cue=add(s,"shot",x,y,z,t)
    if cue then cue.dx,cue.dy,cue.dz=dx/length,dy/length,dz/length end
end

function R.blastFX(s,x,y,z,vehicle,time)
    -- Vehicle destruction and world explosion can report the same blast in either order.
    local t=time or (getTickCount()-s.start)%4294967296
    local list=s.clip.effects
    for i=#list,1,-1 do
        local c=list[i]
        if t-c.t>180 then break end
        if c.vehicle~=nil and c.vehicle~=vehicle and not c.paired
            and (c.x-x)^2+(c.y-y)^2+(c.z-z)^2<16 then
            c.paired,c.kind=true,"explosion_fuel_car"
            return
        end
    end
    local c=add(s,vehicle and "explosion_fuel_car" or "explosion_medium",x,y,z,t)
    if c then c.vehicle=vehicle end
end

-- Sample contact points only for moving cars. Record the surface now because
-- during playback the world under the wheels may not be streamed in.
function R.wheelFX(s,e,f)
    if f.broken or getVehicleType(e)~="Automobile" or f.t<(s.wheels[e] or 0) then return end
    s.wheels[e]=f.t+150
    local vx,vy=getElementVelocity(e)
    if vx*vx+vy*vy<0.012 then return end
    local angle=math.rad(f.rz)
    local sliding=math.abs(vx*math.cos(angle)+vy*math.sin(angle))>0.12
    local wet=isElementInWater(e)
    for _,wheel in ipairs({"wheel_lb_dummy","wheel_rb_dummy"}) do
        local x,y,z=getVehicleComponentPosition(e,wheel,"world")
        if x then
            local hit,_,_,ground,_,_,_,_,surface=processLineOfSight(x,y,z+0.2,x,y,z-0.85,true,false,false,true,false,false,false,false,e)
            if wet then
                add(s,"water_splsh_sml",x,y,z,f.t)
            elseif hit and surface then
                if surface>=28 and surface<=33 then
                    add(s,"prt_sand",x,y,ground+0.05,f.t)
                elseif sliding or surface==6 or (surface>=9 and surface<=26) then
                    add(s,"prt_wheeldirt",x,y,ground+0.05,f.t)
                end
            end
        end
    end
end

function R.clearEffects(p)
    for effect in pairs(p.effects) do
        if isElement(effect) then destroyElement(effect) end
    end
    p.effects={}
end

function R.effects(p,previous)
    local speed=p.paused and 0 or p.rate
    local count=0
    for effect,untilTime in pairs(p.effects) do
        if not isElement(effect) then p.effects[effect]=nil
        elseif p.time>=untilTime then
            destroyElement(effect)
            p.effects[effect]=nil
        else
            count=count+1
            if speed~=p.speed then setEffectSpeed(effect,speed) end
        end
    end
    if previous>=p.time then return end
    local list=R.clip.effects
    local start=previous==0 and -1 or previous
    for i=R.index(list,start)+1,R.index(list,p.time) do
        local c=list[i]
        if c.kind=="shot" then
            if getCameraInterior()==c.interior then fxAddGunshot(c.x,c.y,c.z,c.dx,c.dy,c.dz,true) end
        elseif count<48 then
            local effect=createEffect(c.kind,c.x,c.y,c.z,0,0,0,0,false)
            if effect then
                setElementDimension(effect,getElementDimension(localPlayer))
                setElementInterior(effect,c.interior)
                setEffectSpeed(effect,speed)
                p.effects[effect]=c.t+(c.vehicle~=nil and 4000 or 450)
                count=count+1
            end
        end
    end
end
