-- Security cameras for stealth missions: shared helpers.
-- A camera is a placed map object with a `camera` table (see objects.lua), placed in the Objects tab.
-- Detection runs on the client (line of sight is client-only) and is reported to the server.

DyomCameras = {}
local C = DyomCameras

C.MODEL = 1886
C.MAX = 20

-- Direction the camera looks at: heading in degrees (MTA: 0 faces +Y, counter-clockwise), pitch down in degrees.
function C.forward(yaw,pitch)
    local y,p = math.rad(yaw),math.rad(pitch or 0)
    return -math.sin(y)*math.cos(p),math.cos(y)*math.cos(p),-math.sin(p)
end

-- Current heading of a (possibly sweeping) camera; t is seconds since it was installed.
function C.yaw(def,t)
    local sweep = tonumber(def.sweepAngle) or 0
    if sweep <= 0 then return def.rot or 0 end
    return (def.rot or 0)+math.sin(t*2*math.pi/math.max(0.5,tonumber(def.sweepSeconds) or 8))*sweep/2
end

-- True when the point lies inside the camera's cone and range.
function C.sees(def,yaw,px,py,pz)
    local dx,dy,dz = px-def.x,py-def.y,pz-def.z
    local distance = math.sqrt(dx*dx+dy*dy+dz*dz)
    if distance > (def.range or 25) then return false end
    if distance < 0.5 then return true end
    local fx,fy,fz = C.forward(yaw,def.pitch)
    local dot = (dx*fx+dy*fy+dz*fz)/distance
    return dot >= math.cos(math.rad((def.coneAngle or 60)/2))
end
