-- Player route objective (client): the player is walked along waypoints (walk / run / sprint / crouch).
-- The controls are locked (optional) while the route runs; the server completes the objective on arrival.

addEvent("dyom:playerRoute", true)
addEvent("dyom:objective", true)
addEvent("dyom:started", true)
addEvent("dyom:ended", true)
addEvent("dyom:banner", true)

local D = DyomOptions
local route          -- {points=, index=, speed=, lock=, watch=}
local lastDuckTap = 0

local function findRotation(x1, y1, x2, y2)
    local t = -math.deg(math.atan2(x2 - x1, y2 - y1))
    return t < 0 and t + 360 or t
end

local function stop()
    if not route then return end
    local wasLocked, wasCrouch = route.lock, route.speed == "crouch"
    route = nil
    for _, control in ipairs({ "forwards", "walk", "sprint" }) do setPedControlState(localPlayer, control, false) end
    if wasCrouch and isPedDucked(localPlayer) then
        setPedControlState(localPlayer, "crouch", true)
        setTimer(function() setPedControlState(localPlayer, "crouch", false) end, 80, 1)
    end
    if wasLocked and not dyomCutsceneActive then toggleAllControls(true, true, false) end
end

addEventHandler("dyom:playerRoute", resourceRoot, function(data)
    -- the server ends a walk of the player's sequence (it timed out); a route that replaced it goes on
    if type(data) == "table" and data.stop then
        if route and route.ticket == data.stop then stop() end
        return
    end
    stop()
    if type(data) ~= "table" or type(data.points) ~= "table" or #data.points == 0 then return end
    route = { ticket = data.ticket, points = data.points, index = 1, speed = data.speed or "walk", lock = data.lock ~= false, objective = data.objective,
        cutscene = data.cutscene, cinematic = data.cinematic, boardCar=data.boardCar, seat=data.seat, sequence = data.sequence }
    if route.lock then toggleAllControls(false, true, false) end
end)

-- the next objective (or the end of the mission) always releases the player; a route filmed by cutscenes goes on
-- through the cutscenes that follow and ends when play resumes
addEventHandler("dyom:objective", resourceRoot, function()
    -- a walk of the player's sequence goes on into the next objective; the server ends it
    if route and route.sequence then return end
    if route and route.cinematic then
        local current = route
        setTimer(function()
            if route == current and not dyomCutsceneActive then stop() end
        end, 250, 1)
        return
    end
    stop()
end)
addEventHandler("dyom:started", resourceRoot, stop)
addEventHandler("dyom:ended", resourceRoot, stop)
addEventHandler("dyom:banner", resourceRoot, stop)
addEventHandler("onClientPlayerWasted", localPlayer, stop)
addEventHandler("onClientResourceStop", resourceRoot, stop)

addEventHandler("onClientPreRender", root, function()
    if not route then return end
    if isPedDead(localPlayer) or isPedInVehicle(localPlayer) then return stop() end
    -- Route controls run before the cutscene camera in the render loop.
    -- (only until its first shot is up: the walk then goes on through the cutscenes that follow)
    if route.cutscene and not route.shotSeen then
        if not dyomShotReady(route.cutscene) then return end
        route.shotSeen = true
    end
    -- just put into another interior: wait until the floor is there (client/enex.lua)
    if dyomDoorHold and dyomDoorHold() then
        setPedControlState(localPlayer, "forwards", false)
        return
    end
    local x, y, z = getElementPosition(localPlayer)
    local points = route.points
    if route.boardCar then
        if not isElement(route.boardCar) then return stop() end
        local matrix=getElementMatrix(route.boardCar)
        if matrix then
            local kind=getVehicleType(route.boardCar)
            if kind=="Automobile" and route.seat<=3 then
                local minX,rear,_,maxX,front=getElementBoundingBox(route.boardCar)
                local width=minX and (maxX-minX)/2 or 1
                points[1]={DyomDoors.approach(matrix,route.seat,x,y,rear or -2.5,front or 2.5,width)}
            else
                local ox,oy=DyomDoors.offset(route.seat,kind)
                points[1]={DyomDoors.toWorld(matrix,ox,oy)}
            end
        end
        route.index=1
    end
    local point = points[route.index]
    local _, _, rot = getElementRotation(localPlayer)
    route.watch = route.watch or {}
    if route.boardCar and getDistanceBetweenPoints3D(x,y,z,point[1],point[2],point[3])<0.4 then
        setPedControlState(localPlayer,"forwards",false)
        setPedControlState(localPlayer,"sprint",false)
        return
    end
    while not route.boardCar and point and (D.waypointReached(x, y, z, point, route.speed, rot)
        or D.waypointStuck(route.watch, point, getDistanceBetweenPoints2D(x, y, point[1], point[2]), getTickCount(), 6000)) do
        route.index = route.index + 1
        point = points[route.index]
    end
    if not point then
        -- arrived: stop walking for good (the route is over; the server moves on to the next objective)
        for _, control in ipairs({ "forwards", "walk", "sprint" }) do setPedControlState(localPlayer, control, false) end
        if not route.cutscene and not route.arrived then
            route.arrived = true
            triggerServerEvent("dyom:playerRouteArrived", resourceRoot, route.objective, route.ticket)
            -- the player's sequence: the walk is over, the controls come back at once
            if route.sequence then stop() end
        end
        return
    end
    local speed = route.speed
    local now = getTickCount()
    if (speed == "crouch") ~= isPedDucked(localPlayer) and now - lastDuckTap > 500 then
        lastDuckTap = now
        setPedControlState(localPlayer, "crouch", true)
        setTimer(function() setPedControlState(localPlayer, "crouch", false) end, 80, 1)
    end
    -- like the actors' routes: hop over a low obstacle, walk round a wall or a car (client/actors.lua)
    local walk, sprint = speed == "walk" or speed == "crouch", speed == "sprint"
    if DyomWalkToward then
        DyomWalkToward(localPlayer, x, y, z, point, walk, sprint, speed == "crouch",
            D.tightActorPoint(points, route.index, false, getElementInterior(localPlayer)))
    else
        setPedRotation(localPlayer, findRotation(x, y, point[1], point[2]))
        setPedControlState(localPlayer, "walk", walk)
        setPedControlState(localPlayer, "sprint", sprint)
        setPedControlState(localPlayer, "forwards", true)
    end
end)

-- the player's sequence: one jump (straight up, or a running leap forward)
addEvent("dyom:playerJump", true)
addEventHandler("dyom:playerJump", resourceRoot, function(forward)
    if isPedDead(localPlayer) or isPedInVehicle(localPlayer) then return end
    if forward then
        setPedControlState(localPlayer, "forwards", true)
        setPedControlState(localPlayer, "sprint", true)
    end
    setPedControlState(localPlayer, "jump", true)
    setTimer(function()
        setPedControlState(localPlayer, "jump", false)
        if not forward then return end
        setTimer(function()
            if route then return end   -- a sequence walk that follows has the controls now
            setPedControlState(localPlayer, "forwards", false)
            setPedControlState(localPlayer, "sprint", false)
        end, 700, 1)
    end, 120, 1)
end)
