-- Mounted gunner view: the player stands on a vehicle (glued by the server) and aims in first person with a
-- centre crosshair, limited to an arc around the mounting direction (for example 180 degrees).
local sw,sh = guiGetScreenSize()
local state
local mouseDelay = 0
local BLOCKED = {"forwards","backwards","left","right","jump","sprint","enter_exit","crouch","walk","next_weapon","previous_weapon","aim_weapon","action","change_camera"}

local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end

local function stop()
    if not state then return end
    local previous = state
    state = nil
    for _,control in ipairs(BLOCKED) do toggleControl(control,true) end
    setPedControlState(localPlayer,"aim_weapon",false)
    setPedControlState(localPlayer,"fire",false)
    setCameraTarget(localPlayer)
    showCursor(previous.cursor)
    setPlayerHudComponentVisible("crosshair",true)
end

-- direction of the view in world space: yaw / pitch are relative to the vehicle
local function viewDirection()
    local vehicle = state.vehicle
    local a,p = math.rad(state.base+state.yaw),math.rad(state.pitch)
    local lx,ly,lz = -math.sin(a)*math.cos(p),math.cos(a)*math.cos(p),math.sin(p)
    local m = getElementMatrix(vehicle)
    if not m then return lx,ly,lz end
    return lx*m[1][1]+ly*m[2][1]+lz*m[3][1],lx*m[1][2]+ly*m[2][2]+lz*m[3][2],lx*m[1][3]+ly*m[2][3]+lz*m[3][3]
end

addEvent("dyom:gunner",true)
addEventHandler("dyom:gunner",resourceRoot,function(vehicle,arc,base)
    stop()
    if not isElement(vehicle) then return end
    state = {vehicle=vehicle,arc=clamp(tonumber(arc) or 180,10,360),base=tonumber(base) or 0,yaw=0,pitch=0,sent=0,sentAt=0,
        cursor=isCursorShowing()}
    mouseDelay = 5
    showCursor(false)
    for _,control in ipairs(BLOCKED) do toggleControl(control,false) end
    setPlayerHudComponentVisible("crosshair",false)
end)

addEvent("dyom:gunnerEnd",true)
addEventHandler("dyom:gunnerEnd",resourceRoot,stop)
for _,name in ipairs({"dyom:ended","dyom:banner"}) do addEventHandler(name,resourceRoot,stop) end

-- mouse look, same approach as the free camera (cursor hidden, deltas from the screen centre)
addEventHandler("onClientCursorMove",root,function(_,_,aX,aY)
    if not state then return end
    if isCursorShowing() or isMTAWindowActive() then mouseDelay = 5; return end
    if mouseDelay > 0 then mouseDelay = mouseDelay-1; return end
    aX,aY = aX-sw/2,aY-sh/2
    local half = state.arc/2
    state.yaw = clamp(state.yaw+math.deg(aX*0.0018),-half,half)
    state.pitch = clamp(state.pitch-math.deg(aY*0.0018),-60,70)
end)

addEventHandler("onClientPreRender",root,function()
    if not state then return end
    if not isElement(state.vehicle) or isPedDead(localPlayer) then return stop() end
    local dx,dy,dz = viewDirection()
    local x,y,z = getPedBonePosition(localPlayer,8)
    x,y,z = x+dx*0.18,y+dy*0.18,z+dz*0.18+0.05
    setCameraMatrix(x,y,z,x+dx*30,y+dy*30,z+dz*30,0,75)
    setPedAimTarget(localPlayer,x+dx*60,y+dy*60,z+dz*60)
    setPedControlState(localPlayer,"aim_weapon",true)
    -- the server turns the body; tell it the new heading a few times per second
    local now = getTickCount()
    if now-state.sentAt > 120 and math.abs(state.yaw-state.sent) > 1 then
        state.sent,state.sentAt = state.yaw,now
        triggerServerEvent("dyom:gunnerYaw",resourceRoot,state.yaw)
    end
end)

addEventHandler("onClientRender",root,function()
    if not state then return end
    local cx,cy = sw/2,sh/2
    local color = tocolor(255,255,255,230)
    dxDrawLine(cx-12,cy,cx-4,cy,color,2)
    dxDrawLine(cx+4,cy,cx+12,cy,color,2)
    dxDrawLine(cx,cy-12,cx,cy-4,color,2)
    dxDrawLine(cx,cy+4,cx,cy+12,color,2)
    dxDrawRectangle(cx-1,cy-1,2,2,color)
end)

addEventHandler("onClientResourceStop",resourceRoot,stop)
