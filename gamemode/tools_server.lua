-- Tools belong to one private editor or one explicit solo draft test. A saved
-- mission launched from the editor also reserves a dimension, but is not a test.
local G,C=DyomGame,DyomCore
local states={}
local skins={}
for _,id in ipairs(getValidPedModels()) do skins[id]=true end

local function setToolSkin(p,skin)
    setElementModel(p,skin)
    if skin==0 then
        local top=getPedClothes(p,0)
        if not top or top:lower()=="vestblack" then addPedClothes(p,"vest","vest",0) end
    end
end

local function removeVehicle(p,state)
    local car=state.car
    state.car=nil
    if not isElement(car) then return end
    if isElement(p) and getPedOccupiedVehicle(p)==car then removePedFromVehicle(p) end
    destroyElement(car)
end

function G.clearTools(p,leaving)
    local t=states[p]
    if not t then return end
    removeVehicle(p,t)
    if t.preview then DyomTraffic.editorPreview(p,false); G.trafficWorld(p,false) end
    if leaving then
        if isElement(p) then
            if t.jetpack then setPedWearingJetpack(p,false) end
            if t.skin then setToolSkin(p,t.skin) end
            if t.health and not isPedDead(p) then setElementHealth(p,t.health) end
        end
        states[p]=nil
    else
        t.preview,t.last=nil,nil
    end
end

-- the designer moves to another world: the tool car comes along
function G.moveTools(p,dim)
    local t=states[p]
    if t and isElement(t.car) then setElementDimension(t.car,dim) end
end

function G.toolVehicle(p)
    local t=states[p]
    return t and isElement(t.car) and getPedOccupiedVehicle(p)==t.car
end

local function between(n,a,b)
    return type(n)=="number" and n>=a and n<=b
end

local function debugElements(p,s)
    local refs={peds=s.peds,vehicles=s.vehs,objects={}}
    for id in ipairs(DyomObjects.getMissionObjects(s.m) or {}) do
        local entry=DyomObjects.runEntry(p,id)
        if entry then refs.objects[id]=entry.el end
    end
    triggerClientEvent(p,"dyom:toolElements",resourceRoot,s.dim,refs)
end

addEvent("dyom:tool",true)
G.on("dyom:tool",resourceRoot,function(dim,action,a,b,c,int)
    local p=client
    if not G.authorized(p) or isPedDead(p) or dim~=getElementDimension(p) then return end
    local s=C.running[p]
    if s then
        if not s.draftTest or s.dim~=dim or s.pendingAssets or s.failed or s.done or #s.members>0 then return end
    elseif not G.ownsEditor(p,dim) or C.occupied(p) then return end

    local t=states[p] or {}
    states[p]=t
    if action=="elements" and s then
        local now=getTickCount()
        if t.inspect and (now-t.inspect)%4294967296<250 then return end
        t.inspect=now
        return debugElements(p,s)
    end
    if action=="skip" or action=="restart" then
        if not s or a~=s.idx or not s.m.objectives[s.idx] then return end
        if action=="skip" then s.m.skipped=true; C.advance(p)
        else C.start(p,s.m,false,nil,nil,nil,s.idx,s.package,true) end
        return
    end
    if action=="heal" then
        if not s then t.health=t.health or getElementHealth(p) end
        setElementHealth(p,math.max(100,getElementHealth(p)))
    elseif action=="skin" and skins[a] then
        if not s then t.skin=t.skin or getElementModel(p) end
        setToolSkin(p,a)
    elseif action=="traffic" and type(a)=="boolean" then
        if s then DyomTraffic.testEnabled(p,a)
        else
            if a and G.sharedWorld(p) then
                G.trafficWorld(p,true)
                outputChatBox("[Editor] Traffic is previewed in a private world. Switch it off to return to the others.",p,120,220,255)
            end
            DyomTraffic.editorPreview(p,a); t.preview=a
            if not a then G.trafficWorld(p,false) end
        end
    elseif action=="remove" then
        removeVehicle(p,t)
    elseif action=="repair" or action=="flip" then
        local v=getPedOccupiedVehicle(p) or t.car
        if not isElement(v) or getElementDimension(v)~=dim or (v~=t.car and not s) then return end
        if action=="repair" then fixVehicle(v)
        else
            local x,y,z=getElementPosition(v)
            local _,_,rz=getElementRotation(v)
            setElementRotation(v,0,0,rz)
            setElementPosition(v,x,y,z+1)
        end
    elseif isPedInVehicle(p) then return
    elseif action=="vehicle" and between(a,400,611) and a%1==0 then
        local now=getTickCount()
        if t.spawn and (now-t.spawn)%4294967296<1000 then return end
        t.spawn=now
        local x,y,z=getElementPosition(p)
        local rot=getPedRotation(p)
        local r=math.rad(rot)
        local v=createVehicle(a,x-5*math.sin(r),y+5*math.cos(r),z+0.6,0,0,rot)
        if not v then return end
        removeVehicle(p,t)
        t.car=v
        setElementInterior(v,getElementInterior(p))
        setElementDimension(v,dim)
    elseif action=="jetpack" then
        if not s then t.jetpack=true end
        setPedWearingJetpack(p,not isPedWearingJetpack(p))
    elseif action=="teleport" or action=="back" then
        if action=="back" and t.last then a,b,c,int=unpack(t.last) end
        if not (between(a,-8000,8000) and between(b,-8000,8000) and between(c,-1000,8000)
            and between(int,0,255) and int%1==0) then return end
        local x,y,z=getElementPosition(p)
        t.last={x,y,z,getElementInterior(p)}
        setElementInterior(p,int)
        setElementPosition(p,a,b,c)
        setElementVelocity(p,0,0,0)
    end
end)

addEventHandler("onPlayerQuit",root,function() G.clearTools(source,true) end)
addEventHandler("onResourceStop",resourceRoot,function()
    for p in pairs(states) do G.clearTools(p,true) end
end,true,"low")
