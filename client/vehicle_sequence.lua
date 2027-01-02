-- The sequence of a vehicle in the editor (Vehicles tab > Vehicle route > Vehicle sequence): routes drawn with the free
-- camera or recorded at the wheel, and stops. Each route begins where the one before it ends. The list and the forms
-- are the ones of the actors' action queue (client/inspector.lua, client/classic_menu.lua).
DyomVehicleSequenceEditor = {}
local E = DyomVehicleSequenceEditor
local D,C = DyomOptions,DyomCarrec

-- length, start and end of a recording; the classic menu asks several times a second
local known = setmetatable({},{__mode="v"})
local function infoOf(recording)
    if (recording or "") == "" then return end
    known[recording] = known[recording] or C.info(recording)
    return known[recording]
end

-- the vehicle as it stands when this step begins: where the route before it ends
function E.startOf(car,position)
    local spec = dyomObjectiveRecordingSpec(car)
    for i = 1,position-1 do
        local step = (car.actions or {})[i]
        local info = step and step.kind == "drive" and infoOf(step.routeRec)
        if info then spec.x,spec.y,spec.z,spec.rot = info.finish[2],info.finish[3],info.finish[4],info.finish[7] end
    end
    return spec
end

-- what the list shows: the step, and what it waits for or what is wrong with it
function E.describe(car,index,step)
    local when = (step.objective or 0) > 0 and ("Obj. %d: "):format(step.objective) or ""
    if step.kind == "stop" then return when.."Stop",("%g s"):format(step.seconds or 0) end
    local info = infoOf(step.routeRec)
    if not info then return when.."Route","No route yet" end
    local label = when..(step.routeLoop and "Loop" or "Route")..(" · %.0f m"):format(info.distance)
    if D.vehicleStepBlocked(car,car.actions) == index then return label,"Needs an objective" end
    local from,start = E.startOf(car,index),info.start
    local gap = math.sqrt((from.x-start[2])^2+(from.y-start[3])^2+(from.z-start[4])^2)
    if gap > 3 then return label,("Starts %.0f m away"):format(gap) end
    return label,("%.1f s"):format(info.duration/((step.routeScale or 100)/100))
end

-- host: refresh(), say(text), hide(), show(), valid(car,index)
function E.open(index,car,host,selection,onBack)
    car.actions = car.actions or {}
    local queue = car.actions
    local editStep
    local function reopen(selected) E.open(index,car,host,selected,onBack) end
    -- draws or records the route of a step; done(changes or nil)
    local function layRoute(step,position,record,done)
        if dyomCameraBusy() then return false,"Finish the current camera session first." end
        local spec = E.startOf(car,position)
        local label = ("Vehicle %d, step %d"):format(index,position)
        host.hide()
        local function finish(changes)
            host.show()
            if host.valid(car,index) then done(changes) end
        end
        local started
        if record then
            started = dyomStartVehicleRecord(spec,{label=label,owner=car,loop=step.routeLoop,scale=step.routeScale},function(encoded)
                finish(encoded and {routeRec=encoded,routePoints="",drivePath=C.summaryWaypoints(encoded)})
            end)
        else started = DyomVehicleDraw.draw(step,spec,label,finish) end
        if not started then
            host.show()
            host.say("Finish the current camera or route tool first.")
            done(nil)
        end
        return true
    end
    -- draft: the step as it is being edited, kept while the camera is open
    editStep = function(selected,kind,draft)
        local position = selected or #queue+1
        if not draft then
            draft = {kind=kind}
            for key,value in pairs(selected and queue[selected] or {}) do draft[key] = value end
        end
        local function again() editStep(selected,kind,draft) end
        local function route(record)
            return function(values)
                for key,value in pairs(values) do draft[key] = value end
                return true,nil,function()
                    local ok,reason = layRoute(draft,position,record,function(changes)
                        for key,value in pairs(changes or {}) do draft[key] = value end
                        again()
                    end)
                    if ok == false then host.say(reason); again() end
                end
            end
        end
        dyomOpenInspector(("Vehicle ID %d – Step %d"):format(index,position),D.vehicleActionFields[draft.kind],draft,function(values)
            for key,value in pairs(values) do draft[key] = value end
            if draft.kind == "drive" and (draft.routeRec or "") == "" then return false,"Draw or record the route first." end
            local previous = queue[position]
            queue[position] = draft
            if D.vehicleStepBlocked(car,queue) == position then
                queue[position] = previous
                return false,"The route before this step loops. Choose the objective at which this step starts."
            end
            host.refresh()
            return true,nil,function() reopen(position) end
        end,nil,function() reopen(selected) end,draft.kind == "drive" and {label="Draw route (free camera)",run=route(false),
            second={label="Carrec Path (drive it yourself)",run=route(true)}} or nil)
    end
    dyomOpenActorActions(index,queue,editStep,function(selected)
        dyomCloseInspector()
        local step = queue[selected]
        local ok,reason = layRoute(step,selected,false,function(changes)
            for key,value in pairs(changes or {}) do step[key] = value end
            if changes then host.refresh() end
            reopen(selected)
        end)
        if ok == false then host.say(reason); reopen(selected) end
    end,host.refresh,function()
        if #queue == 0 then car.actions = nil end
        dyomCloseInspector()
        onBack()
    end,selection,{title=("Vehicle ID %d – Sequence"):format(index),menuTitle="Cars",
        adds={{"drive","Add route",1.1},{"stop","Add stop",1}},place="Draw route",placeKind="drive",
        describe=function(i,step) return E.describe(car,i,step) end})
end
