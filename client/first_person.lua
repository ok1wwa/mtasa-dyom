-- Local gameplay camera. The mission, GTA controls and other players keep their
-- normal state. Only the owner of our last matrix may return the view to GTA.
local running, view, nativeAim
local sw, sh = guiGetScreenSize()
local maxPitch = math.rad(80)

local function clamp(value,lo,hi)
    return math.max(lo,math.min(hi,value))
end

local function ownsCamera()
    if not view or getCameraTarget() then return false end
    local x,y,z,lx,ly,lz = getCameraMatrix()
    return math.abs(x-view.x)<0.001 and math.abs(y-view.y)<0.001 and math.abs(z-view.z)<0.001
        and math.abs(lx-view.lx)<0.001 and math.abs(ly-view.ly)<0.001 and math.abs(lz-view.lz)<0.001
end

local function clearSight()
    if not view or not view.aimX then return end
    if view.hidSight then setPlayerHudComponentVisible("crosshair",true) end
    view.aimX,view.hidSight = nil,nil
end

function dyomReleaseFirstPerson()
    if not view then return end
    local restore = ownsCamera()
    clearSight()
    if view.hidHead then setPedHeadless(localPlayer,false) end
    view = nil
    if restore then setCameraTarget(localPlayer) end
end

local function stop()
    running = false
    dyomReleaseFirstPerson()
end

addEventHandler("dyom:started",resourceRoot,function()
    dyomReleaseFirstPerson()
    running,nativeAim = true,false
end)
addEventHandler("dyom:ended",resourceRoot,stop,false,"high")
addEventHandler("dyom:banner",resourceRoot,stop,false,"high")
addEventHandler("onClientResourceStop",resourceRoot,stop)
addEventHandler("onClientPlayerWasted",localPlayer,dyomReleaseFirstPerson)

-- Also allow a per-player change mid-mission, including while suspended.
addCommandHandler("fpp",function()
    local enabled = DyomView.firstPerson(not DyomView.firstPerson())
    if not enabled then dyomReleaseFirstPerson() end
    outputChatBox(enabled and "[DYOM] FPP: ON" or "[DYOM] FPP: OFF",255,220,120)
end)

local function blocked()
    return isPedDead(localPlayer) or isElementFrozen(localPlayer) or isElementAttached(localPlayer)
        or getElementData(localPlayer,"dyom:incapacitated") or isCursorShowing() or isMTAWindowActive()
        or isPlayerMapVisible() or dyomCameraBusy() or dyomGunnerActive or dyomVehicleWorkshopOpen()
        or dyomTrunkCameraBusy() or dyomPlayerRouteActive() or dyomLegacyWalkActive()
        or isPedWearingJetpack(localPlayer) or getPedAnimation(localPlayer)
        or getPedControlState(localPlayer,"enter_exit")
end

addEventHandler("onClientCursorMove",root,function(_,_,x,y)
    if not view or isCursorShowing() or isMTAWindowActive() then return end
    if view.skipMouse then view.skipMouse = false; return end
    view.yaw = view.yaw + (x-sw/2)*0.0018
    if view.vehicle then
        view.yaw = clamp(view.yaw,-math.rad(115),math.rad(115))
        view.idle = 0
    end
    view.pitch = clamp(view.pitch-(y-sh/2)*0.0018,-maxPitch,maxPitch)
end)

local function begin(vehicle,seat)
    local target = getCameraTarget()
    if target~=localPlayer and not (vehicle and target==vehicle) then return end
    if vehicle then return {vehicle=vehicle,seat=seat,yaw=0,pitch=0,idle=0,skipMouse=true} end
    local x,y,z,lx,ly,lz = getCameraMatrix()
    local dx,dy,dz = lx-x,ly-y,lz-z
    return {yaw=math.atan2(dx,dy),pitch=clamp(math.atan2(dz,math.sqrt(dx*dx+dy*dy)),-maxPitch,maxPitch),
        skipMouse=true}
end

-- Read the live skeleton, including custom DFFs, instead of assuming a skin
-- height or keeping a calibration by model ID (mission IDs can be reused).
local function eyes()
    local x,y,z = getElementPosition(localPlayer)
    local hx,hy,hz = getPedBonePosition(localPlayer,8)
    if not hx or not ((hx-x)^2+(hy-y)^2+(hz-z)^2<4) or (hx==0 and hy==0 and hz==0) then return end
    local nx,ny,nz = getPedBonePosition(localPlayer,4)
    local size = 0.18
    if nx then
        local length = math.sqrt((hx-nx)^2+(hy-ny)^2+(hz-nz)^2)
        if length>0.05 and length<0.5 then size = clamp(length,0.12,0.26) end
    end
    return hx,hy,hz,size
end

local function footEyes(v,ms)
    local hx,hy,hz,size = eyes()
    if not hx then return end
    local x,y,z = getElementPosition(localPlayer)
    local model = getElementModel(localPlayer)
    local height = hz-z+size*0.22
    -- Smooth only the animated offset. World motion and sudden changes of
    -- model or location must not drag the camera behind the player.
    if v.model==model and (x-v.px)^2+(y-v.py)^2+(z-v.pz)^2<4 then
        height = height+(v.height-height)*math.exp(-ms/45)
    end
    v.px,v.py,v.pz,v.model,v.height = x,y,z,model,height
    return hx,hy,z+height,size
end

local function obstructed(x,y,z,tx,ty,tz)
    return processLineOfSight(x,y,z,tx,ty,tz,true,true,false,true,true,false,false,false,localPlayer)
end

local function footCamera(v,ms)
    local x,y,z,size = footEyes(v,ms)
    if not x then return end
    local dx,dy = math.sin(v.yaw),math.cos(v.yaw)
    -- Check the player's lean as well as the eye offset. A head bone can
    -- already have passed a thin wall during a run or a crouch.
    if obstructed(v.px,v.py,v.pz,x,y,z) then return end
    local offset = size*0.85
    local hit,hx,hy,hz = obstructed(x,y,z,x+dx*(offset+0.10),y+dy*(offset+0.10),z)
    if hit then
        offset = math.sqrt((hx-x)^2+(hy-y)^2+(hz-z)^2)-0.10
        if offset<0.03 then return end
    end
    local cp = math.cos(v.pitch)
    return x+dx*offset,y+dy*offset,z,dx*cp,dy*cp,math.sin(v.pitch)
end

local function project(axis,x,y,z)
    return axis[1]*x+axis[2]*y+axis[3]*z
end

local function cabinCamera(v,ms)
    local car = v.vehicle
    local m = getElementMatrix(car)
    if not m or m[3][3]<0.25 then return end -- overturned
    local hx,hy,hz,size = eyes()
    if not hx then return end
    -- Follow the occupant's actual seat. Filter the head in local axes so
    -- driving fast or turning cannot leave the camera behind the car.
    local x,y,z = hx-m[4][1],hy-m[4][2],hz-m[4][3]
    local right,forward,up = project(m[1],x,y,z),project(m[2],x,y,z),project(m[3],x,y,z)
    local model = getElementModel(localPlayer)
    if v.model==model and (right-v.right)^2+(forward-v.forward)^2+(up-v.up)^2<0.25 then
        local k = math.exp(-ms/70)
        right,forward,up = right+k*(v.right-right),forward+k*(v.forward-forward),up+k*(v.up-up)
    end
    v.model,v.right,v.forward,v.up = model,right,forward,up
    forward,up = forward+size*0.7,up+size*0.2
    local x0,y0,z0,x1,y1,z1 = getElementBoundingBox(car)
    if x0 then
        if right<x0 or right>x1 or forward<y0 or forward>y1 or up<z0 or up>z1+0.25 then return end
        right = clamp(right,x0+0.10,x1-0.10)
        up = math.min(up,z1-0.09)
    end
    x,y,z = DyomDoors.toWorld(m,right,forward,up)
    if processLineOfSight(hx,hy,hz,x,y,z,true,true,false,true,true,false,false,false,car) then return end

    v.idle = v.idle+ms
    if v.seat==0 and v.idle>1500 then
        local k = math.exp(-ms/220)
        v.yaw,v.pitch = v.yaw*k,v.pitch*k
    end
    local yaw = v.yaw
    if getPedControlState(localPlayer,"vehicle_look_behind") then yaw = math.pi
    elseif getPedControlState(localPlayer,"vehicle_look_left") then yaw = -math.pi/2
    elseif getPedControlState(localPlayer,"vehicle_look_right") then yaw = math.pi/2 end
    local cp = math.cos(v.pitch)
    local dx,dy,dz = DyomDoors.toWorld(m,math.sin(yaw)*cp,math.cos(yaw)*cp,math.sin(v.pitch))
    return x,y,z,dx-m[4][1],dy-m[4][2],dz-m[4][3]
end

-- Observe GTA's shot ray. Never aim a scripted ped on behalf of the player,
-- spawn extra bullets or send an additional damage report to the co-op host.
local function aimPoint(v)
    local sx,sy,sz = getPedTargetStart(localPlayer)
    local ex,ey,ez = getPedTargetEnd(localPlayer)
    local mx,my,mz = getPedWeaponMuzzlePosition(localPlayer)
    if not sx or not ex or not mx then return end
    local dx,dy,dz = ex-sx,ey-sy,ez-sz
    local length = math.sqrt(dx*dx+dy*dy+dz*dz)
    -- Compare with the previous frame actually processed by GTA, before
    -- applying this frame's mouse delta. Crosshairs can be off centre.
    local dot = dx*(v.lx-v.x)+dy*(v.ly-v.y)+dz*(v.lz-v.z)
    if not (length>1 and dot>10*length*math.cos(math.rad(15))) then return end
    if not ((mx-v.x)^2+(my-v.y)^2+(mz-v.z)^2<4) then return end
    if obstructed(v.px,v.py,v.pz,mx,my,mz) then return end

    local hit,hx,hy,hz = processLineOfSight(sx,sy,sz,ex,ey,ez,true,true,true,true,true,false,false,false,localPlayer)
    if hit then ex,ey,ez = hx,hy,hz end
    -- A camera ray can clear a sill with the muzzle still below it.
    local blocked,bx,by,bz = obstructed(mx,my,mz,ex,ey,ez)
    if blocked and (bx-ex)^2+(by-ey)^2+(bz-ez)^2>0.15^2 then return end
    return ex,ey,ez
end

local function nativeCombat()
    -- Stay in GTA for this entire trigger hold, including reloads and
    -- weapon switches. Otherwise a wall can cause alternating views.
    nativeAim = true
    local v = view
    dyomReleaseFirstPerson()
    if v and getCameraTarget()==localPlayer then
        setCameraTarget(v.lx,v.ly,v.lz)
    end
end

local function combat()
    local aim = getPedControlState(localPlayer,"aim_weapon")
    local fire = getPedControlState(localPlayer,"fire")
    if not aim and not fire then
        nativeAim = false
        clearSight()
        return true
    end
    if nativeAim or not view then return false end
    local weapon = getPedWeapon(localPlayer)
    -- Keep GTA's scopes, launchers, melee, throws and unaimed fire.
    if not aim or weapon<22 or weapon>33 then return false end
    local x,y,z = aimPoint(view)
    if not x then return false end
    view.aimX,view.aimY,view.aimZ = x,y,z
    if not view.hidSight and isPlayerHudComponentVisible("crosshair") then
        view.hidSight = setPlayerHudComponentVisible("crosshair",false)
    end
    return true
end

addEventHandler("onClientRender",root,function()
    if not view or not view.aimX or not view.hidSight then return end
    local x,y = getScreenFromWorldPosition(view.aimX,view.aimY,view.aimZ)
    if not x then return nativeCombat() end
    local r = math.max(2,math.floor(sh/360))
    dxDrawRectangle(x-r-1,y-r-1,r*2+2,r*2+2,tocolor(0,0,0,200))
    dxDrawRectangle(x-r,y-r,r*2,r*2,tocolor(255,255,255,230))
end)

-- If a weapon or client reports a markedly different trajectory, let GTA
-- finish this burst. Ignore close parallax and ordinary weapon spread.
addEventHandler("onClientPlayerWeaponFire",localPlayer,function(_,_,_,x,y,z,_,sx,sy,sz)
    if not view or not view.aimX or not sx or not x then return end
    local ax,ay,az = view.aimX-sx,view.aimY-sy,view.aimZ-sz
    local dx,dy,dz = x-sx,y-sy,z-sz
    local a,b = ax*ax+ay*ay+az*az,dx*dx+dy*dy+dz*dz
    if a>25 and b>25 and ax*dx+ay*dy+az*dz<math.sqrt(a*b)*math.cos(math.rad(12)) then
        nativeCombat()
    end
end)

local function changingSeat()
    local task = getPedTask(localPlayer,"primary",3)
    return task and (task:find("ENTER_CAR") or task:find("LEAVE_CAR") or task:find("CAR_JACK"))
end

addEventHandler("onClientPreRender",root,function(ms)
    if not running or not DyomView.firstPerson() or blocked() or (view and not ownsCamera()) then
        dyomReleaseFirstPerson()
        return
    end
    local car = getPedOccupiedVehicle(localPlayer) or nil
    local seat = car and getPedOccupiedVehicleSeat(localPlayer)
    if changingSeat() or (view and (view.vehicle~=car or view.seat~=seat)) then
        return dyomReleaseFirstPerson()
    end
    if car then
        if not seat or not isPedInVehicle(localPlayer) or getVehicleType(car)~="Automobile"
            or isPedDoingGangDriveby(localPlayer) then return dyomReleaseFirstPerson() end
    elseif isPedInVehicle(localPlayer) then return dyomReleaseFirstPerson()
    elseif not combat() then return nativeCombat() end
    local v = view or begin(car,seat)
    if not v then return end
    local pose = car and cabinCamera or footCamera
    local x,y,z,dx,dy,dz = pose(v,ms)
    if not x then return dyomReleaseFirstPerson() end
    local lx,ly,lz = x+dx*10,y+dy*10,z+dz*10
    if not setCameraMatrix(x,y,z,lx,ly,lz,0,DyomView.fov()) then dyomReleaseFirstPerson(); return end
    view = v
    v.x,v.y,v.z,v.lx,v.ly,v.lz = x,y,z,lx,ly,lz
    if not isPedHeadless(localPlayer) then v.hidHead = setPedHeadless(localPlayer,true) end
end,true,"low")
