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

function dyomReleaseFirstPerson()
    if not view then return end
    local restore = ownsCamera()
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
    running = true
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
        or isPedInVehicle(localPlayer) or getPedOccupiedVehicle(localPlayer)
        or getPedWeapon(localPlayer)~=0 or getPedControlState(localPlayer,"fire")
        or getPedControlState(localPlayer,"aim_weapon")
end

addEventHandler("onClientCursorMove",root,function(_,_,x,y)
    if not view or isCursorShowing() or isMTAWindowActive() then return end
    if view.skipMouse then view.skipMouse = false; return end
    view.yaw = view.yaw + (x-sw/2)*0.0018
    view.pitch = clamp(view.pitch-(y-sh/2)*0.0018,-maxPitch,maxPitch)
end)

local function begin()
    if getCameraTarget()~=localPlayer then return end
    local x,y,z,lx,ly,lz = getCameraMatrix()
    local dx,dy,dz = lx-x,ly-y,lz-z
    return {yaw=math.atan2(dx,dy),pitch=clamp(math.atan2(dz,math.sqrt(dx*dx+dy*dy)),-maxPitch,maxPitch),
        skipMouse=true}
end

-- Read the live skeleton, including custom DFFs, instead of assuming a skin
-- height or keeping a calibration by model ID (mission IDs can be reused).
local function eyes(v,ms)
    local x,y,z = getElementPosition(localPlayer)
    local hx,hy,hz = getPedBonePosition(localPlayer,8)
    if not hx or not ((hx-x)^2+(hy-y)^2+(hz-z)^2<4) or (hx==0 and hy==0 and hz==0) then return end
    local nx,ny,nz = getPedBonePosition(localPlayer,4)
    local size = 0.18
    if nx then
        local length = math.sqrt((hx-nx)^2+(hy-ny)^2+(hz-nz)^2)
        if length>0.05 and length<0.5 then size = clamp(length,0.12,0.26) end
    end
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
    local x,y,z,size = eyes(v,ms)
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
    return x+dx*offset,y+dy*offset,z,dx,dy
end

addEventHandler("onClientPreRender",root,function(ms)
    if not running or not DyomView.firstPerson() or blocked() or (view and not ownsCamera()) then
        dyomReleaseFirstPerson()
        return
    end
    local v = view or begin()
    if not v then return end
    local x,y,z,dx,dy = footCamera(v,ms)
    if not x then dyomReleaseFirstPerson(); return end
    local cp = math.cos(v.pitch)
    local lx,ly,lz = x+dx*cp*10,y+dy*cp*10,z+math.sin(v.pitch)*10
    if not setCameraMatrix(x,y,z,lx,ly,lz,0,DyomView.fov()) then dyomReleaseFirstPerson(); return end
    view = v
    v.x,v.y,v.z,v.lx,v.ly,v.lz = x,y,z,lx,ly,lz
    if not isPedHeadless(localPlayer) then v.hidHead = setPedHeadless(localPlayer,true) end
end,true,"low")
