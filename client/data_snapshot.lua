-- Mission element data reaches only the players of that mission (server/server_data.lua). A partner who joins
-- a running mission gets the current values in one event; they are applied locally here, so getElementData and
-- onClientElementDataChange work exactly as for synced data. A partner who leaves gets their copy cleared.
addEvent("dyom:dataSnapshot", true)
addEventHandler("dyom:dataSnapshot", resourceRoot, function(rows)
    if type(rows) ~= "table" then return end
    for _, row in ipairs(rows) do
        local el, key, value = row[1], row[2], row[3]
        if isElement(el) and type(key) == "string" and value ~= nil then setElementData(el, key, value, false) end
    end
end)

addEvent("dyom:dataClear", true)
addEventHandler("dyom:dataClear", resourceRoot, function(rows)
    if type(rows) ~= "table" then return end
    for _, row in ipairs(rows) do
        local el, key = row[1], row[2]
        if isElement(el) and type(key) == "string" and getElementData(el, key) ~= false then
            setElementData(el, key, false, false)
        end
    end
end)
