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

C.HEADER = "cr1|"
C.SAMPLE_MS = 100
C.MAX_FRAMES = 1200       -- up to 2 minutes at 10 Hz
C.MAX_DURATION_MS = 180000
C.MAX_STRING_LEN = 90000  -- safely fits multiple recordings within 1 MB mission JSON cap

C.FLAG_ACCEL = 1
C.FLAG_BRAKE = 2
C.FLAG_HANDBRAKE = 4
C.FLAG_HORN = 8
C.FLAG_GEAR_UP = 16     -- planes: landing gear retracted

-- Sentinel coordinates returned by server-side D.waypoints() for carrec routes
-- so server.lua's legacy 100ms waypoint timer never completes/cancels them early.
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
-- Frame fields: {t, x, y, z, rx, ry, rz, vx, vy, vz, steer, flags}
function C.encode(frames)
    if type(frames) ~= "table" or #frames < 2 then return nil, "Record at least two frames." end
    if #frames > C.MAX_FRAMES then return nil, "Recording exceeds frame limit." end
    local parts = {}
    local prevT = -1
    for i = 1, #frames do
        local f = frames[i]
        local t = math.max(0, math.floor((tonumber(f[1]) or 0) + 0.5))
        if t < prevT then t = prevT end
        prevT = t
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
    local encoded = C.HEADER .. table.concat(parts, ";")
    if #encoded > C.MAX_STRING_LEN then
        return nil, "Recording is too large to save."
    end
    return encoded
end

-- Decode a carrec string into {frames = {...}, duration = ms}.
-- Returns nil, reason on invalid input (or nil, nil if empty string).
function C.decode(data)
    if data == nil or data == "" then return nil, nil end
    if type(data) ~= "string" then return nil, "Invalid recorded route format." end
    if #data > C.MAX_STRING_LEN then return nil, "Recorded route exceeds maximum size." end
    if data:sub(1, #C.HEADER) ~= C.HEADER then
        return nil, "Unsupported recorded route header."
    end

    local body = data:sub(#C.HEADER + 1)
    if body == "" then return nil, "Recorded route has no frames." end

    local frames = {}
    local prevT = -1
    local count = 0
    for token in (body .. ";"):gmatch("(.-);") do
        if token ~= "" then
            count = count + 1
            if count > C.MAX_FRAMES then
                return nil, "Recorded route has too many frames."
            end
            local t, x, y, z, rx, ry, rz, vx, vy, vz, s, fl = token:match(
                "^([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+)$"
            )
            t, x, y, z = tonumber(t), tonumber(x), tonumber(y), tonumber(z)
            rx, ry, rz = tonumber(rx), tonumber(ry), tonumber(rz)
            vx, vy, vz = tonumber(vx), tonumber(vy), tonumber(vz)
            s, fl = tonumber(s), tonumber(fl)
            if not (isFinite(t) and isFinite(x) and isFinite(y) and isFinite(z)
                and isFinite(rx) and isFinite(ry) and isFinite(rz)
                and isFinite(vx) and isFinite(vy) and isFinite(vz)
                and isFinite(s) and isFinite(fl)) then
                return nil, "Recorded route contains invalid numbers."
            end
            if t < 0 or t < prevT or t > C.MAX_DURATION_MS then
                return nil, "Recorded route timestamps are invalid."
            end
            if math.abs(x) > 8000 or math.abs(y) > 8000 or z < -1000 or z > 8000 then
                return nil, "Recorded route coordinates are out of bounds."
            end
            prevT = t
            frames[count] = {
                t, x, y, z,
                rx % 360, ry % 360, rz % 360,
                clamp(vx, -10, 10), clamp(vy, -10, 10), clamp(vz, -10, 10),
                clamp(s, -1, 1), clamp(math.floor(fl), 0, 63)
            }
        end
    end

    if count < 2 then
        return nil, "Recorded route needs at least two frames."
    end
    local duration = frames[count][1] - frames[1][1]
    if duration < 100 then
        return nil, "Recorded route is too short."
    end
    return { frames = frames, duration = duration }
end

function C.validate(data)
    local decoded, err = C.decode(data)
    if not decoded then return false, err or "Empty recorded route." end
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
-- Returns: x, y, z, rx, ry, rz, vx, vy, vz, steer, flags, nextCursor
function C.sample(decoded, timeMs, cursor)
    local frames = decoded.frames
    local n = #frames
    local t0 = frames[1][1]
    local target = t0 + clamp(timeMs, 0, decoded.duration)

    if target <= frames[1][1] then
        local f = frames[1]
        return f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], 1
    end
    if target >= frames[n][1] then
        local f = frames[n]
        return f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[12], n - 1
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

    return x, y, z, rx, ry, rz, vx, vy, vz, steer, flags, idx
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
                        local ok, err = C.validate(vehicle.routeRec)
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
                        local ok, err = C.validate(o.routeRec)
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
