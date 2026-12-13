local R = DyomReplay
local function remove(p,id)
    local e = p.elements[id]
    if isElement(e) then destroyElement(e) end
    p.elements[id],p.last[id] = nil,nil
end

local function spawn(kind,f)
    local create = kind=="vehicle" and createVehicle or kind=="object" and createObject or createPed
    local e = create(f.model,f.x,f.y,f.z)
    if not e then return end
    setElementDimension(e,getElementDimension(localPlayer))
    setElementCollisionsEnabled(e,false)
    setElementFrozen(e,true)
    if kind=="vehicle" then setVehicleDamageProof(e,true) end
    return e
end

local moves = {walk="WALK_player",jog="run_player",sprint="sprint_civi",run="run_player"}
local function pose(e,f,old,p)
    local car = p.elements[f.vehicle]
    local current = getPedOccupiedVehicle(e)
    if current and (current ~= car or getPedOccupiedVehicleSeat(e) ~= f.seat) then
        removePedFromVehicle(e)
        old = nil
    end
    if isElement(car) and f.seat then
        if not getPedOccupiedVehicle(e) then warpPedIntoVehicle(e,car,f.seat) end
        if getPedOccupiedVehicle(e) then return true end
    end
    local speed = p.paused and 0 or p.rate
    if not old or old.anim ~= f.anim or old.block ~= f.block or old.move ~= f.move
        or old.dead ~= f.dead or old.vehicle ~= f.vehicle then
        local block,anim = f.block,f.anim
        if f.dead then block,anim = "ped","KO_shot_front"
        elseif not anim then block,anim = "ped",moves[f.move] end
        setPedAnimation(e)
        if anim and setPedAnimation(e,block,anim,-1,not f.dead,false,false,true,0) then
            setPedAnimationSpeed(e,anim,speed)
        end
    elseif speed ~= p.speed then
        local _,anim = getPedAnimation(e)
        if anim then setPedAnimationSpeed(e,anim,speed) end
    end
end

local function update(p,id,track)
    local a,b,k = R.at(track,p.time)
    if not a then return remove(p,id) end
    local e,old = p.elements[id],p.last[id]
    if not isElement(e) or old.model ~= a.model then
        remove(p,id)
        e,old = spawn(track.kind,a),nil
        if not e then return end
        p.elements[id] = e
    end
    if track.kind=="object" and old==a and #track==1 then return end
    if old ~= a then
        setElementInterior(e,a.interior)
        setElementAlpha(e,a.alpha)
        if track.kind=="vehicle" then
            if not old or old.broken ~= a.broken then
                -- Represent a wreck without causing an explosion in the editor.
                for panel=0,6 do setVehiclePanelState(e,panel,a.broken and 2 or 0) end
            end
            setVehicleEngineState(e,a.engine and not a.broken)
            setVehicleOverrideLights(e,a.lights)
            setVehicleColor(e,a.c1,a.c2,a.c3,a.c4)
        end
        p.last[id] = a
    end
    if (track.kind=="ped" or track.kind=="player") and pose(e,a,old,p) then return end
    setElementPosition(e,a.x+(b.x-a.x)*k,a.y+(b.y-a.y)*k,a.z+(b.z-a.z)*k,false)
    setElementRotation(e,R.angle(a.rx,b.rx,k),R.angle(a.ry,b.ry,k),R.angle(a.rz,b.rz,k),"default",true)
end

function R.seek(t)
    local p = R.playing
    p.time = math.min(R.clip.duration,math.max(0,t))
    if p.time == R.clip.duration then p.paused = true end
    -- Rebuild occupancy independently of the order seats were acquired.
    for _,e in pairs(p.elements) do
        if isElement(e) and getElementType(e)=="ped" and getPedOccupiedVehicle(e) then removePedFromVehicle(e) end
    end
end

local function render(ms)
    local p = R.playing
    if not p.paused then
        p.time = math.min(R.clip.duration,p.time+ms*p.rate)
        if p.time == R.clip.duration then p.paused = true end
    end
    for pass=1,2 do
        for id,track in ipairs(R.clip.tracks) do
            if (track.kind=="vehicle") == (pass==1) then update(p,id,track) end
        end
    end
    p.speed = p.paused and 0 or p.rate
    R.camera(p,ms/1000)
end

function R.stop(interrupted)
    local p = R.playing
    if not p then return end
    R.playing = nil
    removeEventHandler("onClientRender",root,R.overlay)
    removeEventHandler("onClientPreRender",root,render)
    removeEventHandler("onClientKey",root,R.key)
    for id in pairs(p.elements) do remove(p,id) end
    setCameraInterior(p.interior)
    if isElement(p.subject) then setCameraTarget(p.subject) else setCameraMatrix(unpack(p.matrix)) end
    setElementAlpha(localPlayer,p.alpha)
    setCursorAlpha(p.cursor)
    if not interrupted then
        DyomLayout.setVisible(true)
        R.restorePreview()
    end
end

function R.play()
    if R.playing or R.inMission or dyomCameraBusy() or not R.clip then return end
    local matrix = {getCameraMatrix()}
    R.playing = {elements={},last={},time=0,rate=1,target=1,alpha=getElementAlpha(localPlayer),
        cursor=getCursorAlpha(),matrix=matrix,subject=getCameraTarget(),interior=getCameraInterior(),
        x=matrix[1],y=matrix[2],z=matrix[3],yaw=0,pitch=0}
    R.clearPreview()
    DyomLayout.setVisible(false)
    setElementAlpha(localPlayer,0)
    -- Keep the editor cursor's control lock while hiding the pointer.
    setCursorAlpha(0)
    addEventHandler("onClientRender",root,R.overlay)
    addEventHandler("onClientPreRender",root,render)
    addEventHandler("onClientKey",root,R.key,true,"high+10")
end
addEventHandler("onClientResourceStop",resourceRoot,function() R.stop(true) end)
