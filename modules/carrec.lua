-- Shared carrec (pre-recorded vehicle route) codec, validator, spline sampler,
-- and automatic runtime integration with DyomOptions (no manual edits required).
--
-- Format: "cr1|t,x,y,z,rx,ry,rz,vx,vy,vz,steer,flags;..."
--   t     : elapsed ms (integer >= 0)
--   x,y,z : world position
--   rx..rz: vehicle Euler rotation (degrees, MTA default order)
--   vx..vz: vehicle velocity (GTA units per 1/50s)
--   steer : analog steering in [-1, 1] (<0 left, >0 right)
--   flags : bitmask (1=accelerate, 2=brake_reverse, 4=handbrake, 8=horn, 16=landing gear up)

DyomCarrec = {}
local C = DyomCarrec

-- Stop both playback clocks during boarding, including streamed-out cars.
function C.pauseForBoarding(pb,waiting)
    if not pb then return end
    if waiting then
        pb.boardingAt = pb.boardingAt or getTickCount()
    elseif pb.boardingAt then
        pb.startedAt = pb.startedAt + (getTickCount() - pb.boardingAt)
        pb.boardingAt = nil
    end
end

C.HEADER = "cr1|"
C.RHINO = 432
C.HYDRA, C.HUNTER, C.SEA_SPARROW = 520, 425, 447
C.gunInterval = {[425]=160, [447]=92}
function C.isArmedAircraft(model)
    return model == C.HYDRA or C.gunInterval[model] ~= nil
end
C.TANK_EXPLOSION = 10
C.MIN_SHOT_MS = 250
-- cr2 keeps the 12 driving fields and adds turret yaw/pitch (radians),
-- followed only on shot frames by the world-space impact XYZ. Fixed-point
-- integers leave room for the extra fields within the existing route limit.
local RHINO_HEADER = "cr2|"
local scales = {1,100,100,100,10,10,10,1000,1000,1000,100,1,10000,10000,100,100,100}
C.SAMPLE_MS = 100
C.MAX_FRAMES = 1200       -- up to 2 minutes at 10 Hz
C.MAX_DURATION_MS = 180000
C.MAX_STRING_LEN = 90000  -- safely fits multiple recordings within 1 MB mission JSON cap

-- A route car slows down with each burst tyre and stops when it is wrecked (it burns and blows up below 250
-- health). 1 = full speed, 0 = stop. Shared: the server times recordings, the syncer drives robotic routes.
C.TYRE_SPEED = {1, 0.75, 0.55, 0.45, 0.35}
function C.damageFactor(vehicle)
    if (getElementHealth and getElementHealth(vehicle) or 1000) < 250 then return 0 end
    if not getVehicleWheelStates then return 1 end
    local burst = 0
    for _, state in ipairs({getVehicleWheelStates(vehicle)}) do
        if state and state ~= 0 then burst = burst + 1 end
    end
    return C.TYRE_SPEED[burst + 1] or C.TYRE_SPEED[#C.TYRE_SPEED]
end

C.FLAG_ACCEL = 1
C.FLAG_BRAKE = 2
C.FLAG_HANDBRAKE = 4
C.FLAG_HORN = 8
C.FLAG_GEAR_UP = 16     -- planes: landing gear retracted

-- A recorded route publishes this goal so client/vehicle_routes.lua skips
-- its waypoint controller. Playback and retries use the recording itself.
C.SENTINEL_X = 7990
C.SENTINEL_Y = 7990

local ALLOWED_TYPES = {
    Automobile = true,
    Bike = true,
    BMX = true,
    ["Monster Truck"] = true,
    Quad = true,
    Boat = true,
    Helicopter = true,
    Plane = true,
}

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function isFinite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function C.hasFlag(flags, bit)
    return math.floor((flags or 0) / bit) % 2 == 1
end

function C.canRecordModel(vehicleOrModel)
    if not vehicleOrModel then return false end
    local kind = getVehicleType(vehicleOrModel)
    return kind ~= false and ALLOWED_TYPES[kind] == true
end

function C.lerp(a, b, t)
    return a + (b - a) * t
end

function C.lerpAngle(a, b, t)
    local diff = ((b - a + 180) % 360) - 180
    return (a + diff * t) % 360
end

local function hashString(str)
    local h = 5381
    for i = 1, #str do
        h = (h * 33 + str:byte(i)) % 1000000
    end
    return h
end

-- Encode an array of frame tables into a compact carrec string.
-- Frame fields: {t, x, y, z, rx, ry, rz, vx, vy, vz, steer, flags [, yaw, pitch [, hitX, hitY, hitZ]]}
function C.encode(frames, aircraft, events)
    if type(frames) ~= "table" or #frames < 2 then return nil, "Record at least two frames." end
    if #frames > C.MAX_FRAMES then return nil, "Recording exceeds frame limit." end
    local rhino = not aircraft and frames[1][13] ~= nil
    local parts = {}
    local prevT = -1
    for i = 1, #frames do
        local f = frames[i]
        local t = math.max(0, math.floor((tonumber(f[1]) or 0) + 0.5))
        if t < prevT then t = prevT end
        prevT = t
        if rhino or aircraft then
            local fields = {}
            for j = 1, aircraft and 12 or f[15] and 17 or 14 do
                if not isFinite(f[j]) then return nil, "Invalid armed vehicle frame." end
                fields[j] = math.floor(f[j] * scales[j] + 0.5)
            end
            if aircraft then fields[13] = f[13] or 0 end
            fields[1] = t
            parts[i] = table.concat(fields, ",")
        else
            parts[i] = ("%.0f,%.2f,%.2f,%.2f,%.1f,%.1f,%.1f,%.3f,%.3f,%.3f,%.2f,%.0f"):format(
                t,
                clamp(tonumber(f[2]) or 0, -8000, 8000),
                clamp(tonumber(f[3]) or 0, -8000, 8000),
                clamp(tonumber(f[4]) or 0, -1000, 8000),
                (tonumber(f[5]) or 0) % 360,
                (tonumber(f[6]) or 0) % 360,
                (tonumber(f[7]) or 0) % 360,
                clamp(tonumber(f[8]) or 0, -10, 10),
                clamp(tonumber(f[9]) or 0, -10, 10),
                clamp(tonumber(f[10]) or 0, -10, 10),
                clamp(tonumber(f[11]) or 0, -1, 1),
                clamp(math.floor(tonumber(f[12]) or 0), 0, 63)
            )
        end
    end
    local encoded
    -- cr3|model|fixed-point flight frames (field 13 = nozzle setting)|events
    -- Events use route time, explosion type (0 for bullets), target and
    -- optional rocket launch time and origin. Paired missiles remain separate.
    if aircraft then
        local rows = {}
        for i,e in ipairs(events or {}) do
            local row = ("%d,%d,%.2f,%.2f,%.2f"):format(e.time,e.kind,e.x,e.y,e.z)
            if e.launch then row = row .. (",%d,%.2f,%.2f,%.2f"):format(e.launch,e.sx,e.sy,e.sz) end
            rows[i] = row
        end
        encoded = "cr3|" .. aircraft .. "|" .. table.concat(parts,";") .. "|" .. table.concat(rows,";")
    else
        encoded = (rhino and RHINO_HEADER or C.HEADER) .. table.concat(parts, ";")
    end
    if #encoded > C.MAX_STRING_LEN then
        return nil, "Recording is too large to save."
    end
    if rhino or aircraft then
        local decoded, err = C.decode(encoded)
        if not decoded then return nil, err end
    end
    return encoded
end

-- Decode a carrec string into {frames = {...}, duration = ms}.
-- Returns nil, reason on invalid input (or nil, nil if empty string).
function C.decode(data)
    if data == nil or data == "" then return nil, nil end
    if type(data) ~= "string" then return nil, "Invalid recorded route format." end
    if #data > C.MAX_STRING_LEN then return nil, "Recorded route exceeds maximum size." end
    local rhino = data:sub(1, #RHINO_HEADER) == RHINO_HEADER
    local model, flight, eventData = data:match("^cr3|(%d+)|([^|]+)|([^|]*)$")
    local aircraft = tonumber(model)
    if not rhino and not C.isArmedAircraft(aircraft) and data:sub(1, #C.HEADER) ~= C.HEADER then
        return nil, "Unsupported recorded route header."
    end

    local body = flight or data:sub(#C.HEADER + 1)
    if body == "" then return nil, "Recorded route has no frames." end

    local frames, shots = {}, {}
    local prevT = -1
    local count = 0
    for token in (body .. ";"):gmatch("(.-);") do
        if token ~= "" then
            count = count + 1
            if count > C.MAX_FRAMES then
                return nil, "Recorded route has too many frames."
            end
            local f = {}
            for value in (token .. ","):gmatch("([^,]*),") do
                local j = #f + 1
                local v = tonumber(value)
                if j > 17 or not isFinite(v) or ((rhino or aircraft) and v % 1 ~= 0) then
                    return nil, "Recorded route contains invalid numbers."
                end
                f[j] = (rhino or (aircraft and j <= 12)) and v / scales[j] or v
            end
            if aircraft then
                if #f ~= 13 or f[13] < 0 or f[13] > 65535 then return nil, "Invalid aircraft frame." end
            elseif (rhino and #f ~= 14 and #f ~= 17) or (not rhino and #f ~= 12) then
                return nil, "Recorded route has an invalid frame."
            end
            local t, x, y, z = unpack(f, 1, 4)
            if t < 0 or t < prevT or t > C.MAX_DURATION_MS then
                return nil, "Recorded route timestamps are invalid."
            end
            if math.abs(x) > 8000 or math.abs(y) > 8000 or z < -1000 or z > 8000 then
                return nil, "Recorded route coordinates are out of bounds."
            end
            prevT = t
            for j = 5, 7 do f[j] = f[j] % 360 end
            for j = 8, 10 do f[j] = clamp(f[j], -10, 10) end
            f[11], f[12] = clamp(f[11], -1, 1), clamp(math.floor(f[12]), 0, 63)
            frames[count] = f
            if rhino and (math.abs(f[13]) > 6.284 or math.abs(f[14]) > 1.571) then
                return nil, "Invalid Rhino turret angles."
            end
            if f[15] then
                -- Allow some movement while the native explosion sync arrives.
                if (f[15]-x)^2 + (f[16]-y)^2 + (f[17]-z)^2 > 100^2 then
                    return nil, "Rhino impact is too far from the vehicle."
                end
                local shotTime = t - frames[1][1]
                if #shots > 0 and shotTime - shots[#shots].time < C.MIN_SHOT_MS then
                    return nil, "Rhino shots are too close together."
                end
                shots[#shots+1] = {time=shotTime, x=f[15], y=f[16], z=f[17]}
            end
        end
    end

    if count < 2 then
        return nil, "Recorded route needs at least two frames."
    end
    local duration = frames[count][1] - frames[1][1]
    if duration < 100 then
        return nil, "Recorded route is too short."
    end
    local result = {frames=frames, duration=duration, rhino=rhino, aircraft=aircraft, shots=shots}
    if aircraft then
        local rockets, lastGun = {}, -100
        for row in eventData:gmatch("[^;]+") do
            local v = {}
            for field in (row..","):gmatch("([^,]*),") do
                local n = tonumber(field)
                if not isFinite(n) or #v >= 9 then return nil, "Invalid aircraft event." end
                v[#v+1] = n
            end
            local t,k,x,y,z,l,sx,sy,sz = unpack(v)
            if (#v ~= 5 and #v ~= 9) or t%1 ~= 0 or t < 0 or t > duration
                or (#shots>0 and t < shots[#shots].time) then return nil, "Invalid aircraft shot time." end
            local px,py,pz = C.sample(result,l or t)
            if k == 0 then
                if l or not C.gunInterval[aircraft] or t-lastGun < 40 or
                    (px-x)^2+(py-y)^2+(pz-z)^2 > 400^2 then return nil, "Invalid gun shot." end
                lastGun = t
            else
                if aircraft == C.SEA_SPARROW or (k~=2 and k~=3) or not l or l%1~=0 or l<0 or l>t
                    or t-l>15000 or (sx-px)^2+(sy-py)^2+(sz-pz)^2>60^2
                    or (sx-x)^2+(sy-y)^2+(sz-z)^2>2000^2
                    or (#rockets>=4 and t-rockets[#rockets-3]<250) then return nil,"Invalid rocket." end
                rockets[#rockets+1]=t
            end
            shots[#shots+1]={time=t,kind=k,x=x,y=y,z=z,launch=l,sx=sx,sy=sy,sz=sz}
        end
    end
    return result
end

function C.validate(data, model)
    local decoded, err = C.decode(data)
    if not decoded then return false, err or "Empty recorded route." end
    if decoded.aircraft and model and decoded.aircraft ~= tonumber(model) then return false,"Aircraft model mismatch." end
    if decoded.rhino and model and tonumber(model) ~= C.RHINO then
        return false, "Rhino recordings require vehicle model 432."
    end
    return true, decoded
end

-- Summarize a recorded route for editor UI / Stats / 3D previews.
function C.info(data)
    local decoded = type(data) == "table" and data or C.decode(data)
    if not decoded then return nil end
    local frames = decoded.frames
    local dist = 0
    for i = 2, #frames do
        local a, b = frames[i - 1], frames[i]
        local dx, dy, dz = b[2] - a[2], b[3] - a[3], b[4] - a[4]
        dist = dist + math.sqrt(dx * dx + dy * dy + dz * dz)
    end
    return {
        shots = decoded.shots and #decoded.shots or 0,
        frames = #frames,
        duration = decoded.duration / 1000,
        distance = dist,
        start = frames[1],
        finish = frames[#frames],
    }
end

-- Build a compact 3-point drivePath summary ("start;mid;end") for compatibility with
-- server.lua route triggers, checkMission, and Go-to-objective positioning.
-- A tiny sub-centimeter hash tag on the middle Z uniquely identifies this recording.
function C.summaryWaypoints(recString)
    local decoded = C.decode(recString)
    if not decoded then return "" end
    local frames = decoded.frames
    local n = #frames
    local f1 = frames[1]
    local f2 = frames[math.max(1, math.floor((n + 1) / 2))]
    local f3 = frames[n]

    local x1, y1, z1 = f1[2], f1[3], f1[4]
    local x2, y2, z2 = f2[2], f2[3], f2[4]
    local x3, y3, z3 = f3[2], f3[3], f3[4]

    -- Ensure middle point is at least 0.5m from start so distinct-point checks always pass
    if (x2 - x1) ^ 2 + (y2 - y1) ^ 2 < 0.25 then
        x2 = clamp(x1 + 0.6, -7999, 7999)
    end
    if (x3 - x2) ^ 2 + (y3 - y2) ^ 2 < 0.25 then
        y3 = clamp(y2 + 0.6, -7999, 7999)
    end

    local tag = ((hashString(recString) % 997) + 1) * 0.00001
    local z2Tagged = clamp(z2 + tag, -999, 7999)
    return ("%.2f,%.2f,%.2f;%.2f,%.2f,%.5f;%.2f,%.2f,%.2f"):format(
        x1, y1, z1, x2, y2, z2Tagged, x3, y3, z3
    )
end

-- Clamped Cubic Hermite interpolation for a single coordinate axis.
local function hermite(p0, p1, v0, v1, dtSec, u)
    local delta = p1 - p0
    local maxSlope = math.abs(delta) * 2.5 + 0.5
    local m0 = clamp(v0 * 50 * dtSec, -maxSlope, maxSlope)
    local m1 = clamp(v1 * 50 * dtSec, -maxSlope, maxSlope)
    local u2 = u * u
    local u3 = u2 * u
    local h00 = 2 * u3 - 3 * u2 + 1
    local h10 = u3 - 2 * u2 + u
    local h01 = -2 * u3 + 3 * u2
    local h11 = u3 - u2
    return h00 * p0 + h10 * m0 + h01 * p1 + h11 * m1
end

-- Sample the recording at elapsed milliseconds `timeMs`.
-- Returns: x, y, z, rx, ry, rz, vx, vy, vz, steer, flags, nextCursor, optional turret yaw and pitch
function C.sample(decoded, timeMs, cursor)
    local frames = decoded.frames
    local n = #frames
    local t0 = frames[1][1]
    local target = t0 + clamp(timeMs, 0, decoded.duration)

    if target <= frames[1][1] then
        local f = frames[1]
        return f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], 1, f[13], f[14]
    end
    if target >= frames[n][1] then
        local f = frames[n]
        return f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], n - 1, f[13], f[14]
    end

    local idx = cursor
    if not idx or idx < 1 or idx >= n or frames[idx][1] > target then
        local lo, hi = 1, n - 1
        while lo <= hi do
            local mid = math.floor((lo + hi) / 2)
            if frames[mid][1] <= target and frames[mid + 1][1] >= target then
                idx = mid
                break
            elseif frames[mid][1] < target then
                lo = mid + 1
            else
                hi = mid - 1
            end
        end
        idx = idx or 1
    else
        while idx < n - 1 and frames[idx + 1][1] < target do
            idx = idx + 1
        end
    end

    local a, b = frames[idx], frames[idx + 1]
    local span = b[1] - a[1]
    local u = span > 0 and clamp((target - a[1]) / span, 0, 1) or 0
    local dtSec = span / 1000

    local x = hermite(a[2], b[2], a[8], b[8], dtSec, u)
    local y = hermite(a[3], b[3], a[9], b[9], dtSec, u)
    local z = hermite(a[4], b[4], a[10], b[10], dtSec, u)

    local rx = C.lerpAngle(a[5], b[5], u)
    local ry = C.lerpAngle(a[6], b[6], u)
    local rz = C.lerpAngle(a[7], b[7], u)

    local vx = C.lerp(a[8], b[8], u)
    local vy = C.lerp(a[9], b[9], u)
    local vz = C.lerp(a[10], b[10], u)
    local steer = C.lerp(a[11], b[11], u)
    local flags = u < 0.5 and a[12] or b[12]

    local yaw, pitch
    if decoded.aircraft then
        yaw = math.floor(C.lerp(a[13], b[13], u)+0.5)
    elseif decoded.rhino then
        local pi = math.pi
        local delta = (b[13] - a[13] + pi) % (2 * pi) - pi
        yaw = (a[13] + u * delta + pi) % (2 * pi) - pi
        pitch = C.lerp(a[14], b[14], u)
    end
    return x, y, z, rx, ry, rz, vx, vy, vz, steer, flags, idx, yaw, pitch
end

-------------------------------------------------------------------------------
-- Automatic runtime patching of DyomOptions (options.lua needs zero edits)
-------------------------------------------------------------------------------
local D = DyomOptions
if D then
    local routeScaleField = {
        key = "routeScale",
        label = "Playback speed (%)",
        default = 100,
        min = 25,
        max = 200,
    }
    local routeRecField = {
        key = "routeRec",
        label = "Recorded route",
        default = "",
        length = C.MAX_STRING_LEN,
        hidden = true,
    }

    local driverSkinField = { key = "driverSkin", label = "Route driver skin", default = 7, min = 0, max = 312 }
    local driverHiddenField = { key = "driverHidden", label = "Hide route driver", default = false }

    local function injectCarrecFields(list)
        local hasScale, hasRec, hasSkin, hasHidden = false, false, false, false
        local driveIdx = nil
        for i, field in ipairs(list) do
            if field.key == "routeScale" then hasScale = true end
            if field.key == "routeRec" then hasRec = true end
            if field.key == "driverSkin" then hasSkin = true end
            if field.key == "driverHidden" then hasHidden = true end
            if field.key == "routeSpeed" then field.label = "Legacy speed (km/h)" end
            if field.key == "drivePath" then driveIdx = i end
        end
        -- Insert before drivePath so D.inspector("vehicleRoute") still pops drivePath
        local pos = driveIdx or (#list + 1)
        if not hasScale then
            table.insert(list, pos, routeScaleField)
            pos = pos + 1
        end
        if not hasSkin then
            table.insert(list, pos, driverSkinField)
            pos = pos + 1
        end
        if not hasHidden then
            table.insert(list, pos, driverHiddenField)
            pos = pos + 1
        end
        if not hasRec then
            table.insert(list, pos, routeRecField)
        end
        return list
    end

    if type(D.vehicles) == "table" then
        injectCarrecFields(D.vehicles)
    end

    -- A step right after a loop never comes by itself: it needs an objective. Returns the step's number, or nil.
    function D.vehicleStepBlocked(car,actions)
        local loops = (car.drivePath or "") ~= "" and car.routeLoop
        for i,step in ipairs(actions or {}) do
            if loops and (step.objective or 0) == 0 then return i end
            loops = step.kind == "drive" and step.routeLoop
        end
    end

    -- the sequence of a vehicle, checked field by field (car = the vehicle's row)
    function D.readVehicleActions(actions,car)
        local result,reason = D.readActorActions(actions,D.vehicleActionFields)
        if not result then return nil,reason end
        for i,step in ipairs(result) do
            if step.kind == "drive" then
                if step.routeRec == "" then return nil,("Draw or record the route of step %d."):format(i) end
                if not C.canRecordModel(car.model) then return nil,"This vehicle does not support recorded routes." end
                local ok,err = C.validate(step.routeRec,car.model)
                if not ok then return nil,("Step %d has an invalid route (%s)."):format(i,err or "invalid") end
                step.drivePath = C.summaryWaypoints(step.routeRec)
            end
        end
        local blocked = D.vehicleStepBlocked(car,result)
        if blocked then return nil,("Step %d needs an objective to start at, because the route before it loops."):format(blocked) end
        return result
    end

    D.canDriveRoute = function(vehicle)
        return C.canRecordModel(vehicle)
    end

    if type(D.objective) == "function" then
        local origObjective = D.objective
        D.objective = function(kind)
            local list = origObjective(kind)
            if kind == "vehicleRoute" and type(list) == "table" then
                injectCarrecFields(list)
            end
            return list
        end
    end

    if type(D.checkMission) == "function" then
        local origCheckMission = D.checkMission
        D.checkMission = function(m)
            if type(m) == "table" then
                for index, vehicle in ipairs(m.vehicles or {}) do
                    if type(vehicle) == "table" and vehicle.routeRec and vehicle.routeRec ~= "" then
                        if not C.canRecordModel(vehicle.model) then
                            return false, ("Vehicle ID %d does not support recorded routes."):format(index)
                        end
                        local ok, err = C.validate(vehicle.routeRec, vehicle.model)
                        if not ok then
                            return false, ("Vehicle ID %d has an invalid recorded route (%s)."):format(index, err or "invalid")
                        end
                        if not vehicle.drivePath or vehicle.drivePath == "" then
                            vehicle.drivePath = C.summaryWaypoints(vehicle.routeRec)
                        end
                    end
                end
                for index, o in ipairs(m.objectives or {}) do
                    if type(o) == "table" and o.type == "vehicleRoute" and o.routeAction == "drive"
                        and o.routeRec and o.routeRec ~= "" then
                        local car = m.vehicles and m.vehicles[o.target]
                        if car and not C.canRecordModel(car.model) then
                            return false, ("Objective #%d. Vehicle does not support recorded routes."):format(index)
                        end
                        local ok, err = C.validate(o.routeRec, car and car.model)
                        if not ok then
                            return false, ("Objective #%d. Invalid recorded route (%s)."):format(index, err or "invalid")
                        end
                        if not o.drivePath or o.drivePath == "" then
                            o.drivePath = C.summaryWaypoints(o.routeRec)
                        end
                    end
                end
            end

            local ok, reason = origCheckMission(m)
            if ok and type(C._onMissionValidated) == "function" then
                C._onMissionValidated(m)
            end
            return ok, reason
        end
    end
end
