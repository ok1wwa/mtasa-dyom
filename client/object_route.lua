-- Free-camera route editor for moving objects: place points anywhere (also in the air), move and
-- delete points in real time, and watch a translucent ghost of the object travel the route.
DyomObjectRoute = {}
local R = DyomObjectRoute
local O = DyomObjects

local state
local sw = guiGetScreenSize()

local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
local function say(text) outputChatBox("[Object Route] "..text,120,220,255) end
local function distance(a,b) return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2) end

local function aimPoint(f)
    local dir = f.dir
    if state.surface then
        local x2,y2,z2 = f.x+dir[1]*250,f.y+dir[2]*250,f.z+dir[3]*250
        local hit,hx,hy,hz = processLineOfSight(f.x,f.y,f.z,x2,y2,z2,true,not state.vehicle,false,true,false,false,false,false,localPlayer)
        -- a boat's points go on the water's surface when the ray meets water before anything solid
        if state.boat and testLineAgainstWater then
            local wet,wx,wy,wz = testLineAgainstWater(f.x,f.y,f.z,x2,y2,z2)
            if wet and wz and (not hit or (wx-f.x)^2+(wy-f.y)^2+(wz-f.z)^2 < (hx-f.x)^2+(hy-f.y)^2+(hz-f.z)^2) then
                return {wx,wy,wz+state.lift}
            end
        end
        if hit and hz then return {hx,hy,hz+state.lift} end
    end
    return {f.x+dir[1]*state.dist,f.y+dir[2]*state.dist,f.z+dir[3]*state.dist}
end

-- index of the route point nearest to the crosshair (by angle), if reasonably close to it
local function pointNearAim(f)
    local best,bestAngle
    for i,p in ipairs(state.points) do
        local dx,dy,dz = p[1]-f.x,p[2]-f.y,p[3]-f.z
        local length = math.sqrt(dx*dx+dy*dy+dz*dz)
        if length > 0.01 then
            local dot = (dx*f.dir[1]+dy*f.dir[2]+dz*f.dir[3])/length
            if dot > 0.9 then
                local angle = math.acos(clamp(dot,-1,1))
                if not bestAngle or angle < bestAngle then best,bestAngle = i,angle end
            end
        end
    end
    return best
end

-- The line between two points that is under the crosshair: a new point goes there, between the two. Lines are looked at
-- in steps of a few metres; near a point the point itself counts.
local function lineNearAim(f)
    local points = state.points
    local list = {{state.obj.x,state.obj.y,state.obj.z}}
    for _,p in ipairs(points) do list[#list+1] = p end
    if (state.move.mode or "loop") == "loop" and #points > 1 then list[#list+1] = list[1] end
    local best,bestAngle
    for i=2,#list do
        local a,b = list[i-1],list[i]
        local steps = clamp(math.ceil(distance(a,b)/2),8,120)
        for j=1,steps-1 do
            local u = j/steps
            local p = {a[1]+(b[1]-a[1])*u,a[2]+(b[2]-a[2])*u,a[3]+(b[3]-a[3])*u}
            local dx,dy,dz = p[1]-f.x,p[2]-f.y,p[3]-f.z
            local length = math.sqrt(dx*dx+dy*dy+dz*dz)
            if length > 0.5 then
                local angle = math.acos(clamp((dx*f.dir[1]+dy*f.dir[2]+dz*f.dir[3])/length,-1,1))
                if angle < 0.06 and (not bestAngle or angle < bestAngle) then
                    best,bestAngle = {at=i-1,point=p},angle
                end
            end
        end
    end
    if not best then return end
    for _,p in ipairs(points) do
        local dx,dy,dz = p[1]-f.x,p[2]-f.y,p[3]-f.z
        local length = math.sqrt(dx*dx+dy*dy+dz*dz)
        if length > 0.01 and math.acos(clamp((dx*f.dir[1]+dy*f.dir[2]+dz*f.dir[3])/length,-1,1)) < math.min(0.03,bestAngle+0.01) then return end
    end
    return best
end

local function clockText(ms)
    local seconds = math.floor(ms/1000+0.5)
    return ("%d:%02d"):format(math.floor(seconds/60),seconds%60)
end

-- above the ground, or nil where there is none below (or it is not loaded)
local function heightAt(x,y,z)
    local ground = getGroundPosition(x,y,z+0.5)
    if not ground or ground == 0 then return end
    return z-ground
end

-- when each point is reached (ms) and how long the whole route takes
local function travelTimes()
    if state.vehicle then return state.arrivals or {},state.builtDuration end
    local speed = math.max(0.2,tonumber(state.move.speed) or 5)
    local times,total,last = {},0,{state.obj.x,state.obj.y,state.obj.z}
    for i,p in ipairs(state.points) do
        total = total+distance(last,p)/speed*1000
        times[i],last = total,p
    end
    if (state.move.mode or "loop") == "loop" and #state.points > 0 then
        total = total+distance(last,{state.obj.x,state.obj.y,state.obj.z})/speed*1000
    end
    return times,total
end

-- Walls across a vehicle's route. The exact line it will drive is cut into short pieces, and a few of them are tested in
-- each frame: in the middle and at both sides of the body. Only the map near the camera is loaded, so pieces far away
-- wait until the author flies there.
local SCAN = {step=1.5,near=140,perFrame=14}
local function startScan()
    local scan = {pieces={},done=0,at=0,bad={}}
    local frames,arrivals = state.built,state.arrivals or {}
    if not frames then state.scan = nil; return end
    local last,to = frames[1],1
    for i=2,#frames do
        local frame = frames[i]
        if (frame[2]-last[2])^2+(frame[3]-last[3])^2+(frame[4]-last[4])^2 >= SCAN.step^2 or i == #frames then
            while arrivals[to] and last[1] >= arrivals[to] do to = to+1 end
            scan.pieces[#scan.pieces+1] = {a=last,b=frame,to=to}
            last = frame
        end
    end
    state.scan = scan
end

local function blockedPiece(piece)
    local a,b = piece.a,piece.b
    local dx,dy = b[2]-a[2],b[3]-a[3]
    local length = math.sqrt(dx*dx+dy*dy)
    local half = (state.halfWidth or 0.9)*0.8
    local sx,sy = length > 0.01 and -dy/length*half or 0,length > 0.01 and dx/length*half or 0
    for _,side in ipairs({0,1,-1}) do
        local ax,ay,az = a[2]+sx*side,a[3]+sy*side,a[4]+0.2
        local bx,by,bz = b[2]+sx*side,b[3]+sy*side,b[4]+0.2
        local hit,_,_,_,_,_,_,nz = processLineOfSight(ax,ay,az,bx,by,bz,true,false,false,false,false,false,false,false)
        if hit then return math.abs(nz or 0) < 0.6 and "wall" or "ground" end
        -- the mission's own objects; lamp posts and the like give way
        local _,_,_,_,element = processLineOfSight(ax,ay,az,bx,by,bz,false,false,false,true,false,false,false,false)
        if element and isElement(element) and element ~= state.ghost then return "wall" end
    end
end

local function scanWalls(f)
    local scan = state.scan
    if not scan or #scan.pieces == 0 or scan.done == #scan.pieces then return end
    local tested = 0
    for _=1,math.min(#scan.pieces,400) do
        scan.at = scan.at%#scan.pieces+1
        local piece = scan.pieces[scan.at]
        if not piece.checked and (piece.a[2]-f.x)^2+(piece.a[3]-f.y)^2+(piece.a[4]-f.z)^2 < SCAN.near^2 then
            tested = tested+1
            if heightAt(piece.a[2],piece.a[3],piece.a[4]+1.5) then
                piece.checked,scan.done = true,scan.done+1
                piece.bad = blockedPiece(piece)
                if piece.bad and scan.bad[piece.to] ~= "wall" then scan.bad[piece.to] = piece.bad end
            end
            if tested >= SCAN.perFrame then return end
        end
    end
end

-- "a wall between the start and point 1", "the ground between points 3 and 4"
local function scanReport(scan,count)
    local list = {}
    for to,kind in pairs(scan and scan.bad or {}) do list[#list+1] = {to=to,kind=kind} end
    table.sort(list,function(a,b) return a.to < b.to end)
    for i,entry in ipairs(list) do
        local to = entry.to
        list[i] = (entry.kind == "wall" and "a wall " or "the ground ")
            ..(to == 1 and "between the start and point 1" or to > count and ("after point "..(to-1)) or ("between points %d and %d"):format(to-1,to))
    end
    return list
end

local function nodes()
    local list = {{state.obj.x,state.obj.y,state.obj.z}}
    for _,p in ipairs(state.points) do list[#list+1] = p end
    return list
end

local AXES = {"X","Y","Z"}

-- which point the rotation keys act on: the grabbed one, else the one under the crosshair, else the last
local function rotationTarget(f)
    return state.grab or pointNearAim(f) or (#state.points > 0 and #state.points or nil)
end

local function startRotation()
    local obj = state.obj
    return {obj.rx or 0,obj.ry or 0,obj.rz or 0}
end

local function turnPoint(index,delta)
    local p = state.points[index]
    if not p then return end
    if not p[4] then
        local from = (state.points[index-1] and state.points[index-1][4]) and {state.points[index-1][4],state.points[index-1][5],state.points[index-1][6]} or startRotation()
        p[4],p[5],p[6] = from[1],from[2],from[3]
    end
    local axis = 3+state.axis
    p[axis] = (p[axis]+delta)%360
    state.clock = 0
end

local function destroyGhost()
    if state and isElement(state.ghost) then destroyElement(state.ghost) end
    if state then state.ghost = nil end
end

local function ensureGhost()
    if not state.ghostOn then return destroyGhost() end
    if isElement(state.ghost) then return end
    local obj = state.obj
    local el
    if state.vehicle then
        el = createVehicle(obj.model,obj.x,obj.y,obj.z,obj.rx or 0,obj.ry or 0,obj.rz or 0)
        if isElement(el) then
            -- keep the vehicle's body above the surface when points are placed on the ground
            local _,_,minZ = getElementBoundingBox(el)
            local fromBase = getElementDistanceFromCentreOfMassToBaseOfModel(el) or 0
            state.lift = math.max(fromBase,minZ and -minZ or 0,0.45)+0.1
            local minX,_,_,maxX = getElementBoundingBox(el)
            if minX then state.halfWidth = (maxX-minX)/2 end
        end
    else
        el = createObject(obj.model,obj.x,obj.y,obj.z)
        if el then setElementDoubleSided(el,obj.doublesided ~= false) end
    end
    if not isElement(el) then return end
    setElementAlpha(el,130)
    setElementCollisionsEnabled(el,false)
    setElementFrozen(el,true)
    setElementInterior(el,getElementInterior(localPlayer))
    setElementDimension(el,getElementDimension(localPlayer))
    if not state.vehicle and obj.scale and obj.scale ~= 1 then setObjectScale(el,obj.scale) end
    state.ghost = el
    state.clock = 0
end

local function updateGhost(dt)
    ensureGhost()
    local el = state.ghost
    if not isElement(el) then return end
    local list = nodes()
    local obj = state.obj
    if #list < 2 then
        setElementPosition(el,list[1][1],list[1][2],list[1][3])
        state.clock = state.clock+dt
        setElementRotation(el,obj.rx or 0,obj.ry or 0,((obj.rz or 0)+(state.move.spin or 0)*state.clock)%360)
        return
    end
    state.clock = state.clock+dt
    if state.vehicle then
        -- the ghost plays the route exactly as the vehicle will drive it (speed, corners, rotation)
        local signature = {}
        for i,p in ipairs(state.points) do signature[i] = table.concat({p[1],p[2],p[3],p[4] or "-",p[5] or "-",p[6] or "-"},",") end
        signature = table.concat(signature,";").."|"..tostring(state.move.speedKmh).."|"..tostring(state.move.mode)
        if state.signature ~= signature then
            state.signature = signature
            state.clock = 0
            local frames,duration,_,arrivals = state.builder(state.points,state.move)
            state.built,state.builtDuration,state.buildError = frames,frames and duration,(not frames) and duration or nil
            state.arrivals = frames and arrivals
            startScan()
        end
        local frames = state.built
        if not frames then
            setElementPosition(el,obj.x,obj.y,obj.z)
            return
        end
        local length = frames[#frames][1]
        local at = state.clock*1000
        if state.move.mode == "once" then at = math.min(at,length) else at = at%math.max(length,1) end
        local index = 1
        while index < #frames-1 and frames[index+1][1] < at do index = index+1 end
        local a,b = frames[index],frames[index+1]
        local span = b[1]-a[1]
        local u = span > 0 and clamp((at-a[1])/span,0,1) or 0
        setElementPosition(el,a[2]+(b[2]-a[2])*u,a[3]+(b[3]-a[3])*u,a[4]+(b[4]-a[4])*u)
        local function mix(k) return (a[k]+((b[k]-a[k]+180)%360-180)*u)%360 end
        setElementRotation(el,mix(5),mix(6),mix(7))
        return
    end
    local mode = state.move.mode or "loop"
    local sequence = {}
    for i,p in ipairs(list) do sequence[i] = p end
    if mode == "loop" then sequence[#sequence+1] = list[1]
    elseif mode == "pingpong" then for i=#list-1,1,-1 do sequence[#sequence+1] = list[i] end end
    local total = 0
    for i=2,#sequence do total = total+distance(sequence[i-1],sequence[i]) end
    if total < 0.01 then return end
    local speed = math.max(0.2,tonumber(state.move.speed) or 5)
    local travelled = state.clock*speed
    if mode == "once" then travelled = math.min(travelled,total) else travelled = travelled%total end
    for i=2,#sequence do
        local a,b = sequence[i-1],sequence[i]
        local length = distance(a,b)
        if travelled <= length or i == #sequence then
            local t = length > 0.001 and clamp(travelled/length,0,1) or 0
            setElementPosition(el,a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t,a[3]+(b[3]-a[3])*t)
            if b[4] then
                -- point rotation: turn from the previous point's rotation (or the object's own) to this one
                local from = a[4] and a or {0,0,0,obj.rx or 0,obj.ry or 0,obj.rz or 0}
                local function mix(k)
                    return (from[k]+((b[k]-from[k]+180)%360-180)*t)%360
                end
                setElementRotation(el,mix(4),mix(5),mix(6))
            else
                local rz = obj.rz or 0
                if state.move.face and (b[1]-a[1])^2+(b[2]-a[2])^2 > 0.01 then
                    rz = (-math.deg(math.atan2(b[1]-a[1],b[2]-a[2]))+(state.move.yawOffset or 0))%360
                end
                setElementRotation(el,obj.rx or 0,obj.ry or 0,rz)
            end
            return
        end
        travelled = travelled-length
    end
end

local function cross(p,size,color)
    dxDrawLine3D(p[1]-size,p[2],p[3],p[1]+size,p[2],p[3],color,2)
    dxDrawLine3D(p[1],p[2]-size,p[3],p[1],p[2]+size,p[3],color,2)
    dxDrawLine3D(p[1],p[2],p[3]-size,p[1],p[2],p[3]+size,color,2)
end

local function onRender(f)
    local list = nodes()
    local lineColor,loopColor = tocolor(90,220,255,230),tocolor(255,210,90,170)
    for i=2,#list do dxDrawLine3D(list[i-1][1],list[i-1][2],list[i-1][3],list[i][1],list[i][2],list[i][3],lineColor,3) end
    if (state.move.mode or "loop") == "loop" and #list > 1 then
        local last = list[#list]
        dxDrawLine3D(last[1],last[2],last[3],list[1][1],list[1][2],list[1][3],loopColor,2)
    end
    cross(list[1],0.5,tocolor(120,255,140,255))
    for _,piece in ipairs(state.scan and state.scan.pieces or {}) do
        if piece.bad then
            dxDrawLine3D(piece.a[2],piece.a[3],piece.a[4]+0.2,piece.b[2],piece.b[3],piece.b[4]+0.2,tocolor(255,60,60,255),8)
        end
    end
    local near = pointNearAim(f)
    local between = not state.grab and lineNearAim(f)
    if between then
        cross(between.point,0.5,tocolor(120,255,140,255))
        local sx,sy = getScreenFromWorldPosition(between.point[1],between.point[2],between.point[3]+0.6)
        if sx then dxDrawText("T: new point here",sx-90,sy-9,sx+90,sy+9,tocolor(120,255,140,255),1,"default-bold","center","center") end
    end
    local times,total = travelTimes()
    for i,p in ipairs(state.points) do
        local grabbed = state.grab == i
        local color = grabbed and tocolor(255,120,90,255) or (near == i and tocolor(255,230,120,255)) or tocolor(90,220,255,255)
        cross(p,grabbed and 0.7 or 0.4,color)
        local sx,sy = getScreenFromWorldPosition(p[1],p[2],p[3]+0.6)
        local label = tostring(i)
        if p[4] then
            label = ("%d  [%d, %d, %d]"):format(i,math.floor(p[4]+0.5),math.floor(p[5]+0.5),math.floor(p[6]+0.5))
            local rad = math.rad(p[6])
            dxDrawLine3D(p[1],p[2],p[3],p[1]-math.sin(rad)*1.5,p[2]+math.cos(rad)*1.5,p[3],tocolor(255,120,220,255),3)
        end
        if sx then
            local height = heightAt(p[1],p[2],p[3])
            label = label.."\n"..(height and ("%.1f m high"):format(math.max(0,height-(state.vehicle and state.lift or 0))) or ("Z %.1f"):format(p[3]))
                ..(times[i] and "  "..clockText(times[i]) or "")
            dxDrawText(label,sx-110,sy-24,sx+110,sy+9,color,1,"default-bold","center","bottom")
        end
    end
    local aim = aimPoint(f)
    cross(aim,0.6,state.grab and tocolor(255,120,90,255) or tocolor(255,255,255,255))
    local last = state.points[#state.points] or list[1]
    if not state.grab then dxDrawLine3D(last[1],last[2],last[3],aim[1],aim[2],aim[3],tocolor(255,255,255,110),1) end
    local info = ("Points: %d / %d   |   %s   |   Distance: %.0f m   |   Ghost: %s   |   Rotation axis: %s"):format(#state.points,(state and state.maxPoints or O.MAX_ROUTE_POINTS),
        state.surface and "SURFACE" or "AIR",state.dist,state.ghostOn and "on" or "off",AXES[state.axis])
    if state.vehicle then
        info = info..("\nSpeed: %d km/h   |   %s"):format(state.move.speedKmh or 30,(state.move.mode == "once") and "Plays once" or "Loop")
    end
    local lift = state.vehicle and state.lift or 0
    local height = heightAt(aim[1],aim[2],aim[3])
    info = info..(state.vehicle and "   |   " or "\n")..(height and ("Height here: %.1f m"):format(math.max(0,height-lift)) or ("Z here: %.1f"):format(aim[3]))
    if total and #state.points > 0 then info = info.."   |   Travel time: "..clockText(total) end
    if state.vehicle and state.scan and #state.points > 0 then
        local scan = state.scan
        local found = scanReport(scan,#state.points)
        if found[1] then
            dxDrawText("The route goes through "..table.concat(found,", ",1,math.min(3,#found))..(#found > 3 and " and more." or "."),
                0,112,sw,140,tocolor(255,95,85),1.2,"default-bold","center","top")
        elseif scan.done < #scan.pieces then
            info = info..("   |   Checked for walls: %d%% (fly along it)"):format(math.floor(scan.done/#scan.pieces*100))
        else info = info.."   |   No walls in the way" end
    end
    dxDrawText(info,0,64,sw,110,tocolor(170,240,255),1,"default-bold","center","top")
    if state.vehicle and state.buildError and #state.points > 0 then
        dxDrawText(state.buildError,0,112,sw,140,tocolor(255,190,110),1,"default-bold","center","top")
    end
end

local function onKey(key,f)
    local pressed = state
    if key == "mouse_wheel_up" or key == "mouse_wheel_down" then
        local step = getKeyState("lshift") and 5 or 1
        pressed.dist = clamp(pressed.dist+(key == "mouse_wheel_up" and step or -step),1,200)
        return true
    elseif key == "g" then
        pressed.surface = not pressed.surface
        return true
    elseif key == "p" then
        pressed.ghostOn = not pressed.ghostOn
        if not pressed.ghostOn then destroyGhost() else pressed.clock = 0 end
        return true
    elseif key == "backspace" then
        if #pressed.points > 0 then
            if pressed.grab == #pressed.points then pressed.grab = nil end
            table.remove(pressed.points)
        end
        pressed.clock = 0
        return true
    elseif key == "q" then
        local index = pointNearAim(f)
        if index then
            table.remove(pressed.points,index)
            pressed.grab = nil
            pressed.clock = 0
        end
        return true
    elseif key == "e" then
        if pressed.grab then pressed.grab = nil; return true end
        pressed.grab = pointNearAim(f)
        return true
    elseif key == "t" then
        local index,between = pointNearAim(f),not pressed.grab and lineNearAim(f)
        if #pressed.points >= (state and state.maxPoints or O.MAX_ROUTE_POINTS) then say("Route point limit reached."); return true end
        -- on a line: between its two points, in line with them; otherwise after the nearest point
        local at = between and between.at or (index or #pressed.points)+1
        table.insert(pressed.points,at,between and between.point or aimPoint(f))
        if pressed.grab and pressed.grab >= at then pressed.grab=pressed.grab+1 end
        pressed.clock = 0
        return true
    elseif key == "r" then
        pressed.axis = pressed.axis%3+1
        return true
    elseif key == "," or key == "[" or key == "." or key == "]" then
        local index = rotationTarget(f)
        if not index then return true end
        local step = getKeyState("lshift") and 1 or 15
        turnPoint(index,(key == "," or key == "[") and -step or step)
        return true
    elseif key == "k" then
        local index = rotationTarget(f)
        if index and pressed.points[index] then
            pressed.points[index][4],pressed.points[index][5],pressed.points[index][6] = nil,nil,nil
            pressed.clock = 0
        end
        return true
    elseif state.vehicle and (key == "-" or key == "=" or key == "num_sub" or key == "num_add") then
        local step = getKeyState("lshift") and 1 or 5
        local value = (state.move.speedKmh or 30)+((key == "=" or key == "num_add") and step or -step)
        state.move.speedKmh = clamp(value,5,200)
        return true
    elseif state.vehicle and (key == "pgup" or key == "pgdn") then
        -- raise / lower the whole route (for example when it was placed too close to the ground)
        local amount = (key == "pgup" and 1 or -1)*(getKeyState("lshift") and 0.5 or 0.1)
        for _,p in ipairs(state.points) do p[3] = p[3]+amount end
        state.clock = 0
        return true
    elseif state.vehicle and key == "l" then
        state.move.mode = (state.move.mode == "once") and "loop" or "once"
        return true
    elseif key == "delete" then
        dyomFreeCamFinish(false)
        return true
    end
end

-- Moving a waypoint changes only its position. Its explicit rotation must
-- survive both the live drag and the final click.
local function moveGrabbedPoint(f)
    local p,at = state.points[state.grab],aimPoint(f)
    p[1],p[2],p[3] = at[1],at[2],at[3]
end

local function onClick(f)
    if state.grab then
        moveGrabbedPoint(f)
        state.grab = nil
        state.clock = 0
        return
    end
    if #state.points >= (state and state.maxPoints or O.MAX_ROUTE_POINTS) then return say("Route point limit reached.") end
    state.points[#state.points+1] = aimPoint(f)
    state.clock = 0
end

local function onFrame(f,dt)
    if state.grab and state.points[state.grab] then moveGrabbedPoint(f) end
    updateGhost(dt)
    if state.vehicle then scanWalls(f) end
end

-- obj: placed object spec (x,y,z,model,scale,rx,ry,rz); points: absolute positions; move: route settings;
-- onDone(points or nil)
-- options (vehicle routes): {vehicle=true, builder=function(points,move) -> frames,durationMs | nil,reason,
-- title="Vehicle route"}; move = {mode="loop"/"once", speedKmh}; onDone(points, move) receives the settings too
function R.start(obj,points,move,onDone,options)
    if state then return false end
    options = options or {}
    local draft = {}
    for key,value in pairs(move or {}) do draft[key]=value end
    state = {obj=obj,points={},move=draft,dist=12,surface=false,lift=0.3,ghostOn=true,clock=0,axis=3,
        vehicle=options.vehicle,boat=options.boat,builder=options.builder,maxPoints=options.maxPoints}
    for i,p in ipairs(points or {}) do state.points[i] = {p[1],p[2],p[3],p[4],p[5],p[6]} end
    local frame = {obj.x,obj.y-10,obj.z+5,obj.x,obj.y,obj.z}
    local session = {
        hint = "Left click: add / drop point   |   E: grab nearest point   |   Q: delete nearest   |   T: insert between two points   |   Backspace: remove last\n"
            .."Wheel: distance ahead (Shift = x5)   |   G: air / surface   |   P: ghost on / off   |   Right click: save route   |   Delete: discard\n"
            .."R: rotation axis X / Y / Z   |   , and . : turn the point (Shift = 1 deg, else 15)   |   K: clear the point's rotation (automatic facing)"
            ..(options.vehicle and "\n- and = : speed (Shift = 1 km/h)   |   L: loop / play once   |   Page Up / Page Down: raise / lower the whole route (Shift = 0.5 m)" or ""),
        onRender = onRender,onKey = onKey,onClick = onClick,onFrame = onFrame,
        onRightClick = function() dyomFreeCamFinish(true) end,
    }
    local started = dyomStartFreeCam(options.title or "Object route",frame,function(result)
        local finished = state
        state = nil
        if finished and isElement(finished.ghost) then destroyElement(finished.ghost) end
        if not onDone then return end
        if not result or not finished then return onDone(nil) end
        local out = {}
        for i,p in ipairs(finished.points) do out[i] = {p[1],p[2],p[3],p[4],p[5],p[6]} end
        local found = finished.vehicle and scanReport(finished.scan,#out) or {}
        if found[1] then say("Warning: the route goes through "..table.concat(found,", ",1,math.min(3,#found))..(#found > 3 and " and more." or ".")) end
        onDone(out,finished.move)
    end,70,session)
    if not started then state = nil; return false end
    return true
end

function R.active() return state ~= nil end
