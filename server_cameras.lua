-- Security cameras (server): cameras are placed map objects with a `camera` table (objects.lua).
-- server_objects.lua calls install/remove when an object's spawn/hide stage is reached; this file applies the
-- result when a client reports a sighting.

local C = DyomCameras

local function missionOf(objectSession)
    local core = DyomCore
    return core and objectSession and core.running[objectSession.host] or nil
end

function C.install(objectSession,id,spec)
    local mission = missionOf(objectSession)
    if not mission or not spec.camera then return end
    mission.cameras = mission.cameras or {}
    local def = {id=id,x=spec.x,y=spec.y,z=spec.z,rot=spec.rz,interior=spec.interior}
    for key,value in pairs(spec.camera) do def[key] = value end
    if not def.interior or def.interior < 0 then def.interior = mission.m.start.int or 0 end
    if mission.cameras[id] and isElement(mission.cameras[id].object) then destroyElement(mission.cameras[id].object) end
    -- the camera body is a server object, so every co-op player sees the same camera, and the sweep
    -- starts from the same moment for everyone (clients get the time elapsed since it was installed)
    local object = createObject(C.MODEL,def.x,def.y,def.z,-(def.pitch or 0),0,def.rot or 0)
    if object then
        setElementCollisionsEnabled(object,false)
        setElementInterior(object,def.interior)
        setElementDimension(object,mission.dim or 0)
    end
    def.object,def.installedAt = object,getTickCount()
    mission.cameras[id] = def
    triggerClientEvent(DyomCore.audience(mission),"dyom:cameraSet",resourceRoot,id,def,0)
end

function C.remove(objectSession,id)
    local mission = missionOf(objectSession)
    if not mission or not mission.cameras or not mission.cameras[id] then return end
    if isElement(mission.cameras[id].object) then destroyElement(mission.cameras[id].object) end
    mission.cameras[id] = nil
    triggerClientEvent(DyomCore.audience(mission),"dyom:cameraSet",resourceRoot,id,false)
end

-- co-op rejoin: the cameras already in place, at their current point of the sweep
function C.syncPlayer(mission, player)
    if not mission.cameras then return end
    local now = getTickCount()
    for id, def in pairs(mission.cameras) do
        triggerClientEvent(player, "dyom:cameraSet", resourceRoot, id, def, now - (def.installedAt or now))
    end
end

function C.stop(mission)
    if not mission.cameras then return end
    for _,def in pairs(mission.cameras) do
        if isElement(def.object) then destroyElement(def.object) end
    end
    mission.cameras = nil
    local ok,audience = pcall(DyomCore.audience,mission)
    if ok and audience then triggerClientEvent(audience,"dyom:cameraClear",resourceRoot) end
end

addEvent("dyom:cameraSpotted",true)
addEventHandler("dyom:cameraSpotted",resourceRoot,function(id)
    if source ~= resourceRoot or not client or type(id) ~= "number" or not DyomCore then return end
    for _,s in pairs(DyomCore.running) do
        local def = s.cameras and s.cameras[id]
        if def and (s.player == client or DyomCore.active(s,client)) and not s.failed and not s.done then
            if def.onSpotted == "alarm" then
                local radius,seconds = def.alarmRadius or 60,def.alarmSeconds or 20
                s.alarmCounter = (s.alarmCounter or 0)+1
                for _,actor in pairs(s.peds) do
                    if isElement(actor) and not isPedDead(actor) then
                        local group = getElementData(actor,"dyom:group")
                        if group and DyomOptions.enemy(group) then
                            local x,y,z = getElementPosition(actor)
                            if getDistanceBetweenPoints3D(x,y,z,def.x,def.y,def.z) <= radius then
                                DyomCore.alert(s,actor)
                                setElementData(actor,"dyom:alarm",{n=s.alarmCounter,seconds=seconds,radius=radius},true,"deny")
                            end
                        end
                    end
                end
                outputChatBox("A security camera raised the alarm!",DyomCore.audience(s),255,120,60)
                -- the camera rests for everyone, not only for the player it saw
                triggerClientEvent(DyomCore.audience(s),"dyom:cameraCooldown",resourceRoot,id,seconds*1000)
            else
                DyomCore.fail(s,"Spotted by a security camera.")
            end
            return
        end
    end
end)
