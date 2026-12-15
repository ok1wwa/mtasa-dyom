-- GTA draws the radar (including live blips) between HUDRender and Render.
-- Compare the two frames only in the HUD corners, before DYOM draws its UI.
local sw,sh = guiGetScreenSize()
local scene,hud,effect,ready,verticalStretch
local corners = {
    {0,0,0.40,0.31}, -- help
    {1,0,0.29,0.32}, -- status and wanted level
    {0,1,0.24,0.33}, -- radar
    {1,1,0.43,0.24}, -- area and vehicle
}

-- GTA draws full-screen masks in the same pass as the HUD. Scaling just
-- their corners breaks the continuous image around the centre of the screen.
local fullScreenViews = {[34]=true,[35]=true,[36]=true,[43]=true}
local function captureScene()
    ready = false
    if isPlayerMapVisible() or isMTAWindowActive() then return end
    if getPedControlState(localPlayer,"aim_weapon") and fullScreenViews[getPedWeapon(localPlayer)] then return end
    ready = dxUpdateScreenSource(scene,true)
end

local function drawHud()
    if not ready then return end
    ready = false
    if not dxUpdateScreenSource(hud,true) then return end
    for _,box in ipairs(corners) do
        local x,y,w,h = box[1],box[2],box[3],math.min(0.5,box[4]*verticalStretch)
        dxSetShaderValue(effect,"corner",x,y,w,h)
        dxDrawImage(x*sw*(1-w),y*sh*(1-h),w*sw,h*sh,effect)
    end
end

local function updateScale()
    local status = dxGetStatus()
    local a,b = tostring(status.SettingAspectRatio):match("(%d+):(%d+)")
    local ratio = a and tonumber(a)/tonumber(b) or sw/sh
    -- GTA sizes X against a 4:3 canvas. HUD matching enlarges Y as well.
    local sy = status.SettingHUDMatchAspectRatio and ratio*0.75 or 1
    verticalStretch = sy
    local height = math.min(0.8,sy,sw/sh*0.75)
    dxSetShaderValue(effect,"hudScale",height*sh/sw*4/3,height/sy)
end

local function release()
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
