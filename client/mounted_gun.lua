-- Mounted gunner: the server glues the (invisible) player to the vehicle. The camera is the normal game camera;
-- the player always aims, so the game's crosshair is shown, and the camera is held inside an arc around the
-- mounting direction (for example 180 degrees). Movement and weapon switching are blocked.
local state
local BLOCKED = {"forwards","backwards","left","right","jump","sprint","enter_exit","crouch","walk","next_weapon","previous_weapon","change_camera"}

local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
local function angleDifference(a,b) return (a-b+180)%360-180 end

local function stop()
    if not state then return end
    state = nil
    for _,control in ipairs(BLOCKED) do toggleControl(control,true) end
    setPedControlState(localPlayer,"aim_weapon",false)
    setPedControlState(localPlayer,"fire",false)
    setCameraTarget(localPlayer)
end

-- heading (element rotation convention) of the vehicle's front
local function vehicleHeading(vehicle)
    local m = getElementMatrix(vehicle)
    if not m then return 0 end
    return math.deg(math.atan2(-m[2][1],m[2][2]))%360
end

-- heading the camera currently looks along
local function cameraHeading()
    local x,y,_,lx,ly = getCameraMatrix()
    if not x then return end
    return math.deg(math.atan2(-(lx-x),ly-y))%360
end

local function start(vehicle,arc,base)
    stop()
    if not isElement(vehicle) then return end
    state = {vehicle=vehicle,arc=clamp(tonumber(arc) or 180,10,360),base=tonumber(base) or 0,cameraSign=-1,wrong=0}
    for _,control in ipairs(BLOCKED) do toggleControl(control,false) end
    setCameraTarget(localPlayer)
    setPlayerHudComponentVisible("crosshair",true)
    -- begin looking along the mounting direction
    local center = (vehicleHeading(vehicle)+state.base)%360
    setPedCameraRotation(localPlayer,(state.cameraSign*center)%360)
end

addEvent("dyom:gunner",true)
addEventHandler("dyom:gunner",resourceRoot,function(...)
    local ok,err = pcall(start,...)
    if not ok then
        stop()
        outputChatBox("[Mounted gunner] could not start: "..tostring(err),255,120,120)
    end
end)

addEvent("dyom:gunnerEnd",true)
addEventHandler("dyom:gunnerEnd",resourceRoot,stop)
for _,name in ipairs({"dyom:ended","dyom:banner"}) do addEventHandler(name,resourceRoot,stop) end

-- The game's camera angle for the player may use the opposite sign to element rotation. Learn it from the angle the
-- camera really has (skipped near north / south where both signs look the same).
local function calibrateSign(heading)
    local rotation = getPedCameraRotation(localPlayer)
    if not rotation or math.abs(angleDifference(heading,-heading)) < 60 then return end
    if math.abs(angleDifference(rotation,heading)) < 25 then state.cameraSign = 1
    elseif math.abs(angleDifference(rotation,-heading)) < 25 then state.cameraSign = -1 end
end

local function update()
    if not isElement(state.vehicle) or isPedDead(localPlayer) then return stop() end
    setPedControlState(localPlayer,"aim_weapon",true)
    local heading = cameraHeading()
    if not heading then return end
    local center = (vehicleHeading(state.vehicle)+state.base)%360
    local relative = angleDifference(heading,center)
    local half = state.arc/2
    state.relative = relative
    if math.abs(relative) <= half then
        state.wrong = 0
        calibrateSign(heading)
        return
    end
    -- hold the camera at the limit
    local edge = (center+clamp(relative,-half,half))%360
    setPedCameraRotation(localPlayer,(state.cameraSign*edge)%360)
    -- if the camera is still far outside the arc after being set back, the sign is wrong: flip it
    if math.abs(relative) > half+40 then
        state.wrong = state.wrong+1
        if state.wrong > 6 then state.cameraSign,state.wrong = -state.cameraSign,0 end
    else
        state.wrong = 0
    end
end

local reported
addEventHandler("onClientPreRender",root,function()
    if not state then return end
    local ok,err = pcall(update)
    if not ok and not reported then
        reported = true
        outputChatBox("[Mounted gunner] "..tostring(err),255,120,120)
    end
end)

local sw,sh = guiGetScreenSize()
addEventHandler("onClientRender",root,function()
    if not state then return end
    local text = ("Gunner   turn %d / %d deg   sign %d   weapon %d ammo %d"):format(math.floor((state.relative or 0)+0.5),
        math.floor(state.arc/2),state.cameraSign,getPedWeapon(localPlayer),getPedTotalAmmo(localPlayer))
    dxDrawText(text,10,sh-24,sw,sh,tocolor(255,255,255,170),1,"default-bold","left","top")
end)

addEventHandler("onClientResourceStop",resourceRoot,stop)
