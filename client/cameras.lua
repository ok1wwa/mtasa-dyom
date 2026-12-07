-- Security cameras (client): draws cameras and their cone, runs detection for the local player,
-- and previews cameras in the editor.

local C = DyomCameras
local cams = {}

addEvent("dyom:cameraSet",true)
addEvent("dyom:cameraClear",true)

local function destroyCam(id)
    local cam = cams[id]
    if cam and isElement(cam.object) then destroyElement(cam.object) end
    cams[id] = nil
end

local function clearAll()
    for id in pairs(cams) do destroyCam(id) end
end

addEventHandler("dyom:cameraSet",resourceRoot,function(id,def)
    destroyCam(id)
    if not def then return end
    local object = createObject(C.MODEL,def.x,def.y,def.z)
    if isElement(object) then
        setElementCollisionsEnabled(object,false)
        setElementInterior(object,def.interior or 0)
        setElementDimension(object,getElementDimension(localPlayer))
    end
    cams[id] = {def=def,object=object,t0=getTickCount(),seen=0,cooldownUntil=0}
end)
addEventHandler("dyom:cameraClear",resourceRoot,clearAll)
for _,name in ipairs({"dyom:started","dyom:ended","dyom:banner"}) do
    addEvent(name,true)
    addEventHandler(name,resourceRoot,clearAll)
end
addEventHandler("onClientResourceStop",resourceRoot,clearAll)

-- Draws the cone outline: apex at the camera, a circle at maximum range and four edges.
function dyomCameraDrawCone(def,yaw,color,width)
    local fx,fy,fz = C.forward(yaw,def.pitch)
    local rx,ry = fy,-fx
    local rl = math.sqrt(rx*rx+ry*ry)
    if rl < 0.0001 then rx,ry,rl = 1,0,1 end
    rx,ry = rx/rl,ry/rl
    local ux,uy,uz = ry*fz,-rx*fz,rx*fy-ry*fx
    local half = math.rad((def.coneAngle or 60)/2)
    local range = def.range or 25
    local ca,sa = math.cos(half),math.sin(half)
    local function point(phi)
        local cp,sp = math.cos(phi),math.sin(phi)
        return def.x+range*(ca*fx+sa*(cp*rx+sp*ux)),
            def.y+range*(ca*fy+sa*(cp*ry+sp*uy)),
            def.z+range*(ca*fz+sa*(sp*uz))
    end
    local segments = 20
    local px,py,pz = point(0)
    for i=1,segments do
        local nx,ny,nz = point(i*math.pi*2/segments)
        dxDrawLine3D(px,py,pz,nx,ny,nz,color,width or 2)
        if i%5 == 0 then dxDrawLine3D(def.x,def.y,def.z,nx,ny,nz,color,width or 2) end
        px,py,pz = nx,ny,nz
    end
end

local function now() return getTickCount() end

addEventHandler("onClientRender",root,function()
    if not next(cams) then return end
    if isPedDead(localPlayer) then return end
    local px,py,pz = getElementPosition(localPlayer)
    local interior,dimension = getElementInterior(localPlayer),getElementDimension(localPlayer)
    local tick = now()
    for id,cam in pairs(cams) do
        local def = cam.def
        if isElement(cam.object) then setElementDimension(cam.object,dimension) end
        if (def.interior or 0) == interior then
            local yaw = C.yaw(def,(tick-cam.t0)/1000)
            if isElement(cam.object) then
                setElementRotation(cam.object,-(def.pitch or 0),0,yaw)
            end
            local active = tick >= cam.cooldownUntil
            local visible = false
            if active then
                local hx,hy,hz = px,py,pz+0.5
                if C.sees(def,yaw,hx,hy,hz) and isLineOfSightClear(def.x,def.y,def.z,hx,hy,hz,true,false,false,true,false,false,false,cam.object) then
                    visible = true
                end
            end
            local spot = math.max(0.1,tonumber(def.spotSeconds) or 1.5)
            local step = (tick-(cam.last or tick))/1000
            cam.last = tick
            if visible then cam.seen = cam.seen+step else cam.seen = math.max(0,cam.seen-step*0.6) end
            local fraction = math.min(1,cam.seen/spot)
            local color = active and tocolor(255,math.floor(230-190*fraction),math.floor(60-20*fraction),170)
                or tocolor(120,120,120,90)
            if getDistanceBetweenPoints3D(px,py,pz,def.x,def.y,def.z) < (def.range or 25)+40 then
                dyomCameraDrawCone(def,yaw,color,2)
            end
            if active and cam.seen >= spot then
                cam.seen = 0
                cam.cooldownUntil = tick+((def.onSpotted == "alarm") and (def.alarmSeconds or 20)*1000 or 5000)
                triggerServerEvent("dyom:cameraSpotted",resourceRoot,id)
            end
        end
    end
end)

-- Editor preview: shows the cone (and its sweep) of every "securityCamera" objective.
addEventHandler("onClientRender",root,function()
    if not (dyomEditorMission and dyomEditorPreviewing) or not dyomEditorPreviewing() then return end
    local M = dyomEditorMission()
    if type(M) ~= "table" then return end
    local interior = getElementInterior(localPlayer)
    local px,py,pz = getElementPosition(localPlayer)
    for _,o in ipairs(M.objectives or {}) do
        if o.type == "securityCamera" and o.x
            and ((o.interior and o.interior >= 0) and o.interior or (M.start and M.start.int) or 0) == interior
            and getDistanceBetweenPoints3D(px,py,pz,o.x,o.y,o.z) < 150 then
            local def = {x=o.x,y=o.y,z=o.z,rot=o.rot or 0,range=o.range or 25,coneAngle=o.coneAngle or 60,
                pitch=o.pitch or 20,sweepAngle=o.sweepAngle or 0,sweepSeconds=o.sweepSeconds or 8}
            dyomCameraDrawCone(def,C.yaw(def,getTickCount()/1000),tocolor(255,200,60,190),2)
        end
    end
end)
