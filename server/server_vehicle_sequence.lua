-- The sequence of a vehicle (Vehicles tab): routes and stops, one after another, like an actor's action queue. It
-- begins after the vehicle's own route. A step can wait for an objective; a looping route goes on until the next
-- step is due, and then finishes its lap. Nothing here fails a mission: without a driver the sequence waits.
DyomVehicleSequence = {}
local VS = DyomVehicleSequence

local function stateOf(s,id)
    s.carSteps = s.carSteps or {}
    s.carSteps[id] = s.carSteps[id] or {next=1}
    return s.carSteps[id]
end

local function rowOf(s,vehicle)
    for id,car in pairs(s.vehs or {}) do
        if car == vehicle then return s.m.vehicles[id],id end
    end
end

-- more steps to come: an actor set to leave after the route stays at the wheel until the last one
function VS.pending(s,vehicle)
    local row,id = rowOf(s,vehicle)
    if not row or not row.actions or s.legacy then return false end
    return row.actions[stateOf(s,id).next] ~= nil
end

-- a test from a chosen objective: the last step tied to an objective up to there plays first
local function startingStep(row,index)
    local first = 1
    for i,step in ipairs(row.actions) do
        if step.objective > 0 and step.objective <= index then first = i end
    end
    return first
end

local function boarding(s,car)
    for _,board in pairs(s.pendingBoard or {}) do
        if board.vehicle == car and board.seat == 0 then return true end
    end
end

-- nobody keeps a stopped aircraft up: it is held where it is, like at the end of a route
local function hold(car)
    if DyomOptions.isAircraft(getElementModel(car)) and not isVehicleOnGround(car) then
        setElementVelocity(car,0,0,0)
        setElementFrozen(car,true)
        setElementData(car,"dyom:airHold",true,false)
    end
end

local function update(s,id,row,car,now)
    local st = stateOf(s,id)
    if s.testFrom and not st.tested then
        st.tested = true
        local first = startingStep(row,s.testFrom)
        if first > 1 then st.next,st.force = first,true end
    end
    local route = s.vehicleRoutes[car]
    if st.untilAt then
        if now < st.untilAt then return end
        st.untilAt = nil
        if not row.actions[st.next] then DyomCore.leaveAfterRoute(s,car) end
    end
    local step = row.actions[st.next]
    if not step or boarding(s,car) then return end
    if step.objective > (s.idx or 0) then return end
    if route and not st.force then
        -- a route that ends is driven to its end; a loop is left only for a step with its own objective
        if not route.loop or step.objective == 0 then return end
    end
    if step.kind == "drive" then
        -- the wait before driving
        if not st.readyAt then st.readyAt = now+step.seconds*1000 end
        if now < st.readyAt then return end
        if route and route.loop and not st.force and route.recording and DyomCarrec.endLoop(car) then
            route.loop = false      -- the lap is driven to its end, then the next route begins there
            return
        end
        local driver = getVehicleOccupant(car,0)
        if not driver or getElementType(driver) ~= "ped" or isPedDead(driver) then
            if not st.told and s.draftTest and not (driver and getElementType(driver) == "player") then
                st.told = true
                outputChatBox(("[Editor] Vehicle ID %d: seat an actor as its driver, its sequence waits for one."):format(id),s.player,255,190,110)
            end
            return
        end
        st.next,st.readyAt,st.force,st.told = st.next+1,nil,nil,nil
        DyomCore.setVehicleRoute(s,car,{routeRec=step.routeRec,routeScale=step.routeScale,routeLoop=step.routeLoop,
            routeSpeed=step.routeSpeed,drivePath=step.drivePath,driverSkin=row.driverSkin,driverHidden=row.driverHidden})
    else
        st.next,st.force = st.next+1,nil
        if route then DyomCore.setVehicleRoute(s,car,nil) end
        hold(car)
        st.untilAt = now+step.seconds*1000
    end
end

function VS.update(s,now)
    if s.legacy or s.failed or s.done or s.restoring or s.pendingAssets or not s.vehicleRoutes then return end
    for id,row in ipairs(s.m.vehicles) do
        local car = row.actions and row.actions[1] and s.vehs[id]
        -- (a race rival's car belongs to its race)
        if car and isElement(car) and not isVehicleBlown(car) and not (DyomRaceCourse and DyomRaceCourse.isRival(s.m,id)) then update(s,id,row,car,now) end
    end
end

setTimer(function()
    local now = getTickCount()
    for _,s in pairs(DyomCore.running) do VS.update(s,now) end
end,200,0)

-- respawn points (server.lua): the running route itself is kept there with the vehicle
function VS.capture(s,now)
    local saved = {}
    for id,st in pairs(s.carSteps or {}) do
        saved[id] = {next=st.next,tested=st.tested,left=st.untilAt and math.max(0,st.untilAt-now),
            delay=st.readyAt and math.max(0,st.readyAt-now)}
    end
    return saved
end
function VS.restore(s,saved,now)
    s.carSteps = {}
    for id,st in pairs(saved or {}) do
        s.carSteps[id] = {next=st.next,tested=st.tested,untilAt=st.left and now+st.left,readyAt=st.delay and now+st.delay}
    end
end
