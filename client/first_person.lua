-- Local gameplay camera. The mission, GTA controls and other players keep their
-- normal state. Only the owner of our last matrix may return the view to GTA.
local running, view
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

-- GTA's headless flag removes a body part and spawns blood. Instead collapse
-- the four skinning matrices locally, after animation and replay sampling.
-- Leave their world positions intact for the camera and hit detection.
local savedBones={}
local maskedModel
local function restoreHead()
    if not maskedModel then return end
    local sameSkin=getElementModel(localPlayer)==maskedModel
    for bone=5,8 do
        local m=savedBones[bone]
        if m and sameSkin then
            -- The numeric form also works on 1.6 builds predating matrix table input.
            local a,b,c,p=m[1],m[2],m[3],m[4]
            setElementBoneMatrix(localPlayer,bone,a[1],a[2],a[3],b[1],b[2],b[3],c[1],c[2],c[3],p[1],p[2],p[3])
        end
        savedBones[bone]=nil
    end
    maskedModel=nil
end

addEventHandler("onClientPedsProcessed",root,function()
    if maskedModel or not ownsCamera() or isPedHeadless(localPlayer) then return end
    maskedModel=getElementModel(localPlayer)
    for bone=5,8 do
        local m=getElementBoneMatrix(localPlayer,bone)
        if m then
            local p=m[4]
            if setElementBoneMatrix(localPlayer,bone,0,0,0,0,0,0,0,0,0,p[1],p[2],p[3]) then
                savedBones[bone]=m
            end
        end
    end
end,true,"low")

addEventHandler("onClientHUDRender",root,restoreHead,true,"high")

-- GTA's heat shimmer draws displaced rectangles from the frame buffer.
-- Only change effects while we own the image, and respect later overrides.
local function clearLens(v)
    local haze={getHeatHaze()}
    if haze[1] and haze[1]>0 and setHeatHaze(0) then v.haze=haze end
    local blur=getBlurLevel()
    if blur and blur>0 and setBlurLevel(0) then v.blur=blur end
end

local function restoreLens(v)
    if v.haze and getHeatHaze()==0 then setHeatHaze(unpack(v.haze)) end
    if v.blur and getBlurLevel()==0 then setBlurLevel(v.blur) end
end

local launcher

local function clearSight()
    if view and view.sightWeapon then
        setPlayerHudComponentVisible("crosshair",true)
        view.sightWeapon,view.lastShot=nil,nil
    end
end

function dyomReleaseFirstPerson()
    launcher=nil
    DyomView.releaseFire()
    if not view then return end
    local restore = ownsCamera()
    clearSight()
    restoreLens(view)
    if view.nearClip and math.abs(getNearClipDistance()-0.1)<0.0001 then
        setNearClipDistance(view.nearClip)
    end
    restoreHead()
    view = nil
    if restore then setCameraTarget(localPlayer) end
end

local function stop()
    running,DyomView.forced = false,false
    dyomReleaseFirstPerson()
end

addEventHandler("dyom:started",resourceRoot,function(_,_,_,_,forceFirstPerson)
    dyomReleaseFirstPerson()
    running,DyomView.forced = true,forceFirstPerson==true
end)
addEventHandler("dyom:ended",resourceRoot,stop,false,"high")
addEventHandler("dyom:banner",resourceRoot,stop,false,"high")
addEventHandler("onClientResourceStop",resourceRoot,stop)
addEventHandler("onClientPlayerWasted",localPlayer,dyomReleaseFirstPerson)

-- Also allow a per-player change mid-mission, including while suspended.
addCommandHandler("fpp",function()
    if DyomView.forced then
        outputChatBox("[DYOM] This mission requires first-person view.",255,220,120)
        return
    end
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
end

local centerX,centerY=math.floor(sw/2),math.floor(sh/2)
local sensitivity=0.003
addEventHandler("onClientCursorMove",root,function(_,_,x,y)
    local view=view or launcher
    if not view or (view.transfer and view.transfer.active) or isCursorShowing() or isMTAWindowActive() then return end
    if view.skipMouse then view.skipMouse = false; return end
    -- WM_MOUSEMOVE carries positions. Several reports may precede the
    -- next GTA recenter. Adding each one's distance from centre overcounts
    -- high polling rate mice, especially on slower frames.
    local dx,dy=x-centerX,centerY-y
    if dx==0 and dy==0 then
        view.mouseX,view.mouseY=0,0
        return
    end
    view.pendingYaw=(view.pendingYaw or 0)+(dx-(view.mouseX or 0))*sensitivity
    view.pendingPitch=(view.pendingPitch or 0)+(dy-(view.mouseY or 0))*sensitivity
    view.mouseX,view.mouseY=dx,dy
    if view.vehicle then view.idle=0 end
end)

local function stepAngle(angle,delta,limit,decay)
    if not delta then return angle end
    local goal=angle+delta
    if limit then goal=clamp(goal,-limit,limit) end
    local rest=(goal-angle)*decay
    if math.abs(rest)<0.00005 then return goal end
    return goal-rest,rest
end

local function smoothLook(v,ms)
    v.mouseX,v.mouseY=0,0
    local decay=math.exp(-ms/14)
    v.yaw,v.pendingYaw=stepAngle(v.yaw,v.pendingYaw,v.vehicle and math.rad(115),decay)
    v.pitch,v.pendingPitch=stepAngle(v.pitch,v.pendingPitch,maxPitch,decay)
end

local function begin(vehicle,seat)
    local target = getCameraTarget()
    if target~=localPlayer and not (vehicle and target==vehicle) then return end
    if vehicle then return {vehicle=vehicle,seat=seat,yaw=0,pitch=0,idle=0,skipMouse=true} end
    local x,y,z,lx,ly,lz = getCameraMatrix()
    local dx,dy,dz = lx-x,ly-y,lz-z
    return {yaw=math.atan2(dx,dy),pitch=clamp(math.atan2(dz,math.sqrt(dx*dx+dy*dy)),-maxPitch,maxPitch),
        skipMouse=true}
end

local function footEyes(v,ms)
    local hx,hy,hz,size = DyomView.head(localPlayer)
    if not hx then return end
    local x,y,z = getElementPosition(localPlayer)
    local model = getElementModel(localPlayer)
    local height = hz-z+size*0.22
    -- Use the player's centreline. A weapon pose can move the skull
    -- sideways and forwards while the player stands perfectly still.
    local dx,dy=math.sin(v.yaw),math.cos(v.yaw)
    local ducked=isPedDucked(localPlayer)
    local lean=ducked and (hx-x)*dx+(hy-y)*dy or 0
    -- Smooth only the animated offset. World motion and sudden changes of
    -- model or location must not drag the camera behind the player.
    if v.model==model and (x-v.px)^2+(y-v.py)^2+(z-v.pz)^2<4 then
        -- Ignore small idle/weapon changes relative to the last stable
        -- eye level. Larger posture changes still move the view.
        if ducked==v.ducked and math.abs(height-v.eyeLevel)<0.05 then height=v.eyeLevel end
        v.eyeLevel=height
        local k=math.exp(-ms/45)
        height = height+(v.height-height)*k
        lean=lean+(v.lean-lean)*k
    else
        v.eyeLevel=height
    end
    v.ducked=ducked
    v.px,v.py,v.pz,v.model,v.height = x,y,z,model,height
    v.lean=lean
    return x+dx*lean,y+dy*lean,z+height,size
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
    -- GTA pulls the wrist back to the face during a reload. Ease back to
    -- the head, never behind it or through a nearby wall.
    local reload=v.reloading and 1 or 0
    v.pullback=reload+((v.pullback or 0)-reload)*math.exp(-ms/55)
    local offset = math.max(0.03,size*(0.85-0.8*v.pullback))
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

local openSeat = {Bike=true,BMX=true,Quad=true}
local function supported(car)
    local kind = getVehicleType(car)
    return kind=="Automobile" or openSeat[kind]
end

local function cabinCamera(v,ms)
    local car = v.vehicle
    local m = getElementMatrix(car)
    if not m or m[3][3]<0.25 then return end -- overturned
    local hx,hy,hz,size = DyomView.head(localPlayer)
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
    -- A rider's head normally sits above the bike's bounding box.
    if x0 and not openSeat[getVehicleType(car)] then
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

local nativeView = {[34]=true,[35]=true,[36]=true,[43]=true}
local function pointOrbit(v)
    local x,y,z=getElementPosition(localPlayer)
    local cp=math.cos(v.pitch)
    setCameraTarget(x+math.sin(v.yaw)*cp*100,y+math.cos(v.yaw)*cp*100,z+0.6+math.sin(v.pitch)*100)
end

local function footCombat(ms)
    local aim = getPedControlState(localPlayer,"aim_weapon")
    local weapon = getPedWeapon(localPlayer) or 0
    if nativeView[weapon] and (aim or getPedControlState(localPlayer,"fire")) then
        local v=view
        if v then dyomReleaseFirstPerson() end
        if getCameraTarget()==localPlayer then
            -- Keep GTA's native launcher, lock-on and projectile. Drive its
            -- orbit with the same mouse accumulator as ordinary FPP.
            if weapon==35 or weapon==36 then
                launcher=launcher or v or begin()
                if launcher then smoothLook(launcher,ms); pointOrbit(launcher) end
            elseif v then
                pointOrbit(v)
            else
                launcher=nil
            end
        else
            launcher=nil
        end
        return false
    end
    local firearm=DyomFireInterval[weapon] and weapon
    if not aim or not firearm then clearSight() end
    return true,aim and firearm,firearm
end

local function syncAim(v,weapon)
    local heading=-math.deg(v.yaw)
    if not v.reloading then setPedRotation(localPlayer,heading%360) end
    pointOrbit(v)
    setPedCameraRotation(localPlayer,heading)
    if not v.sightWeapon then
        if not isPlayerHudComponentVisible("crosshair") or not setPlayerHudComponentVisible("crosshair",false) then return end
    end
    if weapon~=v.sightWeapon then v.lastShot=nil end
    v.sightWeapon=weapon
end

local r = math.max(2,math.floor(sh/450+0.5))
local function sightBar(x,y,w,h,color)
    dxDrawRectangle(x-1,y-1,w+2,h+2,tocolor(0,0,0,205))
    dxDrawRectangle(x,y,w,h,color)
end

local function drawSight(x,y,warning)
    local color=warning and tocolor(255,185,65,245) or tocolor(255,255,255,245)
    -- Leave the centre clear so the sight doesn't hide a distant target.
    sightBar(x-5*r,y-r/2,3*r,r,color)
    sightBar(x+2*r,y-r/2,3*r,r,color)
    if not warning then
        sightBar(x-r/2,y-5*r,r,3*r,color)
        sightBar(x-r/2,y+2*r,r,3*r,color)
    end
end

addEventHandler("onClientRender",root,function()
    if not running then return end
    if not view then
        if DyomView.usesFirstFov() and isPedDoingGangDriveby(localPlayer) then
            local car=getPedOccupiedVehicle(localPlayer)
            local target=getCameraTarget()
            if car and (target==localPlayer or target==car) then DyomView.drawHeading(car) end
        end
        return
    end
    if not ownsCamera() then return end
    DyomView.drawHeading(view.vehicle)
    if not view.sightWeapon then return end
    if view.reloading then
        view.lastShot=nil
        return
    end
    local hit=DyomView.shotRay(view)
    drawSight(sw/2,sh/2,not hit or hit.covered)

    local shot=view.lastShot
    if not shot then return end
    local age=getTickCount()-shot.time
    if age<0 or age>=150 then view.lastShot=nil; return end
    -- Reproject the world point as the player turns between shots.
    local ix,iy=DyomView.project(shot.x,shot.y,shot.z)
    if ix then sightBar(ix-r,iy-r,2*r,2*r,tocolor(75,225,255,245)) end
end)

-- The enter request can precede the actual GTA task by a round trip. Keep
-- normal controls until that task starts, including for a rejected request.
local function requestTransfer(player,seat)
    if player~=localPlayer or not view or not supported(source) then return end
    if view.vehicle and view.vehicle~=source then return end
    view.transfer={car=source,seat=seat,age=0}
end
addEventHandler("onClientVehicleStartEnter",root,requestTransfer)
addEventHandler("onClientVehicleStartExit",root,requestTransfer)

local function changingSeat()
    local task,sub = getPedTask(localPlayer,"primary",3)
    if sub=="TASK_SIMPLE_CAR_DRIVE_TIMED" then return false end
    return task and (task:find("ENTER_CAR") or task:find("LEAVE_CAR") or task:find("CAR_JACK"))
end

local function angleDelta(from,to)
    return math.atan2(math.sin(to-from),math.cos(to-from))
end

local function cameraAngles(v)
    local x,y,z=v.lx-v.x,v.ly-v.y,v.lz-v.z
    return math.atan2(x,y),math.atan2(z,math.sqrt(x*x+y*y))
end

local function transferring(v,car,seat,seated,changing,ms)
    local t=v.transfer
    if not t then return false end
    t.age=t.age+ms
    if not isElement(t.car) or (car and car~=t.car) or t.age>8000 then
        v.transfer=nil
        return false
    end
    if not t.active then
        if not changing and car==v.vehicle and seated==(car~=nil) then
            if t.age>2000 then v.transfer=nil end
            return false
        end
        t.yaw,t.pitch=cameraAngles(v)
        clearSight()
        v.settle=nil
        v.pendingYaw,v.pendingPitch=nil,nil
        t.active=true
    end
    -- The network seat and the physical ped can change on different frames.
    if changing or seated~=(car~=nil) or (car and not seat) then return true end

    -- Use the actual destination, also when the player cancelled the task.
    -- Clear the old filter: foot offsets and seat offsets use different axes.
    if car~=v.vehicle then
        v.yaw,v.pitch,v.idle=car and 0 or t.yaw,0,0
    end
    v.vehicle,v.seat,v.model,v.transfer=car,seat,nil,nil
    v.settle={age=0}
    return false
end

local function transferCamera(v,ms)
    local t=v.transfer
    local m=getElementMatrix(t.car)
    if not m or m[3][3]<0.25 then return end
    local hx,hy,hz,size=DyomView.head(localPlayer)
    if not hx then return end
    -- Use the live skeleton for the step, duck and rise. Turn towards the
    -- opening as the head crosses the side of the vehicle, on either side.
    local kind=getVehicleType(t.car)
    local right=project(m[1],hx-m[4][1],hy-m[4][2],hz-m[4][3])
    local width=DyomDoors.halfWidth(kind)
    local side=DyomDoors.side(t.seat,kind)
    if math.abs(right)>width*0.55 then side=right<0 and -1 or 1 end
    local outside=clamp((math.abs(right)/width-0.45)*1.6,0,1)
    local turn=openSeat[kind] and 28 or 52
    local lean=v.vehicle and side or -side*outside
    local yaw=math.atan2(m[2][1],m[2][2])+math.rad(turn)*lean
    local pitch=math.rad(-12)*(v.vehicle and 1-outside or outside)
    local k=1-math.exp(-ms/145)
    t.yaw=t.yaw+angleDelta(t.yaw,yaw)*k
    t.pitch=t.pitch+(pitch-t.pitch)*k
    local dx,dy,cp=math.sin(t.yaw),math.cos(t.yaw),math.cos(t.pitch)
    local x,y,z=hx+dx*size*0.7,hy+dy*size*0.7,hz+size*0.2
    if processLineOfSight(hx,hy,hz,x,y,z,true,true,false,true,true,false,false,false,t.car) then return end
    return x,y,z,dx*cp,dy*cp,math.sin(t.pitch)
end

-- Blend out only the difference to the new pose, so moving away or driving
-- off immediately never leaves the camera behind in world space.
local function settleCamera(v,ms,x,y,z,dx,dy,dz)
    local b=v.settle
    b.age=b.age+ms
    local yaw,pitch=math.atan2(dx,dy),math.atan2(dz,math.sqrt(dx*dx+dy*dy))
    if not b.x then
        b.x,b.y,b.z=v.x-x,v.y-y,v.z-z
        local oldYaw,oldPitch=cameraAngles(v)
        b.yaw,b.pitch=angleDelta(yaw,oldYaw),oldPitch-pitch
    end
    if b.age>=280 or b.x^2+b.y^2+b.z^2>1 then
        v.settle=nil
        return x,y,z,dx,dy,dz
    end
    local k=(1-b.age/280)^2
    local tx,ty,tz=x+b.x*k,y+b.y*k,z+b.z*k
    if not processLineOfSight(x,y,z,tx,ty,tz,true,true,false,true,true,false,false,false,v.vehicle or localPlayer) then
        x,y,z=tx,ty,tz
    end
    yaw,pitch=yaw+b.yaw*k,pitch+b.pitch*k
    return x,y,z,math.sin(yaw)*math.cos(pitch),math.cos(yaw)*math.cos(pitch),math.sin(pitch)
end

addEventHandler("onClientPreRender",root,function(ms)
    -- A minimized window may skip the HUD pass.
    restoreHead()
    if not running or not DyomView.usesFirstFov() or blocked() or (view and not ownsCamera()) then
        dyomReleaseFirstPerson()
        return
    end
    local car = getPedOccupiedVehicle(localPlayer) or nil
    local seat = car and getPedOccupiedVehicleSeat(localPlayer)
    local seated,changing = isPedInVehicle(localPlayer),changingSeat()
    local moving = view and transferring(view,car,seat,seated,changing,ms)
    local aimedWeapon,firearm
    if car and isPedDoingGangDriveby(localPlayer) then return dyomReleaseFirstPerson() end
    if not moving and (changing or seated~=(car~=nil) or (car and (not seat or not supported(car)))
        or (view and (view.vehicle~=car or view.seat~=seat))) then
        return dyomReleaseFirstPerson()
    end
    if not moving and not car then
        local keepView
        keepView,aimedWeapon,firearm=footCombat(ms)
        if not keepView then return end
    end
    local v = view or begin(car,seat)
    if launcher and v and not car then
        v.yaw,v.pitch,v.skipMouse=launcher.yaw,launcher.pitch,false
        v.pendingYaw,v.pendingPitch=launcher.pendingYaw,launcher.pendingPitch
    end
    launcher=nil
    if not v then return end
    v.reloading=firearm and isPedReloadingWeapon and isPedReloadingWeapon(localPlayer)
    if not moving then smoothLook(v,ms) end
    local pose = moving and transferCamera or car and cabinCamera or footCamera
    local x,y,z,dx,dy,dz = pose(v,ms)
    if not x then return dyomReleaseFirstPerson() end
    if aimedWeapon then v.settle=nil end
    if v.settle then x,y,z,dx,dy,dz=settleCamera(v,ms,x,y,z,dx,dy,dz) end
    local fov = DyomView.firstPersonFov()
    local lx,ly,lz = x+dx*10,y+dy*10,z+dz*10
    if not setCameraMatrix(x,y,z,lx,ly,lz,0,fov) then
        return dyomReleaseFirstPerson()
    end
    if not view then
        clearLens(v)
        -- The normal GTA near plane can cut off the dashboard and hands.
        local previous = getNearClipDistance()
        if previous>0.1001 and setNearClipDistance(0.1) then v.nearClip = previous end
    end
    view = v
    v.x,v.y,v.z,v.lx,v.ly,v.lz = x,y,z,lx,ly,lz
    v.gun,v.trace=firearm,nil
    if aimedWeapon then syncAim(v,aimedWeapon) end
    DyomView.updateFire(v)
end,true,"low")
