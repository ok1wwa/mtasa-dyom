-- Local gameplay camera. Scripted camera matrices keep their own lens.
DyomView = {min=70,max=120}
local V = DyomView
local original, current, saved, save, warn
local firstFov, savedFirstFov

-- Labels drawn after the world pass must follow the same viewport as the
-- player sees. Other cameras and the normal HUD use unmodified coordinates.
function V.project(x,y,z)
    local sx,sy,depth = getScreenFromWorldPosition(x,y,z)
    local crop = V.aimCrop
    if sx and crop then
        sx,sy = sx-crop.left,sy-crop.top
        if sx<0 or sy<0 or sx>crop.width or sy>crop.height then return false end
        sx,sy = sx/crop.scale,sy/crop.scale
    end
    return sx,sy,depth
end

-- Read the live skeleton, including custom DFFs, instead of assuming a skin
-- height or keeping a calibration by model ID (mission IDs can be reused).
function V.head(subject)
    local x,y,z = getElementPosition(subject)
    local hx,hy,hz = getPedBonePosition(subject,8)
    if not hx or (hx==0 and hy==0 and hz==0) then return end
    -- MTA can substitute the element origin for a corrupt bone transform.
    local d2 = (hx-x)^2+(hy-y)^2+(hz-z)^2
    if not (d2>0.0001 and d2<4) then return end
    local nx,ny,nz = getPedBonePosition(subject,5)
    local size = 0.18
    if nx then
        local length = math.sqrt((hx-nx)^2+(hy-ny)^2+(hz-nz)^2)
        if length>0.05 and length<0.5 then size = math.max(0.12,math.min(0.26,length)) end
    end
    return hx,hy,hz,size
end

local function apply(value)
    setCameraFieldOfView("player",value)
    setCameraFieldOfView("vehicle",value)
    -- Preserve the extra field of view at speed even above GTA's usual cap.
    local extra = math.max(0,original.vehicle_max-original.vehicle)
    setCameraFieldOfView("vehicle_max",math.min(179,value+extra))
    current = value
end

local function readFov(read,key)
    local value = tonumber(read(key) or "")
    if value and value>=V.min and value<=V.max then return math.floor(value+0.5) end
end

function V.start(read,write,message)
    save,warn = write,message
    original = {}
    for _,mode in ipairs({"player","vehicle","vehicle_max"}) do
        original[mode] = getCameraFieldOfView(mode)
    end
    saved = readFov(read,"fov")
    if saved then apply(saved) end
    savedFirstFov = readFov(read,"firstPersonFov") or V.max
    firstFov = savedFirstFov
    V.first = read("firstPerson")=="true"
    V.compact = read("compactHud")=="true"
    if V.compact then V.compact = V.enableHud(true) end
end

-- A mission may require FPP even if the personal toggle is off.
function V.firstPersonFov()
    return firstFov
end

function V.usesFirstFov()
    return V.forced or V.firstPerson()
end

function V.fov(value,preview)
    if value then
        value = math.max(V.min,math.min(V.max,math.floor(value+0.5)))
        -- FPP sets its own lens in setCameraMatrix. Leave GTA's player and
        -- vehicle lenses alone when adjusting the first-person slider.
        if V.usesFirstFov() then firstFov=value
        elseif current~=value then apply(value) end
        if not preview then V.commit() end
    end
    if V.usesFirstFov() then return firstFov end
    return current or math.floor(original.player+0.5)
end

function V.commit()
    if firstFov~=savedFirstFov then
        if save("firstPersonFov",tostring(firstFov)) then savedFirstFov=firstFov
        else warn("Could not save first-person field of view.") end
    end
    if not current or current==saved then return end
    if save("fov",tostring(current)) then saved=current
    else warn("Could not save field of view.") end
end

function V.firstPerson(enabled)
    if enabled~=nil and enabled~=V.first then
        V.first = enabled
        if not save("firstPerson",tostring(enabled)) then warn("Could not save first-person view.") end
    end
    return V.first
end

function V.compactHud(enabled)
    if enabled~=nil and enabled~=V.compact then
        V.compact = V.enableHud(enabled)
        if V.compact==enabled and not save("compactHud",tostring(enabled)) then
            warn("Could not save HUD size.")
        end
    end
    return V.compact
end

function V.stop()
    V.commit()
    if current then
        for mode,value in pairs(original) do setCameraFieldOfView(mode,value) end
    end
    if V.compact then V.enableHud(false) end
end

function V.fraction()
    return math.max(0,math.min(1,(V.fov()-V.min)/(V.max-V.min)))
end

function V.slide(fraction)
    V.fov(V.min+fraction*(V.max-V.min),true)
end
