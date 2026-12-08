-- A ped attached to a vehicle keeps its own world heading when the vehicle turns. Actors glued to a vehicle
-- (actor option "Glue to vehicle") are therefore turned every frame to the vehicle's heading plus their glue rotation.
addEventHandler("onClientPreRender",root,function()
    for _,ped in ipairs(getElementsByType("ped",root,true)) do
        local glue = getElementData(ped,"dyom:glued")
        if type(glue) == "table" and isElement(glue.vehicle) and not isPedDead(ped) then
            local m = getElementMatrix(glue.vehicle)
            if m then
                local heading = (math.deg(math.atan2(-m[2][1],m[2][2]))+(glue.rz or 0))%360
                setElementRotation(ped,0,0,heading,"default",true)
            end
        end
    end
end)
