-- Free-camera editor for the position of a character glued to a vehicle (glued actors, the glue objective and the
-- mounted gunner). The vehicle and a character are shown as local previews; aim at the vehicle and click (or hold the
-- button and drag) to place the character there, then fine-tune height, position and rotation with the keys. The
-- character moves with the gizmo and is gone when the tool closes.
DyomGlueEditor = {}
local G = DyomGlueEditor

local state
local sw = guiGetScreenSize()


local function vehicleLocal(vehicle,x,y,z)
    local m = getElementMatrix(vehicle)
    if not m then return end
    local dx,dy,dz = x-m[4][1],y-m[4][2],z-m[4][3]
    return dx*m[1][1]+dy*m[1][2]+dz*m[1][3],dx*m[2][1]+dy*m[2][2]+dz*m[2][3],dx*m[3][1]+dy*m[3][2]+dz*m[3][3]
end

local function vehicleWorld(vehicle,x,y,z)
    local m = getElementMatrix(vehicle)
    if not m then return x,y,z end
    return x*m[1][1]+y*m[2][1]+z*m[3][1]+m[4][1],x*m[1][2]+y*m[2][2]+z*m[3][2]+m[4][2],x*m[1][3]+y*m[2][3]+z*m[3][3]+m[4][3]
end

-- A frozen character does not follow what it is attached to, so it is put in its place directly, like the ghost of
-- the placement tool. Only an attached one can be tilted: then it is attached, and not frozen.
local function apply()
    local v,ped,vehicle = state.values,state.ped,state.vehicle
    if not isElement(ped) or not isElement(vehicle) then return end
    if state.objectMode then return setElementAttachedOffsets(ped,v.x,v.y,v.z,v.rx,v.ry,v.rz) end
    if v.rx%360 > 0.01 or v.ry%360 > 0.01 then
        if isElementAttached(ped) then return setElementAttachedOffsets(ped,v.x,v.y,v.z,v.rx,v.ry,v.rz) end
        setElementFrozen(ped,false)
        return attachElements(ped,vehicle,v.x,v.y,v.z,v.rx,v.ry,v.rz)
    end
    if isElementAttached(ped) then detachElements(ped) end
    setElementFrozen(ped,true)
    local x,y,z = vehicleWorld(vehicle,v.x,v.y,v.z)
    local px,py,pz = getElementPosition(ped)
    -- (no warp: that would restart the animation)
    if math.abs(px-x)+math.abs(py-y)+math.abs(pz-z) > 0.001 then setElementPosition(ped,x,y,z,false) end
    local _,_,heading = getElementRotation(vehicle)
    setElementRotation(ped,0,0,(heading+v.rz)%360,"default",true)
end

local function destroyPreviews()
    if not state then return end
    if isElement(state.ped) then destroyElement(state.ped) end
    if isElement(state.vehicle) then destroyElement(state.vehicle) end
end

local function aimOnVehicle(f)
    local dir = f.dir
    local hit,hx,hy,hz,element = processLineOfSight(f.x,f.y,f.z,f.x+dir[1]*80,f.y+dir[2]*80,f.z+dir[3]*80,false,true,false,true,false,false,false,false,state.ped)
    if hit and element == state.vehicle and hx then return hx,hy,hz end
end

local function onClick(f)
    local hx,hy,hz = aimOnVehicle(f)
    if not hx then return end
    local x,y,z = vehicleLocal(state.vehicle,hx,hy,hz)
    if not x then return end
    state.dragging = true
    local v = state.values
    v.x,v.y,v.z = x,y,z+state.standHeight
    apply()
end

local function onKey(key)
    local v = state.values
    local step = getKeyState("lalt") and 0.01 or 0.05
    if key == "mouse_wheel_up" then v.z = v.z+step; apply(); return true
    elseif key == "mouse_wheel_down" then v.z = v.z-step; apply(); return true
    elseif key == "backspace" then
        for k,value in pairs(state.original) do v[k] = value end
        apply()
        return true
    elseif key == "enter" or key == "num_enter" then
        dyomFreeCamFinish(true)
        return true
    elseif key == "space" and state.classic then
        if state.ready then dyomFreeCamFinish(true) end
        return true
    elseif key == "delete" then
        dyomFreeCamFinish(false)
        return true
    end
end

local function onFrame(f,dt)
    local v = state.values
    if not getKeyState("space") then state.ready = true end     -- the press that chose the menu item is over
    if state.dragging then
        if getKeyState("mouse1") then onClick(f) else state.dragging = nil end
    end
    local fine = getKeyState("lalt")
    local move = (fine and 0.15 or 1.2)*dt
    local turn = (fine and 8 or 70)*dt
    local changed
    local function bump(field,amount,wrap)
        v[field] = wrap and (v[field]+amount)%360 or v[field]+amount
        changed = true
    end
    if getKeyState("r") then bump("z",move) end
    if getKeyState("f") then bump("z",-move) end
    if getKeyState("arrow_u") then bump("y",move) end
    if getKeyState("arrow_d") then bump("y",-move) end
    if getKeyState("arrow_r") then bump("x",move) end
    if getKeyState("arrow_l") then bump("x",-move) end
    if getKeyState("e") then bump("rz",turn,true) end
    if getKeyState("q") then bump("rz",-turn,true) end
    if getKeyState("x") then bump("rx",turn,true) end
    if getKeyState("z") then bump("rx",-turn,true) end
    if getKeyState("v") then bump("ry",turn,true) end
    if getKeyState("c") then bump("ry",-turn,true) end
    if changed or not state.objectMode then apply() end
end

-- red: left / right, green: back / front, blue: height (the vehicle's own directions); thicker while it moves
local axes = {{"X",1,0,0,{255,65,65},"arrow_l","arrow_r"},{"Y",0,1,0,{75,245,95},"arrow_u","arrow_d"},
    {"Z",0,0,1,{75,165,255},"r","f"}}
local function drawGizmo(vehicle,v,px,py,pz)
    for _,axis in ipairs(axes) do
        local c = axis[5]
        local color = tocolor(c[1],c[2],c[3],240)
        local x,y,z = vehicleWorld(vehicle,v.x+axis[2]*1.4,v.y+axis[3]*1.4,v.z+axis[4]*1.4)
        dxDrawLine3D(px,py,pz,x,y,z,color,(getKeyState(axis[6]) or getKeyState(axis[7])) and 7 or 4)
        local sx,sy = getScreenFromWorldPosition(x,y,z)
        if sx then dxDrawText(axis[1],sx-12,sy-12,sx+12,sy+12,color,1.2,"default-bold","center","center") end
    end
end

local function onRender(f)
    local v = state.values
    local vehicle = state.vehicle
    if not isElement(vehicle) then return end
    local px,py,pz = vehicleWorld(vehicle,v.x,v.y,v.z)
    -- facing arrow (and the camera arc of a mounted gunner)
    local function ray(angle,length,color,width)
        local a = math.rad(angle)
        local x2,y2,z2 = vehicleWorld(vehicle,v.x-math.sin(a)*length,v.y+math.cos(a)*length,v.z)
        dxDrawLine3D(px,py,pz,x2,y2,z2,color,width)
    end
    ray(v.rz,2.5,tocolor(255,120,220,255),3)
    if state.arc then
        local half = state.arc/2
        ray(v.rz-half,5,tocolor(255,210,90,220),2)
        ray(v.rz+half,5,tocolor(255,210,90,220),2)
    end
    drawGizmo(vehicle,v,px,py,pz)
    local hx,hy,hz = aimOnVehicle(f)
    if hx then
        dxDrawLine3D(hx-0.3,hy,hz,hx+0.3,hy,hz,tocolor(120,255,140,255),2)
        dxDrawLine3D(hx,hy-0.3,hz,hx,hy+0.3,hz,tocolor(120,255,140,255),2)
        dxDrawLine3D(hx,hy,hz-0.3,hx,hy,hz+0.3,tocolor(120,255,140,255),2)
    end
    dxDrawText(("Offset  X %.2f   Y %.2f   Z %.2f      Rotation  X %d   Y %d   Z %d"):format(v.x,v.y,v.z,
        math.floor(v.rx+0.5),math.floor(v.ry+0.5),math.floor(v.rz+0.5)),0,64,sw,90,tocolor(170,240,255),1,"default-bold","center","top")
end

-- title: window title; vehicleSpec: {model,x,y,z,rot}; skin: character model; values: {x,y,z,rx,ry,rz};
-- options: {arc=degrees (draws the camera arc of the mounted gunner), onlyYaw=true (hides tilt keys),
-- dress=function(ped) (clothes and animation), vehicle=function() (a vehicle with the right paint and parts)};
-- onDone(values or nil)
function G.start(title,vehicleSpec,skin,values,options,onDone)
    if state or dyomCameraBusy() then return false end
    options = options or {}
    local interior = vehicleSpec.interior or getElementInterior(localPlayer)
    local vehicle
    if options.vehicle then
        vehicle = options.vehicle()
        if isElement(vehicle) then
            setElementPosition(vehicle,vehicleSpec.x,vehicleSpec.y,vehicleSpec.z)
            setElementRotation(vehicle,0,0,vehicleSpec.rot or 0)
        end
    else
        vehicle = createVehicle(DyomMissionModels.id("vehicles",vehicleSpec.model,vehicleSpec.customModel),vehicleSpec.x,vehicleSpec.y,vehicleSpec.z,0,0,vehicleSpec.rot or 0)
    end
    if not isElement(vehicle) then return false end
    setElementFrozen(vehicle,true)
    setElementInterior(vehicle,interior)
    setElementDimension(vehicle,getElementDimension(localPlayer))
    -- options.model: preview a map object instead of a character (object attachment)
    local ped
    if options.model then
        ped = createObject(options.model,vehicleSpec.x,vehicleSpec.y,vehicleSpec.z)
        if isElement(ped) then
            setObjectScale(ped,options.scale or 1)
            setElementCollisionsEnabled(ped,false)
        end
    else
        ped = createPed(skin or 0,vehicleSpec.x,vehicleSpec.y,vehicleSpec.z)
    end
    if not isElement(ped) then destroyElement(vehicle); return false end
    setElementInterior(ped,interior)
    setElementDimension(ped,getElementDimension(localPlayer))
    setElementFrozen(ped,true)
    local v = {x=values.x or 0,y=values.y or 0,z=values.z or 0,rx=values.rx or 0,ry=values.ry or 0,rz=values.rz or 0}
    local original = {}
    for k,value in pairs(v) do original[k] = value end
    local classic = DyomLayout and DyomLayout.classic
    state = {vehicle=vehicle,ped=ped,values=v,original=original,standHeight=options.model and 0 or 1,arc=options.arc,
        objectMode=options.model ~= nil,classic=classic}
    if state.objectMode then attachElements(ped,vehicle,v.x,v.y,v.z,v.rx,v.ry,v.rz)
    else
        setElementCollisionsEnabled(ped,false)
        apply()
        if options.dress then options.dress(ped) end
    end
    local rad = math.rad(vehicleSpec.rot or 0)
    local frame = {vehicleSpec.x+5*math.cos(rad),vehicleSpec.y+5*math.sin(rad),vehicleSpec.z+3,vehicleSpec.x,vehicleSpec.y,vehicleSpec.z+0.5}
    local session = {
        hint = "Click on the vehicle: place the "..(options.model and "object" or "character").." there (hold to drag)   |   R / F or mouse wheel: higher / lower   |   Arrow keys: move on the vehicle\n"
            .."Q / E: turn   |   Z / X and C / V: tilt (lie down)   |   Hold Alt: fine adjustment   |   Backspace: reset   |   "
            ..(classic and "Space, Enter" or "Enter").." or right click: save   |   Delete: cancel",
        onClick = onClick,onKey = onKey,onFrame = onFrame,onRender = onRender,
        onRightClick = function() dyomFreeCamFinish(true) end,
    }
    local started = dyomStartFreeCam(title or "Glue position",frame,function(result)
        local finished = state
        state = nil
        if finished then
            if isElement(finished.ped) then
                finished.wx,finished.wy,finished.wz = getElementPosition(finished.ped)
                finished.wrx,finished.wry,finished.wrz = getElementRotation(finished.ped)
            end
            if isElement(finished.ped) then destroyElement(finished.ped) end
            if isElement(finished.vehicle) then destroyElement(finished.vehicle) end
        end
        if not onDone then return end
        if not result or not finished then return onDone(nil) end
        local out = {}
        for k,value in pairs(finished.values) do out[k] = math.floor(value*100+0.5)/100 end
        out.wx,out.wy,out.wz = finished.wx,finished.wy,finished.wz
        out.wrx,out.wry,out.wrz = finished.wrx,finished.wry,finished.wrz
        onDone(out)
    end,70,session)
    if not started then destroyPreviews(); state = nil; return false end
    return true
end

-- Ground mode (mounted gunner on the ground): aim at the ground and click to choose the spot.
local ground

local function destroyGround()
    if ground and isElement(ground.ped) then destroyElement(ground.ped) end
end

-- options (lowrider challenge): vehicle = a function that makes the vehicle to place instead of a person,
-- what = the name of what is placed, height = its centre above the ground, look = a point to start the camera at, hint = the first line on the screen
function G.startGround(title,skin,values,onDone,options)
    options = options or {}
    local lift = options.height or 1
    if state or ground or dyomCameraBusy() then return false end
    local v = {x=values.x or 0,y=values.y or 0,z=values.z or 0,rz=values.rz or 0}
    local placed = not (v.x == 0 and v.y == 0 and v.z == 0)
    -- classic style works from the keyboard: it stands beside the starting point at once, for the arrow keys to move
    local classic = DyomLayout and DyomLayout.classic
    if classic and not placed and options.look then
        v.x,v.y,v.z = options.look[1]+2,options.look[2],options.look[3]-1
        placed = true
    end
    local ready = false         -- the Space that chose the menu item has been let go
    local ped
    if options.vehicle then ped = options.vehicle() else ped = createPed(skin or 0,v.x,v.y,v.z+1) end
    if not isElement(ped) then return false end
    if options.dress then options.dress(ped) end
    setElementFrozen(ped,true)
    setElementInterior(ped,getElementInterior(localPlayer))
    setElementDimension(ped,getElementDimension(localPlayer))
    setElementAlpha(ped,placed and 255 or 0)
    if options.vehicle then
        setElementCollisionsEnabled(ped,false)
        setElementPosition(ped,v.x,v.y,v.z+lift)
        setElementRotation(ped,0,0,v.rz)
    end
    ground = {values=v,ped=ped,placed=placed}

    local function refresh()
        local g = ground
        setElementPosition(g.ped,g.values.x,g.values.y,g.values.z+lift)
        if options.vehicle then setElementRotation(g.ped,0,0,g.values.rz) else setPedRotation(g.ped,g.values.rz) end
        setElementAlpha(g.ped,255)
    end
    local function onClick(f)
        local dir = f.dir
        local hit,hx,hy,hz = processLineOfSight(f.x,f.y,f.z,f.x+dir[1]*200,f.y+dir[2]*200,f.z+dir[3]*200,true,true,true,true,false,false,false,false,ground.ped)
        if not hit or not hx then return end
        ground.values.x,ground.values.y,ground.values.z = hx,hy,hz
        ground.placed = true
        refresh()
    end
    local function onKey(key)
        if not ground.placed then
            if key == "delete" then dyomFreeCamFinish(false); return true end
            return
        end
        local step = getKeyState("lalt") and 0.01 or 0.05
        if key == "mouse_wheel_up" then ground.values.z = ground.values.z+step; refresh(); return true
        elseif key == "mouse_wheel_down" then ground.values.z = ground.values.z-step; refresh(); return true
        elseif key == "enter" or key == "num_enter" then dyomFreeCamFinish(true); return true
        elseif key == "space" and classic then
            if ready then dyomFreeCamFinish(true) end
            return true
        elseif key:find("^arrow_") then return true
        elseif key == "delete" then dyomFreeCamFinish(false); return true end
    end
    local function onFrame(f,dt)
        if not getKeyState("space") then ready = true end
        if not ground.placed then return end
        local fine = getKeyState("lalt")
        local move,turn = (fine and 0.15 or 1.2)*dt,(fine and 8 or 70)*dt
        local changed
        -- the arrow keys push it along the ground, as seen from the camera
        local ahead = (getKeyState("arrow_u") and 1 or 0)-(getKeyState("arrow_d") and 1 or 0)
        local side = (getKeyState("arrow_r") and 1 or 0)-(getKeyState("arrow_l") and 1 or 0)
        local flat = f and f.dir and math.sqrt(f.dir[1]^2+f.dir[2]^2) or 0
        if (ahead ~= 0 or side ~= 0) and flat > 0.001 then
            local g,fx,fy = ground.values,f.dir[1]/flat,f.dir[2]/flat
            local step = (fine and 0.5 or 4)*dt
            g.x,g.y = g.x+(fx*ahead+fy*side)*step,g.y+(fy*ahead-fx*side)*step
            local hit,_,_,hz = processLineOfSight(g.x,g.y,g.z+1.6,g.x,g.y,g.z-60,true,true,false,true,false,false,false,false,ground.ped)
            if hit then g.z = hz end
            changed = true
        end
        if getKeyState("r") then ground.values.z = ground.values.z+move; changed = true end
        if getKeyState("f") then ground.values.z = ground.values.z-move; changed = true end
        if getKeyState("e") then ground.values.rz = (ground.values.rz+turn)%360; changed = true end
        if getKeyState("q") then ground.values.rz = (ground.values.rz-turn)%360; changed = true end
        if changed then refresh() end
    end
    local function onRender(f)
        local g = ground.values
        if ground.placed then
            local a = math.rad(g.rz)
            dxDrawLine3D(g.x,g.y,g.z+1,g.x-math.sin(a)*2.5,g.y+math.cos(a)*2.5,g.z+1,tocolor(255,120,220,255),3)
            dxDrawLine3D(g.x-0.5,g.y,g.z,g.x+0.5,g.y,g.z,tocolor(255,255,255,230),2)
            dxDrawLine3D(g.x,g.y-0.5,g.z,g.x,g.y+0.5,g.z,tocolor(255,255,255,230),2)
        end
        local dir = f.dir
        local hit,hx,hy,hz = processLineOfSight(f.x,f.y,f.z,f.x+dir[1]*200,f.y+dir[2]*200,f.z+dir[3]*200,true,true,true,true,false,false,false,false,ground.ped)
        if hit and hx then
            dxDrawLine3D(hx-0.3,hy,hz,hx+0.3,hy,hz,tocolor(120,255,140,255),2)
            dxDrawLine3D(hx,hy-0.3,hz,hx,hy+0.3,hz,tocolor(120,255,140,255),2)
            dxDrawLine3D(hx,hy,hz-0.3,hx,hy,hz+0.3,tocolor(120,255,140,255),2)
        end
        dxDrawText(ground.placed and ("Position  X %.2f   Y %.2f   Z %.2f      Facing %d"):format(g.x,g.y,g.z,math.floor(g.rz+0.5))
            or options.hint or "Click on the ground to choose the gunner's position",0,64,sw,90,tocolor(170,240,255),1,"default-bold","center","top")
    end
    local session = {
        hint = "Click on the ground: place the "..(options.what or options.vehicle and "car" or "gunner").." there   |   Arrows: move   |   R / F or mouse wheel: higher / lower   |   Q / E: facing   |   Hold Alt: fine\n"
            ..(classic and "Space, Enter" or "Enter").." or right click: save   |   Delete: cancel",
        onClick = onClick,onKey = onKey,onFrame = onFrame,onRender = onRender,
        onRightClick = function() if ground and ground.placed then dyomFreeCamFinish(true) end end,
    }
    local frame
    if placed then
        local away = options.vehicle and 8 or 4
        frame = {v.x+away,v.y-away,v.z+away*0.75,v.x,v.y,v.z+1}
    elseif options.look then
        local p = options.look
        frame = {p[1]+10,p[2]-10,p[3]+9,p[1],p[2],p[3]}
    end
    local started = dyomStartFreeCam(title or "Gunner position",frame,function(result)
        local finished = ground
        destroyGround()
        ground = nil
        if not onDone then return end
        if not result or not finished or not finished.placed then return onDone(nil) end
        local out = {}
        for k,value in pairs(finished.values) do out[k] = math.floor(value*100+0.5)/100 end
        onDone(out)
    end,70,session)
    if not started then destroyGround(); ground = nil; return false end
    return true
end

function G.active() return state ~= nil or ground ~= nil end
