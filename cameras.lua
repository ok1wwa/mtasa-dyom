-- Security cameras for stealth missions: shared definitions + DyomOptions integration.
-- "securityCamera" installs a camera at a placed position; "securityCameraOff" switches one off.
-- Detection runs on the client (line of sight is client-only) and is reported to the server.

DyomCameras = {}
local C = DyomCameras

C.MODEL = 1886
C.MAX = 20
C.OBJECTIVE_TYPES = {securityCamera=true,securityCameraOff=true}

local D = DyomOptions
if D then
    for _, row in ipairs({{"securityCamera","Install security camera"},{"securityCameraOff","Disable security camera"}}) do
        D.names[row[1]] = row[2]
        D.types[#D.types+1] = row
    end
    D.positions.securityCamera = true

    local text = {key="text",label="Objective text (optional)",default="",length=100}
    local id = {key="cameraId",label="Camera number",default=1,min=1,max=C.MAX}
    local fields = {
        securityCamera = {
            text,id,
            {key="x",label="Position X",default=0,min=-8000,max=8000},
            {key="y",label="Position Y",default=0,min=-8000,max=8000},
            {key="z",label="Position Z",default=0,min=-8000,max=8000},
            {key="rot",label="Facing (degrees)",default=0,min=0,max=360},
            {key="interior",label="Interior ID",default=-1,min=-1,max=255},
            {key="range",label="Vision range (m)",default=25,min=5,max=80,float=true,slider=true},
            {key="coneAngle",label="Cone of vision width (degrees)",default=60,min=10,max=170,float=true,slider=true},
            {key="pitch",label="Tilt down (degrees)",default=20,min=0,max=80,float=true,slider=true},
            {key="sweepAngle",label="Sweep angle (degrees, 0 = fixed)",default=0,min=0,max=360,float=true,slider=true},
            {key="sweepSeconds",label="Seconds per sweep",default=8,min=2,max=60,float=true},
            {key="spotSeconds",label="Time in view before spotted (seconds)",default=1.5,min=0.2,max=10,float=true},
            {key="onSpotted",label="When spotted",default="fail",values={"fail","alarm"}},
            {key="alarmRadius",label="Alarm radius for enemies (m)",default=60,min=5,max=300},
            {key="alarmSeconds",label="Alarm duration (seconds)",default=20,min=3,max=300},
        },
        securityCameraOff = {text,id},
    }
    local origObjective,origInspector = D.objective,D.inspector
    D.objective = function(kind) return fields[kind] or origObjective(kind) end
    D.inspector = function(kind) return fields[kind] or origInspector(kind) end
end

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
