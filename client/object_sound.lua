-- Sound objects (client): 3D sounds played by placed Sound objects while they are active.
-- The server tells every participant when a sound object spawns (dyom:soundSet) and when it hides (dyom:soundClear).
local A = DyomAudio
local active = {}   -- [id] = {handle=, interior=}

addEvent("dyom:soundSet",true)
addEvent("dyom:soundClear",true)
addEvent("dyom:started",true)
addEvent("dyom:ended",true)

local function remove(id)
    local entry = active[id]
    if entry then A.stop(entry.handle) end
    active[id] = nil
end

local function clearAll()
    for id in pairs(active) do remove(id) end
end

addEventHandler("dyom:soundSet",resourceRoot,function(id,url,volume,x,y,z,radius,loop,interior)
    remove(id)
    local handle = A.open({url = url,volume = volume,loop = loop == true,x = x,y = y,z = z,radius = radius,interior = interior or 0,silenced = (interior or 0) ~= getElementInterior(localPlayer),onFail = function(reason)
        active[id] = nil
        outputChatBox(("[Audio] Sound object %d could not be played (%s)."):format(id,tostring(reason)),255,170,90)
    end})
    if handle then active[id] = {handle = handle,interior = interior or 0} end
end)
addEventHandler("dyom:soundClear",resourceRoot,remove)

-- a sound in another interior is not heard
local function updateInterior(interior)
    for _,entry in pairs(active) do A.setSilenced(entry.handle,entry.interior ~= interior) end
end
-- Switch sources at black instead of waiting up to 500 ms for the poll.
addEventHandler("dyom:doorLanding",resourceRoot,function(_,_,_,interior)
    updateInterior(interior)
end)
setTimer(function() updateInterior(getElementInterior(localPlayer)) end,500,0)

addEventHandler("dyom:started",resourceRoot,clearAll)
addEventHandler("dyom:ended",resourceRoot,clearAll)
addEventHandler("onClientResourceStop",resourceRoot,clearAll)
