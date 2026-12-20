-- GTA draws the radar (including live blips) between HUDRender and Render.
-- Compare the two frames only in the HUD corners, before DYOM draws its UI.
local sw,sh = guiGetScreenSize()
local scene,hud,effect,ready,verticalStretch
local measuringFade
local clock,fist,sniper,unit
local disc,ring,scope,ringSize,ringLeft,ringTop
local scaleX,scaleY,radarX
local restoreClock,restoreWeapon,hiddenScope
local frameClock,frameIcon
local corners = {
    {0,0,0.40,0.31}, -- help
    {1,0,0.29,0.32}, -- status and wanted level
    {0,1,0.24,0.33}, -- radar, anchored to the bottom left
    -- Area names can cross the centre. The mission HUD fits the whole label.
}

-- Native vehicle names can extend past the capture rectangle on wide
-- screens. Hide them only during GTA's HUD pass and draw one fitted label.
local hiddenName,vehicle,label
local hiddenRadio,channel,station
local function restoreComponents()
    if restoreClock~=nil then setPlayerHudComponentVisible("clock",restoreClock) end
    if restoreWeapon~=nil then setPlayerHudComponentVisible("weapon",restoreWeapon) end
    if hiddenScope then setPlayerHudComponentVisible("crosshair",true) end
    restoreClock,restoreWeapon,hiddenScope=nil,nil,false
    if hiddenRadio then
        setPlayerHudComponentVisible("radio",true)
        hiddenRadio=false
    end
    if hiddenName then
        setPlayerHudComponentVisible("vehicle_name",true)
        hiddenName = false
    end
end

-- A menu or cutscene can start between the two render callbacks. Never
-- save temporary sprite suppression as the player's HUD preference.
function DyomView.beforeHudSnapshot()
    ready=false
    restoreComponents()
end

-- Render the supplied HD sprites at their final size, outside the capture.
local function drawClock()
    local hour,minute=getTime()
    local value=("%02d:%02d"):format(hour,minute)
    local right=sw-31*unit
    for i=5,1,-1 do
        local glyph=tonumber(value:sub(i,i)) or 10
        local width=glyph==10 and 8 or 13.5
        dxDrawImageSection(math.floor(right-(width/2+8)*unit),math.floor(21*unit),
            16*unit,23*unit,glyph*56,0,56,72,clock)
        right=right-width*unit
    end
end

-- Use a replacement when available, otherwise let GTA supply the icon.
-- nil means no visibility change. false means restore a hidden component.
local function captureSprite(component,visible,sprite,recover)
    if not visible and not recover then return end
    local native=not sprite
    if visible==native then return nil,sprite end
    if setPlayerHudComponentVisible(component,native) then return visible,sprite end
end

-- GTA centres radio names across the help and status capture boundaries.
-- Suppress the native text only during capture and draw one centred line.
local function captureRadio(current)
    if not isPlayerHudComponentVisible("radio") then
        channel,station=nil,nil
        return
    end
    hiddenRadio=setPlayerHudComponentVisible("radio",false)
    local nextChannel=current and getRadioChannel() or nil
    if nextChannel==channel and current==vehicle then return end
    local previous=channel
    channel,station=nextChannel,nil
    if not channel or (channel==0 and not previous) then return end
    local name=getRadioChannelName(channel)
    if not name then return end
    name=string.upper(name)
    local scale=math.min(sh*0.04/dxGetFontHeight(1,"bankgothic"),
        sw*0.40/math.max(1,dxGetTextWidth(name,1,"bankgothic")))
    station={name=name,scale=scale,start=getTickCount()}
end

local function drawRadio()
    if not station then return end
    local age=getTickCount()-station.start
    if age>=2500 then station=nil return end
    local alpha=255*math.min(1,(2500-age)/450)
    local y=sh*0.055
    local stroke=math.max(1,math.floor(sh/540+0.5))
    for x=-stroke,stroke,stroke do
        for dy=-stroke,stroke,stroke do
            if x~=0 or dy~=0 then
                dxDrawText(station.name,x,y+dy,sw+x,sh+dy,tocolor(0,0,0,alpha),station.scale,"bankgothic","center","top")
            end
        end
    end
    dxDrawText(station.name,0,y,sw,sh,tocolor(190,135,47,alpha),station.scale,"bankgothic","center","top")
end

local function captureComponents()
    local id=getPedWeapon(localPlayer)
    local icon=id==0 and fist or id==34 and sniper
    local hasWeapon=isPlayerHudComponentVisible("weapon")
    local hasClock=isPlayerHudComponentVisible("clock")
    -- Some sessions keep the icon and clock disabled after leaving a hidden
    -- HUD. Recover the status panel only while gameplay stats are visible.
    local recover=not hasWeapon and isPlayerHudComponentVisible("ammo")
        and isPlayerHudComponentVisible("health")
    restoreClock,frameClock=captureSprite("clock",hasClock,clock,recover)
    restoreWeapon,frameIcon=captureSprite("weapon",hasWeapon,icon,recover)
    local current = getPedOccupiedVehicle(localPlayer)
    captureRadio(current)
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
    restoreComponents()
    ready = false
    -- Native camera fades change the whole image between captures.
    if DyomView.doorFading or (DyomHome and (DyomHome.inMenu() or not DyomHome.loggedIn())) then return end
    -- Chat input counts as an MTA window, but GTA still draws its normal HUD.
    if isPlayerMapVisible() or (isMTAWindowActive() and not isChatBoxInputActive()) then return end
    local weapon=getPedWeapon(localPlayer)
    if weapon==34 and isPlayerCrosshairVisible then
        -- Holding aim does not mean the lens is active yet. Keep the HUD
        -- compact through the transition and leave zoom to GTA.
        if isPlayerCrosshairVisible() then
            if not scope or not isPlayerHudComponentVisible("crosshair") or getPedOccupiedVehicle(localPlayer) then return end
            hiddenScope=setPlayerHudComponentVisible("crosshair",false)
            if not hiddenScope or not dxDrawImage(0,0,sw,sh,scope) then restoreComponents(); return end
        end
    elseif fullScreenViews[weapon] and getPedControlState(localPlayer,"aim_weapon") then
        return
    end
    ready = dxUpdateScreenSource(scene,true)
    if ready then
        captureComponents()
        -- GTA darkens the scene between captures. Sample its actual gain
        -- from a white corner pixel, overwritten by the help panel pass.
        measuringFade=DyomView.compactDoorFade and dxDrawRectangle(0,0,1,1,tocolor(255,255,255)) or false
    end
end

local function drawHud()
    if not ready then restoreComponents(); return end
    ready = false
    local showName,showClock,icon,showRadio = hiddenName,frameClock,frameIcon,hiddenRadio
    restoreComponents()
    if DyomView.doorFading then return end
    if dxUpdateScreenSource(hud,true) then
        dxSetShaderValue(effect,"measureFade",measuringFade and 1 or 0)
        for _,box in ipairs(corners) do
            -- Match the shader bounds to whole destination pixels.
            local x,y=box[1],box[2]
            local w=math.ceil(box[3]*sw)
            local h=math.ceil(math.min(0.5,box[4]*verticalStretch)*sh)
            if dxSetShaderValue(effect,"corner",x,y,w/sw,h/sh)
                and dxSetShaderValue(effect,"hudScale",y==1 and radarX or scaleX,scaleY) then
                if dxDrawImage(x*(sw-w),y*(sh-h),w,h,effect) and y==1 and ring
                    and isPlayerHudComponentVisible("radar") then
                    dxDrawImage(ringLeft,ringTop,ringSize,ringSize,ring)
                end
            end
        end
    end
    if icon then dxDrawImage(sw-143*unit,20*unit,47*unit,58*unit,icon) end
    if showClock then drawClock() end
    if showName then drawName() end
    if showRadio then drawRadio() end
end

local function updateScale()
    local status = dxGetStatus()
    local a,b = tostring(status.SettingAspectRatio):match("(%d+):(%d+)")
    local ratio = a and tonumber(a)/tonumber(b) or sw/sh
    -- GTA sizes X against a 4:3 canvas. HUD matching enlarges Y as well.
    local sy = status.SettingHUDMatchAspectRatio and ratio*0.75 or 1
    verticalStretch = sy
    -- GTA still masks the sides separately from the crosshair. Fit inside
    -- its 210-unit half-width and leave room for the rim and pixel rounding.
    local aperture=math.min(sw*210/640/sy,sh*210/448)
    if scope and not dxSetShaderValue(scope,"lens",sw,sh,aperture-8) then
        destroyElement(scope)
        scope=nil
    end
    local height = math.min(0.94,sy,sw/sh*0.75)
    unit=height*sh/480
    -- The GTA disc spans 102 by 84 units on a 640 by 448 canvas.
    -- Apply one circular transform to the map, ring and every live blip.
    scaleX,scaleY=height*sh/sw*4/3,height/sy
    radarX=height*sh/sw*84/448*640/102
    ringSize=sw*102/640*radarX
    ringLeft,ringTop=sw*36/640*radarX,sh-sh*108/448*sy*scaleY
    if ring and not dxSetShaderValue(ring,"bounds",36/640,1-108/448*sy,102/640,84/448*sy) then
        destroyElement(ring)
        ring=nil
    end
end

local function release()
    restoreComponents()
    vehicle,label,channel,station = nil,nil,nil,nil
    if effect then destroyElement(effect) end
    if clock then destroyElement(clock) end
    if fist then destroyElement(fist) end
    if sniper then destroyElement(sniper) end
    if scope then destroyElement(scope) end
    if ring then destroyElement(ring) end
    if disc then destroyElement(disc) end
    clock,fist,sniper,scope,ring,disc=nil,nil,nil,nil,nil,nil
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
        and dxSetShaderValue(effect,"pivotOffset",0,0)
        and dxSetShaderValue(effect,"screenSize",sw,sh,1/sw,1/sh)
        and dxSetShaderValue(effect,"hudTexture",hud)) then
        release()
        outputChatBox("[Editor] Compact HUD unavailable. Using the standard HUD.",255,180,90)
        return false
    end
    clock=dxCreateTexture("client/ui/hud-clock.png","argb",false,"clamp")
    fist=dxCreateTexture("client/ui/hud-fist.png","argb",true,"clamp")
    sniper=svgCreate(256,256,"client/ui/hud-sniper.svg")
    disc=dxCreateTexture("client/ui/hud-disc.png","argb",true,"clamp")
    ring=disc and dxCreateShader("client/ui/hud_disc.fx")
    if ring and not (dxSetShaderValue(ring,"quadrant",disc) and dxSetShaderValue(ring,"nativeHud",hud)) then
        destroyElement(ring)
        ring=nil
    end
    scope=dxCreateShader("client/ui/hud_scope.fx")
    updateScale()
    addEventHandler("onClientRestore",root,updateScale)
    addEventHandler("onClientHUDRender",root,captureScene,true,"low-10")
    addEventHandler("onClientRender",root,drawHud,true,"high+100")
    return true
end
