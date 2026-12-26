-- Race objective, like Cesar's and Wu Zi Mu's street races (client/race.lua shows it).
--
-- The author records the course (driving it in a car, or a train for a race on the rails); the checkpoints are
-- laid along that recording (modules/race_course.lua). Rival actors sit at the wheel of their cars, each car with
-- its own recorded route, or of trains that drive or replay a recorded ride. A rival's vehicle waits until the
-- countdown (everyone held still) is over, then plays its recording; the player has to pass
-- each checkpoint in turn (in a vehicle, unless the author allows on foot), for the set number of laps, and
-- finish in the set place or better (1st by default). The race is lost as soon as enough rivals are home
-- that the place can no longer be reached. In co-op the players race as one team: a checkpoint counts for the
-- team when any of them passes it, and the team's place is the leading player's.
DyomObjectiveKinds = DyomObjectiveKinds or {}
DyomRace = {}
local D = DyomOptions

DyomRace.course = DyomRaceCourse.checkpoints

-- past `point` on the way to `following`
function DyomRace.beyond(x,y,z,point,following)
    if not following then return false end
    local span = (following[1]-point[1])^2+(following[2]-point[2])^2+(following[3]-point[3])^2
    return (x-following[1])^2+(y-following[2])^2+(z-following[3])^2 < span*0.36
end

local function crossed(last,sample,point,radius)
    return D.markerEntry(last,sample,point[1],point[2],radius,point[3]-radius-4,point[3]+radius+4)
end

local function driving(rival)
    return isElement(rival.car) and not isVehicleBlown(rival.car)
        and isElement(rival.ped) and not isPedDead(rival.ped)
        and getPedOccupiedVehicle(rival.ped) == rival.car and getVehicleOccupant(rival.car,0) == rival.ped
end

local function distance(element,point)
    local x,y,z = getElementPosition(element)
    return math.sqrt((x-point[1])^2+(y-point[2])^2+(z-point[3])^2)
end

-- racers ordered: finished ones by finishing order, then by checkpoints passed and distance to the next one
function DyomRace.standings(racers)
    local order = {}
    for _,racer in ipairs(racers) do if not racer.out then order[#order+1] = racer end end
    table.sort(order,function(a,b)
        if a.finished or b.finished then
            if a.finished and b.finished then return a.finished < b.finished end
            return a.finished ~= nil
        end
        if a.passed ~= b.passed then return a.passed > b.passed end
        if a.gap ~= b.gap then return a.gap < b.gap end
        return a.team == true and b.team ~= true
    end)
    return order
end

-- the vehicles of the rivals: each listed actor alive at the wheel of a car or train
local function rivalsOf(s,o)
    local rivals = {}
    for _,id in ipairs(D.ids(o.rivals or "",math.max(100,#(s.m.peds or {}))) or {}) do
        local ped = s.peds[id]
        local car = isElement(ped) and not isPedDead(ped) and getPedOccupiedVehicle(ped)
        local row
        for vehicleId,vehicle in pairs(s.vehs) do if vehicle == car then row = s.m.vehicles[vehicleId] end end
        if car and row and getVehicleOccupant(car,0) == ped and not isVehicleBlown(car) then
            rivals[#rivals+1] = {ped=ped,car=car,row=row,id=id,passed=0,gap=0}
        else
            outputDebugString(("DYOM race: actor %d is not driving a car, left out of the race"):format(id))
        end
    end
    return rivals
end

DyomObjectiveKinds.race = function(s,o,p,cur)
    local course,lapLength = DyomRace.course(o)
    if not course then return DyomCore.fail(s,"The race has no recorded course.") end
    local index = s.idx
    local size = tonumber(o.size) or 8
    local team = {team=true,passed=0,gap=0}
    local racers = {team}
    for _,rival in ipairs(rivalsOf(s,o)) do racers[#racers+1] = rival end
    local finishedCount = 0
    local interior = getElementInterior(p)

    local markers = {}
    local function showCheckpoint()
        for _,element in ipairs(markers) do if isElement(element) then destroyElement(element) end end
        markers = {}
        local point,following = course[team.passed+1],course[team.passed+2]
        if not point then return end
        local marker = cur(createMarker(point[1],point[2],point[3],"checkpoint",size,230,40,40,170,p),interior)
        if marker then
            if following then setMarkerTarget(marker,following[1],following[2],following[3])
            else setMarkerIcon(marker,"finish") end
            markers[#markers+1] = marker
        end
        markers[#markers+1] = cur(createBlip(point[1],point[2],point[3],0,3,230,40,40,255,0,99999,p),interior)
        if following then
            markers[#markers+1] = cur(createBlip(following[1],following[2],following[3],0,1,230,40,40,170,0,99999,p),interior)
        end
    end

    local lastSent
    local function report(countdown)
        local order = DyomRace.standings(racers)
        local place = 1
        for i,racer in ipairs(order) do if racer == team then place = i end end
        local laps = math.max(1,tonumber(o.laps) or 1)
        local state = {idx=index,place=place,racers=#order,passed=team.passed,total=#course,
            lap=math.min(laps,math.floor(team.passed/lapLength)+1),laps=laps,countdown=countdown}
        local key = ("%d/%d/%d/%d"):format(place,#order,team.passed,state.lap)
        if countdown or key ~= lastSent then
            lastSent = key
            if s.lastObjective then s.lastObjective.race,s.lastObjective.raceAt=state,getTickCount() end
            triggerClientEvent(DyomCore.audience(s),"dyom:race",resourceRoot,state)
        end
        return place
    end

    -- countdown: everyone held still
    local seconds = tonumber(o.raceCountdown) or 3
    local held = {}
    local function hold(vehicle)
        if isElement(vehicle) and not isElementFrozen(vehicle) then
            setElementFrozen(vehicle,true)
            held[#held+1] = vehicle
        end
    end
    local function release()
        for _,vehicle in ipairs(held) do if isElement(vehicle) then setElementFrozen(vehicle,false) end end
        held = {}
    end
    if seconds > 0 then
        for i=2,#racers do hold(racers[i].car) end
        DyomCore.eachParticipant(s,function(player)
            local vehicle = isElement(player) and getPedOccupiedVehicle(player)
            if vehicle and getVehicleController(vehicle) == player then hold(vehicle) end
        end)
    end
    showCheckpoint()
    report(seconds)
    local started = seconds == 0
    DyomCore.after(s,seconds*1000,function()
        release()
        if not DyomCore.isCurrent(s,o) then return end
        started = true
        for i=2,#racers do
            local rival = racers[i]
            if driving(rival) then
                -- the rival's own recording: a car's recorded route, a train's drive or recorded ride
                if D.isTrain(rival.row.model) then DyomTrains.go(s,rival.car,rival.row)
                elseif (rival.row.routeRec or "") ~= "" or (rival.row.drivePath or "") ~= "" then
                    DyomCore.setVehicleRoute(s,rival.car,rival.row)
                end
            end
        end
    end)   -- (not an objective timer: the cars are let go even when the objective ends during the countdown)

    -- Overlapping gates (or a lap with only a finish) must never credit
    -- multiple laps to someone parked inside the finish cylinder.
    local function ready(passed,previous)
        return passed < lapLength or (passed+1)%lapLength ~= 0
            or (previous and not crossed(nil,previous,course[lapLength],size))
    end

    local samples = {}
    DyomCore.monitor(s,o,function()
        if not started then return false end
        local now = getTickCount()
        local current, arrivals = {}, {}
        local function arrive(racer,time)
            arrivals[#arrivals+1]={racer=racer,time=time,order=#arrivals}
        end
        -- rivals
        for i=2,#racers do
            local rival = racers[i]
            if not rival.out and not rival.finished then
                if not driving(rival) then
                    rival.out = true
                elseif getElementInterior(rival.car) == interior then
                    local x,y,z = getElementPosition(rival.car)
                    local sample = {x,y,z,now}
                    current[rival.car] = sample
                    -- a rival's recording is its own line: a wider gate, and a checkpoint counts as passed once the
                    -- rival is nearer the one after it than the two checkpoints are to each other
                    -- (the finish line is as wide for them as for the players)
                    local previous,entry = samples[rival.car]
                    while course[rival.passed+1] and ready(rival.passed,previous) do
                        local gate = course[rival.passed+1]
                        local finish = (rival.passed+1)%lapLength == 0
                        entry = crossed(previous,sample,gate,finish and size or size*2.5)
                        if not entry and (finish or not DyomRace.beyond(x,y,z,gate,course[rival.passed+2])) then break end
                        rival.passed = rival.passed+1
                        if finish then break end
                    end
                    if rival.passed >= #course then
                        arrive(rival,entry)
                    else
                        rival.gap = distance(rival.car,course[rival.passed+1])
                    end
                end
            end
        end
        -- the players
        local point = course[team.passed+1]
        local best,nextBest,arrival
        DyomCore.eachParticipant(s,function(player)
            if not isElement(player) or isPedDead(player) or not DyomCore.active(s,player) then return end
            local vehicle = getPedOccupiedVehicle(player)
            if o.inVehicle ~= false and not vehicle then return end
            local subject = vehicle or player
            if getElementInterior(subject) ~= interior then return end
            local x,y,z = getElementPosition(subject)
            local sample = {x,y,z,now}
            current[subject] = sample
            local previous = samples[subject]
            local entry = ready(team.passed,previous) and crossed(previous,sample,point,size)
            if entry then arrival = math.min(arrival or now,entry) end
            best = math.min(best or math.huge,distance(subject,point))
            if course[team.passed+2] then
                nextBest = math.min(nextBest or math.huge,distance(subject,course[team.passed+2]))
            end
        end)
        samples = current
        if arrival then
            team.passed = team.passed+1
            if team.passed >= #course then
                arrive(team,arrival)
            else
                team.gap = nextBest
                triggerClientEvent(DyomCore.audience(s),"dyom:raceCheckpoint",resourceRoot)
                showCheckpoint()
            end
        elseif best then
            team.gap = best
        end
        table.sort(arrivals,function(a,b)
            if a.time == b.time then return a.order < b.order end
            return a.time < b.time
        end)
        for _,entry in ipairs(arrivals) do
            finishedCount = finishedCount+1
            entry.racer.finished = finishedCount
        end
        local place = report()
        if team.finished then
            if place <= (tonumber(o.racePlace) or 1) then return true end
            DyomCore.fail(s,("You finished the race in place %d."):format(place))
            return false
        end
        local home = 0
        for i=2,#racers do if racers[i].finished then home = home+1 end end
        if home >= (tonumber(o.racePlace) or 1) then
            DyomCore.fail(s,"You lost the race.")
        end
        return false
    end,200)
end
