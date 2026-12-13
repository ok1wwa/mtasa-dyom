local R = DyomReplay

function R.nextTarget(p)
    for offset=1,#R.clip.tracks do
        local id = (p.target+offset-1)%#R.clip.tracks+1
        if isElement(p.elements[id]) then
            p.target,p.free = id,false
            return
        end
    end
end

local function axis(positive,negative)
    return (getKeyState(positive) and 1 or 0)-(getKeyState(negative) and 1 or 0)
end

-- Integrate a first-order velocity filter so easing is independent of frame rate.
local function motion(p,key,delta,dt)
    if not p.smooth or dt<=0 then return delta end
    local old=p.velocity[key] or 0
    local target=delta/dt
    local change=(target-old)*(1-math.exp(-9*dt))
    p.velocity[key]=old+change
    return delta-change/9
end

function R.camera(p,dt)
    local target = p.elements[p.target]
    if not p.free then
        if not isElement(target) then target = p.elements[1] end
        if not isElement(target) then return end
        local x,y,z = getElementPosition(target)
        local _,_,rz = getElementRotation(target)
        if p.follow==target and not p.snap then
            rz = R.angle(math.deg(p.yaw),rz,1-math.exp(-12*dt))
        end
        p.follow,p.snap = target,false
        p.yaw,p.pitch = math.rad(rz),-0.25
        p.x,p.y,p.z = x+7*math.sin(p.yaw),y-7*math.cos(p.yaw),z+2.5
        setCameraInterior(getElementInterior(target))
    elseif not isChatBoxInputActive() and not isMTAWindowActive() then
        p.follow = nil
        local factor=p.slow and 0.2 or 1
        local yaw=axis("arrow_l","arrow_r")*dt*2
        local pitch=axis("arrow_u","arrow_d")*dt*2
        local sw,sh = guiGetScreenSize()
        local x,y = getCursorPosition()
        local cx,cy = math.floor(sw/2),math.floor(sh/2)
        if x and not p.centerMouse then
            local sensitivity = 0.003*p.fov/70
            yaw = yaw-(x*sw-cx)*sensitivity
            pitch = pitch-(y*sh-cy)*sensitivity
        end
        p.centerMouse = not x
        if x then setCursorPosition(cx,cy) end
        p.yaw=p.yaw+motion(p,"yaw",yaw*factor,dt)
        p.pitch=math.max(-1.5,math.min(1.5,p.pitch+motion(p,"pitch",pitch*factor,dt)))
        local speed=dt*factor*(getKeyState("lshift") and 40 or getKeyState("lalt") and 2 or 10)
        local forward,right=axis("w","s")*speed,axis("d","a")*speed
        local up=forward*math.sin(p.pitch)+axis("e","q")*speed
        forward=forward*math.cos(p.pitch)
        p.x=p.x+motion(p,"x",-forward*math.sin(p.yaw)+right*math.cos(p.yaw),dt)
        p.y=p.y+motion(p,"y",forward*math.cos(p.yaw)+right*math.sin(p.yaw),dt)
        p.z=p.z+motion(p,"z",up,dt)
    else
        p.velocity={}
        p.centerMouse=true
    end
    setCameraMatrix(p.x,p.y,p.z,p.x-math.sin(p.yaw),p.y+math.cos(p.yaw),p.z+math.tan(p.pitch),0,p.fov)
end
