-- Free-camera "Draw route" for vehicles: place route points anywhere (also in the air), set the yaw / pitch / roll of
-- points, adjust the speed and watch a ghost vehicle drive the exact route. The points are turned into a robotic
-- carrec recording (carrec_build.lua), so the vehicle follows the route precisely, as a recorded route does.
DyomVehicleDraw = {}
local V = DyomVehicleDraw
local C = DyomCarrec
local D = DyomOptions

local MAX_POINTS = 60

local function say(text) outputChatBox("[Vehicle Route] "..text,120,220,255) end

-- "x:y:z[:rx:ry:rz];..." <-> points
function V.encodePoints(points)
    local parts = {}
    for i,p in ipairs(points) do
        local text = ("%.2f:%.2f:%.2f"):format(p[1],p[2],p[3])
        if p[4] then text = text..(":%.1f:%.1f:%.1f"):format(p[4],p[5] or 0,p[6] or 0) end
        parts[i] = text
    end
    return table.concat(parts,";")
end

function V.decodePoints(text)
    local points = {}
    for token in (tostring(text or "")..";"):gmatch("(.-);") do
        if token ~= "" then
            local numbers = {}
            for number in token:gmatch("[^:]+") do numbers[#numbers+1] = tonumber(number) end
            if #numbers >= 3 then
                local p = {numbers[1],numbers[2],numbers[3]}
                if #numbers >= 6 then p[4],p[5],p[6] = numbers[4],numbers[5],numbers[6] end
                points[#points+1] = p
            end
        end
    end
    return points
end

-- points of an existing route: saved points, else the waypoints of an old (driver steered) route
local function currentPoints(owner)
    local points = V.decodePoints(owner.routePoints)
    if #points == 0 and (owner.routeRec or "") == "" and (owner.drivePath or "") ~= "" then
        for _,p in ipairs(D.waypoints(owner.drivePath) or {}) do points[#points+1] = {p[1],p[2],p[3]} end
    end
    return points
end

-- owner: the row that stores the route (a vehicle, or a Drive route objective); car: the vehicle row it drives
-- onDone(changes or nil): changes = fields to store in owner
function V.draw(owner,car,label,onDone)
    if DyomObjectRoute.active() then return false end
    local start = {x=car.x,y=car.y,z=car.z,rz=car.rot or 0}
    local obj = {model=car.model,x=car.x,y=car.y,z=car.z,rx=0,ry=0,rz=car.rot or 0,interior=car.interior}
    local move = {mode=(owner.routeLoop and "loop" or "once"),speedKmh=tonumber(owner.routeSpeed) or 30}
    local function builder(points,mv)
        return C.buildRoute(start,points,{speed=(mv.speedKmh or 30)/3.6,loop=mv.mode ~= "once"})
    end
    return DyomObjectRoute.start(obj,currentPoints(owner),move,function(points,settings)
        if not points then return onDone(nil) end
        if #points == 0 then return onDone(nil) end
        local loop = settings.mode ~= "once"
        local encoded,duration = C.encodeRoute(start,points,{speed=(settings.speedKmh or 30)/3.6,loop=loop})
        if not encoded then
            say(duration or "The route could not be saved.")
            return onDone(nil)
        end
        say(("Route saved: %.1f s at %d km/h."):format(duration/1000,math.floor((settings.speedKmh or 30)+0.5)))
        onDone({
            routePoints = V.encodePoints(points),
            routeRec = encoded,
            drivePath = C.summaryWaypoints(encoded),
            routeSpeed = math.floor((settings.speedKmh or 30)+0.5),
            routeLoop = loop,
            routeScale = 100,
        },label)
    end,{vehicle=true,boat=getVehicleType and getVehicleType(car.model) == "Boat",builder=builder,
        title=label or "Vehicle route",maxPoints=MAX_POINTS})
end
