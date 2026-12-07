-- Security cameras (server): installs and disables cameras, applies the result when a client reports a sighting.

local C = DyomCameras

local function eachMission(client,id,fn)
    local core = DyomCore
    if not core then return end
    for _,s in pairs(core.running) do
        if (s.player == client or core.active(s,client)) and s.cameras and s.cameras[id]
            and not s.failed and not s.done then
            return fn(s)
        end
    end
end

function C.objective(s,o)
    s.cameras = s.cameras or {}
    local id = tonumber(o.cameraId) or 1
    if o.type == "securityCameraOff" then
        s.cameras[id] = nil
        triggerClientEvent(DyomCore.audience(s),"dyom:cameraSet",resourceRoot,id,false)
        return
    end
    local def = {id=id,x=o.x,y=o.y,z=o.z,rot=o.rot or 0,interior=o.interior or -1,range=o.range,
        coneAngle=o.coneAngle,pitch=o.pitch,sweepAngle=o.sweepAngle,sweepSeconds=o.sweepSeconds,
        spotSeconds=o.spotSeconds,onSpotted=o.onSpotted,alarmRadius=o.alarmRadius,alarmSeconds=o.alarmSeconds}
    if def.interior < 0 then def.interior = s.m.start.int or 0 end
    s.cameras[id] = def
    triggerClientEvent(DyomCore.audience(s),"dyom:cameraSet",resourceRoot,id,def)
end

function C.stop(s)
    if not s.cameras then return end
    s.cameras = nil
    local ok,audience = pcall(DyomCore.audience,s)
    if ok and audience then triggerClientEvent(audience,"dyom:cameraClear",resourceRoot) end
end

addEvent("dyom:cameraSpotted",true)
addEventHandler("dyom:cameraSpotted",resourceRoot,function(id)
    if source ~= resourceRoot or not client or type(id) ~= "number" then return end
    eachMission(client,id,function(s)
        local def = s.cameras[id]
        if def.onSpotted == "alarm" then
            local radius = def.alarmRadius or 60
            local seconds = def.alarmSeconds or 20
            s.alarmCounter = (s.alarmCounter or 0)+1
            for _,actor in pairs(s.peds) do
                if isElement(actor) and not isPedDead(actor) then
                    local data = getElementData(actor,"dyom:group")
                    if data and DyomOptions.enemy(data) then
                        local x,y,z = getElementPosition(actor)
                        if getDistanceBetweenPoints3D(x,y,z,def.x,def.y,def.z) <= radius then
                            DyomCore.alert(s,actor)
                            setElementData(actor,"dyom:alarm",{n=s.alarmCounter,seconds=seconds,radius=radius,
                                x=def.x,y=def.y,z=def.z},true,"deny")
                        end
                    end
                end
            end
            outputChatBox("Security camera "..id.." raised the alarm!",s.player,255,120,60)
        else
            DyomCore.fail(s,"Spotted by a security camera.")
        end
    end)
end)
