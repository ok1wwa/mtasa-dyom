-- Checkpoints outlive a run. Keep mutable execution state out of the snapshot.
DyomRetry = {}
local R = DyomRetry

function R.captureAction(state,now)
    if not state then return end
    return {steps=state.steps,index=state.index,point=state.point,points=state.points,passed=state.passed,
        current=state.current,remaining=state.deadline and math.max(0,state.deadline-now),
        startAt=state.startAt,idle=state.idle}
end

function R.resumeAction(saved,now)
    local step = saved.current
    local state = {steps=saved.steps,index=saved.index,startAt=saved.startAt,idle=saved.idle}
    -- a timed action still waiting: run the step again with the time it had left
    if step and (step.kind == "group" or step.kind == "exitVehicle") then
        state.index=state.index-1
        local steps,change={},{}
        for i,v in ipairs(saved.steps) do steps[i]=v end
        for k,v in pairs(step) do change[k]=v end
        change.seconds=(saved.remaining or 0)/1000
        steps[saved.index]=change
        state.steps=steps
        return state
    end
    if not step or saved.remaining == 0 then return state end
    if saved.points and saved.points[saved.point] then
        state.current,state.points,state.point,state.passed = step,saved.points,saved.point,saved.passed
        if saved.remaining then state.deadline=now+saved.remaining end
        -- updateActorActions publishes the saved point with a fresh watchdog.
    elseif step.kind == "animation" then
        state.index=state.index-1
        if saved.remaining then
            local steps,clip={},{}
            for i,v in ipairs(saved.steps) do steps[i]=v end
            for k,v in pairs(step) do clip[k]=v end
            clip.seconds=saved.remaining/1000
            steps[saved.index]=clip
            state.steps=steps
        end
    end
    return state
end

-- A reconnect gives the guest a new element. Move only that guest's records.
function R.rebind(s,old,player)
    if not old or old==player then return end
    local function move(t)
        if type(t)=="table" and t[old]~=nil then t[player],t[old]=t[old],nil end
    end
    for _,claimed in pairs(s.collected) do move(claimed) end
    s.guestSkins[old]=nil
    local point=s.retryPoint
    if not point then return end
    move(point.players)
    for _,claimed in pairs(point.collected) do move(claimed) end
    for _,item in pairs(point.items) do
        if item.carrier==old then item.carrier=player end
    end
end
