-- Non-interactive background aircraft. Only the flight path is networked.
local active,flight,plane
local function clear()
    if isElement(plane) then destroyElement(plane) end
    plane,flight=nil,nil
end
local function stop()
    active=false
    clear()
end
addEventHandler("dyom:started",resourceRoot,function() clear(); active=true end)
addEventHandler("dyom:ended",resourceRoot,stop)
addEventHandler("dyom:banner",resourceRoot,stop)
addEventHandler("onClientResourceStop",resourceRoot,stop)

local function position(f,t)
    local along=(t-0.5)*1100
    return f.x+along*f.dx,f.y+along*f.dy,f.z
end

addEvent("dyom:flight",true)
addEventHandler("dyom:flight",resourceRoot,function(f,elapsed)
    clear()
    if not active or not f or f.dim~=getElementDimension(localPlayer) or getElementInterior(localPlayer)~=0 then return end
    local angle=math.rad(f.heading)
    f.dx,f.dy=-math.sin(angle),math.cos(angle)
    f.start=getTickCount()-elapsed
    local x,y,z=position(f,elapsed/f.duration)
    plane=createVehicle(f.model,x,y,z,0,0,f.heading)
    if not plane then return end
    flight=f
    setElementDimension(plane,f.dim)
    setElementStreamable(plane,false)
    setElementFrozen(plane,true)
    setElementCollisionsEnabled(plane,false)
    setVehicleDamageProof(plane,true)
    setVehicleEngineState(plane,true)
    setVehicleLandingGearDown(plane,false)
    setElementAlpha(plane,0)
end)

addEventHandler("onClientPreRender",root,function()
    if not flight then return end
    local t=((getTickCount()-flight.start)%4294967296)/flight.duration
    if t>=1 or not isElement(plane) or getElementDimension(localPlayer)~=flight.dim
        or getElementInterior(localPlayer)~=0 then return clear() end
    setElementPosition(plane,position(flight,t))
    local alpha=math.floor(255*math.min(1,t*8,(1-t)*8))
    if flight.alpha~=alpha then
        setElementAlpha(plane,alpha)
        flight.alpha=alpha
    end
end)
