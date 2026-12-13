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
        local sw,sh = guiGetScreenSize()
        local x,y = getCursorPosition()
        local cx,cy = math.floor(sw/2),math.floor(sh/2)
        if x and not p.centerMouse then
            local sensitivity = 0.003*p.fov/70
            p.yaw = p.yaw-(x*sw-cx)*sensitivity
            p.pitch = p.pitch-(y*sh-cy)*sensitivity
        end
        p.centerMouse = not x
        if x then setCursorPosition(cx,cy) end
        p.yaw = p.yaw+axis("arrow_l","arrow_r")*dt*2
        p.pitch = math.max(-1.5,math.min(1.5,p.pitch+axis("arrow_u","arrow_d")*dt*2))
        local speed = dt*(getKeyState("lshift") and 40 or getKeyState("lalt") and 2 or 10)
        local forward,right = axis("w","s")*speed,axis("d","a")*speed
        p.z = p.z+forward*math.sin(p.pitch)
        forward = forward*math.cos(p.pitch)
        p.x = p.x-forward*math.sin(p.yaw)+right*math.cos(p.yaw)
        p.y = p.y+forward*math.cos(p.yaw)+right*math.sin(p.yaw)
        p.z = p.z+axis("e","q")*speed
    end
    setCameraMatrix(p.x,p.y,p.z,p.x-math.sin(p.yaw),p.y+math.cos(p.yaw),p.z+math.tan(p.pitch),0,p.fov)
end
