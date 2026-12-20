-- GTA draws the radar (including live blips) between HUDRender and Render.
-- Compare the two frames only in the HUD corners, before DYOM draws its UI.
local sw,sh = guiGetScreenSize()
local scene,hud,effect,ready,verticalStretch
local compactFrame,scaleX,scaleY
local corners = {
    {0,0,0.40,0.31}, -- help
    {1,0,0.29,0.32}, -- status and wanted level
    -- Keep the radar disc's left and bottom edges fixed in GTA's 640x448 HUD.
    {0,1,0.24,0.33,36/640,-24/448},
    {1,1,0.43,0.24}, -- area
}

-- Native vehicle names can extend past the capture rectangle on wide
-- screens. Hide them only during GTA's HUD pass and draw one fitted label.
local hiddenName,vehicle,label
local function restoreName()
    if hiddenName then
        setPlayerHudComponentVisible("vehicle_name",true)
        hiddenName = false
    end
end

local function captureName()
    local current = getPedOccupiedVehicle(localPlayer)
    if current ~= vehicle then
        vehicle,label = current,nil
        if current then
            local name = string.upper(getVehicleName(current))
            local scale = math.min(sh*0.05/dxGetFontHeight(1,"pricedown"),
                sw*0.36/math.max(1,dxGetTextWidth(name,1,"pricedown")))
            label = {text=name,scale=scale,start=getTickCount()}
        end
    end
    if isPlayerHudComponentVisible("vehicle_name") then
        hiddenName = setPlayerHudComponentVisible("vehicle_name",false)
    end
end

local function drawName()
    if not label then return end
    local age = getTickCount()-label.start
    if age>=4000 then label=nil return end
    local alpha = 255*math.min(1,age/200,(4000-age)/600)
    local x,y = sw-sh*0.06,sh*0.69
    local shadow = math.max(1,math.floor(sh/450))
    dxDrawText(label.text,0,0,x+shadow,y+shadow,tocolor(0,0,0,alpha),label.scale,"pricedown","right","bottom")
    dxDrawText(label.text,0,0,x,y,tocolor(114,180,104,alpha),label.scale,"pricedown","right","bottom")
end

-- GTA draws full-screen masks in the same pass as the HUD. Scaling just
-- their corners breaks the continuous image around the centre of the screen.
local fullScreenViews = {[34]=true,[35]=true,[36]=true,[43]=true}
local function captureScene()
    restoreName()
    ready,compactFrame = false,false
    -- GTA applies fadeCamera between our captures, changing the entire scene.
    if DyomView.doorFading then return end
    -- Chat input counts as an MTA window, but GTA still draws its normal HUD.
    if isPlayerMapVisible() or (isMTAWindowActive() and not isChatBoxInputActive()) then return end
    if getPedControlState(localPlayer,"aim_weapon") and fullScreenViews[getPedWeapon(localPlayer)] then return end
    ready = dxUpdateScreenSource(scene,true)
    if ready then captureName() end
end

local function drawHud()
    if not ready then return end
    ready = false
    local showName = hiddenName
    restoreName()
    if DyomView.doorFading or not dxUpdateScreenSource(hud,true) then return end
    compactFrame=true
    for _,box in ipairs(corners) do
        local x,y,w,h = box[1],box[2],box[3],math.min(0.5,box[4]*verticalStretch)
        dxSetShaderValue(effect,"corner",x,y,w,h)
        dxSetShaderValue(effect,"pivotOffset",box[5] or 0,(box[6] or 0)*verticalStretch)
        dxDrawImage(x*sw*(1-w),y*sh*(1-h),w*sw,h*sh,effect)
    end
    if showName then drawName() end
end

local function hudStretch()
    local status = dxGetStatus()
    local a,b = tostring(status.SettingAspectRatio):match("(%d+):(%d+)")
    local ratio = a and tonumber(a)/tonumber(b) or sw/sh
    -- GTA sizes X against a 4:3 canvas. HUD matching enlarges Y as well.
    return status.SettingHUDMatchAspectRatio and ratio*0.75 or 1
end

local normalStretch,lastCheck
local function normalHudStretch()
    local now=getTickCount()
    if not lastCheck or (now-lastCheck)%4294967296>=1000 then
        normalStretch,lastCheck=hudStretch(),now
    end
    return normalStretch
end

local function updateScale()
    local sy = hudStretch()
    verticalStretch = sy
    local height = math.min(0.94,sy,sw/sh*0.75)
    scaleX,scaleY=height*sh/sw*4/3,height/sy
    dxSetShaderValue(effect,"hudScale",scaleX,scaleY)
end

-- Cover only GTA's centre sprite. Its centre is (87,382) on the
-- 640x448 HUD canvas. Use the same pivot as the compact HUD pass.
function DyomView.drawHeading(car)
    if DyomView.doorFading or isPlayerMapVisible() or not isPlayerHudComponentVisible("radar") then return end
    local sx,sy=sw/640,sh/448*(verticalStretch or normalHudStretch())
    local kx,ky=1,1
    if compactFrame then kx,ky=scaleX,scaleY end
    local x,y=(36+51*kx)*sx,sh-(24+42*ky)*sy
    local radius=math.max(6,7*sx*math.max(kx,ky))
    local angle=0
    if car then
        local m=getElementMatrix(car)
        if not m then return end
        local cx,cy,_,lx,ly=getCameraMatrix()
        angle=math.atan2(m[2][1],m[2][2])-math.atan2(lx-cx,ly-cy)
    end
    local dx,dy=math.sin(angle)*radius,-math.cos(angle)*radius
    local white=tocolor(255,255,255,255)
    local function point(f,r)
        return {x+dx*f-dy*r,y+dy*f+dx*r,white}
    end
    dxDrawCircle(x,y,radius,0,360,tocolor(0,0,0,255),tocolor(0,0,0,255),24)
    dxDrawPrimitive("trianglefan",false,point(0.92,0),point(-0.56,0.61),
        point(-0.28,0),point(-0.56,-0.61))
end

local function release()
    compactFrame,verticalStretch=false,nil
    restoreName()
    vehicle,label = nil,nil
    if effect then destroyElement(effect) end
    if scene then destroyElement(scene) end
    if hud then destroyElement(hud) end
    effect,scene,hud,ready = nil,nil,nil,false
end

function DyomView.enableHud(enabled)
    if not enabled then
        removeEventHandler("onClientHUDRender",root,captureScene)
        removeEventHandler("onClientRender",root,drawHud)
        removeEventHandler("onClientRestore",root,updateScale)
        release()
        return false
    end
    effect = dxCreateShader("client/ui/compact_hud.fx")
    scene = dxCreateScreenSource(sw,sh)
    hud = dxCreateScreenSource(sw,sh)
    if not (effect and scene and hud and dxSetShaderValue(effect,"sceneTexture",scene)
        and dxSetShaderValue(effect,"screenSize",sw,sh,1/sw,1/sh)
        and dxSetShaderValue(effect,"hudTexture",hud)) then
        release()
        outputChatBox("[Editor] Compact HUD unavailable. Using the standard HUD.",255,180,90)
        return false
    end
    updateScale()
    addEventHandler("onClientRestore",root,updateScale)
    addEventHandler("onClientHUDRender",root,captureScene,true,"low-10")
    addEventHandler("onClientRender",root,drawHud,true,"high+100")
    return true
end
