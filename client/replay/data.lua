-- Session-only format v1. Array indices are replay IDs. No MTA handles.
DyomReplay = {enabled=false}
local R = DyomReplay
R.stride = {walk=0.78,jog=1.35,run=1.35,sprint=1.65}

function R.newClip()
    return {version=1, duration=0, tracks={}, events={},sounds={}, effects={}, count=0}
end

-- Flat snapshots allow exact change detection. Hold the last unchanged
-- sample time so movement after a long stop isn't spread across the stop.
function R.append(clip, track, frame)
    local last = track[#track]
    if last and not last.removed and not frame.removed then
        local same = true
        for key,value in pairs(frame) do
            if key ~= "t" and last[key] ~= value then same = false; break end
        end
        if same then
            for key in pairs(last) do
                if key~="hold" and frame[key]==nil then same=false; break end
            end
        end
        if same then last.hold = frame.t; return end
    end
    track[#track+1] = frame
    clip.count = clip.count+1
end

function R.index(list,t)
    local lo,hi = 0,#list
    while lo < hi do
        local mid = math.ceil((lo+hi)/2)
        if list[mid].t <= t then lo = mid else hi = mid-1 end
    end
    return lo
end

function R.at(track,t)
    local i = R.index(track,t)
    local a,b = track[i],track[i+1]
    if not a or a.removed then return end
    -- Network replicas can repeat a position for several ticks before the next
    -- update. Blend across short gaps, but keep the end of genuine stops.
    local start = a.t
    if a.hold and (track.localPlayer or a.localCar or a.hold-a.t>150) then start=a.hold end
    if not b or b.removed or a.shot ~= b.shot or start >= t or a.interior ~= b.interior
        or a.broken ~= b.broken or a.mount ~= b.mount or a.model ~= b.model or a.variant ~= b.variant or a.vehicle ~= b.vehicle or a.seat ~= b.seat or b.t-start > 500
        or (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2 > 900 then
        return a,a,0
    end
    -- Do not draw a straight path through scenery across stalls or position resets.
    if track.localPlayer or a.localCar then
        local dt=b.t-start
        local limit=0.6+dt*(a.localCar and 0.16 or 0.025)
        if dt>150 or (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2>limit*limit then
            return a,a,0
        end
    end
    return a,b,(t-start)/(b.t-start)
end

function R.angle(a,b,f)
    return a+((b-a+180)%360-180)*f
end
