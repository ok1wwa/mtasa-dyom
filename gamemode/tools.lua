-- Session state and world overrides. Only an explicit camera import edits M.
local A,L=DyomEditorApi,DyomLayout
local defaultSpeed=18
local T={state={},speed=defaultSpeed,maxSpeed=100,positions={}}
DyomTools=T
local tr=DyomMenuUI.tr
local editing,test,paused=false,false
local world,hud,flight,camera,cinematicMode
local marksFile
local function request(action,...)
    triggerServerEvent("dyom:tool",resourceRoot,getElementDimension(localPlayer),action,...)
end
T.request=request

function T.available()
    return editing and A.active() and (not A.testing() or test) and DyomHome.loggedIn()
        and not DyomHome.inMenu() and not DyomReplay.playing and not isPedDead(localPlayer)
end
function T.testing() return test end
function T.labels() return T.state.labels~=false end
function T.cleanView() return hud~=nil end
function T.inCamera() return camera end

-- Private, bounded slots, isolated across accounts and servers.
local function openSettings(write)
    if not marksFile then return false end
    local f=fileExists(marksFile) and xmlLoadFile(marksFile)
    if not f and write then f=xmlCreateFile(marksFile,"tools") end
    return f
end
local function marks(write)
    local f=openSettings(write)
    if not f then return false end
    local ok=true
    for _,kind in ipairs({"places","cameras"}) do
        if write then
            ok=xmlNodeSetAttribute(f,kind,toJSON(T[kind],true)) and ok
        else
            local list=fromJSON(xmlNodeGetAttribute(f,kind) or "[]")
            if type(list)=="table" then
                for _,item in ipairs(list) do
                    local valid=type(item)=="table" and type(item.name)=="string" and type(item.interior)=="number" and type(item.values)=="table"
                    for i=1,kind=="places" and 3 or 6 do valid=valid and type(item.values[i])=="number" end
                    if valid and #T[kind]<8 then table.insert(T[kind],item) end
                end
            end
        end
    end
    if write then
        ok=xmlSaveFile(f) and ok
    else
        local speed=tonumber(xmlNodeGetAttribute(f,"flightSpeed"))
        if speed and speed>=1 and speed<=T.maxSpeed and speed%1==0 then T.speed=speed end
        local positions=fromJSON(xmlNodeGetAttribute(f,"positions") or "{}")
        for _,id in ipairs({"panel","hud"}) do
            local pos=type(positions)=="table" and positions[id]
            if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number"
                and pos.x>=0 and pos.x<=1 and pos.y>=0 and pos.y<=1 then T.positions[id]=pos end
        end
    end
    xmlUnloadFile(f)
    return ok
end
function T.savePreferences()
    local f=openSettings(true)
    local ok=f and xmlNodeSetAttribute(f,"positions",toJSON(T.positions,true))
        and xmlNodeSetAttribute(f,"flightSpeed",tostring(T.speed)) and xmlSaveFile(f)
    if f then xmlUnloadFile(f) end
    if not ok then A.say(tr("Could not save tool settings.","Nie udało się zapisać ustawień narzędzi.")) end
end
function T.save(kind,index,name)
    local list=T[kind]
    local old=list[index]
    if name then
        local x,y,z=getElementPosition(localPlayer)
        local frame=kind=="cameras" and T.frame
        if kind=="cameras" and not frame then return false end
        list[index]={name=name,values=frame and {unpack(frame)} or {x,y,z},
            interior=frame and frame.interior or getElementInterior(localPlayer),fov=frame and frame.fov or nil}
    else table.remove(list,index) end
    if marks(true) then return true end
    if name then list[index]=old else table.insert(list,index,old) end
    return false
end

local function releaseWorld()
    if not world then return end
    setTime(world.hour,world.minute)
    setWeather(world.weather)
    setMinuteDuration(world.duration)
    setCloudsEnabled(world.clouds)
    if world.clip then resetFarClipDistance() end
    if world.fog then resetFogDistance() end
    world=nil
end

function T.applyWorld()
    local s=T.state
    s.world=true
    if not world then
        local h,m=getTime()
        world={hour=h,minute=m,weather=getWeather(),duration=getMinuteDuration(),clouds=getCloudsEnabled()}
    end
    if s.hour then setTime(s.hour,s.minute) end
    if s.weather then setWeather(s.weather) end
    if s.freeze~=nil then setMinuteDuration(s.freeze and 1000000 or 1000) end
    if s.clouds~=nil then setCloudsEnabled(s.clouds) end
    if s.clip then setFarClipDistance(s.clip); world.clip=true end
    if s.noFog then
        setFogDistance(math.max(10,getFarClipDistance()-10))
        world.fog=true
    elseif world.fog then resetFogDistance(); world.fog=nil end
end

function T.resetWorld()
    releaseWorld()
    for _,key in ipairs({"world","hour","minute","weather","freeze","clouds","clip","noFog"}) do T.state[key]=nil end
end

function T.traffic(on)
    T.state.traffic=on
    if not test then dyomTrafficPreview(on) end
    request("traffic",on)
end

function T.hideHUD(enabled)
    if enabled and not hud then
        if DyomView and DyomView.beforeHudSnapshot then DyomView.beforeHudSnapshot() end
        hud={chat=isChatVisible(),components={}}
        showChat(false)
        for _,id in ipairs({"ammo","armour","breath","clock","health","money","weapon","wanted",
            "vehicle_name","area_name","radar","radio","crosshair","help_text","vital_stats"}) do
            hud.components[id]=isPlayerHudComponentVisible(id)
            setPlayerHudComponentVisible(id,false)
        end
    elseif not enabled and hud then
        for id,value in pairs(hud.components) do setPlayerHudComponentVisible(id,value) end
        showChat(hud.chat)
        hud=nil
    end
end

-- Work in metres per second. Ease down over the last fraction of a
-- second, keeping enough downward speed for GTA to register foot contact.
local function softDescent(dx,dy,dz,ms)
    if dz>=-2 then return dz end
    local x,y,z=getElementPosition(localPlayer)
    local reach=1-dz*0.2
    local function limitAt(px,py)
        local hit,_,_,floor=processLineOfSight(px,py,z,px,py,z-reach,true,true,false,true,false,false,false,false,localPlayer)
        if hit then
            local clearance=z-floor-1
            dz=math.max(dz,-math.max(2,clearance/0.2))
        end
    end
    limitAt(x,y)
    -- Look ahead as well when crossing a ledge at speed.
    local dt=math.min(ms,100)/1000
    if (dx*dx+dy*dy)*dt*dt>0.04 then limitAt(x+dx*dt,y+dy*dt) end
    return dz
end

-- GTA can report ground contact before it delivers the fall damage event.
local landing
local function updateLanding(ms)
    if not T.available() or isPedInVehicle(localPlayer) or isPedWearingJetpack(localPlayer)
        or isElementInWater(localPlayer) then
        landing=nil
    elseif landing.groundedAt or isPedOnGround(localPlayer) then
        local now=getTickCount()
        landing.groundedAt=landing.groundedAt or now
        if (now-landing.groundedAt)%4294967296>=300 then landing=nil end
    elseif not isElementFrozen(localPlayer) and not dyomCameraBusy() then
        local vx,vy,vz=getElementVelocity(localPlayer)
        local dz=softDescent(vx*50,vy*50,vz*50,ms)
        if dz>vz*50 then setElementVelocity(localPlayer,vx,vy,dz/50) end
    end
end
addEventHandler("onClientPlayerSpawn",localPlayer,function() landing=nil end)

local flightClip="FALL_SkyDive_Accel"
local function flightAnimation(enabled)
    if not flight or flight.animated==enabled then return end
    local block,name=getPedAnimation(localPlayer)
    if enabled then
        if not block then
            flight.animated=setPedAnimation(localPlayer,"PARACHUTE",flightClip,-1,true,false,false,false)
        end
    else
        if block and block:lower()=="parachute" and name:lower()==flightClip:lower() then
            setPedAnimation(localPlayer)
        end
        flight.animated=false
    end
end
local function stopFlight()
    if not flight then return end
    flightAnimation(false)
    setElementCollisionsEnabled(localPlayer,flight.collisions)
    for control,on in pairs(flight.controls) do toggleControl(control,on) end
    setElementVelocity(localPlayer,0,0,0)
    flight=nil
end
function T.fly(mode)
    if mode then landing=nil
    elseif flight then landing={} end
    stopFlight()
    T.state.fly=mode
    if not mode then return end
    if isPedInVehicle(localPlayer) or isPedWearingJetpack(localPlayer) then
        T.state.fly=nil
        return A.say(tr("Exit the vehicle or remove the jetpack first.","Wysiądź lub zdejmij jetpack."))
    end
    flight={collisions=getElementCollisionsEnabled(localPlayer),controls={},animated=false,rightX=1,rightY=0}
    for _,control in ipairs({"forwards","backwards","left","right","jump","sprint","crouch","enter_exit"}) do
        flight.controls[control]=isControlEnabled(control)
        toggleControl(control,false)
    end
    if mode=="noclip" then setElementCollisionsEnabled(localPlayer,false) end
end
-- Steer the model along the short arc and blend the requested direction
-- separately so a reversal brakes through zero instead of looping sideways.
local function steerFlight(dx,dy,dz,ms)
    if dx*dx+dy*dy>1e-8 then
        local _,_,yaw=getElementRotation(localPlayer)
        local target=math.deg(math.atan2(-dx,dy))
        local delta=(target-yaw+180)%360-180
        local limit=900*ms/1000
        setElementRotation(localPlayer,0,0,(yaw+math.max(-limit,math.min(limit,delta)))%360,"default",true)
    end
    if flight.dx then
        local x,y,z=dx-flight.dx,dy-flight.dy,dz-flight.dz
        local distance=math.sqrt(x*x+y*y+z*z)
        local step=ms/80 -- 160 ms for a full reversal, independent of speed
        if distance>step then
            local t=step/distance
            dx,dy,dz=flight.dx+x*t,flight.dy+y*t,flight.dz+z*t
        end
    end
    flight.dx,flight.dy,flight.dz=dx,dy,dz
    return dx,dy,dz
end

local function axis(pos,neg) return (getKeyState(pos) and 1 or 0)-(getKeyState(neg) and 1 or 0) end
addEventHandler("onClientPreRender",root,function(ms)
    if landing then updateLanding(ms) end
    if not flight then return end
    if not T.available() or isPedInVehicle(localPlayer) or isPedWearingJetpack(localPlayer) then return T.fly(nil) end
    if isElementFrozen(localPlayer) then
        flight.dx=nil
        return flightAnimation(false)
    end
    local dx,dy,dz=0,0,0
    local moving=false
    if not isCursorShowing() and not guiGetInputEnabled() and not isMTAWindowActive() and not dyomCameraBusy()
        and not isChatBoxInputActive() and not isPlayerMapVisible() and not A.placing() and not L.blocked() then
        local x,y,z,lx,ly,lz=getCameraMatrix()
        local fx,fy,fz=lx-x,ly-y,lz-z
        local flat=math.sqrt(fx*fx+fy*fy)
        local length=math.sqrt(flat*flat+fz*fz)
        -- Keep strafing level and retain the last heading at vertical pitch.
        if flat>1e-6 then flight.rightX,flight.rightY=fy/flat,-fx/flat end
        local f=length>1e-6 and axis("w","s")/length or 0
        local r=axis("d","a")
        dx,dy=f*fx+r*flight.rightX,f*fy+r*flight.rightY
        dz=f*fz+axis("space","lctrl")
        local speed=math.min(T.maxSpeed,T.speed*(getKeyState("lshift") and 4 or getKeyState("lalt") and 0.25 or 1))
        local magnitude=math.sqrt(dx*dx+dy*dy+dz*dz)
        moving=magnitude>1e-6
        local scale=1/math.max(1,magnitude)
        dx,dy,dz=dx*scale,dy*scale,dz*scale
        if moving and T.state.fly=="fly" then
            dx,dy,dz=steerFlight(dx,dy,dz,math.min(ms,50))
        end
        dx,dy,dz=dx*speed,dy*speed,dz*speed
    end
    if T.state.fly=="noclip" then
        local x,y,z=getElementPosition(localPlayer)
        local dt=math.min(ms,100)/1000
        setElementPosition(localPlayer,x+dx*dt,y+dy*dt,z+dz*dt,false)
        setElementVelocity(localPlayer,0,0,0)
    else
        if not moving then flight.dx=nil end
        dz=softDescent(dx,dy,dz,ms)
        flightAnimation(moving)
        setElementVelocity(localPlayer,dx/50,dy/50,dz/50)
    end
end)
function T.invulnerable()
    return (flight~=nil or T.state.god==true) and T.available()
end
addEventHandler("onClientPlayerDamage",localPlayer,function(_,cause)
    -- Once flight is off, only the landing itself (GTA damage ID 54) is safe.
    if T.invulnerable() or (landing and cause==54 and T.available()) then cancelEvent() end
end)

function T.cameraTeleport(f)
    if not camera then return false end
    if (getTickCount()-T.cameraStart)%4294967296<200 then return true end
    request("teleport",f.x,f.y,f.z,getElementInterior(localPlayer))
    return true
end
addEventHandler("onClientKey",root,function(key,down)
    if not camera or key~="h" or not down or isCursorShowing() or isMTAWindowActive()
        or isChatBoxInputActive() or guiGetInputEnabled() then return end
    cancelEvent()
    cinematicMode=not T.cleanView()
    T.hideHUD(cinematicMode)
end)
function T.freecam(frame,cinematic)
    T.close(false)
    stopFlight()
    if cinematic==nil then cinematic=T.state.hidden end
    cinematicMode=cinematic
    T.cameraStart=getTickCount()
    T.hideHUD(cinematic)
    camera=dyomStartFreeCam("Developer Tools",frame,function(result)
        camera,cinematicMode=nil,nil
        T.hideHUD(T.state.hidden)
        if T.state.fly and T.available() then T.fly(T.state.fly) end
        if result then
            result.interior=getCameraInterior()
            T.frame=result
            A.say(tr("Frame captured. Open Camera tools to save or use it.","Kadr przechwycony. Zapisz lub użyj go w narzędziach kamery."))
        end
    end,frame and frame.fov or A.view.fov())
    if not camera then
        T.hideHUD(T.state.hidden)
        if T.state.fly then T.fly(T.state.fly) end
    end
end
local function stopCamera()
    if camera then dyomFreeCamFinish(false) end
end
function T.beforeTest()
    if test then return end
    T.state.resumeCamera=nil
    if camera then
        local x,y,z,lx,ly,lz,_,fov=getCameraMatrix()
        T.state.resumeCamera={x,y,z,lx,ly,lz,fov=fov,cinematic=cinematicMode}
    end
    stopCamera()
    T.close(false)
end
local function release()
    T.close(false)
    stopCamera()
    T.hideHUD(false)
    stopFlight()
    landing=nil
    releaseWorld()
    if not test and T.state.traffic then dyomTrafficPreview(false) end
    T.state,T.refs,T.objective={},nil,nil
end
function T.reset()
    release()
    editing,test,paused,T.frame=false,false,nil,nil
end
addEventHandler("dyom:screen",resourceRoot,function(page,name,host,port)
    if page=="editor" then editing=true; return end
    T.reset()
    T.places,T.cameras,T.positions,T.speed={},{},{},defaultSpeed
    marksFile=name and "@dyom-tools-"..hash("sha256",host..":"..port..":"..name)..".xml"
    marks(false)
end,true,"high")
addEventHandler("dyom:started",resourceRoot,function()
    if editing and not paused then paused=T.state end
    release()
    test=false
end,true,"high+30")
addEventHandler("dyom:playStarted",resourceRoot,function(host,members,_,draft)
    test=editing and draft==true and host==localPlayer and #members==0
    if test then T.state.traffic=true end
end)
addEventHandler("dyom:banner",resourceRoot,function()
    if test then release(); test=false end
end,true,"high")
addEventHandler("dyom:ended",resourceRoot,function()
    release()
    test=false
end,true,"high")
addEventHandler("dyom:ended",resourceRoot,function()
    if paused and editing and A.active() then
        T.state=paused
        if T.state.fly then T.fly(T.state.fly) end
        if T.state.traffic then T.traffic(true) end
        if T.state.world then T.applyWorld() end
        if T.state.hidden then T.hideHUD(true) end
    end
    paused=nil
end,true,"low-50")
-- F1 may have confirmed a return to the main menu instead of F4.
addEventHandler("dyom:ended",resourceRoot,function()
    local frame=T.state.resumeCamera
    T.state.resumeCamera=nil
    if not frame or not T.available() or dyomCameraBusy() then return end
    L.setVisible(false)
    showCursor(false)
    T.freecam(frame,frame.cinematic)
end,true,"low-150")
-- The mission's own weather and hour replace a time or weather picked in the tools panel.
function T.environment(weather,hour,minute)
    if world then
        local s=T.state
        if weather>=0 then world.weather,s.weather=weather,nil end
        if hour>=0 then world.hour,world.minute,s.hour,s.minute=hour,minute or 0,nil,nil end
        T.applyWorld()
    end
end
addEventHandler("dyom:env",resourceRoot,T.environment,true,"low")
addEventHandler("dyom:objective",resourceRoot,function(_,_,index)
    if not test then return end
    T.objective=index
    if T.state.labels or T.state.zones or T.state.info then request("elements") end
end)
addEventHandler("dyom:cutscene",resourceRoot,function()
    if test then T.close(false); stopCamera(); T.fly(nil) end
end,true,"high")
addEvent("dyom:toolElements",true)
addEventHandler("dyom:toolElements",resourceRoot,function(dim,refs)
    if test and dim==getElementDimension(localPlayer) then T.refs=refs end
end)
addEventHandler("onClientResourceStop",resourceRoot,T.reset,true,"high+50")

-- Debug overlays read the draft; live IDs come from the server's test run.
local gold,cyan=DyomMenuUI.gold,DyomMenuUI.white
local function labels()
    local names={peds=tr("Actor","Aktor"),vehicles=tr("Vehicle","Pojazd"),objects=tr("Object","Obiekt")}
    for group,list in pairs(T.refs or {}) do
        for id,el in pairs(list) do
            if isElement(el) and isElementStreamedIn(el) and getElementInterior(el)==getElementInterior(localPlayer) then
                local x,y,z=getElementPosition(el)
                local sx,sy=getScreenFromWorldPosition(x,y,z+1.4)
                if sx then
                    dxDrawText(names[group].." #"..id,sx-90,sy-12,sx+90,sy+12,gold,1,"default-bold","center","center")
                end
            end
        end
    end
end

local function zones(m,x,y,int)
    for i,o in ipairs(m.objectives) do
        if o.x and o.size and (o.interior or m.start and m.start.int or 0)==int
            and getDistanceBetweenPoints2D(x,y,o.x,o.y)<150 then
            local color=i==T.objective and gold or cyan
            local r,z=o.size,o.z-0.8
            local px,py=o.x+r,o.y
            for n=1,28 do
                local a=n*math.pi/14
                local nx,ny=o.x+math.cos(a)*r,o.y+math.sin(a)*r
                dxDrawLine3D(px,py,z,nx,ny,z,color,2)
                px,py=nx,ny
            end
        end
    end
end

local paths=setmetatable({},{__mode="k"})
local function drawRoute(row,path)
    if not path or path=="" then return end
    local points=paths[row]
    if not points then points=DyomOptions.waypoints(path) or {}; paths[row]=points end
    for i=2,#points do
        local a,b=points[i-1],points[i]
        dxDrawLine3D(a[1],a[2],a[3],b[1],b[2],b[3],cyan,2)
    end
end
local function routes(m,int)
    for _,actor in ipairs(m.peds) do
        if (actor.interior or m.start.int)==int then
            drawRoute(actor,actor.patrolPath)
            for _,step in ipairs(actor.actions or {}) do
                if step.kind=="move" then drawRoute(step,step.path) end
            end
        end
    end
    for _,o in ipairs(m.objectives) do
        if o.type=="actorTask" and (o.interior or m.start.int)==int then drawRoute(o,o.path) end
    end
end
local function status(m,o,x,y,z,int)
    if not o then return tr("Editor preview","Podgląd edytora") end
    local prefix=("#%d/%d   %s"):format(T.objective,#m.objectives,o.type)
    if o.interior and o.interior>=0 and int~=o.interior then return prefix.."   →   Interior "..o.interior end
    if o.inVehicle and not isPedInVehicle(localPlayer) then return prefix..tr("   ·   Vehicle required","   ·   Wymagany pojazd") end
    if o.x and o.y and o.z then
        local distance=getDistanceBetweenPoints3D(x,y,z,o.x,o.y,o.z)
        return prefix..("   ·   %.1f m"):format(distance)..(o.size and ("   /   R %g m"):format(o.size) or "")
    end
    local group=DyomOptions.actorTargets[o.type] and "peds" or DyomOptions.vehicleTargets[o.type] and "vehicles"
    if group and o.target and o.target>0 and T.refs then
        local el=T.refs[group][o.target]
        local row=m[group][o.target]
        prefix=prefix.."   ·   ID "..o.target
        if row and row.spawn and row.spawn>T.objective then return prefix.."   ·   spawn #"..row.spawn end
        if not isElement(el) then return prefix..tr("   ·   Missing","   ·   Brak elementu") end
        return prefix..("   ·   %d HP"):format(getElementHealth(el))
    end
    return prefix
end
addEventHandler("onClientRender",root,function()
    local s=T.state
    if not (s.info or s.zones or test and (s.labels or s.routes)) or hud or not T.available() or dyomCameraBusy() then return end
    local m=A.mission()
    local x,y,z=getElementPosition(localPlayer)
    local int=getElementInterior(localPlayer)
    if s.zones then zones(m,x,y,int) end
    if test and s.labels then labels() end
    if test and s.routes then routes(m,int) end
    if not s.info then return end
    local _,_,rot=getElementRotation(localPlayer)
    local pos=("XYZ   %.2f   %.2f   %.2f    /    %.1f°    /    INT %d"):format(x,y,z,rot,int)
    local box=T.debugBox()
    local l,t=box.x,box.y
    local ui=DyomMenuUI
    if ui.classic() then dxDrawRectangle(l,t,box.w,box.h,ui.classicColors.box)
    else ui.box("window",l/ui.scale,t/ui.scale,box.w/ui.scale,box.h/ui.scale) end
    local left,width=(l+8)/ui.scale,(box.w-16)/ui.scale
    ui.label(pos,left,(t+1)/ui.scale,width,31/ui.scale,cyan,0.98/ui.scale,"center")
    ui.label(status(m,m.objectives[T.objective],x,y,z,int),left,(t+31)/ui.scale,width,33/ui.scale,gold,1/ui.scale,"center")
end)
