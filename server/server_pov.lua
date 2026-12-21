-- Point of view objectives (client/pov.lua draws them).
--
-- A "Point of view" objective puts the camera at the spot where the author placed it, for the rest of the mission:
-- until another point of view takes over or an "End point of view" objective turns it off. The players keep full
-- control of their characters. Which view is on follows from the objectives already started, so a retry, a test
-- from a chosen objective and a co-op player joining late all get the same view.
DyomObjectiveKinds = DyomObjectiveKinds or {}
DyomPov = {}

local function viewOf(o)
    return {mode=o.povMode == "2D side view" and "side" or "fixed",x=o.x,y=o.y,z=o.z+(tonumber(o.povHeight) or 4),
        ground=o.z,interior=tonumber(o.interior) or -1,aimAssist=o.aimAssist ~= false,aimRange=tonumber(o.aimRange) or 60}
end

-- the view that is on when objective `index` starts: the last point of view objective before it
function DyomPov.at(objectives,index)
    for i=math.min(index,#objectives+1)-1,1,-1 do
        local o = objectives[i]
        if o.type == "povOff" then return nil,i end
        if o.type == "pov" then return viewOf(o),i end
    end
    return nil,0
end

local function send(s,view,to,from)
    triggerClientEvent(to or DyomCore.audience(s),"dyom:pov",resourceRoot,view or false,from or 0)
end

function DyomPov.set(s,view,from)
    s.pov,s.povFrom = view,from
    send(s,view,nil,from)
end

-- called as each objective starts
function DyomPov.sync(s)
    if not s.povHooked then
        s.povHooked = true
        s.joinHooks = s.joinHooks or {}
        s.joinHooks[#s.joinHooks+1] = function(player)
            if s.pov then send(s,s.pov,player,s.povFrom) end
        end
    end
    local view,from = DyomPov.at(s.m.objectives,s.idx)
    if from ~= (s.povFrom or 0) then DyomPov.set(s,view,from) end
end

DyomObjectiveKinds.pov = function(s,o,p)
    DyomPov.set(s,viewOf(o),s.idx)
    DyomCore.after(s,150,function() DyomCore.advance(p) end,s.objTimers)
end

DyomObjectiveKinds.povOff = function(s,o,p)
    DyomPov.set(s,nil,s.idx)
    DyomCore.after(s,150,function() DyomCore.advance(p) end,s.objTimers)
end
